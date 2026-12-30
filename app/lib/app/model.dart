/// Saatin menüleri ve modları, saatteki ayarların telefondaki kopyası.
/// Çekirdek 0.1 bu ayarları telefona okutmaz ve telefondan almaz: değerler telefonda tutulur,
/// "Saate yaz" çekirdek bunu desteklemiyorsa "Yazılım eski." ekranına gider (Caps.settings).
library;

import 'dart:typed_data';

import '../kernel/module_manifest.dart';
import '../kernel/protocol.dart';
import '../l10n/app_localizations.dart';
import 'bundled_foreign.dart';
import 'manifest_cache.dart';

export 'manifest_cache.dart' show ForeignSource;

/// Mod nerede: ana menü, ikinci menü, kapalı, menüde durmaz (yalnız kayıpken görünür).
enum Where { main, second, off, lost }

/// Saatteki menülerin sınırı (çekirdek menu_layout_ok aynısını denetler). Uygulamadaki mod sayısına sınır yok.
const kMenuMax = {Where.main: 5, Where.second: 6};

class Mode {
  Mode({
    required this.id,
    required this.chip,
    required this.name,
    required this.where,
    this.page,
    this.fixed = false,
    this.keep = false,
    this.added = false,
    this.spoken,
  });

  final String id;

  /// Saatin ekranındaki kısaltma (AL, ST, 00 …); saat yüzünde günün kısaltması.
  final String Function(WatchSettings w) chip;
  final String Function(AppLocalizations l) name;
  Where where;

  /// Ayar sayfası (yoksa satır modun yerini açar).
  final String? page;

  /// Yeri değişmez (saat yüzü ana menünün ilk ekranıdır).
  final bool fixed;

  /// Ana menüde sabit: kapatılamaz, ikinci menüye gidemez, ana menüde yalnız sırası değişir (00: telefon saatle buradan
  /// eşleşir; kullanıcı kararı 23 Aralık 2026). Eski yerleşimde ikinci menüde duruyorsa sonraki yazmada ana menüye geçer.
  final bool keep;

  /// Sonradan eklenmiş: saatten kaldırılabilir.
  final bool added;

  /// Ekran okuyucunun adı, ekrandakinden farklıysa (dosyadan eklenen mod: ekranda "*dE").
  final String Function(AppLocalizations l)? spoken;
}

/// Saatin gösterdiği gün kısaltmaları (saat ekranı yazısıdır, çevrilmez).
const kDayTr = ['Pt', 'SA', 'CA', 'PE', 'CU', 'Ct', 'PA']; // core/faces.c DAYS_TR
const kDayEn = ['MO', 'TU', 'WE', 'TH', 'Fr', 'SA', 'SU'];
const kDayDe = ['MO', 'dI', 'MI', 'dO', 'Fr', 'SA', 'SO']; // core/faces.c DAYS_DE

/// Saatin gün adı dili ([kDayTr] 0, [kDayEn] 1, [kDayDe] 2) uygulamanın dilinden (Faz 10, kullanıcı kararı 25 Aralık 2026):
/// tr ve de kendi dili, öbür her dil İngilizce. [german] false (dev6'dan eski saat Almancayı bilmez) ise de İngilizce.
int dayLangFor(String locale, {bool german = true}) => switch (locale) {
  'tr' => 0,
  'de' => german ? 2 : 1,
  _ => 1,
};

/// Saate yüklenebilecek modlar (modüller). Yüklenince hiçbir menüde durmaz (kapalı); menüye ayrıca eklenir.
const kCatalog = ['PL', '2F', 'Ht', 'HA', '8'];

/// Ayarı olmayan, yalnız bilgi sayfası olan modlar: eklenince ayar sayfası açılmaz, modun sayfası kalır.
const kInfoOnlyModes = {'8'};

/// Eklenebilecek modun adı ve ayar sayfası.
String modeName(String id, AppLocalizations l) => switch (id) {
  'PL' => l.modeFind,
  '2F' => l.mode2fa,
  'Ht' => l.modeHttp,
  'HA' => l.modeHa,
  '8' => l.modeBall,
  _ => l.menuMode,
};

/// Modun kısa özeti (Faz 7 karar 11): Modlar'da modun sayfasında, başlığın hemen altında 1-2 cümle. Bizim her modun (ana
/// menü yüzleri, kayıp ekranı ve kataloğdaki modüller) bir ARB anahtarı vardır; yeni bir bizim mod özetsiz eklenemez (test:
/// [WatchSettings.modes] ve [kCatalog] içindeki her kimlik). Başka yazarların modlarında null (özet manifestin about alanı).
String? modSummary(String id, AppLocalizations l) => switch (id) {
  'saat' => l.modSummaryClock,
  'al' => l.modSummaryAlarm,
  'st' => l.modSummaryCountdown,
  '00' => l.modSummarySleep,
  'wa' => l.modSummaryLost,
  'PL' => l.modSummaryFind,
  '2F' => l.modSummary2fa,
  'Ht' => l.modSummaryHttp,
  'HA' => l.modSummaryHa,
  '8' => l.modSummaryBall,
  _ => null,
};

String? modePage(String id) => const {'PL': 'fbu', '2F': 'f2f', 'Ht': 'fht', 'HA': 'fha', '8': 'fball'}[id];

/// Uygulamanın dilleri: kod ve dilin kendi adı (çevrilmez). Kendi adlarının sırasıyla dizilir.
const kLanguages = [('de', 'Deutsch'), ('en', 'English'), ('tr', 'Türkçe')];

/// Çekirdek yüzlerinin menü öğesi kimlikleri (core/menu.h). WA listede durmaz.
const kBuiltinItem = {'saat': kItemClock, 'al': kItemAlarm, 'st': kItemCountdown, '00': kItemSleep};

/// Modüllerin tercih ettiği yuva ve kalıcı uid'i (watch/modules/build.py MODULES; uid asla değişmez). Menü öğesi
/// 0x10 + gerçek yuva: dev18'de modül tercih ettiğinden başka bir yuvada olabilir, yuvası uid'den bulunur
/// ([WatchSettings.slots]). dev17 ve öncesinde modül hep tercih ettiği yuvadadır.
const kModulePref = {'PL': 0, '2F': 1, 'Ht': 2, 'HA': 3, '8': 4};
const kModuleUid = {'PL': 0x42393101, '2F': 0x42393102, 'Ht': 0x42393103, 'HA': 0x42393104, '8': 0x42393105};

/// Uygulamanın içindeki imzalı modül dosyası (`assets/modules/<ad>.romod`).
const kModuleAsset = {'PL': 'find', '2F': 'totp', 'Ht': 'http', 'HA': 'ha', '8': 'ball'};

/// Yabancı modun (başka yazarın açık modülü) kalıcı kimliği: 'y:' + uid (8 küçük onaltılık). Yuvası 'Y' 'L'den.
String foreignId(int uid) => 'y:${(uid & 0xFFFFFFFF).toRadixString(16).padLeft(8, '0')}';

bool isForeign(String id) => id.length == 10 && id.startsWith('y:');

/// Dosyadan eklenen modun adı ekranda: baştaki "*", boşluklar, yön ve görünmez karakterler atılır (önüne "*"i uygulama
/// koyar; addaki bir "*" ya da yön işareti onu taklit etmesin). Boş kalırsa null.
String? foreignLabel(String? raw) {
  if (raw == null) return null;
  final s = raw
      .replaceAll(RegExp(r'[\u0000-\u001F\u007F-\u009F\u00AD\u061C\u180E\u200B-\u200F\u202A-\u202E\u2060-\u2069\uFEFF]'), '')
      .replaceFirst(RegExp(r'^[\s*]+'), '')
      .trimRight();
  return s.isEmpty ? null : s;
}

/// Saatteki yabancı mod ('Y' 'L'den; ad ve yazar etiketi dev20'de 'Y' 'I'den). Uygulama yabancı modun ayarını bilmez, ona
/// 'J' göndermez; yalnız menüdeki yerini korur, yerini değiştirir ve saatten kaldırır.
class ForeignInfo {
  const ForeignInfo({required this.slot, required this.uid, required this.time, this.label, this.tag, this.stopped = false, this.manifest, this.source});
  final int slot;
  final int uid;

  /// Biletteki zaman (31 bit).
  final int time;

  /// Görüntü başlığındaki iki-dört harf ([0-9A-Za-z], gerisi '?'). Bilinmiyorsa null (dev19; bu oturumda kurulmadıysa).
  final String? label;

  /// Yazar etiketi (8 bayt, dev20). Bilinmiyorsa null.
  final Uint8List? tag;

  /// Saat onu durdurdu (çöktü ya da bozuk).
  final bool stopped;

  /// Modun manifesti (Faz 7): bu oturumda kurulan dosyadan ya da önbellekten (aynı uid + yazar etiketi + bilet zamanı).
  /// Bilinmiyorsa null: ad saatteki etikete döner.
  final ModManifest? manifest;

  /// Kaynak: dosyadan eklendi ya da BLE91 güncellemesiyle geldi. Saatteki mod (uid, yazar etiketi, bilet zamanı) bir paket
  /// dosyasıyla aynıysa bundled; değilse önbellekteki girdiden; o da yoksa ve uid bir paket modununsa file (yazarın kendi
  /// yayımladığı başka sürüm). Bilinmiyorsa null (dosya sayılır).
  final ForeignSource? source;
}

/// Modlar listesindeki durum: ana menüde, ikinci menüde, kapalı (saatte, menüde değil), saatte yok, kayıpken (WA),
/// durdu (modül çöktü ya da bozuk; saat onu durdurdu, menüdeki yeri durur).
enum ModeStatus { main, second, off, notInstalled, lost, stopped }

/// Yazma olmazsa geri dönülecek durum.
class WatchSnapshot {
  WatchSnapshot._(this._scalars, this._modes, this._where, this._catalog);
  final List<Object> _scalars;
  final List<Mode> _modes;
  final List<Where> _where;
  final List<String> _catalog;
}

/// Geride kaldı uyarısı: bağlantı kaç dakika koparsa saat öter.
const kLeftAfter = [2, 5, 10];

/// Saatteki bir 2FA hesabı. Anahtar yalnız saatte durur; telefon adını ve saatteki adını bilir.
class TotpAccount {
  /// [fromLink] verilmezse eski kayıt kuralı: uzun ad saatteki adtan farklıysa bağlantıdan gelmiş sayılır.
  TotpAccount(this.label, this.name, this.added, {bool? fromLink}) : fromLink = fromLink ?? name.trimRight() != label.trimRight();

  /// Saatin ana satırında görünen ad (en çok 6 karakter; eski uygulamanın yazdığı hesaplarda iki).
  final String label;

  /// Telefondaki uzun ad (bağlantıdaki hesap adı); yalnız telefonda.
  final String name;
  final DateTime added;

  /// Uzun ad otpauth bağlantısından geldi: saatteki ad değişince uzun ad değişmez.
  final bool fromLink;
}

class WatchSettings {
  /// 0: 24 saat, 1: 12 saat.
  int fmt = 0;

  /// Saatteki gün adı: 0 Türkçe, 1 İngilizce.
  int dayLang = 0;
  bool alarm = true;
  bool chime = false;

  /// Saatteki altı alarm yeri (çekirdek 0.2.0-dev7); ilki [ah], [am], [alarm] ile aynı alarmdır. Boş liste: okunmadı.
  List<WatchAlarm?> alarms = const [];

  void setAlarms(List<WatchAlarm?> v) {
    alarms = v;
    final a = v.firstOrNull;
    if (a == null) return;
    ah = a.h;
    am = a.m;
    alarm = a.on;
  }

  /// Sıradaki çalma: açık alarmların en yakını.
  DateTime? nextAlarm(DateTime now) {
    DateTime? best;
    for (final a in alarms) {
      final t = a?.next(now);
      if (t != null && (best == null || t.isBefore(best))) best = t;
    }
    return best;
  }

  int ah = 7, am = 30;
  int ch = 0, cm = 5, cs = 0;

  /// 0 kapalı, 1 gece, 2 hep.
  int sleep = 1;

  /// Süre: 30 / 60 / 90 / 120 sn.
  int dur = 1;

  /// PL: telefon geride kaldı uyarısı ve kaç dakika sonra ([kLeftAfter] sırası).
  bool leftBehind = false;
  int leftAfter = 1;

  /// 2F: saatteki hesaplar.
  final List<TotpAccount> totp = [];

  String day(DateTime now) => (dayLang == 2
      ? kDayDe
      : dayLang == 1
      ? kDayEn
      : kDayTr)[now.weekday - 1];
  String alarmText() => '${_pad(ah)}:${_pad(am)}';
  String countdownText() => '$ch:${_pad(cm)}:${_pad(cs)}';

  late final List<Mode> modes = [
    Mode(id: 'saat', chip: (w) => w.day(DateTime.now()), name: (l) => l.faceClock, where: Where.main, page: 'fsaat', fixed: true),
    Mode(id: 'al', chip: (_) => 'AL', name: (l) => l.faceAlarm, where: Where.main, page: 'fal'),
    Mode(id: 'st', chip: (_) => 'ST', name: (l) => l.faceCountdown, where: Where.main, page: 'fst'),
    Mode(id: '00', chip: (_) => '00', name: (l) => l.faceInfo, where: Where.main, page: 'f00', keep: true),
    Mode(id: 'wa', chip: (_) => 'WA', name: (l) => l.rowLostScreen, where: Where.lost, page: 'fwa'),
  ];

  late final List<String> catalog = [...kCatalog];

  /// Modülün saatteki gerçek yuvası ('Y' 'L'den, uid ile; AppState doldurur). Yoksa tercih edilen yuva.
  final Map<String, int> slots = {};

  /// Yuvalar saatten kesin biliniyor (dev18, uid'li liste): menüde yuvası bilinmeyen öğe hiçbir modüle eşlenmez
  /// (tercih edilen yuvaya bakılmaz; orada yabancı ya da başka bir modül olabilir).
  bool slotsExact = false;

  /// Uid'li liste bilen saatte (dev18) liste bu bağlantıda okunamadı: modül öğesi tercih yuvasından tahmin edilmez (yuva
  /// 0–4'te yabancı mod olabilir, dev20), [unmapped]'e girer; liste okununca eşlenir (AppState doldurur).
  bool listMissing = false;

  /// Saatte dolu yuvalar (son listeden; yabancı ve durmuş modüller dahil).
  final Set<int> busySlots = {};

  /// Durmuş modüller ('Y' 'L' durum 2 çöktü, 3 bozuk). Menüdeyse yeri durur, silik görünür ve yere sayılır.
  final Set<String> stopped = {};

  /// Saatteki yabancı modlar: kimlik ([foreignId]) -> yuva, ad, etiket, durdu mu (AppState doldurur, son listeden).
  final Map<String, ForeignInfo> foreign = {};

  /// Uygulamayla gelen, denetimden geçmiş paket modları (Faz 7): kimlik ([foreignId]) -> dosyanın bilgisi. Saatte olmasa da
  /// Modlar listesinde durur (bizim kurulmamış modlar gibi). AppState doldurur ([kBundledForeign]; bu fazda boş).
  final Map<String, BundledMod> bundled = {};

  /// Saatteki mod (yazar etiketi, bilet zamanı) bu kimliğin paket dosyasıyla aynı mı ("Kaynak: BLE91 güncellemesi").
  bool isBundledCopy(String id, Uint8List? tag, int time) {
    final b = bundled[id];
    return b != null && b.sameTag(tag) && b.time == time;
  }

  /// "Yeni sürümü var": paket dosyasının bilet zamanı saatteki aynı uid + yazar etiketli modunkinden büyük. Kurulum yine
  /// saatte onaylıdır ([AppState.installBundled]); [AppState.ensureModules] buna dokunmaz.
  bool bundledNewer(String id) {
    final b = bundled[id], f = foreign[id];
    return b != null && f != null && b.sameTag(f.tag) && b.time > f.time;
  }

  /// Saatte olmayan paket modu (Modlar listesinde durur; sayfası "Saatte yok.", Yer seçilince kurulur).
  bool bundledAbsent(String id) => bundled.containsKey(id) && !foreign.containsKey(id) && byId(id) == null;

  /// Son 'G'de uygulamanın tanımadığı modül öğeleri (yuvası henüz bilinmeyen) ve menüleri. Menü yazımından önce liste
  /// okunup bunlar yeniden eşlenir (AppState): tanınmayan öğe yazma yüzünden saatin menüsünden silinmesin.
  final Map<int, Where> unmapped = {};

  /// Modun menü öğesi: çekirdek yüzü sabit, modül 0x10 + gerçek yuva (bilinmiyorsa tercih edilen). Bilinmeyen: null.
  int? itemOf(String id) {
    final b = kBuiltinItem[id];
    if (b != null) return b;
    if (isForeign(id)) {
      final f = foreign[id];
      return f == null ? null : kItemModFirst + f.slot;
    }
    final pref = kModulePref[id];
    if (pref == null) return null;
    return kItemModFirst + (slots[id] ?? pref);
  }

  /// Menü öğesinin modu. Modül öğesi önce gerçek yuvalardan (bizim, sonra yabancı); yuvalar kesin değilse tercih edilen
  /// yuvası bu olan (ve gerçek yuvası bilinmeyen) modül. Hiçbiri değilse null (boş yuva ya da yuvası bilinmeyen modül).
  String? idOfItem(int item) {
    for (final e in kBuiltinItem.entries) {
      if (e.value == item) return e.key;
    }
    if (item < kItemModFirst) return null;
    final slot = item - kItemModFirst;
    for (final e in slots.entries) {
      if (e.value == slot) return e.key;
    }
    for (final e in foreign.entries) {
      if (e.value.slot == slot) return e.key;
    }
    if (listMissing) return null;
    // yuvalar kesin bilinirken dolu yuva başka bir şeydir (yabancı modül); boş tercih yuvası saatte olmayan modülündür
    // (menüde durup saatte olmayan modül yazmadan önce yine kurulur)
    if (slotsExact && busySlots.contains(slot)) return null;
    for (final e in kModulePref.entries) {
      if (e.value == slot && !slots.containsKey(e.key)) return e.key;
    }
    return null;
  }

  List<Mode> inMenu(Where w) => modes.where((m) => m.where == w).toList();
  Mode? byId(String id) => modes.where((m) => m.id == id).firstOrNull;

  static Mode added(String id, [Where where = Where.second]) =>
      Mode(id: id, chip: (_) => id, name: (l) => modeName(id, l), where: where, page: modePage(id), added: true);

  /// Yabancı modun satırı: çip saatteki adı (bilinmiyorsa '?'); ad "*" + saatteki ad, ad bilinmiyorsa "*Mod 9" (yuvası).
  /// "*" işaretini uygulama koyar (başka yazarın modu). Ayar sayfası yok. Ekran okuyucu nereden geldiğini söyler:
  /// uygulamayla gelen (paket) mod "Uygulamayla gelen mod: Garaj", öbürü "Dosyadan eklenen mod: Garaj".
  Mode foreignMode(String id, [Where where = Where.off]) => Mode(
    id: id,
    chip: (w) => _foreignLabel(w, id) ?? '?',
    name: (l) => '*${_foreignShown(l, id)}',
    spoken: (l) => isBundledMode(id) ? l.a11yBundledMode(_foreignShown(l, id)) : l.a11yForeignMode(_foreignShown(l, id)),
    where: where,
    added: true,
  );

  /// Uygulamayla gelen (paket) mod: saatteki kopyası paket yoluyla geldi ya da saatte değil ama uygulamada paketi var.
  bool isBundledMode(String id) {
    final f = foreign[id];
    return f == null ? bundled.containsKey(id) : f.source == ForeignSource.bundled;
  }

  /// Yabancı modun manifesti: saattekinin (oturum, önbellek ya da aynı paket dosyası), saatte değilse paket dosyasınınki.
  /// Bilinmiyorsa null (manifestsiz dosya, dev19 ya da okunamadı).
  ModManifest? foreignManifest(String id) {
    final f = foreign[id];
    return f == null ? bundled[id]?.manifest : f.manifest;
  }

  static String? _foreignLabel(WatchSettings w, String id) => foreignLabel(w.foreign[id]?.label);

  /// Yabancı modun görünen adı ("*" olmadan), tek ad işlevi. Sıra: manifestteki ad (uygulama dili, yoksa "en"; oturumdaki
  /// dosyadan ya da önbellekten) -> saatteki etiket -> null ("Mod {n}"e [_foreignShown] döner).
  String? foreignName(String locale, String id) {
    final f = foreign[id];
    if (f == null) {
      // saatte olmayan paket modu: dosyasının manifesti, sonra etiketi
      final b = bundled[id];
      return foreignLabel(b?.manifest.nameFor(locale)) ?? foreignLabel(b?.label);
    }
    return foreignLabel(f.manifest?.nameFor(locale)) ?? foreignLabel(f.label);
  }

  String _foreignShown(AppLocalizations l, String id) => foreignName(l.localeName, id) ?? l.foreignModeFallback(foreign[id]?.slot ?? 0);

  /// Sıralama için adların dili (AppState uygulamanın diline bağlar).
  String Function() nameLocale = () => 'en';

  /// Saatte artık olmayan yabancı modlar listeden ve menüden düşer (liste her okunduğunda).
  void pruneForeign() => modes.removeWhere((m) => isForeign(m.id) && !foreign.containsKey(m.id));

  /// Menüde kaç boş yer var (Saat ve 00 ana menüde sayılır; SET ve WA sayılmaz).
  int free(Where w) {
    final max = kMenuMax[w];
    if (max == null) return 0;
    final n = max - inMenu(w).length;
    return n < 0 ? 0 : n;
  }

  /// Modlar listesinin sırası: yerleşikler, sonra bizim modüller (kCatalog sırasıyla), sonra saatteki yabancı modlar: önce
  /// paket modları (BLE91 güncellemesi), sonra dosyadan eklenenler; her grup kendi içinde görünen ada göre (büyük/küçük harf
  /// duyarsız), eşitse uid. Adı bilinmeyenler ("Mod {n}") grubun sonunda uid sırasıyla. Sıra menüdeki yerle değişmez.
  /// Saatte olmayan paket modları ([bundled]) da paket grubunda durur.
  List<String> get allIds {
    final loc = nameLocale();
    final rows = <(String, int, int)>[
      for (final e in foreign.entries) (e.key, e.value.uid, e.value.source == ForeignSource.bundled ? 0 : 1),
      for (final e in bundled.entries)
        if (!foreign.containsKey(e.key)) (e.key, e.value.entry.uid, 0),
    ];
    final ext = rows
      ..sort((a, b) {
        final g = a.$3.compareTo(b.$3);
        if (g != 0) return g;
        final na = foreignName(loc, a.$1)?.toLowerCase(), nb = foreignName(loc, b.$1)?.toLowerCase();
        if (na != nb) {
          if (na == null) return 1;
          if (nb == null) return -1;
          final c = na.compareTo(nb);
          if (c != 0) return c;
        }
        return a.$2.compareTo(b.$2);
      });
    return [
      for (final id in const ['saat', 'al', 'st', '00', 'wa'])
        if (byId(id) != null) id,
      ...kCatalog,
      ...ext.map((e) => e.$1),
    ];
  }

  ModeStatus status(String id) {
    final m = byId(id);
    if (m == null) return ModeStatus.notInstalled;
    if (m.added && stopped.contains(id)) return ModeStatus.stopped;
    return switch (m.where) {
      Where.main => ModeStatus.main,
      Where.second => ModeStatus.second,
      Where.off => ModeStatus.off,
      Where.lost => ModeStatus.lost,
    };
  }

  /// Eski yerleşim: 00 ikinci menüde. Ana menüde yer varsa ana menünün sonuna geçer (yazmadan hemen önce). Yer yoksa
  /// olduğu gibi kalır; true döner (ekran "ana menü dolu" der).
  bool keepInMain() {
    final z = modes.where((m) => m.keep && m.where == Where.second).toList();
    for (final m in z) {
      if (hasRoom(Where.main)) {
        place(m, Where.main);
      }
    }
    return modes.any((m) => m.keep && m.where == Where.second);
  }

  /// Saatte yüklü modüller ('Y' 'L'den, menü öğesi kimlikleriyle; önce [slots] ve [foreign] yazılır): menüde olmayan
  /// yüklü modül kapalı sayılır, saatte olmayan ve menüde de durmayan modül listeden çıkıp "yüklü değil" olur (yabancı mod
  /// kataloğa girmez, listeden düşer). Menüdeki modüle dokunulmaz (menü 'G'den).
  void installedFrom(Set<int> items) {
    final ids = {for (final it in items) ?idOfItem(it)};
    for (final id in ids) {
      if (byId(id) != null) continue;
      if (isForeign(id)) {
        modes.add(foreignMode(id));
        continue;
      }
      if (!catalog.remove(id)) continue;
      modes.add(added(id, Where.off));
    }
    for (final m in modes.where((m) => m.added && m.where == Where.off && !ids.contains(m.id)).toList()) {
      modes.remove(m);
      if (!isForeign(m.id) && !catalog.contains(m.id)) catalog.add(m.id);
    }
    catalog.sort((a, b) => kCatalog.indexOf(a).compareTo(kCatalog.indexOf(b)));
  }

  /// Menünün yeni sırası: o menünün modları verilen sıraya girer, öbürleri yerinde kalır.
  void reorder(Where w, List<String> ids) {
    if (!ids.every((id) => modes.any((m) => m.id == id))) return;
    final ordered = [for (final id in ids) byId(id)!];
    final at = modes.indexWhere((m) => m.where == w);
    final rest = modes.where((m) => m.where != w).toList();
    rest.insertAll(at < 0 ? rest.length : (at > rest.length ? rest.length : at), ordered);
    modes
      ..clear()
      ..addAll(rest);
  }

  /// Mod yeni menünün sonuna gider.
  /// Bu menüye bir mod daha girer mi.
  bool hasRoom(Where w) => inMenu(w).length < (kMenuMax[w] ?? 1 << 20);

  void place(Mode m, Where w) {
    if (m.where == w) return;
    m.where = w;
    modes
      ..remove(m)
      ..add(m);
  }

  // ---------------------------------------------------------------- çekirdekle alışveriş
  KernelSettings toKernel() => KernelSettings(
    alarmH: ah,
    alarmM: am,
    alarmOn: alarm,
    chimeOn: chime,
    sleepMode: sleep,
    sleepDur: dur,
    dayLang: dayLang,
    h12: fmt == 1,
    cdH: ch,
    cdM: cm,
    cdS: cs,
    // yuvası bilinmeyen mod (saatten yeni düşmüş yabancı) yazılmaz
    main: [for (final m in inMenu(Where.main)) ?itemOf(m.id)],
    second: [for (final m in inMenu(Where.second)) ?itemOf(m.id)],
  );

  /// Saatteki değerler geçerlidir: bağlanınca okunur. Menüde olmayan çekirdek yüzü kapalı sayılır;
  /// menüde duran ama telefonun bilmediği modül eklenmiş sayılır.
  void fromKernel(KernelSettings k) {
    valuesFrom(k);
    menusFrom(k);
  }

  void valuesFrom(KernelSettings k) {
    ah = k.alarmH;
    am = k.alarmM;
    alarm = k.alarmOn;
    chime = k.chimeOn;
    sleep = k.sleepMode;
    dur = k.sleepDur;
    dayLang = k.dayLang;
    fmt = k.h12 ? 1 : 0;
    ch = k.cdH;
    cm = k.cdM;
    cs = k.cdS;
    if (alarms.firstOrNull case final a?) alarms = [a.copy(h: ah, m: am, on: alarm), ...alarms.skip(1)];
  }

  /// Yalnız menüler 'G'den: yabancı öğe atılmaz, yabancı mod olarak menüsüne girer. Tanınmayan modül öğesi [unmapped]'e.
  void menusFrom(KernelSettings k) {
    final placed = <Mode>[];
    unmapped.clear();
    for (final (w, items) in [(Where.main, k.main), (Where.second, k.second)]) {
      for (final it in items) {
        final id = idOfItem(it);
        if (id == null) {
          if (it >= kItemModFirst) unmapped[it] = w;
          continue;
        }
        var m = byId(id);
        if (m == null) {
          if (isForeign(id)) {
            m = foreignMode(id, w);
          } else {
            if (!catalog.remove(id)) continue;
            m = added(id);
          }
          modes.add(m);
        }
        m.where = w;
        placed.add(m);
      }
    }
    final rest = modes.where((m) => !placed.contains(m)).toList();
    for (final m in rest) {
      if (m.where != Where.lost) m.where = Where.off;
    }
    modes
      ..clear()
      ..addAll([...placed, ...rest]);
  }

  WatchSnapshot snapshot() => WatchSnapshot._(
    [fmt, dayLang, alarm, chime, ah, am, ch, cm, cs, sleep, dur, leftBehind, leftAfter, alarms],
    [...modes],
    [for (final m in modes) m.where],
    [...catalog],
  );

  void restore(WatchSnapshot s) {
    final v = s._scalars;
    fmt = v[0] as int;
    dayLang = v[1] as int;
    alarm = v[2] as bool;
    chime = v[3] as bool;
    ah = v[4] as int;
    am = v[5] as int;
    ch = v[6] as int;
    cm = v[7] as int;
    cs = v[8] as int;
    sleep = v[9] as int;
    dur = v[10] as int;
    leftBehind = v[11] as bool;
    leftAfter = v[12] as int;
    alarms = v[13] as List<WatchAlarm?>;
    for (final (i, m) in s._modes.indexed) {
      m.where = s._where[i];
    }
    modes
      ..clear()
      ..addAll(s._modes);
    catalog
      ..clear()
      ..addAll(s._catalog);
  }

  /// Modül saate yüklendi: listeye girer. Varsayılan ikinci menü (testler); Modlar akışı kapalı ekler ([Where.off]).
  void add(String id, [Where where = Where.second]) {
    if (!catalog.remove(id)) return;
    modes.add(added(id, where));
  }

  void remove(Mode m) {
    if (!m.added || !modes.remove(m)) return;
    stopped.remove(m.id);
    if (isForeign(m.id)) return; // yabancı mod kataloğa girmez
    catalog.add(m.id);
    catalog.sort((a, b) => kCatalog.indexOf(a).compareTo(kCatalog.indexOf(b)));
  }
}

String _pad(int v) => v.toString().padLeft(2, '0');
