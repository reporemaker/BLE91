/// Üç sekmeli uygulama: Saat, Yüzler, Ayarlar. Her ekranın bir adı (id) var; ekran tanımı (Spec)
/// adından ve uygulamanın durumundan üretilir (design/uygulama.html P tablosunun karşılığı).
///
/// Geçiş kuralı: kullanıcının kendi yaptığı geçiş (sekme, geri, satır) beklemeden olur;
/// uygulamanın kendi yaptığı geçiş (yazıldı, bulundu) kısa bir solmayla gelir.
library;

import 'dart:async';
import 'dart:io' show File;
import 'dart:ui' as ui;
import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform, listEquals, visibleForTesting;
import 'package:flutter/material.dart' hide Tab;
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:universal_ble/universal_ble.dart';

import '../app/app_state.dart';
import '../app/app_update.dart';
import '../app/author_book.dart' show AuthorStatus;
import '../app/glyphs.dart';
import '../app/lcd_font.dart';
import '../app/mac_lock.dart';
import '../app/share_text.dart';
import '../app/model.dart';
import '../app/screen_texts.dart';
import '../kernel/ble_scan.dart' show kKernelName;
import '../kernel/kernel_link.dart' show KernelError;
import '../kernel/firmware_image.dart' show splitBundle;
import '../kernel/module_import.dart' show OpenCheck, kOpenFileMax, watchFingerprint, watchFingerprintLength;
import '../kernel/module_manifest.dart' show ManifestIssue, ModKey, ModSetting;
import '../kernel/link_log.dart';
import '../kernel/protocol.dart';
import '../kernel/updater.dart';
import '../l10n/app_localizations.dart';
import '../ui/desk_scale.dart' show isDesk;
import '../ui/drag_proxy.dart';
import '../ui/lcd.dart';
import '../ui/owner_card.dart';
import '../ui/page.dart';
import '../ui/pick_file.dart';
import '../ui/parts.dart';
import '../ui/segments.dart';
import 'fault_text.dart';

part 'guncelle.dart';
part 'saat.dart';
part 'yuzler.dart';
part 'ayarlar.dart';
part 'ikinci.dart';
part 'yazilar.dart';
part 'sahiplik.dart';
part 'foreign_settings.dart';

class AppShell extends StatefulWidget {
  const AppShell({super.key, required this.app, this.start, this.debugInit});
  final AppState app;

  /// Taslak ve testler için: açılış ekranı.
  final String? start;

  /// Testler için: açılıştan önce ekran durumunu hazırlar (hangi mod, hangi liste).
  final void Function(ShellState s)? debugInit;

  @override
  State<AppShell> createState() => ShellState();
}

class ShellState extends State<AppShell> {
  AppState get app => widget.app;
  late AppLocalizations l;

  String id = 'home';
  double _fade = 1;
  Timer? _swapT, _auto, _pendT;
  final scroll = ScrollController();

  // ekranlar arası taşınan küçük durumlar
  bool busy = false;
  bool _choiceBusy = false; // bir seçim yazılıyor: öbür seçimler basılmaz (geri alma yalnız onu geri alsın)
  String? pendKey; // yanıp sönen seçim parçası: "anahtar,sıra"
  String? inlineErr;
  bool taking = false; // Ollee uygulamasından dönüş görüntüsü okunuyor
  String up = 'yuzler'; // yüz sayfasından Geri: hangi listeye
  String mup = 'modlar'; // modun yerinden Geri
  String curMode = 'al';
  String retry = 'home'; // "Olmadı." ekranında yeniden dene
  String failBack = 'home';
  String? oldFace; // "Yazılım eski." ekranının yüzü
  String oldBack = 'yuzler';
  String? pick;
  // Mod ekleme (modun sayfasında Yer: Ana / İkinci): beklerken düğmenin yazısı, yükleme ilerlemesi, bitince açılan
  // sayfanın onay satırı ve hangi sayfada durduğu; olmazsa "Olmadı" sayfasının nedeni
  String? busyText;
  double? addProgress;
  String? addedNote;
  String? addedAt;
  String? failNote;
  String? addFresh; // eklenen mod saatte değildi: işlem bitip sayfa geçene kadar sayfası "Saatte yok." kalır
  String? addOff; // eklenen mod saatte kapalıydı: işlem bitip sayfa geçene kadar sayfası "Kapalı" kalır ("Ana menüde." bir an görünmesin)
  String? failGo; // iş yarıda kaldıysa "Olmadı"dan Geri ve Yeniden dene buraya (iş belirler; yoksa yazmanın sayfası)
  int writeGen = 0; // her yazmada ve süre dolunca artar: geride kalan işin sonuçları eskisini bilir
  String tmBack = 'fsaat'; // elle saat ayarından Geri: saat yüzü ya da ana menünün SET satırı
  bool lostJustRead = false; // numara yazılırken saatten okundu: kayıp ekranı sayfası açılınca yeniden okunmaz
  bool lostOnAfterNumber = false; // numarasızken kayıp ekranı açılmak istendi: numara yazılınca açılır
  int acc = 0; // açık 2FA hesabı
  int htKey = 0; // düzenlenen Ht tuşu (A, A uzun, L, L uzun)
  bool htPost = false, htReply = false;
  // 2FA hesabı eklenirken: anahtar yalnız bellekte durur, saate yazılınca ya da akıştan çıkılınca silinir
  Uint8List? totpSecret;
  String? totpName;
  String? keyText;
  // 2F adı (gizli değil): yazma başarısız olup yeniden denenirken alan yazılan adla dolu gelsin
  String? nameDraft;
  String ringBack = 'home'; // telefon çalarken açık olan ekran
  Map<String, int>? _snap;
  bool _commit = false;
  double? progress;
  // ekran yazıları: hangi modun yazıları, açık yazı, düzenlenen çizgiler, seçili hane, saatte gösterim
  String txMode = 'saat';
  String txBack = 'fsaat';
  int txIdx = 0;
  List<int> txDraft = const [];
  int txSel = 0;
  bool txPreview = false;
  Timer? txPreviewT;
  // alarm düzenleyici: açık yer (null: yeni alarm) ve taslağı
  int? alSlot = 0;
  WatchAlarm alDraft = const WatchAlarm(h: 7, m: 0);
  DateTime tmDraft = DateTime(2026); // elle saat ayarının taslağı
  Timer? _runT; // kronometre ya da geri sayım çalışırken ekrandaki süreler ilerler
  final field = TextEditingController();
  final fieldFocus = FocusNode();
  DateTime _themeLock = DateTime(0);
  File? appFile; // indirilip doğrulanmış yeni uygulama
  UpdateFault? appFault; // uygulama güncellemesi neden olmadı
  String? linkLogText; // bağlantı günlüğü sayfası: dosyadan okunan metin (testler hazır verir)
  // sahiplik ekranı: üç alan (ad soyad, e-posta, telefon); yazma olmazsa "Olmadı"dan dönünce alanlar yazılanla dolu gelsin
  final ownerFields = List.generate(3, (_) => TextEditingController());
  final ownerFocus = List.generate(3, (_) => FocusNode());
  List<String>? ownerDraft;
  OwnerCard? ownerBase; // alanların doldurulduğu kart: yalnız kullanıcının değiştirdiği alanlar yazılır
  // Dosyadan mod ekleme: seçilen dosyanın denetimi, seçilen menü, yükleme ilerlemesi, saatte onay (kalan saniye) ve sonuç
  ImportPreview? impPreview;
  ForeignResult? impResult;
  Where impWhere = Where.second;
  double? impProgress;
  bool impWaiting = false;
  bool impLostEarly = false; // saat modu kurmadı: eski sırada onaydan önce, dev22'de onay beklerken ya da veri bitmeden koptu
  bool impFirst = false; // dev22 sırası (KernelLink.approveFirstOk): önce saatte onay, A'dan sonra gönderim
  bool impApproved = false; // dev22: saatte A'ya basıldı, veri gidiyor (sonuç sayfasına dek kalır)
  bool impCounting = false; // saat parmak izini gösteriyor: geri sayım sürüyor (dev22'de 'Y' 'T' kabulünden önce durur)
  int impLeft = kImportWait;
  int impGen = 0; // her kurulumda ve bağlantı kopunca artar: ekranın bıraktığı işin sonucu gösterilmez
  Timer? impTimer;
  DateTime? impPausedAt; // sayfadan çıkılan an: dönünce sayaç kalan süreden sürer
  VoidCallback? impDeferred; // sonuç telefon çalarken geldi: sayfaya dönünce gösterilir
  bool impPicking = false;
  String? impBundled; // kurulan paket modunun kimliği (installBundled yolu; denetim sayfası yok); dosyadan eklemede null

  @override
  void initState() {
    super.initState();
    id = widget.start ?? 'home';
    app.addListener(_changed);
    field.addListener(() => setState(() {}));
    for (final c in ownerFields) {
      c.addListener(() => setState(() {}));
    }
    widget.debugInit?.call(this);
    _enter(id);
  }

  @override
  void dispose() {
    app.removeListener(_changed);
    _swapT?.cancel();
    _auto?.cancel();
    _pendT?.cancel();
    txPreviewT?.cancel();
    _runT?.cancel();
    impTimer?.cancel();
    scroll.dispose();
    field.dispose();
    fieldFocus.dispose();
    for (final c in ownerFields) {
      c.dispose();
    }
    for (final f in ownerFocus) {
      f.dispose();
    }
    super.dispose();
  }

  void _changed() {
    if (!mounted) return;
    if (app.ringing && id != 'fring') {
      ringBack = id;
      go('fring', cut: false);
      return;
    }
    _syncRun();
    // yükleme sırasında bağlantı koptu (onay beklerken ya da öncesinde): Geri ve sekmeler açılır, sayfa durumu söyler (saatte A yine kurabilir)
    if (id == 'iyukle' && busy && !app.connected) {
      importLost();
      return;
    }
    // ayarı olan modun ilk sayfası: saatteki mod sayfanın modu çıkmadı, yazılmadı; modun sayfasına dönülür
    if (foreignSettingsGone) {
      go('iyabanci', cut: false);
      return;
    }
    setState(() {});
  }

  /// Ekran parçalarından durum değişikliği (setState korumalıdır).
  void refresh(VoidCallback f) => setState(f);

  void clearTotpDraft() {
    totpSecret = null;
    totpName = null;
    keyText = null;
  }

  // ---------------------------------------------------------------- gezinme
  /// [cut]: kullanıcının kendi geçişi, beklemeden. Değilse kısa solma.
  void go(String to, {bool cut = true}) {
    _auto?.cancel();
    _swapT?.cancel();
    _pendT?.cancel();
    pendKey = null;
    inlineErr = null;
    if (to == id) {
      setState(() {
        addOff = null;
        addFresh = null; // sayfa geçmedi: ekleme bittiyse sayfa hemen güncel durumu gösterir
        _releaseHold();
      });
      return;
    }
    _leave(id, to);
    if (cut || reduceMotion(context)) {
      setState(() {
        id = to;
        _fade = 1;
        _releaseHold();
      });
      _enter(to);
      _resetScroll();
      return;
    }
    setState(() => _fade = 0);
    _swapT = Timer(const Duration(milliseconds: 100), () {
      if (!mounted) return;
      setState(() {
        id = to;
        _fade = 1;
        _releaseHold();
      });
      _enter(to);
      _resetScroll();
    });
  }

  /// Yazma bitince sayfa solarak geçerken (100 ms) eski sayfa "Ekleniyor" durumunda kalır: yazmanın yeni durumu
  /// ("Ana menüde." başlığı) solan sayfada bir an görünmesin. Sayfa geçince bırakılır.
  bool _holdBusy = false;

  /// Sayfa solarak geçiyor (yazma bitti, yeni sayfa henüz yok).
  @visibleForTesting
  bool get fading => _fade < 1;

  void _releaseHold() {
    if (!_holdBusy) return;
    _holdBusy = false;
    busy = false;
    busyText = null;
    addProgress = null;
  }

  void _resetScroll() {
    if (scroll.hasClients) scroll.jumpTo(0);
  }

  /// Ekrandaki süreler saniyede bir çizilir; saate sorulmaz. Geri sayım bitince saatten bir kez okunur.
  void _syncRun() {
    final on = id == 'fst' && app.connected && app.run?.moving == true;
    if (!on) {
      _runT?.cancel();
      _runT = null;
      return;
    }
    _runT ??= Timer.periodic(const Duration(seconds: 1), (_) {
      final r = app.run;
      if (r != null && r.cd == 1 && r.left(DateTime.now()) == Duration.zero) unawaited(app.readRun());
      if (mounted) setState(() {});
    });
  }

  void _leave(String from, String to) {
    if (from == 'fst') {
      _runT?.cancel();
      _runT = null;
    }
    if (from == 'iayar') leaveForeignSettings();
    if (from == 'iyukle') {
      impTimer?.cancel();
      if (impWaiting && impCounting) impPausedAt = DateTime.now();
    }
    // düzenleyiciden yazmadan çıkıldı: eski değerler geri gelir
    if (_snap != null && !_commit && _editorKeys(from) != _editorKeys(to)) {
      _restore(_snap!);
      _snap = null;
    }
    _commit = false;
    pick = null;
    if (from == addedAt) addedNote = addedAt = null; // onay satırı bir kez görünür
    if (from == 'fring' && app.ringing) app.stopRing(); // Geri ya da sekme de susturur
    if (from == 'yazi' && txPreview) {
      txPreviewT?.cancel();
      txPreview = false;
      unawaited(app.stopPreview()); // düzenleyiciden çıkınca saat yüzüne döner
    }
    if (from == 'f2fkey') keyText = field.text;
    if ({'f2fkey', 'f2fname'}.contains(from) && !{'f2fkey', 'f2fname', 'wrfail'}.contains(to)) clearTotpDraft();
    if (from == 'wrfail' && !{'f2fkey', 'f2fname'}.contains(to)) clearTotpDraft(); // sır, başarısız yazmadan sonra da bellekte kalmasın
    if ({'f2fname', 'f2fren'}.contains(from)) nameDraft = to == 'wrfail' ? field.text : null;
    if (from == 'wrfail' && !{'f2fname', 'f2fren'}.contains(to)) nameDraft = null;
    if (from == 'owner') ownerDraft = to == 'wrfail' ? [for (final c in ownerFields) c.text] : null;
    if (from == 'wrfail' && to != 'owner') ownerDraft = null;
  }

  void _enter(String to) {
    final lostFresh = lostJustRead;
    lostJustRead = false;
    addFresh = null; // ekleme bitti ve sayfa geçti (solma bitti)
    addOff = null;
    final keys = _editorKeys(to);
    if (keys != null && _snap == null) _snap = _snapshot(keys);
    if ({'yuzler', 'fal', 'fsaat'}.contains(to)) {
      unawaited(app.reread(() => mounted && _snap == null && !busy && pendKey == null)); // saatte tuşlarla değişmiş olabilir
    }
    if (to == 'iyukle') {
      final d = impDeferred;
      if (d != null) {
        impDeferred = null;
        Future.microtask(() => mounted ? d() : null);
      } else if (impWaiting && impCounting) {
        resumeWait();
      }
    }
    if (to == 'fst' && app.caps.alarms && app.connected) unawaited(app.readRun());
    if (to == 'iayar') enterForeignSettings();
    if (to == 'fwanew') field.text = '';
    if (to == 'fwa' || to == 'fwanone') {
      lostOnAfterNumber = false;
      // saatteki açık/kapalı durumu okunur: telefondaki değer eski olabilir, hiç okunmadıysa sayfa "Açık" göstermez
      if (!lostFresh && app.connected && app.caps.lostSwitch) unawaited(app.readLost());
    }
    if (to == 'owner') enterOwner();
    // saatin ışığı: saatteki değer okunur (telefondaki kopya eski olabilir, bağlanınca okunamamış olabilir)
    if (to == 'aisik' && app.connected && app.caps.light) unawaited(app.readLight());
    if (to == 'upnone' || to == 'upoff') unawaited(app.checkRestore());
    if (to == 'alog') unawaited(_readLinkLog());
    if (to == 'fwaedit') field.text = app.lostNumber ?? '';
    if (to == 'f2fkey') field.text = keyText ?? '';
    if (to == 'f2fname') field.text = nameDraft ?? totpNameFrom(totpName); // öneri: bağlantıdaki hesap adından
    if (to == 'f2fren') {
      clearTotpDraft(); // ad değiştirmede anahtar yok: önceki eklemeden bellekte bir şey kalmasın
      field.text = nameDraft ?? _acc?.label ?? '';
    }
    if (to == 'f2fname' || to == 'f2fren') nameDraft = null;
    if (to == 'fhtedit') {
      final b = app.httpButtons[htKey];
      field.text = b.url;
      htPost = b.post;
      htReply = b.reply;
    }
  }

  /// Günlük dosyası okunur (açıksa); test ve gösterimde günlük yoksa hazır verilen metin kalır.
  Future<void> _readLinkLog() async {
    final log = LinkLog.current;
    if (log == null) return;
    final text = await log.read();
    if (mounted && id == 'alog') setState(() => linkLogText = text);
  }

  void announce(String text) {
    final dir = Directionality.maybeOf(context) ?? ui.TextDirection.ltr;
    // ignore: deprecated_member_use
    SemanticsService.announce(text, dir);
  }

  void tab(Tab t) => go(switch (t) {
    Tab.saat => 'home',
    Tab.yuzler => 'yuzler',
    Tab.ayarlar => 'ayarlar',
  });

  /// Saate yazma: düğme "Yazılıyor" olur, saat onaylayınca [then] ekranına solarak geçilir.
  /// [wait]: beklerken düğmenin yazısı ve duyurusu ("Ekleniyor"); [done]: bitince duyurulan ("Ana menüye eklendi.").
  Future<void> write(Future<bool> Function() job, {required String then, required String back, String? retryTo, String? wait, String? Function()? done}) async {
    if (busy) return;
    setState(() {
      busy = true;
      busyText = wait;
    });
    _commit = true;
    app.clearModuleFault(); // "Olmadı" sayfası yalnız bu yazmanın nedenini söyler
    failNote = null;
    failGo = null;
    writeGen++;
    announce(wait ?? l.statusWriting);
    var ok = false;
    try {
      // Her komutun kendi zaman aşımı var; modül yüklemesi (120 parça + imza) dakikayı bulabilir. Kısa bir üst sınır
      // işi ekranda "başarısız" gösterip arkada sürdürür, ikinci yazma onunla çakışırdı. Bu yalnız son çare.
      ok = await job().timeout(
        const Duration(minutes: 3),
        onTimeout: () {
          writeGen++; // iş arkada sürse de sonucu bu ekrana yazılmaz (eski "… menüye eklendi" satırı kalmaz)
          return false;
        },
      );
    } catch (_) {}
    if (!mounted) return;
    // addFresh sayfa geçince silinir (_enter): solma sırasında eklenen modun sayfası "Saatte yok." kalır
    if (ok) {
      _holdBusy = true; // düğme sayfa geçene kadar meşgul kalır (go bırakır)
      _snap = null;
      announce(done?.call() ?? l.a11ySaved);
      go(then, cut: false);
    } else {
      busy = false;
      busyText = null;
      addProgress = null;
      _commit = false;
      retry = failGo ?? retryTo ?? id;
      failBack = failGo ?? back;
      go('wrfail', cut: false);
    }
  }

  /// Seçim parçası: dokununca yanıp söner, saat onaylayınca sabit yanar; olmazsa satırın altına tek cümle gelir.
  /// Saat onayladıysa true.
  Future<bool> writeChoice(String key, int index, void Function() apply, void Function() undo, {Future<bool> Function()? job}) async {
    // Yazılırken ikinci seçim kabul edilmez: ilki olmazsa tüm modelin anlık görüntüsüne dönmek ikincinin değişikliğini de silerdi
    if (_choiceBusy) return false;
    _choiceBusy = true;
    try {
      // yazma telefondaki kopyada başka şey de değiştirebilir (eski yerleşimde 00'ın ana menüye geçmesi): olmazsa o da geri
      final snap = app.watch.snapshot();
      apply();
      setState(() {
        pendKey = '$key,$index';
        inlineErr = null;
      });
      final ok = await (job ?? app.writeSettings)();
      if (!mounted) return false;
      if (ok) {
        _pendT = Timer(const Duration(milliseconds: 700), () {
          if (mounted) setState(() => pendKey = null);
          announce(l.a11ySaved);
        });
      } else {
        undo();
        app.watch.restore(snap);
        setState(() {
          pendKey = null;
          inlineErr = l.writeFailedInline;
        });
      }
      return ok;
    } finally {
      _choiceBusy = false;
    }
  }

  /// Saatte hemen olan iş (başlat, sıfırla, çal): sayfa değişmez, olmazsa altta tek cümle.
  Future<void> act(Future<bool> Function() job) async {
    if (busy) return;
    setState(() {
      busy = true;
      inlineErr = null;
    });
    app.runStOff = false; // yalnız bu işin 'X' reddi "ST kapalı" der
    var ok = false;
    try {
      ok = await job();
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      busy = false;
      if (!ok) inlineErr = app.runStOff ? l.runStOffInline : l.writeFailedInline;
    });
  }

  /// Geri sayımı başlat ya da duraklat. Süre sayfada değiştirildiyse önce saate yazılır.
  Future<bool> _countdown(int cmd) async {
    if (cmd == 1 && _snap != null && _snap!.entries.any((e) => _get(e.key) != e.value)) {
      if (!await app.writeSettings()) return false;
      _snap = _snapshot(['ch', 'cm', 'cs']);
    }
    for (var i = 0; i < 3; i++) {
      if (await app.readRun(KernelCommands.countdown(cmd))) return true; // süre saatte uygulanırken bir an "ERR X" gelebilir
      if (app.runStOff) return false; // ST kapalı: yeniden denemek boşuna
      await Future<void>.delayed(const Duration(milliseconds: 400));
    }
    return false;
  }

  // ---------------------------------------------------------------- düzenleyici anlık görüntüsü
  List<String>? _editorKeys(String s) => switch (s) {
    'faledit' => ['ah', 'am'],
    'fst' => ['ch', 'cm', 'cs'],
    _ => null,
  };

  int _get(String k) => switch (k) {
    'ah' => app.watch.ah,
    'am' => app.watch.am,
    'ch' => app.watch.ch,
    'cm' => app.watch.cm,
    _ => app.watch.cs,
  };

  void _setV(String k, int v) {
    final w = app.watch;
    switch (k) {
      case 'ah':
        w.ah = v;
      case 'am':
        w.am = v;
      case 'ch':
        w.ch = v;
      case 'cm':
        w.cm = v;
      case 'cs':
        w.cs = v;
    }
  }

  Map<String, int> _snapshot(List<String> keys) => {for (final k in keys) k: _get(k)};
  void _restore(Map<String, int> s) => s.forEach(_setV);

  void stepV(String k, int max, int d) {
    setState(() => _setV(k, (_get(k) + d + max + 1) % (max + 1)));
  }

  // ---------------------------------------------------------------- yardımcılar
  List<String> H(String s) => s.split('\n');

  String when(DateTime? t) {
    if (t == null) return l.valueNone;
    final now = DateTime.now();
    final d0 = DateTime(now.year, now.month, now.day), d = DateTime(t.year, t.month, t.day);
    final days = d0.difference(d).inDays;
    if (days == 0) return l.valueToday(hm(t));
    if (days == 1) return l.valueYesterday(hm(t));
    return l.valueDateTime(DateFormat.MMMd(l.localeName).format(t), hm(t));
  }

  String p(num n) => pct(l.localeName, n);

  BackTo back(String target, String to) => BackTo(target, () => go(to));

  /// Saat bağlı değilken her sayfa aynı kurala uyar: son okunan değerler düz yazı, denetim ve düğme yok.
  bool get off => !app.connected;

  // ---------------------------------------------------------------- ekran tanımı
  /// Ekranın tanımı; mod yeni eklendiyse açılan sayfada onay satırıyla.
  Spec spec(String s) {
    final note = addedNote;
    final sp = _spec(s);
    return note != null && s == addedAt ? sp.withNote(note) : sp;
  }

  Spec _spec(String s) {
    if (IkinciScreens.ids.contains(s)) return ikinciSpec(s);
    if (YaziScreens.ids.contains(s)) return yaziSpec(s);
    if (GuncelleScreens.ids.contains(s)) return guncelleSpec(s);
    switch (s) {
      case 'home':
        return homeSpec();
      case 'owner':
        return ownerSpec();
      case 'homehelp':
      case 'async':
      case 'pil':
      case 'upnone':
      case 'upbad':
      case 'asaat':
      case 'upready':
      case 'uprun':
      case 'updone':
      case 'upfail':
      case 'uprefused':
      case 'upoff':
      case 'upoffdone':
        return saatSpec(s);
      case 'yuzler':
      case 'yuzler2':
      case 'modlar':
      case 'modyer':
      case 'modsil':
      case 'fsaat':
      case 'fal':
      case 'faledit':
      case 'falbir':
      case 'fsaatset':
      case 'fst':
      case 'f00':
      case 'fwa':
      case 'fwanone':
      case 'fwanew':
      case 'fwaedit':
      case 'wrold':
      case 'iyabanci':
      case 'iyabancisil':
      case 'idenetim':
      case 'iret':
      case 'ieski':
      case 'iyer':
      case 'iyukle':
      case 'isonuc':
        return yuzSpec(s);
      case 'iayar':
        return foreignSettingsSpec();
      case 'wrfail':
        return Spec(
          tab: _tabOf(failBack),
          off: off,
          back: back(l.a11yBackEdit, failBack),
          face: oldFace,
          head: H(l.writeFailTitle),
          // modül yüklemesinde saatin söylediği neden tek cümleyle (ERR Y UID, ERR Y STORE, boş yuva yok); mod eklemede
          // yüklenip menüye giremediyse o (mod kapalı kaldı, yeniden denemede yalnız menüye eklenir)
          paras: [
            switch (app.moduleFault) {
              ModuleFault.uid => l.modFaultUid,
              ModuleFault.store => l.modFaultStore,
              ModuleFault.noSlot => l.modFaultNoSlot,
              ModuleFault.unverified => l.modFaultUnverified,
              null => failNote ?? l.writeFailBody,
            },
          ],
          cta: CtaSpec(l.actionRetry, () => go(retry)),
        );
      default:
        return ayarSpec(s);
    }
  }

  Tab _tabOf(String s) {
    const saat = {'home', 'homehelp', 'async', 'pil', 'uprun', 'updone', 'upfail', 'owner'};
    const ayar = {
      'ayarlar',
      'adil',
      'aisik',
      'amac',
      'abag',
      'abild',
      'aapp',
      'alog',
      'aforget',
      'aforgetnote',
      'upnone',
      'upbad',
      'asaat',
      'upready',
      'uprefused',
      'upoff',
      ...GuncelleScreens.ids,
    };
    return saat.contains(s) ? Tab.saat : (ayar.contains(s) ? Tab.ayarlar : Tab.yuzler);
  }

  @override
  Widget build(BuildContext context) {
    l = AppLocalizations.of(context);
    final s = spec(id);
    return PopScope(
      canPop: s.back == null && id == 'home',
      onPopInvokedWithResult: (didPop, _) {
        if (didPop || busy) return;
        if (s.back != null) {
          s.back!.onTap();
        } else {
          go('home');
        }
      },
      child: Material(
        type: MaterialType.transparency,
        child: LcdPage(
          spec: s,
          fade: _fade,
          scroll: scroll,
          onTab: tab,
          onMenu: (i) {
            final to = ['yuzler', 'yuzler2', 'modlar'][i];
            if (to != id) {
              go(to);
              announce([l.menuMain, l.menuSecond, l.menuModes][i]);
            }
          },
        ),
      ),
    );
  }
}
