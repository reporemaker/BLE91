/// Uygulamanın durumu: telefonda saklanan ayarlar, saat bağlantısı, yazılım deposu.
/// Ekranlar yalnız bunu okur ve buna yazar.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:universal_ble/universal_ble.dart';

import '../kernel/ble_fault.dart';
import '../kernel/firmware_image.dart';
import '../kernel/firmware_store.dart';
import '../kernel/kernel_link.dart';
import '../kernel/module_import.dart';
import '../kernel/mod_settings.dart';
import '../kernel/module_manifest.dart';
import '../kernel/protocol.dart';
import '../kernel/stock_ollee.dart';
import '../kernel/updater.dart';
import 'app_update.dart';
import 'author_book.dart';
import 'away_guard.dart';
import 'bundled_foreign.dart';
import 'glyphs.dart';
import 'lcd_font.dart';
import 'mac_lock.dart';
import 'manifest_cache.dart';
import 'model.dart';
import 'screen_texts.dart';

/// Telefon uygulamasının sürümü (pubspec.yaml ile aynı). Saat yazılımının sürümü ayrı: çekirdekte FW_VER.
const String kAppVersion = '0.9.0';

/// Saatin telefondan neleri alabildiği. Çekirdek 0.1: yalnız saat, kayıp numarası ve güncelleme.
class Caps {
  const Caps({
    this.settings = false,
    this.texts = false,
    this.dayDe = false,
    this.alarms = false,
    this.lostSwitch = false,
    this.quietOff = false,
    this.owner = false,
    this.openImport = false,
    this.moduleInfo = false,
    this.modSettings = false,
    this.light = false,
  });

  /// Alarm, geri sayım, uyku, 12/24, gün adı, menü sırası, mod ekle/kaldır.
  final bool settings;

  /// Ekran yazılarının düzeltmeleri ve saatte gösterme ('V', 'Q'; 0.2.0-dev4 ve üstü).
  final bool texts;

  /// Almanca gün adları (0.2.0-dev6 ve üstü; eski çekirdek 'E'de 2'yi reddeder).
  final bool dayDe;

  /// Altı alarm, kronometre ve geri sayım kumandası ('C', 'X'; 0.2.0-dev7 ve üstü).
  final bool alarms;

  /// Kayıp ekranı açılıp kapatılabilir ('W' + bayt; 0.2.0-dev18 ve üstü). Eskisinde kayıp ekranı hep açık.
  final bool lostSwitch;

  /// Kapalı AL ve ST susar (0.2.0-dev18 ve üstü): Kapalı açıklaması buna göre seçilir.
  final bool quietOff;

  /// Sahip kartı okunur ve yazılır ('O' '?', 'O' 'W'; 0.2.0-dev19 ve üstü). Eskisinde kart özelliği gizli.
  final bool owner;

  /// Başka yazarın açık modülü uygulamadan kurulabilir (0.2.0-dev18 ve üstü). Çekirdek açık bileti dev13'ten beri bilir, ama
  /// dev13-17 listesinde bizim/yabancı ayrımı ve uid yok: uygulama kurduğu modu tanıyamaz, menüde tutamazdı. Eskisinde ekran
  /// "Önce saat yazılımını güncelle" der.
  final bool openImport;

  /// 'Y' 'I', yuva 0–4 (0.2.0-dev20 ve üstü). Eskisinde yabancı modülün adı ve yazarı saatten bilinmez.
  final bool moduleInfo;

  /// Yabancı modun ayarları okunur ve yazılır ('Y' 'G', 'Y' 'S') ve manifesti saatten okunur ('Y' 'M'; 0.2.0-dev21 ve
  /// üstü). Eskisinde ayar sayfası "Önce saat yazılımını güncelle" der; bu komutların hiçbiri gönderilmez.
  final bool modSettings;

  /// Saatin ışığı (L) okunur ve yazılır ('G' 'L', 'E' 'L'; 0.2.0-dev22 ve üstü). Eskisinde ışık sayfası "önce güncelle"
  /// der; ışık komutu gönderilmez.
  final bool light;
}

/// Modül yüklemesinde saatin anlaşılır hatası: modül zaten başka bir yuvada ("ERR Y UID"), saatin deposunda yer yok
/// ("ERR Y STORE"), saatte boş modül yuvası yok (uygulama hesaplar).
/// [unverified]: modül saatte ama kimliği doğrulanamıyor (iki kopya ya da uid'siz kayıt); gizli veri ve silme gönderilmedi.
enum ModuleFault { uid, store, noSlot, unverified }

/// Başka yazarın mod dosyasının denetimi ([AppState.importModule]): ekranın gösterdiği her şey. Saate bir şey gönderilmez.
/// Kurulmaz: [check] ok değilse (dosya bozuk ya da saat kabul etmez) ya da [blocked] doluysa (yuva ve sürüm kararı).
class ImportPreview {
  const ImportPreview({
    required this.label,
    required this.size,
    required this.watchFp,
    required this.fullFp,
    required this.author,
    required this.update,
    required this.check,
    this.blocked,
    this.name,
    this.authorName,
    this.github,
    this.version,
    this.manifest = ManifestIssue.none,
    this.previousName,
    this.reservedName = false,
    this.about,
    this.keys = const [],
    this.names,
  });

  /// Görüntü başlığındaki ad ([OpenModule.label]); dosya ayrıştırılamadıysa boş.
  final String label;

  /// Görüntünün boyu (bayt).
  final int size;

  /// Saatte görülecek parmak izi ("xxxxxx xxxxxx") ve tam parmak izi (SHA-256, dörderli 16 grup). Ayrıştırılamadıysa boş.
  final String watchFp;
  final String fullFp;
  final AuthorStatus author;

  /// Saattekinin yeni sürümü (aynı yuvaya gider, ayarları korunur).
  final bool update;
  final OpenCheck check;

  /// Yükleme başlamaz: [OpenFault.slotBusy] aynı kimlikli başka yazarın modu, [OpenFault.listBroken] liste bozuk,
  /// [OpenFault.full] boş yer yok, [OpenFault.sameVersion] bu sürüm saatte zaten kurulu (M2), [OpenFault.older] saatteki
  /// daha yeni, [OpenFault.old] saat
  /// yazılımı eski (açık bilet ya da uid'li liste yok, dev18'den önce).
  final OpenFault? blocked;

  /// Faz 7: geçerli manifestten modun adı (uygulama dilinde, yoksa "en"; baştaki "*" atılmış), yazar adı, GitHub adı ve
  /// sürüm. Manifest yoksa, geçersizse ya da adı ayrılmışsa null. Yazarın kendi yazdığıdır, doğrulanmaz.
  final String? name;
  final String? authorName;
  final String? github;
  final String? version;

  /// Okuyucunun kararı: none (manifest yok), ok, reserved, ya da geçersizliğin nedeni (yok sayıldı; kurulum serbest).
  final ManifestIssue manifest;

  /// [author] nameChanged ve nameChangedTaken: bu anahtarın hafızadaki eski adı; nameTaken: bu adı (iskeletle) tutan başka
  /// yazarın kayıtlı adı.
  final String? previousName;

  /// Geçerli manifestteki açıklama (dil nesnesi, "en" var); yoksa null. Denetim sayfasında başlığın altında, ekran dilinde
  /// (yoksa "en"). Yazarın kendi yazdığıdır, çevrilmez.
  final Map<String, String>? about;

  /// Geçerli manifestteki tuş satırları ("Saatte ne yapar"); yoksa boş. Denetim sayfasında açıklamanın altında.
  final List<ModKey> keys;

  /// Manifestteki adın bütün dilleri ([name] bunlardan ekran dilindeki, yoksa "en"); başlığın okunuşunda adın dili
  /// buradan bulunur. Yoksa null.
  final Map<String, String>? names;

  /// Yazar adı ayrılmış ("BLE91" ya da benzeri): kurulum başlamaz, saate hiçbir komut gitmez.
  final bool reservedName;

  bool get canInstall => check == OpenCheck.ok && blocked == null && !reservedName;
}

/// Yabancı mod kurulumunun sonucu. installed: kuruldu ve istenen yerde; unplaced: kuruldu ama menüye konamadı (menü dolu,
/// yerleşim yazılamadı ya da liste okunamadı; mod Kapalı); cancelled: saatte L ya da süre doldu; busy: saat başka bir
/// kurulum için bekliyor ya da az önce iptal edildi ("ERR Y BUSY", M3: iki anlam tek durum); lost: bağlantı koptu (saatte A'ya
/// basılırsa kurulum yine olabilir); refused: saat reddetti ([ForeignResult.fault]); blocked: yükleme başlamadı (içe
/// aktarılmış kurulabilir dosya yok ya da [ImportPreview.blocked]).
enum ForeignStatus { installed, unplaced, cancelled, busy, lost, refused, blocked }

class ForeignResult {
  const ForeignResult(this.status, {this.fault, this.id, this.stopped = false, this.bundled, this.busySeconds});
  final ForeignStatus status;
  final OpenFault? fault;

  /// Saat meşgulse ([OpenFault.busyCool]) engelin kalan saniyesi (dev23); bilinmiyorsa null.
  final int? busySeconds;

  /// Paket modu kurulmadı ([AppState.installBundled]): dosya izin listesindekiyle aynı değil ya da listede yok. Saate hiçbir
  /// komut gitmedi.
  final BundledIssue? bundled;

  /// Kurulan modun kimliği ([foreignId]); kurulmadıysa null.
  final String? id;

  /// Kuruldu ama saat onu durdurdu (çöktü ya da bozuk; M2a).
  final bool stopped;
}

/// Ht: saatin bir tuşuna bağlı istek. Telefonda saklanır; isteği telefon yapar.
class HttpButton {
  const HttpButton({this.url = '', this.post = false, this.reply = false});
  final String url;
  final bool post;

  /// Saatte yanıtın kendisi mi (true) yoksa durum kodu mu (false) görünür.
  final bool reply;
  bool get empty => url.isEmpty;

  Map<String, Object> toJson() => {'url': url, 'post': post, 'reply': reply};
  static HttpButton fromJson(Map<String, dynamic> j) =>
      HttpButton(url: j['url'] as String? ?? '', post: j['post'] as bool? ?? false, reply: j['reply'] as bool? ?? false);
}

/// Son okunan pil (saat bağlı değilken gösterilir).
class BatterySeen {
  BatterySeen(this.pct, this.days, this.mv);
  final int pct;
  final int? days;
  final int mv;
}

class AppState extends ChangeNotifier {
  AppState({required this.link, required this.prefs, required this.store, Updater? updater}) : updater = updater ?? Updater(link, store) {
    watch.nameLocale = () => locale; // Modlar listesi yabancı modları uygulamanın dilindeki ada göre dizer
    unawaited(loadBundled()); // paket modları (bu fazda liste boş: hiçbir şey okunmaz)
    link.addListener(_onLink);
    link.onPaired = _onPaired;
    link.onMoved = _onMoved;
    _evSub = link.events.listen(_onWatchEvent);
    _load();
    syncBackground();
    _syncAway();
    _availSub = UniversalBle.availabilityStream.listen((a) {
      bluetooth = a;
      notifyListeners();
    }, onError: (_) {});
  }

  final KernelLink link;
  final SharedPreferences prefs;
  final FirmwareStore store;
  final Updater updater;
  StreamSubscription<AvailabilityState>? _availSub;
  StreamSubscription<String>? _evSub;

  /// Gösterim modu (DEMO): saat olmadan bütün ekranlar görülebilsin diye çekirdek taklit edilir.
  bool get demo => false;

  final WatchSettings watch = WatchSettings();
  AvailabilityState bluetooth = AvailabilityState.unknown;

  // ---------------------------------------------------------------- telefonda saklananlar
  int theme = 0; // 0 açık, 1 koyu

  /// Seçilen dil: 'system' telefonun dilini izler, yoksa dil kodu ([kLanguages]).
  String localePref = 'system';

  /// Gösterilen dil: seçilen ya da telefonun dili (desteklenmiyorsa İngilizce).
  String get locale => localePref == 'system' ? systemLocale() : localePref;
  bool background = true, updateCheck = true, notifLow = true, notifNew = true, notifLost = true;

  /// Mac: saatten (PL, A) kilitle ve bağlantı kopunca kilitle.
  bool macLockFind = true, macLockAway = false;

  /// Her bağlantıda saat bu cihazın saatine ayarlanır. Kapalıysa elle ayarlanan saat kalır.
  bool autoTime = true;
  String? pairedId;

  /// Eşleşilen saatin wid'i (BLE91 kimliği, gizli değil). Bağlanan saat bununla doğrulanır; [pairedId] yalnız
  /// doğrudan bağlanmak için (işletim sisteminin cihaz kimliği değişebilir).
  String? pairedWid;
  DateTime? lastSeen, lastSync, lastCheck;
  BatterySeen? battery;
  String? lostNumber;
  String? watchVersion;

  /// Kayıp ekranı açık mı (saatten son okunan; telefonda saklanır, saat bağlı değilken gösterilir). null: bilinmiyor
  /// (saatten hiç okunmadı) ya da çekirdek anahtarı bilmiyor (orada hep açık, [caps] söyler). Bilinmiyorken ekran
  /// "Açık" göstermez: saat okununca güncellenir.
  bool? lostOn;

  /// Son kayıp ekranı okuması cevap alamadı (başarısız ya da zaman aşımı). [lostOn] hâlâ null ise ekran "bilinmiyor" der.
  bool lostReadFailed = false;

  /// Saatte kayıp numarası var mı ('W' '?'ten). null: okunmadı; o zaman telefondaki numaraya bakılır.
  bool? _lostNumberOnWatch;

  /// Kayıp ekranının numarası var mı: saat söylediyse o, yoksa telefonda kayıtlı numara.
  bool get hasLostNumber => _lostNumberOnWatch ?? (lostNumber != null);

  /// Saatteki sahip kartının son kopyası (saatten son okunan ya da saate son yazılan; telefonda saklanır, saat bağlı
  /// değilken salt okunur gösterilir). null: bilinmiyor (hiç okunmadı). Gizli veri değil: saate bağlanan herkes görür.
  OwnerCard? owner;

  /// Saatin ışığı (L): süre sırası ([kLightSeconds]) ve renk (0..[kLightColors]-1). Saatten son okunan ya da saate son
  /// yazılan; telefonda saklanır, saat bağlı değilken gösterilir. null: bilinmiyor (hiç okunmadı ya da eski saat).
  ({int dur, int color})? light;

  /// Eşleşme ekranında bulunan saatin sahip kartı (açık okuma); dolu değilse null. Saklanmaz.
  OwnerCard? foundOwner;

  /// Kayıp ekranı 36 saat bağlantısızlıktan sonra mı açılır (çekirdek [kLostShortMin] ve üstü), yoksa 5 gün sonra mı.
  /// Saatin sürümü bilinmiyorsa yeni değer.
  bool get lostAfter36h => watchVersion == null || versionAtLeast(watchVersion, kLostShortMin);

  /// Yarıda kalan güncelleme: saat bOOt'ta olabilir.
  bool updateHalfway = false;

  /// Yarıda kalan, Ollee'nin yazılımına dönüştü: saat bütün yazılım alanını sildi, dönüş bOOt'ta bitirilebilir. Başka bir
  /// yazılım gönderilmeye başlayınca ya da saat BLE91 ile bağlanınca biter.
  bool returnHalfway = false;
  void _setReturnHalfway(bool v) {
    if (returnHalfway == v) return;
    returnHalfway = v;
    prefs.setBool('returnHalfway', v);
  }

  /// Saat güncelleme modunda görüldü (bağlı değilken kısa taramayla).
  bool bootSeen = false;

  // ---------------------------------------------------------------- saatten okunanlar
  BatteryLedger? ledger;
  AccelStatus? accel;
  StoreStatus? storeStatus;

  /// Telefonda saatteki sürümden yeni bir yazılım varsa: derleme zamanı ve sürüm adı.
  StoredFirmware? pending;

  /// Çekirdek ayarları kabul ediyor mu: bağlanınca 'G' cevap verdiyse evet (0.2 ve üstü).
  Caps get caps => Caps(
    settings: _settingsOk,
    texts: _textsOk,
    dayDe: _settingsOk && versionAtLeast(watchVersion, '0.2.0-dev6'),
    alarms: _settingsOk && _alarmsOk,
    lostSwitch: versionAtLeast(watchVersion, kLostSwitchMin),
    quietOff: versionAtLeast(watchVersion, kQuietOffMin),
    owner: versionAtLeast(watchVersion, kOwnerMin),
    openImport: versionAtLeast(watchVersion, kOpenModuleMin) && versionAtLeast(watchVersion, kModulesPagedMin),
    moduleInfo: versionAtLeast(watchVersion, kModuleInfoMin),
    modSettings: versionAtLeast(watchVersion, kModSettingsMin),
    light: versionAtLeast(watchVersion, kLightMin),
  );
  bool _settingsOk = false;
  bool _textsOk = false;
  bool _alarmsOk = false;

  /// Saatteki yazı düzeltmeleri: kayıt yeri (0..31) -> kayıt. Bağlanınca saatten okunur.
  final Map<int, TextFix> texts = {};

  /// Telefonda saatteki sürümden yeni bir yazılım var mı.
  bool get hasUpdate => pending != null;

  bool get paired => pairedId != null;
  bool get connected => link.isReady;
  bool get searching => link.state != KernelState.idle && link.state != KernelState.waiting && !link.isReady;

  void _load() {
    theme = prefs.getInt('theme') ?? 0;
    final lp = prefs.getString('locale') ?? 'system';
    localePref = lp == 'system' || kLanguages.any((x) => x.$1 == lp) ? lp : 'system';
    background = prefs.getBool('bg') ?? true;
    updateCheck = prefs.getBool('chk') ?? true;
    notifLow = prefs.getBool('nLow') ?? true;
    notifNew = prefs.getBool('nNew') ?? true;
    notifLost = prefs.getBool('nLost') ?? true;
    macLockFind = prefs.getBool('mFind') ?? true;
    macLockAway = prefs.getBool('mAway') ?? false;
    autoTime = link.autoTime = prefs.getBool('autoTime') ?? true;
    pairedWid = prefs.getString('pairedWid');
    // Yol 1'den önceki eşleşmenin wid'i yok: o kimlik (eski Bluetooth adresi) artık görünmez ve saatte anahtarı yok.
    // Eşleşmemiş sayılır, uygulama eşleşme akışına geçer. Eski 'paired' değeri yeni eşleşmede üzerine yazılır.
    pairedId = pairedWid == null ? null : prefs.getString('paired');
    link.onlyId = pairedId;
    link.pairedWid = pairedWid;
    if (pairedId != null) _loadTotp();
    lastSeen = _time('lastSeen');
    lastSync = _time('lastSync');
    lastCheck = _time('appCheck');
    unawaited(_loadAppRelease());
    lostNumber = prefs.getString('lostNumber');
    lostOn = prefs.getBool('lostOn');
    owner = OwnerCard.fromJson(prefs.getString('owner'));
    light = _lightFrom(prefs.getInt('lightDur'), prefs.getInt('lightCol'));
    _haPend = prefs.getBool('haKeyPending') ?? false;
    watchVersion = prefs.getString('watchVersion');
    updateHalfway = prefs.getBool('halfway') ?? false;
    returnHalfway = prefs.getBool('returnHalfway') ?? false;
    final p = prefs.getInt('batPct');
    if (p != null) battery = BatterySeen(p, prefs.getInt('batDays'), prefs.getInt('batMv') ?? 0);
  }

  /// Telefonun dil listesinde desteklenen ilk dil; hiçbiri yoksa İngilizce.
  static String systemLocale() {
    for (final l in PlatformDispatcher.instance.locales) {
      if (kLanguages.any((x) => x.$1 == l.languageCode)) return l.languageCode;
    }
    return 'en';
  }

  DateTime? _time(String k) {
    final v = prefs.getInt(k);
    return v == null ? null : DateTime.fromMillisecondsSinceEpoch(v);
  }

  void _setTime(String k, DateTime t) => prefs.setInt(k, t.millisecondsSinceEpoch);

  // ---------------------------------------------------------------- telefon ayarları
  void setTheme(int v) {
    theme = v;
    prefs.setInt('theme', v);
    notifyListeners();
  }

  void setLocale(String v) {
    localePref = v;
    prefs.setString('locale', v);
    notifyListeners();
    if (link.isReady) unawaited(syncWatchLanguage());
  }

  /// Uygulamaya dönülünce: telefonun dili değişmiş olabilir.
  void localeMaybeChanged() {
    if (localePref != 'system') return;
    notifyListeners();
    if (link.isReady) unawaited(syncWatchLanguage()); // telefonun dili değişmiş olabilir: saatin dili de izler
  }

  void setFlag(String key, bool v) {
    switch (key) {
      case 'bg':
        background = v;
        syncBackground();
      case 'chk':
        updateCheck = v;
      case 'nLow':
        notifLow = v;
      case 'nNew':
        notifNew = v;
      case 'nLost':
        notifLost = v;
      case 'mFind':
        macLockFind = v;
        _syncAway();
      case 'mAway':
        macLockAway = v;
        _syncAway();
    }
    prefs.setBool(key, v);
    notifyListeners();
  }

  int get notifCount => (notifLow ? 1 : 0) + (updateCheck && notifNew ? 1 : 0) + (notifLost ? 1 : 0);

  // ---------------------------------------------------------------- bağlantı
  KernelState _was = KernelState.idle;

  void _onLink() {
    final now = link.state;
    if (now == KernelState.ready && _was != KernelState.ready) unawaited(_arrived());
    if (now == KernelState.ready && _was != KernelState.ready) _guard.cancel();
    if ((now == KernelState.ready) != (_was == KernelState.ready)) _syncAway();
    if (now == KernelState.idle && _was != KernelState.idle && paired && !link.isReady) unawaited(_checkBoot());
    _was = now;
    notifyListeners();
  }

  /// Saat bağlandı: ilk bağlantıda saat zaten ayarlandı (KernelLink), pil ve durum okunur.
  Future<void> _arrived() async {
    bootSeen = false;
    final t = DateTime.now();
    lastSeen = t;
    _setTime('lastSeen', t);
    if (autoTime) {
      lastSync = t;
      _setTime('lastSync', t);
    }
    final st = link.status;
    if (st != null) {
      watchVersion = st.version;
      prefs.setString('watchVersion', st.version);
      _setReturnHalfway(false);
      if (updateHalfway) {
        updateHalfway = false;
        prefs.setBool('halfway', false);
      }
    }
    if (autoTime) _zone = DateTime.now().timeZoneOffset; // bağlanırken saat zaten bu farkla yazıldı
    // dev18: modül yuvası uid'den bulunur; 'G'deki menü öğeleri (0x10 + yuva) gerçek yuvalarla eşlensin diye liste önce.
    // Eski çekirdekte (ya da liste okunamazsa) önceki saatin yuva haritası kalmasın.
    final have = link.modulesPaged ? await link.readModules() : null;
    _takeModules(have ?? const {}, missing: link.modulesPaged && have == null);
    await _readForeignInfo(); // dev20: yabancı modların adı ve yazar etiketi ('G' eşlenmeden önce)
    await readSettings();
    if (caps.settings) {
      // Uygulamadaki modül saattekinden yeniyse (uygulama güncellendi) bağlanınca yüklenir; menü yazılmayı beklemez.
      final k = watch.toKernel();
      if (!await ensureModules([...k.main, ...k.second])) debugPrint('[BLE91] modüller güncellenemedi');
      await readInstalled(); // menüde olmayan yüklü modüller "kapalı"; 'G' yalnız menüyü söyler
    }
    if (caps.settings && !await syncWatchLanguage()) debugPrint('[BLE91] saatin dili yazılamadı');
    await readLost();
    await readOwner();
    await readLight();
    await readTexts();
    await _retryForeignSettings(); // dev21: BUSY ya da kopma yüzünden yazılamayan ayar, bağlanınca bir kez daha
    if (_inMenu('PL')) {
      await _toModule('PL', [0x3F]); // '?': geride kaldı ayarı (saatte L uzun değiştirmiş olabilir)
      await sendFindDeviceKind();
    }
    // 2F menüde olmasa da (kapalı) çalışıyorsa dilim gider: kapalı modül 'J' alır, menüye konunca doğru kod üretsin.
    // Cevaptaki 'N' hesap listesidir.
    if (moduleRunning('2F')) _zoneStale = !await _sendZone();
    // yarıda kalan HA kurulumu: anahtar saate yazılmamış (kurulumdan hemen sonra bağlantı koptu)
    await _resendHaKey();
    await refreshWatch();
  }

  /// PL: bu cihazın türü, saatte "PHOnE" ya da "PC" yazması için. 0 telefon (Android, iOS), 1 bilgisayar (macOS, Windows, Linux).
  /// Testte ezilir.
  @visibleForTesting
  int get findDeviceKind => !kIsWeb && (Platform.isMacOS || Platform.isWindows || Platform.isLinux) ? 1 : 0;

  /// PL modülüne 'D' + tür gönderir (yalnız PL menüdeyse). Başarısızlık sessiz geçilir: eski çekirdek ya da modül "ERR ?"
  /// diyebilir, bağlantı akışı bozulmaz.
  @visibleForTesting
  Future<void> sendFindDeviceKind() async {
    if (!_inMenu('PL')) return;
    try {
      await _toModule('PL', [0x44, findDeviceKind]); // 'D'
    } catch (e) {
      debugPrint('[BLE91] PL cihaz türü gitmedi: $e');
    }
  }

  /// Modülden gelen olay: "J|kimlik|onaltılık" (KApi.send).
  void _onWatchEvent(String line) {
    final f = line.split('|');
    if (f.length != 3 || f[0] != 'J' || f[2].length.isOdd) return;
    final slot = int.tryParse(f[1], radix: 16);
    final d = [for (var i = 0; i < f[2].length; i += 2) int.tryParse(f[2].substring(i, i + 2), radix: 16) ?? -1];
    if (slot == null || d.isEmpty || d.contains(-1)) return;
    final id = _idAt(slot); // olay yuvayla gelir: modül uid'den (dev18) ya da tercih edilen yuvadan bulunur
    // 2F her komuttan sonra iki olay gönderir: 'L' (adların ilk iki baytı, eski uygulama için) ve 'N' (6 karakterlik adlar).
    // 'L' yok sayılır: iki harfle karşılaştırmak 6 harfli adları bozardı.
    if (id == '2F' && d[0] == 0x4E && d.length >= 2 && d.length >= 2 + 6 * d[1]) {
      final n = d[1] > kTotpMax ? kTotpMax : d[1]; // saat en çok 6 hesap tutar: fazlası kırpılır
      _onTotpNames([for (var i = 0; i < n; i++) String.fromCharCodes(d.sublist(2 + 6 * i, 8 + 6 * i)).trimRight()]);
    }
    if (id == 'Ht' && d[0] == 0x4B && d.length >= 2) unawaited(_runHttp(d[1])); // 'K' tuş
    if (id == 'PL') {
      if (d[0] == 0x46) {
        // 'F': Mac'te A kilitler; "Saatten kilitle" kapalıysa Mac hiçbir şey yapmaz, yalnız saatteki rInG kalkar ('S')
        if (!MacLock.supported) {
          startRing();
        } else if (macLockFind) {
          unawaited(_lockFromWatch());
        } else {
          unawaited(_toModule('PL', [0x53]));
        }
      }
      if (d[0] == 0x53) stopRing(fromWatch: true); // 'S'
      if (d[0] == 0x43 && d.length >= 3) {
        // 'C' açık dakika
        watch.leftBehind = d[1] != 0;
        debugPrint('[BLE91] PL geride kaldı uyarısı ${watch.leftBehind ? 'açık' : 'kapalı'}, ${d[2]} dk');
        final i = kLeftAfter.indexOf(d[2]);
        if (i >= 0) watch.leftAfter = i;
        notifyListeners();
      }
    }
  }

  Future<void> refreshWatch() async {
    ledger = await link.readBattery();
    accel = await link.readAccel();
    storeStatus = await link.readStore();
    final st = link.status;
    if (ledger != null && st != null) {
      battery = BatterySeen(ledger!.pct, ledger!.days, st.batteryMv);
      prefs.setInt('batPct', ledger!.pct);
      if (ledger!.days == null) {
        prefs.remove('batDays');
      } else {
        prefs.setInt('batDays', ledger!.days!);
      }
      prefs.setInt('batMv', st.batteryMv);
    }
    await checkPending();
    notifyListeners();
  }

  /// Saat bağlanmıyorsa kısa bir taramayla güncelleme modunda mı diye bakılır.
  Future<void> _checkBoot() async {
    try {
      final seen = await updater.needsRecovery(scan: const Duration(seconds: 4));
      if (seen != bootSeen) {
        bootSeen = seen;
        notifyListeners();
      }
    } catch (_) {}
  }

  /// İlk açılış bitti: bu saat hatırlanır, kendiliğinden bağlanma açılır.
  void pairedWith(String id) {
    pairedId = id;
    link.onlyId = id;
    prefs.setString('paired', id);
    link.autoReconnect = true;
    syncBackground();
    notifyListeners();
  }

  /// Android: eşleşilmiş saat varsa ve "arka planda" açıksa ön plan hizmeti çalışır (bildirimde "saate bağlı").
  /// Sistem uygulamayı dondurmaz; kapatılsa da saatin olaylarını (HTTP, bul) karşılar, bağlantıyı bekler.
  static const _bg = MethodChannel('ble91/bg');
  void syncBackground() {
    if (kIsWeb || !Platform.isAndroid) return;
    final on = paired && background;
    unawaited(_bg.invokeMethod<bool>(on ? 'start' : 'stop').catchError((_) => false));
  }

  /// Uygulamanın içinden yeniden eşleşme (saat bu cihazı tanımıyor, anahtar tutmuyor): eşleşme ekranı açılır.
  /// Kayıt silinmez; yenisi eşleşme bitince eskinin yerine yazılır. Gösterim için, saklanmaz.
  bool repairing = false;

  void startRepair() {
    // bağlantının yeniden deneme zamanlayıcısı durur: eşleşme ekranının taramasıyla link.connect()'in taraması çakışmasın
    // (authFailed yeniden denemeyi durdurmadan gelir). Vazgeçilirse main.dart retrySoon ile yeniden başlatır.
    unawaited(link.disconnect(by: 'yeniden eşleşme'));
    repairing = true;
    notifyListeners();
  }

  void endRepair() {
    if (!repairing) return;
    repairing = false;
    notifyListeners();
  }

  /// Kullanıcı saatte bOOt'u gördüğünü söyledi (eski yazılım): yazılım yükleme ekranı açılır.
  void markBoot() {
    bootSeen = true;
    notifyListeners();
  }

  /// İlk kurulumda kart sürümü okunamadıysa işletim sisteminin bağlantı hatası (ekran gerçek sebebi söyler).
  BleFault? stockFault;

  /// Eşleşilen saatin yerel kaydı (wid → anahtar) silinir; saat bu cihazı unuttuysa kayıt zaten yoktur.
  Future<void> _dropPeer() async {
    final w = pairedWid, store = link.peers;
    if (w == null || store == null || !RegExp(r'^[0-9a-f]{16}$').hasMatch(w)) return;
    try {
      await store.remove([for (var i = 0; i < 16; i += 2) int.parse(w.substring(i, i + 2), radix: 16)]);
    } catch (e) {
      debugPrint('[BLE91] eşleşme kaydı silinemedi: ${e.runtimeType}');
    }
  }

  /// Eşleşme bitti (KernelLink kaydı yazdı): saatin wid'i saklanır.
  void _onPaired(String wid) {
    pairedWid = wid;
    prefs.setString('pairedWid', wid);
    notifyListeners();
  }

  /// Saat yeni bir işletim sistemi kimliğiyle bulundu ve wid'i doğrulandı: doğrudan bağlanma yeni kimliğe gider.
  void _onMoved(String id) {
    pairedId = id;
    prefs.setString('paired', id);
    notifyListeners();
  }

  /// "Saati unut"un saat tarafı: saat bu cihazın kaydını siler (oturumda 'K' 'X'), sonra yerel kayıt silinir.
  /// false: saat silmedi ya da bağlı değil; yerel kayıt durur (ekran kısa bir not gösterir, [forget] yine siler).
  Future<bool> forgetOnWatch() => link.forgetOnWatch();

  /// Saati unut: bu cihaz saati unutur (eşleşme kaydı dahil), saatteki ayarlar kalır. Saatteki kayıt [forgetOnWatch]
  /// ile ayrıca silinir; saat bağlı değilse saat bu cihazı hatırlamaya devam eder.
  Future<void> forget() async {
    link.autoReconnect = false;
    await link.disconnect(by: 'saati unut');
    await _dropPeer();
    repairing = false;
    pairedId = null;
    pairedWid = null;
    link.pairedWid = null;
    syncBackground();
    link.onlyId = null;
    battery = null;
    lastSeen = null;
    lastSync = null;
    watchVersion = null;
    for (final k in [
      'paired',
      'pairedWid',
      'batPct',
      'batDays',
      'batMv',
      'lastSeen',
      'lastSync',
      'watchVersion',
      'lostNumber',
      'lostOn',
      'owner',
      'lightDur',
      'lightCol',
      'haKey',
      'haKeyPending',
      'totp',
    ]) {
      prefs.remove(k);
    }
    lostOn = null;
    lostReadFailed = false;
    owner = null; // başka bir saat bağlanırsa onun kartı okunur
    light = null; // başka bir saatin ışığı okunur
    _lostNumberOnWatch = null;
    _modules.clear();
    _infoCache.clear();
    _sessionLabels.clear();
    _sessionManifests.clear(); // oturum adları da unutulur (7.5 inceleme Küçük 1)
    _openPending = null;
    _listMissing = false;
    _syncSlots(); // başka saat bağlanırsa eski yuva haritası kalmasın
    _haKeyPending = false;
    _zoneStale = false;
    watch.totp.clear();
    lostNumber = null;
    texts.clear(); // başka bir saat bağlanırsa onun düzeltmeleri okunur
    _textsHeld = 0;
    notifyListeners();
  }

  // ---------------------------------------------------------------- saat dilimi
  Timer? _zoneT;
  Duration _zone = DateTime.now().timeZoneOffset;

  /// Telefonun saat farkı değişince (yaz saati, yolculuk) bağlıysa saat ve 2FA dilimi yeniden yazılır.
  /// Yalnız uygulamada başlatılır (main): testlerde bekleyen zamanlayıcı bırakmasın.
  void watchZone() {
    _zoneT ??= Timer.periodic(const Duration(minutes: 1), (_) => unawaited(checkZone()));
  }

  Future<void> checkZone() async {
    final z = DateTime.now().timeZoneOffset;
    if (z == _zone || !link.isReady || !autoTime) return; // elle ayarlı saat telefonla birlikte dilim değiştirmez
    if (!await syncTime()) return; // olmadıysa bir sonraki dakika yine denenir
    if (moduleRunning('2F')) {
      if (!await _sendZone()) return; // 2F kodları yanlış dilimle kalmasın: yine denenir
      _zoneStale = false;
    } else if (watch.byId('2F') != null) {
      _zoneStale = true; // 2F saatte ama çalışmıyor (çökmüş): menüye konup açılınca dilim gider
    }
    _zone = z;
  }

  /// Saatin telefondan mı elle mi ayarlanacağı. Yeniden açılınca saat hemen eşitlenir.
  Future<bool> setAutoTime(bool v) async {
    autoTime = link.autoTime = v;
    prefs.setBool('autoTime', v);
    notifyListeners();
    if (!v || !link.isReady) return true;
    if (!await syncTime()) return false;
    if (moduleRunning('2F')) _zoneStale = !await _sendZone();
    _zone = DateTime.now().timeZoneOffset;
    return true;
  }

  /// Elle saat ayarı: saat bir daha kendiliğinden eşitlenmez (yoksa sonraki bağlantı elle ayarı silerdi).
  Future<bool> setManualTime(DateTime t) async {
    if (!await link.setTime(t)) return false;
    autoTime = link.autoTime = false;
    prefs.setBool('autoTime', false);
    lastSync = DateTime.now();
    _setTime('lastSync', lastSync!);
    notifyListeners();
    return true;
  }

  // ---------------------------------------------------------------- saate yazma
  Future<bool> syncTime() async {
    final ok = await link.syncTime();
    if (ok) {
      lastSync = DateTime.now();
      _setTime('lastSync', lastSync!);
      notifyListeners();
    }
    return ok;
  }

  Future<bool> setLostNumber(String number) async {
    final ok = await link.setLostNumber(number);
    if (ok) {
      lostNumber = number;
      if (_lostNumberOnWatch != null) _lostNumberOnWatch = true;
      prefs.setString('lostNumber', number);
      notifyListeners();
    }
    return ok;
  }

  /// Bağlanınca ve kayıp ekranı sayfası açılınca: kayıp ekranı ayarı okunur. Yalnız [kLostSwitchMin] ve üstünde: eski
  /// çekirdeğe 'W' + bayt gitmez (dev17 baytı yok sayıp kayıp denemesini kurar). Saat cevap verdiyse true.
  Future<bool> readLost() async {
    if (!caps.lostSwitch) {
      _lostNumberOnWatch = null;
      return false;
    }
    if (lostReadFailed) {
      lostReadFailed = false; // yeni okuma sürerken eski hata "bilinmiyor" göstermesin ("okunuyor" görünür)
      notifyListeners();
    }
    final r = await link.readLostSwitch();
    if (r == null) {
      lostReadFailed = true; // okuma başarısız ya da zaman aşımı: ekran "okunuyor"da sonsuza kalmaz
      notifyListeners();
      return false;
    }
    lostReadFailed = false;
    lostOn = r.on;
    _lostNumberOnWatch = r.hasNumber;
    prefs.setBool('lostOn', r.on);
    notifyListeners();
    return true;
  }

  /// Kayıp ekranını açar ya da kapatır. Eski çekirdekte hiçbir şey gönderilmez, false. Saat onaylayınca saklanır.
  /// Kapatma ('W' 0x00) yalnız kullanıcı kayıp ekranı sayfasında "Kapalı"ya basınca çağrılır; başka hiçbir yol (numara
  /// yazma, bağlanma, eşitleme, geri alma) kapatmaz (test/mod_flow_test.dart bunu tarar).
  Future<bool> setLostSwitch(bool on) async {
    if (!caps.lostSwitch) return false;
    if (!await link.setLostSwitch(on)) return false;
    lostOn = on;
    prefs.setBool('lostOn', on);
    notifyListeners();
    return true;
  }

  // ---------------------------------------------------------------- saatin ışığı (0.2.0-dev22)
  static ({int dur, int color})? _lightFrom(int? dur, int? color) =>
      dur == null || color == null || dur < 0 || dur >= kLightSeconds.length || color < 0 || color >= kLightColors ? null : (dur: dur, color: color);

  void _keepLight(int dur, int color) {
    light = (dur: dur, color: color);
    prefs.setInt('lightDur', dur);
    prefs.setInt('lightCol', color);
    notifyListeners();
  }

  /// Bağlanınca: saatin ışığı okunur, telefondaki kopya güncellenir. Eski çekirdekte hiçbir şey gönderilmez. Okunduysa true.
  Future<bool> readLight() async {
    if (!caps.light) return false;
    final v = await link.readLight();
    if (v == null) return false;
    _keepLight(v.dur, v.color);
    return true;
  }

  /// Saatin ışığını yazar; saat onaylayınca saklanır ve true. Eski çekirdekte gönderilmez, false; olmazsa değer değişmez.
  Future<bool> setLight(int dur, int color) async {
    if (!caps.light) return false;
    if (!await link.writeLight(dur, color)) return false;
    _keepLight(dur, color);
    return true;
  }

  // ---------------------------------------------------------------- sahip kartı (0.2.0-dev19)
  /// Bağlanınca ve sahiplik ekranı açılınca: kart oturumda şifreli okunur, telefondaki kopya güncellenir (saatte tuşlarla
  /// değişmez ama başka bir cihazdan yazılmış olabilir). Eski çekirdekte hiçbir şey gönderilmez. Okunduysa true.
  Future<bool> readOwner() async {
    if (!caps.owner) return false;
    final c = await link.readOwner();
    if (c == null) return false;
    _keepOwner(c);
    return true;
  }

  void _keepOwner(OwnerCard c) {
    owner = c;
    prefs.setString('owner', c.toJson());
    notifyListeners();
  }

  /// Sahip kartını saate yazar. Yalnız kullanıcı sahiplik ekranında "Saate yaz"a basınca çağrılır (saatte kart her
  /// değiştiğinde flash sayfaları silinir): bağlanma, eşitleme ya da kopyanın saatten farklı olması yazma başlatmaz.
  /// Yazılan alanlar: kullanıcının değiştirdikleri ([base]: alanların doldurulduğu kart; yoksa telefondaki kopya), ve
  /// bunlardan saatte (yazmadan hemen önce yeniden okunan) değeri zaten aynı olmayanlar; saatteki sırayla, her biri ayrı
  /// komut (boş alan silinir). Biri olmazsa durulur; o ana kadar yazılanlar kopyaya geçer. Eski çekirdekte gönderilmez;
  /// bir alan saatin kuralına uymuyorsa hiçbiri gönderilmez.
  Future<OwnerWrite> writeOwner(OwnerCard next, {OwnerCard? base}) async {
    if (!caps.owner) return OwnerWrite.unsupported;
    for (final f in OwnerField.values) {
      if (!ownerValueOk(f, next.of(f))) return OwnerWrite.invalid;
    }
    final want = (base ?? owner ?? OwnerCard.empty).changesTo(next);
    if (want.isEmpty) return OwnerWrite.ok;
    await readOwner(); // başka bir cihaz aynı değeri yazmış olabilir: aynıysa yazılmaz
    for (final f in want) {
      if (owner != null && owner!.of(f) == next.of(f)) continue;
      final r = await link.writeOwnerField(f, next.of(f));
      if (r != OwnerWrite.ok) return r;
      _keepOwner((owner ?? OwnerCard.empty).put(f, next.of(f)));
    }
    return OwnerWrite.ok;
  }

  /// Eşleşme ekranı: bulunan saatin kartı açık yoldan okunur (eşleşmemiş cihaz). Dolu kart [foundOwner]'a.
  Future<OwnerCard?> peekOwner(String id) async {
    final c = await link.peekOwner(id);
    foundOwner = c == null || c.isEmpty ? null : c;
    notifyListeners();
    return foundOwner;
  }

  /// Telefondaki ayar kopyasını saate yazar (ayarlar + menü). Çekirdek ayarı almıyorsa false
  /// (ekran "Yazılım eski." gösterir).
  Future<bool> writeSettings() async {
    if (!caps.settings) return false;
    if (!await _mapUnknown()) return false; // tanınmayan menü öğesi bu yazmayla saatten silinmesin
    watch.keepInMain(); // eski yerleşimde ikinci menüdeki 00, yer varsa ana menüye geçer
    var k = watch.toKernel();
    final base = _seen;
    if (base != null) {
      // Saatte tuşlarla değişen ayar (alarm, 12/24, süre) telefondaki eski kopyayla ezilmez.
      final fresh = await link.readSettings();
      if (fresh != null) k = KernelSettings.merge(base, k, fresh);
    }
    if (!await ensureModules([...k.main, ...k.second])) return false;
    // modül yüklenince yuvası tercih edilenden başka olabilir (dev18): menü öğeleri gerçek yuvalarla yeniden
    final menus = watch.toKernel();
    k = k.withMenus(menus.main, menus.second);
    final had = {...?base?.main, ...?base?.second};
    final ok = await link.writeSettings(k);
    if (ok) {
      _seen = k;
      watch.valuesFrom(k);
      watch.unmapped.clear(); // saatin menüsü artık telefondaki kopyadır
      // Saat yerleşimi ve ayarları aldı: bundan sonraki modül iletileri ayrı işlerdir. Biri olmazsa (modül çökmüş,
      // başka cihazdan silinmiş: "ERR J") yazma başarısız sayılmaz, telefondaki kopya geri alınmaz.
      final now = {...k.main, ...k.second};
      if (moduleRunning('PL')) {
        if (!await writeFind()) debugPrint('[BLE91] PL ayarı gitmedi');
        await sendFindDeviceKind(); // PL bu bağlantıda menüye yeni girmiş olabilir
      }
      // 2F menüye yeni girdiyse ya da dilim değişikliği ona gidemediyse: dilim şimdi gider
      final t = watch.itemOf('2F');
      if (moduleRunning('2F') && (_zoneStale || (now.contains(t) && !had.contains(t)))) _zoneStale = !await _sendZone();
    }
    notifyListeners();
    return ok;
  }

  /// PL: geride kaldı ayarı ('C'). Yalnız çalışan PL'ye gider (menüde olmasa da); yoksa false (ekran "yazılamadı" der).
  Future<bool> writeFind() async {
    if (!moduleRunning('PL')) return false;
    return _toModule('PL', [0x43, watch.leftBehind ? 1 : 0, kLeftAfter[watch.leftAfter]]); // 'C'
  }

  /// Saatteki ayarı değiştir: önce telefondaki kopya değişir, saat onaylamazsa eski hâline döner.
  Future<bool> changeWatch(void Function() change) async {
    final before = watch.snapshot();
    change();
    if (await writeSettings()) return true;
    watch.restore(before);
    notifyListeners();
    return false;
  }

  /// Saatin gün adı dili her zaman uygulamanın o an gösterdiği dil (Faz 10): bağlanınca ve dil değişince yazılır. Aynıysa ya da
  /// saat ayarları bilmiyorsa hiçbir şey gönderilmez. Yazılamazsa telefondaki kopya eski hâline döner ([changeWatch]).
  Future<bool> syncWatchLanguage() async {
    if (!link.isReady || !caps.settings) return false;
    final want = dayLangFor(locale, german: caps.dayDe);
    if (watch.dayLang == want) return true;
    return changeWatch(() => watch.dayLang = want);
  }

  /// Bağlanınca: saatteki ayarlar okunur ve telefondaki kopyanın yerine geçer.
  Future<void> readSettings() async {
    final k = await link.readSettings();
    _settingsOk = k != null;
    _seen = k;
    if (k != null) watch.fromKernel(k);
    final a = k != null && versionAtLeast(watchVersion, '0.2.0-dev7') ? await link.readAlarms() : null;
    _alarmsOk = a != null;
    watch.setAlarms(a ?? const []);
    notifyListeners();
  }

  /// Saatten son okunan ya da saate son yazılan ayarlar ([KernelSettings.merge] tabanı).
  KernelSettings? _seen;

  /// Ayar sayfası açılınca: saatte tuşlarla değişmiş olabilecek değerler yeniden okunur. [still] false dönerse (kullanıcı bu
  /// arada bir şey düzenlemeye başladı) okunan değerler atılır.
  Future<void> reread(bool Function() still) async {
    if (!link.isReady || !caps.settings) return;
    final k = await link.readSettings();
    final a = k != null && caps.alarms ? await link.readAlarms() : null;
    if (k == null || !still()) return;
    _seen = k;
    watch.valuesFrom(k);
    if (a != null) watch.setAlarms(a);
    notifyListeners();
  }

  // ---------------------------------------------------------------- alarmlar, kronometre, geri sayım (0.2.0-dev7)
  /// Bir alarm yerini yazar ([a] null: siler). [slot] null: ilk boş yer. Öbür yerler saatten taze okunur.
  Future<bool> saveAlarm(int? slot, WatchAlarm? a) async {
    final now = await link.readAlarms();
    if (now == null) return false;
    final i = slot ?? now.indexOf(null);
    if (i < 0 || (i == 0 && a == null)) return false;
    now[i] = a;
    if (!await link.writeAlarms(now)) return false;
    watch.setAlarms(now);
    if (i == 0 && _seen != null) _seen = KernelSettings.merge(_seen!, watch.toKernel(), _seen!);
    notifyListeners();
    return true;
  }

  Future<bool> playTune(int tune) => link.playTune(tune);

  /// Saatteki kronometre ve geri sayım; okunmadıysa null.
  WatchRun? run;

  /// Son kumanda kapalı ST yüzünden olmadı: dev18'de ST hiçbir menüde değilken kronometre ve geri sayım duraklar,
  /// saat başlatmayı "ERR X" ile reddeder (ekran genel hata yerine nedenini söyler).
  bool runStOff = false;

  Future<bool> readRun([Uint8List? cmd]) async {
    final r = await link.run(cmd);
    runStOff = r == null && link.runRefused && caps.quietOff && watch.byId('st')?.where == Where.off;
    if (r == null) return false;
    run = r;
    notifyListeners();
    return true;
  }

  // ---------------------------------------------------------------- ekran yazıları
  static const kTextSlots = 32;

  /// Yazı komutu saate gider; gösterim modu bunu taklit eder.
  Future<String?> textCommand(Uint8List cmd) => link.command(cmd);

  /// Bağlanınca: saatteki düzeltmeler okunur. Çekirdek 'V' bilmiyorsa düzenleyici "Yazılım eski." der.
  Future<void> readTexts() async {
    // Cevap gelmezse (null) bir kez daha sorulur; "ERR …" gelirse çekirdek 'V' bilmiyordur.
    var reply = await textCommand(KernelCommands.texts());
    reply ??= await textCommand(KernelCommands.texts());
    final used = parseTextSlots(reply);
    _textsOk = used != null;
    texts.clear();
    _textsHeld = 0;
    if (used == null) return notifyListeners();
    for (var k = 0; k < kTextSlots; k++) {
      if (used & (1 << k) == 0) continue;
      TextFix? f;
      for (var tries = 0; tries < 2 && f == null; tries++) {
        final b = parseTextRecord(await textCommand(KernelCommands.textRead(k)), k);
        f = b == null ? null : TextFix.parse(b);
      }
      if (f != null) {
        texts[k] = f;
      } else {
        _textsHeld |= 1 << k; // dolu ama okunamadı: boş sanılıp üstüne başka yazı yazılmasın
      }
    }
    notifyListeners();
  }

  /// Saatte dolu olduğu bilinen ama okunamayan yerler.
  int _textsHeld = 0;

  bool _slotFree(int k) => !texts.containsKey(k) && _textsHeld & (1 << k) == 0;

  /// Aynı yazı birden çok yerdeyse saat en sonuncuyu çizer (txt_apply yerleri sırayla dolaşır): o geçerlidir.
  int? _slotOf(ScreenText t) => texts.entries.where((e) => t.same(e.value)).map((e) => e.key).fold<int?>(null, (a, k) => a == null || k > a ? k : a);

  /// Yazının saatteki çizgileri: düzeltme varsa o, yoksa bugünkü hali.
  List<int> textMasks(ScreenText t) => texts[_slotOf(t)]?.masks ?? t.defaults;

  bool textChanged(ScreenText t) => _slotOf(t) != null;

  /// Saatte yer kaldı mı (yeni bir düzeltme için).
  bool textRoomFor(ScreenText t) => _slotOf(t) != null || [for (var k = 0; k < kTextSlots; k++) k].any(_slotFree);

  /// Çizgileri saate yazar. Bugünkü hali ise düzeltme silinir. Saat meşgulse (önceki kayıt depoya yazılıyor) kısa bekleyip
  /// yeniden dener. "OK" yalnız kaydın alındığını söyler; depoya ana döngü yazar, o yüzden kayıt saatten geri okunur.
  Future<bool> saveText(ScreenText t, List<int> masks) async {
    final slot = _slotOf(t);
    final isDefault = _sameList(masks, t.defaults);
    if (isDefault && slot == null) return true;
    final free = slot ?? [for (var k = 0; k < kTextSlots; k++) k].where(_slotFree).firstOrNull;
    if (free == null) return false;
    final fix = TextFix(t.ctx, t.from, t.orig, masks);
    final cmd = isDefault ? KernelCommands.textDelete(free) : KernelCommands.textWrite(free, fix.bytes);
    final want = isDefault ? 'OK VX' : 'OK VW';
    for (var i = 0; i < 4; i++) {
      final r = await textCommand(cmd);
      if (r == want) {
        if (!await _textStored(free, isDefault ? const [] : fix.bytes)) return false;
        if (isDefault) {
          texts.remove(free);
        } else {
          texts[free] = fix;
        }
        // aynı yazının başka yerdeki eski kopyaları silinir (yoksa biri ötekini örter)
        for (final k in [
          for (final e in texts.entries)
            if (e.key != free && t.same(e.value)) e.key,
        ]) {
          if (await textCommand(KernelCommands.textDelete(k)) == 'OK VX' && await _textStored(k, const [])) texts.remove(k);
        }
        notifyListeners();
        return true;
      }
      if (r != 'ERR V BUSY') return false;
      await Future<void>.delayed(const Duration(milliseconds: 300));
    }
    return false;
  }

  /// Çizgileri kaydetmeden saatte gösterir ([seconds] saniye; sonra saat yüzüne döner).
  Future<bool> previewText(ScreenText t, List<int> masks, {int seconds = 10}) async {
    final bits = rawBits({for (var i = 0; i < t.length; i++) t.from + i: masks[i]});
    return await textCommand(KernelCommands.raw(seconds, bits)) == 'OK Q';
  }

  /// Saatteki yer [slot] [want] kaydını tutuyor mu (boş liste: yer boş). Depo dolu ya da yazılamadıysa saat eski
  /// kaydı tutar; birkaç kez bakılır.
  Future<bool> _textStored(int slot, List<int> want) async {
    for (var i = 0; i < 8; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 250));
      final got = parseTextRecord(await textCommand(KernelCommands.textRead(slot)), slot);
      if (got != null && _sameList(got, want)) return true;
    }
    return false;
  }

  /// Saatte gösterimi erken bitirir.
  Future<void> stopPreview() async {
    await textCommand(KernelCommands.rawOff());
  }

  static bool _sameList(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  // ---------------------------------------------------------------- modül dosyaları
  /// Modüllerin tercih ettiği yuvalar (watch/modules/build.py MODULES). Gerçek yuva [slotOf]: dev18'de uid'den
  /// bulunur, eskisinde tercih edilen yuvadır.
  static const kFind = 0, kTotp = 1, kHttp = 2, kHa = 3, kBall = 4;
  static const kTotpMax = 6; // modules/totp: saat en çok 6 hesap tutar

  /// Saatteki modüller, yuvaya göre ('Y' 'L'den son okunan; yükleme ve açma sonrası güncellenir). Modüle ileti yalnız
  /// çalışana gider: çekirdek 'J'yi durmuş modüle "ERR J" ile reddeder.
  final Map<int, WatchModule> _modules = {};

  /// Yuvalar uid'den mi bulunur: saat dev18 (sayfalı, uid'li liste) ve son liste uid taşıyor.
  /// Sürüm tek kaynaktan: bağlantının okuduğu durum ([KernelLink.modulesPaged]); sayfalı okuma ve hedef baytı da ona bakar.
  bool get _byUid => link.modulesPaged && !_modules.values.any((m) => m.uid == null);

  /// Modülün saatteki yuvası. dev18: uid'i tutan (bizim imzalı) yuva; yoksa null. Uid'siz eski kayıt (uid 0) tercih
  /// edilen yuvadaysa yalnız gizli olmayan iş için o yuva. [secret]: gizli veri (2F anahtarı, HA anahtarı) yalnız uid'i
  /// doğrulanmış, tek yuvaya gider; eşleşme belirsizse (iki kopya, uid'siz kayıt) null. [unique]: iki kopya belirsizdir,
  /// ama tercih yuvasındaki bizim uid'siz kayıt bu modüldür (çekirdeğin eski kayıt kuralı; kurulum hedefi ve silme gizli
  /// veri taşımaz). dev17 ve öncesi: tercih edilen yuva (bugünkü davranış; uygulama oraya kurar).
  int? slotOf(String id, {bool secret = false, bool unique = false}) {
    final pref = kModulePref[id], uid = kModuleUid[id];
    if (pref == null || uid == null) return null;
    if (!_byUid) return pref;
    final hits = [
      for (final m in _modules.values)
        if (m.uid == uid && m.ours) m.id,
    ]..sort();
    if (hits.length == 1) return hits.single;
    if (hits.length > 1) return secret || unique ? null : hits.first;
    final old = _modules[pref];
    if (!secret && old != null && old.uid == 0 && old.ours) return pref;
    return null;
  }

  /// Yuvadaki modül ('J' olayı yuvayla gelir). Uid biliniyorsa ondan; liste okunmadıysa ya da kayıt uid'sizse tercih
  /// edilen yuvası bu olan (ve başka yuvada olduğu bilinmeyen) modül. Yabancı modül: null.
  String? _idAt(int slot) {
    final m = _modules[slot];
    if (m != null && !m.ours) return null;
    if (m?.uid case final uid? when uid != 0) {
      for (final e in kModuleUid.entries) {
        if (e.value == uid) return e.key;
      }
      return null;
    }
    for (final e in kModulePref.entries) {
      final at = slotOf(e.key);
      if (e.value == slot && (at == null || at == slot)) return e.key;
    }
    return null;
  }

  /// Modül saatte çalışıyor mu (menüde olmasa da).
  bool moduleRunning(String id) {
    final s = slotOf(id);
    return s != null && _modules[s]?.state == ModuleState.running;
  }

  /// Tercih yuvasında bu modülün uid'siz eski kaydı var mı (dev18 listesinde uid 00000000, bizim). Yerinde yeniden kurulunca
  /// kayıt uid kazanır; o zamana kadar gizli veri ona gitmez.
  bool _legacy(String id) {
    final pref = kModulePref[id];
    if (pref == null || !_byUid || _modules.values.any((m) => m.uid == kModuleUid[id] && m.ours)) return false;
    final old = _modules[pref];
    return old != null && old.uid == 0 && old.ours;
  }

  /// Bu oturumda yerinde yeniden kurulması denenmiş uid'siz kayıtlar: olmadıysa her yazmada yeniden yüklenmesin.
  final Set<String> _legacyTried = {};

  /// Okunan listeyi alır; modellerin yuva haritasını ve durmuş modülleri yeniler.
  /// [missing]: uid'li liste bilen saatte liste okunamadı (boş harita "saatte modül yok" demek değil).
  void _takeModules(Map<int, WatchModule> have, {bool missing = false}) {
    _modules
      ..clear()
      ..addAll(have);
    _listMissing = missing;
    _syncSlots();
  }

  /// Son liste okunamadı ([WatchSettings.listMissing]).
  bool _listMissing = false;

  void _syncSlots() {
    watch.slots.clear();
    watch.stopped.clear();
    watch.slotsExact = _byUid;
    watch.listMissing = _listMissing;
    watch.busySlots
      ..clear()
      ..addAll(_modules.keys);
    for (final id in kModulePref.keys) {
      final s = slotOf(id);
      final m = s == null ? null : _modules[s];
      if (m == null) continue;
      watch.slots[id] = s!;
      if (m.stopped) watch.stopped.add(id);
    }
    // Yabancılar: yalnız uid'li listede (dev18) 'y' olanlar. Eski listede bizim/yabancı ayrımı yok.
    watch.foreign.clear();
    for (final m in _modules.values.toList()..sort((a, b) => a.id.compareTo(b.id))) {
      final u = m.uid;
      if (m.ours || u == null) continue;
      final id = foreignId(u);
      if (watch.foreign.containsKey(id)) continue; // aynı uid iki yuvada olamaz (çekirdek B5); olursa ilk yuva
      final c = _infoCache[m.id];
      final info = c != null && c.time == m.time && c.uid == u ? c.info : null;
      final tag = info?.tag;
      // ad kaynağı: bu oturumda kurulan dosyanın manifesti (aynı bilet zamanı), sonra önbellek (aynı uid + etiket + zaman),
      // sonra uygulamadaki aynı paket dosyası (aynı uid + etiket + zaman)
      final sm = _sessionManifests[u];
      final cached = tag == null ? null : manifests.lookup(u, tag, m.time);
      final copy = watch.isBundledCopy(id, tag, m.time);
      final cachedSource = tag == null ? null : manifests.source(u, tag, m.time);
      watch.foreign[id] = ForeignInfo(
        slot: m.id,
        uid: u,
        time: m.time,
        label: info?.label ?? _sessionLabels[u],
        tag: tag,
        stopped: m.stopped,
        manifest:
            (sm != null && sm.time == m.time && (tag == null || _sameBytes(tag, sm.tag)) ? sm.manifest : null) ??
            cached ??
            (copy ? watch.bundled[id]!.manifest : null),
        // paket dosyasıyla aynı: BLE91 güncellemesi; değilse önbellek; o da yoksa ve uid bir paket modununsa yazarın kendi dosyası
        source: copy ? ForeignSource.bundled : cachedSource ?? (tag != null && watch.bundled.containsKey(id) ? ForeignSource.file : null),
      );
      if (m.stopped) watch.stopped.add(id);
    }
    watch.pruneForeign();
  }

  /// Yabancı yuvaların 'Y' 'I' kaydı (dev20): yuva -> (o anki zaman ve uid, okunan bilgi; okunamadıysa null).
  final Map<int, ({int time, int uid, ModuleInfo? info})> _infoCache = {};

  /// Bu oturumda bu cihazın kurduğu yabancı modların adı (dosyadan; dev19'da saat adı söylemez): uid -> ad.
  final Map<int, String> _sessionLabels = {};

  /// Bu oturumda kurulan yabancı modların geçerli manifesti (bilet zamanı ve yazar etiketiyle): uid -> manifest.
  final Map<int, ({int time, Uint8List tag, ModManifest manifest})> _sessionManifests = {};

  static bool _sameBytes(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  /// dev20: her yeni ya da değişmiş (yuva + zaman + uid) yabancı yuva için bir kez 'Y' 'I' okunur (ad ve yazar etiketi).
  /// Okunamayan da kaydedilir: yuva değişmedikçe yeniden sorulmaz. Eskisinde hiçbir şey gönderilmez.
  Future<void> _readForeignInfo() async {
    if (!link.moduleInfoOk) return;
    var changed = false;
    final live = <int>{};
    for (final m in _modules.values.toList()) {
      final u = m.uid;
      if (m.ours || u == null) continue;
      live.add(m.id);
      final c = _infoCache[m.id];
      if (c != null && c.time == m.time && c.uid == u) continue;
      final i = await link.readModuleInfo(m.id);
      _infoCache[m.id] = (time: m.time, uid: u, info: i != null && !i.ours ? i : null);
      changed = true;
    }
    final stale = _infoCache.keys.where((s) => !live.contains(s)).toList();
    for (final s in stale) {
      _infoCache.remove(s);
    }
    if (changed) _syncSlots();
    await _readForeignManifests();
    await _learnAuthors();
  }

  /// Faz 10: saatte kurulu yabancı modların yazarları bu cihazın hafızasına girer ([AuthorBook.learn]): etiket ('Y' 'I') ve
  /// manifest biliniyorsa yazar adı ile GitHub adı. Etiketi bilinmeyen (dev20'den eski) yuva atlanır.
  Future<void> _learnAuthors() async {
    for (final f in watch.foreign.values) {
      final tag = f.tag;
      if (tag == null) continue;
      final mf = f.manifest;
      await authors.learn(tag, f.uid, name: mf?.author, github: mf?.github);
    }
  }

  /// Bu oturumda 'Y' 'M' okuması kesin sonuçla bitmiş yabancı modlar (uid, yazar etiketi, bilet zamanı, yuva): blok okundu
  /// ya da saat "blok yok" dedi. Geçersiz ya da bloksuz manifest her bağlantıda yeniden sorulmasın; yarıda kopan okuma
  /// işaretlenmez, aynı oturumda yeniden sorulur. Okunan geçerli manifest önbelleğe girer, sonra hiç sorulmaz.
  final Set<String> _manifestTried = {};

  /// dev21: manifesti bu cihazda bilinmeyen (dosyası hiç görülmemiş) yabancı yuvanın manifesti saatten okunur ('Y' 'M') ve
  /// önbelleğe yazılır: "*Garaj" ve ayar şeması o cihazda da görünür. Okunan JSON Faz 7'nin doğrulayıcısından
  /// (ModManifest.fromBytes) geçmeli ve kimliği saatteki modunkiyle tutmalı: uid ('Y' 'L'), başlıktaki etiket ve bayrak
  /// ('Y' 'I'). Manifestteki "slot" (tercih yuvası) kurulu yuvayla karşılaştırılmaz. Yazar etiketi bilinmeyen yuva okunmaz
  /// (önbellek anahtarı). Eskisinde hiçbir şey gönderilmez.
  Future<void> _readForeignManifests() async {
    if (!link.modSettingsOk) return;
    var changed = false;
    for (final e in watch.foreign.entries.toList()) {
      final f = e.value, tag = f.tag;
      if (f.manifest != null || tag == null) continue;
      final c = _infoCache[f.slot], w = _modules[f.slot];
      final info = c != null && c.time == f.time && c.uid == f.uid ? c.info : null;
      final raw = info?.nameBytes;
      if (info == null || raw == null || raw.length < 2 || w == null || w.ours || w.uid != f.uid || w.time != f.time) continue;
      final key = '${f.uid}:${tag.map((v) => v.toRadixString(16).padLeft(2, '0')).join()}:${f.time}:${f.slot}';
      if (_manifestTried.contains(key)) continue;
      final json = await link.readModManifest(f.slot);
      if (json == null) continue; // yarıda koptu ya da cevap bozuk: işaretlenmez
      _manifestTried.add(key);
      if (json.isEmpty) continue; // blok yok
      final (m, issue) = ModManifest.fromBytes(json);
      if (issue != ManifestIssue.ok || m == null) continue;
      if (m.uid != f.uid || m.label != String.fromCharCodes(raw.sublist(0, 2)) || m.flags != info.flags) continue;
      await manifests.put(f.uid, tag, f.time, m.json, ForeignSource.file, label: m.label, slot: m.slot, flags: m.flags);
      changed = true;
    }
    if (changed) {
      _syncSlots();
      notifyListeners();
    }
  }

  /// Saatin son menüsünde uygulamanın tanımadığı modül öğesi varsa ([WatchSettings.unmapped]: 'G' liste bilinmeden
  /// okundu) liste okunur ve öğeler eşlenir: modu telefondaki listede olmayan ya da Kapalı sanılan öğe menüsünün sonuna girer. Liste
  /// okunamazsa false: yazma, tanınmayan öğeyi saatin menüsünden silmesin. Liste okunduktan sonra da tanınmayan öğe boş
  /// yuvanındır, yazmada düşer. [WatchSettings.unmapped] yazma başarılı olunca temizlenir (geri alınan yazma yeniden dener).
  Future<bool> _mapUnknown() async {
    if (watch.unmapped.isEmpty) return true;
    final have = await link.readModules();
    if (have == null) return false;
    _takeModules(have);
    await _readForeignInfo();
    for (final e in watch.unmapped.entries) {
      final id = watch.idOfItem(e.key);
      if (id == null) continue;
      final had = watch.byId(id);
      if (had != null) {
        // modelde Kapalı sanılan mod saatte bu menüde (başka cihaz koydu, 'G' liste bilinmeden okundu)
        if (had.where == Where.off) watch.place(had, e.value);
        continue;
      }
      if (isForeign(id)) {
        watch.modes.add(watch.foreignMode(id, e.value));
      } else if (watch.catalog.remove(id)) {
        watch.modes.add(WatchSettings.added(id, e.value));
      }
    }
    return true;
  }

  /// Yüklenen ya da açılan modül listeye işlenir (liste yeniden okunana kadar).
  void _mark(int slot, ModuleBundle b, int time) {
    _modules[slot] = WatchModule(slot, ModuleState.running, time, uid: _byUid ? (b.uid ?? 0) : null);
    _syncSlots();
  }

  /// Son modül yüklemesinin saatten gelen anlaşılır nedeni (ekran "Olmadı" sayfasında tek cümleyle söyler); yoksa null.
  ModuleFault? moduleFault;

  void clearModuleFault() => moduleFault = null;

  /// Modülü yükler: dev18'de hedef yuva aynı uid'li yuva, yoksa tercih edilen yuva boşsa o, değilse ilk boş yuva; eski
  /// çekirdekte biletteki kimlik. "ERR Y UID" (modül zaten başka yuvada) gelirse liste yeniden okunur, yeniden deneme
  /// doğru yuvaya gider. Başarıda yuvası, yoksa null.
  Future<int?> _install(String id, ModuleBundle b, {void Function(double)? progress}) async {
    _ownInstalls++;
    try {
      return await _installRun(id, b, progress: progress);
    } finally {
      _ownInstalls--;
    }
  }

  /// Süren kendi modül yüklemesi sayısı: sürerken [installForeign] başlamaz (iki yükleme tek tamponu karıştırırdı).
  int _ownInstalls = 0;

  Future<int?> _installRun(String id, ModuleBundle b, {void Function(double)? progress}) async {
    _lastInstallReply = null;
    int? target;
    if (_byUid) {
      // uid'siz eski kayıt tercih yuvasındaysa yerinde güncellenir (ikinci kopya kurulmaz; kayıt uid kazanır)
      target = slotOf(id, unique: true) ?? installSlot(_modules, b.id, b.uid);
      if (target == null) {
        moduleFault = ModuleFault.noSlot;
        return null;
      }
    }
    final r = await link.installModule(b, slot: target, progress: progress == null ? null : (done, total) => progress(total <= 0 ? 0 : done / total));
    _lastInstallReply = r;
    if (r != null) {
      if (r.startsWith('ERR Y UID')) {
        moduleFault = ModuleFault.uid;
        await readInstalled();
      } else if (r.startsWith('ERR Y STORE')) {
        moduleFault = ModuleFault.store;
      }
      return null;
    }
    final at = target ?? b.id;
    _mark(at, b, b.time & 0x7FFFFFFF);
    return at;
  }

  /// Son [_install]'ın saatten gelen cevabı (başarıda ya da yükleme başlamadıysa null).
  String? _lastInstallReply;

  /// Saat başka yazarın modu için onay bekliyor ya da L'den sonra engelli ("ERR Y BUSY") ya da yükleme yarıda kaldı
  /// ("ERR YD"): bizim çalışan modülün güncellemesi ertelenir, kalıcı hata sayılmaz.
  @visibleForTesting
  static bool deferrable(String? r) => r != null && (r.startsWith('ERR Y BUSY') || r.startsWith('ERR YD'));

  /// 2F'nin saat dilimi saate gidemedi (2F çalışmıyordu ya da ileti olmadı): sonraki uygun yazmada gider.
  bool _zoneStale = false;

  /// HA yeni kuruldu ama telefondaki anahtar saate yazılamadı: yeniden denenir, o zamana kadar HA "anahtarsız" görünür.
  /// Tercihlerde de tutulur (gizli değil): uygulama kapanıp açılsa da yarım kalan anahtar yazımı unutulmaz.
  bool _haPend = false;
  bool get _haKeyPending => _haPend;
  set _haKeyPending(bool v) {
    if (_haPend == v) return;
    _haPend = v;
    v ? prefs.setBool('haKeyPending', true) : prefs.remove('haKeyPending');
  }

  bool get haReady => haKey != null && !_haKeyPending;

  /// HA anahtarı bekliyor ama saatteki HA'nın kimliği doğrulanamıyor (iki kopya ya da uid'siz kayıt): anahtar gönderilmez,
  /// HA sayfası nedenini söyler. Ayar yazmalarını engellemez.
  bool get haKeyUnverified => _haKeyPending && haKey != null && moduleRunning('HA') && slotOf('HA', secret: true) == null;

  /// Bekleyen HA anahtarını yazar. Gönderildiyse ya da beklemiyorsa true; ileti olmadıysa false. Kimlik doğrulanamıyorsa
  /// ([haKeyUnverified]) gönderilmez ve true döner: yazmalar sonsuza dek düşmesin; anahtar beklemede kalır.
  Future<bool> _resendHaKey() async {
    final key = haKey;
    if (!_haKeyPending || key == null || !moduleRunning('HA')) return !_haKeyPending;
    if (slotOf('HA', secret: true) == null) return true;
    if (!await _sendHaKey(key)) return false;
    _haKeyPending = false;
    notifyListeners();
    return true;
  }

  bool _inMenu(String id) => watch.inMenu(Where.main).any((m) => m.id == id) || watch.inMenu(Where.second).any((m) => m.id == id);

  /// Modüle 'J' iletisi, saatteki gerçek yuvasına. Yuvası bilinmiyorsa (ya da [secret] iken doğrulanamıyorsa) gönderilmez.
  Future<bool> _toModule(String id, List<int> data, {bool secret = false}) async {
    final s = slotOf(id, secret: secret);
    if (s == null) {
      if (secret && slotOf(id) != null) moduleFault = ModuleFault.unverified; // modül saatte ama kimliği belirsiz
      return false;
    }
    return link.sendToModule(s, data);
  }

  /// 2F: yerel saat ile UTC arasındaki fark (dk). Kod UTC'den hesaplanır, saat yerel saati tutar.
  Future<bool> _sendZone() {
    // Elle ayarlı saatte telefonun yeni dilimi değil, saatin son eşitlendiği dilim geçerlidir.
    final z = autoTime ? DateTime.now().timeZoneOffset.inMinutes : prefs.getInt('zone') ?? DateTime.now().timeZoneOffset.inMinutes;
    prefs.setInt('zone', z);
    return _toModule('2F', [0x5A, z & 0xFF, (z >> 8) & 0xFF]); // 'Z'
  }

  /// Uygulamanın içindeki imzalı modül ([kModuleAsset]; watch/modules/build.py --sign kopyalar). Biletteki kimlik
  /// tercih edilen yuvayla, uid (API 2) [kModuleUid] ile tutmazsa null.
  Future<ModuleBundle?> moduleBundle(String id) async {
    final name = kModuleAsset[id];
    if (name == null) return null;
    try {
      final d = await rootBundle.load('assets/modules/$name.romod');
      final b = ModuleBundle.parse(d.buffer.asUint8List(d.offsetInBytes, d.lengthInBytes));
      if (b == null || b.id != kModulePref[id]) return null;
      if (b.uid != null && b.uid != kModuleUid[id]) return null;
      return b;
    } catch (_) {
      return null;
    }
  }

  /// Menüdeki modüller saatte çalışmıyorsa ya da uygulamadaki sürüm daha yeniyse yüklenir (durmuş modül açılır).
  /// Menüye yazmadan önce: çekirdek yüklü olmayan modülü menüde göstermez.
  Future<bool> ensureModules(List<int> items) async {
    moduleFault = null;
    // Menüdeki bizim modlar da: saatte olmayan modun öğesi tercih yuvasıyla yazılır, o yuva başka bir modülündeyse (yabancı)
    // öğe ona eşlenirdi; mod kurulunca öğesi gerçek yuvayla yeniden yazılır (writeSettings).
    final want = {
      for (final i in items)
        if (i >= kItemModFirst) ?watch.idOfItem(i),
      for (final w in const [Where.main, Where.second])
        for (final m in watch.inMenu(w))
          if (kModulePref.containsKey(m.id)) m.id,
    };
    if (want.isEmpty) return true;
    final have = await link.readModules();
    if (have == null) return false;
    _takeModules(have);
    for (final id in kModulePref.keys.where(want.contains)) {
      final b = await moduleBundle(id);
      if (b == null) return false;
      final s = slotOf(id);
      final m = s == null ? null : _modules[s];
      final t = b.time & 0x7FFFFFFF;
      if (m != null && m.time >= t && m.state == ModuleState.running) {
        // uid'siz eski kayıt yerinde yeniden kurulur (uid kazanır, gizli veri alabilir). Olmazsa yazma yine sürer.
        if (!_openBusy && _legacy(id) && _legacyTried.add(id) && await _install(id, b) == null) {
          debugPrint('[BLE91] $id eski kaydı uid kazanamadı');
          if (deferrable(_lastInstallReply)) _legacyTried.remove(id); // saat meşguldü: sonra yine denenir
          moduleFault = null;
        }
        if (id == 'HA' && !await _resendHaKey()) return false;
        continue;
      }
      if (m != null && m.time >= t && m.state == ModuleState.crashed) {
        if (!await link.enableModule(m.id)) return false; // kullanıcı menüye yeniden koydu: bir şans daha
        _mark(m.id, b, m.time);
        continue;
      }
      // Çalışan modülün güncellemesi, saat yabancı bir mod için onay beklerken denenmez; saat meşgulse ertelenir. Eski
      // sürüm çalışmaya devam eder, sonraki yazmada ya da bağlantıda yeniden denenir. Saatte hiç olmayan modül ise kurulmadan
      // menüye konamaz: yazma olmaz.
      final update = m != null && m.state == ModuleState.running;
      if (update && _openBusy) continue;
      // yabancı yükleme sürerken (parçalar gidiyor ya da onay bekleniyor) yeni yükleme saatin tek yükleme tamponunu ezerdi
      if (_openBusy) return false;
      if (await _install(id, b) == null) {
        if (update && deferrable(_lastInstallReply)) {
          debugPrint('[BLE91] $id güncellemesi ertelendi (saat meşgul)');
          moduleFault = null;
          continue;
        }
        return false;
      }
      // Yeni kurulan HA'nın anahtarı yok: telefondaki anahtar (kullanıcı Home Assistant'a girmiş olabilir) yeniden yazılır.
      // Olmazsa iş yarıda kalır; sonraki denemede modül yüklü bulunsa da anahtar yine yazılır.
      if (id == 'HA' && haKey != null) {
        _haKeyPending = true;
        if (!await _resendHaKey()) return false;
      }
    }
    return true;
  }

  /// Saatte yüklü modüller okunur ('Y' 'L'; dev18'de bütün sayfalar): menüde olmayan yüklü modül "kapalı", olmayan
  /// "yüklü değil". Durmuş modül (çökmüş ya da bozuk) da yüklüdür: "durdu" görünür, menüdeyse yeri durur.
  Future<bool> readInstalled() async {
    final have = await link.readModules();
    if (have == null) return false;
    _takeModules(have);
    await _readForeignInfo();
    // 'G' liste bilinmeden okunduysa (bağlanırken liste okunamadı) tanınmayan öğeler şimdi saatteki menülerine eşlenir
    final k = _seen;
    if (k != null && watch.unmapped.isNotEmpty) watch.menusFrom(k);
    watch.installedFrom({for (final id in watch.slots.keys) watch.itemOf(id)!, for (final id in watch.foreign.keys) watch.itemOf(id)!});
    notifyListeners();
    return true;
  }

  /// Mod eklemenin ilk adımı (modun sayfasında Yer: Ana / İkinci; durmuş modülde "Yeniden başlat"): modül saate yüklenir,
  /// hiçbir menüye girmez (kapalı; yer kaplamaz; dev18'de çekirdek de kapalı başlatır); menüye ekran ayrıca yazar.
  /// Çekirdek modülü menüden bağımsız tutar ('Y' 'X' gelene kadar),
  /// ayarları yüklendikten sonra gönderilir. Çökmüş modül yeniden yüklenmeden açılır ('Y' 'E'), bozuk olan yeniden
  /// yüklenir. Bitince modül listesi ve menü saatten yeniden okunur. [progress]: yükleme ilerlemesi (0–1), yükleme
  /// gerekirse.
  Future<bool> installMode(String id, {void Function(double)? progress}) async {
    if (!caps.settings || !kModulePref.containsKey(id)) return false;
    moduleFault = null; // önceki yazmanın nedeni bu işin sonucunda görünmesin
    final b = await moduleBundle(id);
    if (b == null) return false;
    final have = await link.readModules();
    if (have == null) return false;
    _takeModules(have);
    final s = slotOf(id);
    final m = s == null ? null : _modules[s];
    final t = b.time & 0x7FFFFFFF;
    // Yarıda kalabilir: her adım yeniden denemede baştan sınanır (yüklüyse yükleme atlanır, eksik adım yine yapılır).
    // uid'siz eski kayıt da yerinde yeniden kurulur: uid kazanır, gizli veri doğrulanmış yuvaya gidebilir
    if (m == null || m.time < t || m.state == ModuleState.broken || _legacy(id)) {
      // yabancı yükleme sürüyor: saatin yükleme tamponu dolu. Yalnız yükleme bekler; çökmüş modülü açmak ve HA
      // anahtarını yeniden yazmak yükleme istemez, onlar sürer
      if (_openBusy) return false;
      if (await _install(id, b, progress: progress) == null) return false;
    } else if (m.state == ModuleState.crashed) {
      if (!await link.enableModule(m.id)) return false;
      _mark(m.id, b, m.time);
    }
    // HA: telefonda anahtar varsa her seferinde yeniden yazılır (yinelemek zararsız). Yarım kalmış ve işareti kaybolmuş
    // bir kurulum da (çalışıyor ama anahtarsız) böylece düzelir.
    if (id == 'HA' && haKey != null) _haKeyPending = true;
    if (id == 'HA' && !await _resendHaKey()) return false;
    if (id == 'HA' && haKeyUnverified) {
      moduleFault = ModuleFault.unverified; // anahtar gönderilmedi: "Olmadı" nedenini söyler
      return false;
    }
    // 2F: saat dilimi kurulumdan hemen sonra (hesap eklemeden önce de kodlar doğru dilimde olsun)
    if (id == '2F') _zoneStale = !await _sendZone();
    await readInstalled(); // yuvalar önce: 'G'deki öğeler gerçek yuvalarla eşlenir
    final k = await link.readSettings();
    if (k != null) {
      _seen = k;
      watch.fromKernel(k);
    }
    watch.add(id, Where.off); // 'Y' 'L' okunamasa da listeye girer
    notifyListeners();
    return true;
  }

  /// HA anahtarı gizlidir: yalnız uid'i doğrulanmış HA yuvasına gider.
  Future<bool> _sendHaKey(String hex) =>
      _toModule('HA', [0x4B, for (var i = 0; i < 32; i += 2) int.parse(hex.substring(i, i + 2), radix: 16)], secret: true); // 'K'

  /// Silinecek yuva belli mi: silme gizli veri taşımaz, tercih yuvasındaki uid'siz kayıt da bu modüldür; iki kopya
  /// belirsizdir. Belirsizse [moduleFault] doğrulanamadı der.
  bool canDelete(String modeId) {
    if (isForeign(modeId)) return watch.foreign.containsKey(modeId);
    if (slotOf(modeId, unique: true) != null) return true;
    if (slotOf(modeId) != null) moduleFault = ModuleFault.unverified;
    return false;
  }

  /// "Modu kaldır": menüden çıktıktan sonra modül ve saatteki verisi (2F anahtarları gibi) silinir. Yuvası belirsizse
  /// (iki kopya) ya da saat silmediyse false: liste saatten yeniden okunur (mod yine görünür), ekran başarı göstermez.
  Future<bool> deleteModule(String modeId) async {
    if (isForeign(modeId)) return _deleteForeignSlot(modeId);
    final slot = slotOf(modeId, unique: true);
    if (slot == null) {
      canDelete(modeId);
      await readInstalled();
      return false;
    }
    final ok = await link.deleteModule(slot);
    if (!ok) {
      await readInstalled();
      return false;
    }
    _modules.remove(slot);
    _syncSlots();
    if (modeId == 'HA') _haKeyPending = false;
    if (modeId == '2F') {
      watch.totp.clear(); // anahtarlar saatle birlikte silindi
      _saveTotp();
    }
    notifyListeners();
    return true;
  }

  // ---------------------------------------------------------------- yabancı modlar (başka yazarın açık modülü)
  /// Güvenilen yazar hafızası (cihaza özel; dışa aktarmaya ve senkrona girmez).
  late final AuthorBook authors = AuthorBook(prefs);

  /// Yabancı modların manifest önbelleği (cihaza özel; dışa aktarmaya ve senkrona girmez; yalnız manifest metni).
  late final ManifestCache manifests = ManifestCache(prefs);

  /// Son içe aktarılan, kurulabilir dosya. Yalnız bellekte (telefonda saklanmaz); kurulunca ya da saat unutulunca düşer.
  OpenModule? _openPending;

  /// Saat yabancı mod için onay bekliyor (bu cihazın başlattığı açık yükleme sürüyor).
  bool _openBusy = false;

  /// Kurulum hedefi: yuva, güncelleme mi, yükleme başlamazsa neden. Son okunan listeden ve 'Y' 'I' kayıtlarından.
  ({int? slot, bool update, OpenFault? fault}) _openTarget(OpenModule m) {
    final info = <int, ModuleInfo>{};
    for (final e in _infoCache.entries) {
      final w = _modules[e.key], i = e.value.info;
      if (i != null && w != null && w.time == e.value.time && w.uid == e.value.uid) info[e.key] = i;
    }
    switch (installSlotOpen(_modules, m, lowSlots: caps.moduleInfo, info: info)) {
      case OpenSlotConflict():
        return (slot: null, update: false, fault: OpenFault.listBroken);
      case OpenSlotOtherAuthor():
        return (slot: null, update: false, fault: OpenFault.slotBusy);
      case OpenSlotFull():
        return (slot: null, update: false, fault: OpenFault.full);
      case OpenSlotAt(:final slot, :final update):
        // M2: aynı dosya (aynı uid, aynı bilet zamanı) zaten bu yuvada: onay ekranı ve yanlış "kuruldu" olmasın
        final w = _modules[slot];
        if (update && w != null && !w.ours && w.uid == m.uid && w.time == m.time) return (slot: slot, update: true, fault: OpenFault.sameVersion);
        // saattekinden eski sürüm: saat "ERR Y OLD" derdi
        if (update && w != null && !w.ours && w.uid == m.uid && w.time > m.time) return (slot: slot, update: true, fault: OpenFault.older);
        return (slot: slot, update: update, fault: null);
    }
  }

  /// Uygulama yabancı mod kurabilir mi: tek kapı [Caps.openImport] (dev18).
  bool get _foreignOk => caps.openImport;

  /// Okunmayan (çok büyük ya da okunamayan) dosya seçildi: önceki geçerli dosya kurulabilir kalmasın.
  void dropOpenPending() => _openPending = null;

  /// Başka yazarın mod dosyası: ayrıştırılır ve saatle aynı sırayla denetlenir, yuva son okunan listeden seçilir, yazar
  /// hafızaya sorulur. Saate bir şey göndermez. Kurulabilir dosya bellekte kalır ([installForeign]).
  Future<ImportPreview> importModule(Uint8List file) async {
    final p = await checkOpenModule(file);
    final m = p.module;
    _openPending = p.result == OpenCheck.ok ? m : null;
    if (m == null) {
      return ImportPreview(label: '', size: file.length, watchFp: '', fullFp: '', author: AuthorStatus.newAuthor, update: false, check: p.result);
    }
    // manifest yalnız denetimden geçen dosyada okunur (OpenModule.manifest başka kararda (null, none))
    final (mf, issue) = m.manifest;
    // ayrılmış yazar adı (BLE91): kurulabilir dosya bellekte kalmaz, yuva seçilmez, saate hiçbir komut gitmez
    final reserved = p.result == OpenCheck.ok && m.reservedName;
    if (reserved) _openPending = null;
    OpenFault? blocked;
    var update = false;
    if (p.result == OpenCheck.ok && !reserved) {
      if (!_foreignOk) {
        blocked = OpenFault.old;
      } else {
        final t = _openTarget(m);
        blocked = t.fault;
        update = t.update;
      }
    }
    // dosya denetimden geçmediyse anahtarı kimin olduğunu kanıtlamaz: tanıdık denmez
    final author = p.result == OpenCheck.ok
        ? authors.status(m.authorKey, m.uid, name: mf?.author, watchTagForUid: watch.foreign[foreignId(m.uid)]?.tag)
        : AuthorStatus.newAuthor;
    return ImportPreview(
      label: m.label,
      size: m.image.length,
      watchFp: watchFingerprint(m.authorHash, watchFingerprintLength(watchVersion)),
      fullFp: fullFingerprint(m.authorKey),
      author: author,
      update: update,
      check: p.result,
      blocked: blocked,
      name: foreignLabel(mf?.nameFor(locale)),
      authorName: mf?.author,
      github: mf?.github,
      version: mf?.version,
      manifest: issue,
      previousName: switch (author) {
        AuthorStatus.nameChanged || AuthorStatus.nameChangedTaken => authors.previousName(m.authorKey),
        AuthorStatus.nameTaken when mf != null => authors.nameOwner(mf.author, except: m.authorKey),
        _ => null,
      },
      reservedName: reserved,
      about: mf?.about,
      names: mf?.name,
      keys: mf?.keys ?? const [],
    );
  }

  /// İçe aktarılan dosyayı kurar: liste yeniden okunur, yuva yeniden seçilir, saat onayı beklenir ([onWaiting]: saat parmak
  /// izini gösteriyor, kullanıcı karşılaştırıp A ya da L'ye basar) ve yüklenir. Sıra saat sürümüne göre
  /// ([KernelLink.approveFirstOk]): dev22'de önce onay, A'dan sonra veri ([onSending], veri gitmeden hemen önce); eskisinde
  /// önce veri, sonra onay ([onSending] çağrılmaz). Onay sırasında öbür yazmalar sürer. Kurulunca yazar hatırlanır, liste ve
  /// menü yeniden okunur, mod [where] menüsünün sonuna konur (bizim modların eklemesi gibi; [Where.off]: menüye konmaz).
  /// Güncellemede mod menüdeki yerinde kalır. [progress]: yükleme ilerlemesi (0–1).
  Future<ForeignResult> installForeign(Where where, {void Function(double)? progress, void Function()? onWaiting, void Function()? onSending}) async {
    final m = _openPending;
    if (m == null || m.reservedName) return const ForeignResult(ForeignStatus.blocked); // ayrılmış ad: hiçbir komut gitmez
    return _installOpen(m, where, ForeignSource.file, progress: progress, onWaiting: onWaiting, onSending: onSending);
  }

  // ---------------------------------------------------------------- paket modları (Faz 7, Görev 7.6)
  /// Uygulamanın izin listesi ([kBundledForeign]; bu fazda boş). Yalnız testte başka liste verilir.
  List<BundledForeign> bundledForeign = kBundledForeign;

  /// Paket dosyasının baytları (varlıktan; okunamazsa null). Yalnız testte değiştirilir.
  Future<Uint8List?> Function(String asset) bundledLoader = _assetBytes;

  static Future<Uint8List?> _assetBytes(String asset) async {
    try {
      final d = await rootBundle.load(asset);
      return d.buffer.asUint8List(d.offsetInBytes, d.lengthInBytes);
    } catch (_) {
      return null;
    }
  }

  /// Paket dosyalarını okur ve denetler ([checkBundled]); geçenler Modlar listesine girer ([WatchSettings.bundled]). Geçmeyen
  /// listeye girmez (yalnız günlüğe yazılır). Liste boşsa hiçbir şey okunmaz. Saate bir şey göndermez.
  /// Kurucuda beklenmeden çağrılır (Görev 7.6 M4): aynı anda tek okuma sürer (ikinci çağrı aynı işi bekler), bir dosyanın
  /// okunamaması ya da denetimin hata atması öbürlerini durdurmaz (o dosya bu okumada listeye girmez); çağıran hata görmez.
  /// Liste her okumada baştan kurulur: yalnız bu okumada geçen dosyalar kalır (hiçbiri geçmezse liste boşalır). Bu yüzden
  /// ikinci bir okumada geçici bir okuma hatası o paket modunu listeden düşürür; bugün tek çağrı var (kurucu). Listenin
  /// bir önceki halinde kaldığı tek durum, döngü dışındaki beklenmedik hata (dış catch).
  Future<void> loadBundled() => _bundledLoad ??= _loadBundled().whenComplete(() => _bundledLoad = null);
  Future<void>? _bundledLoad;

  Future<void> _loadBundled() async {
    if (bundledForeign.isEmpty && watch.bundled.isEmpty) return;
    try {
      final found = <String, BundledMod>{};
      for (final b in bundledForeign) {
        try {
          final bytes = await bundledLoader(b.asset);
          if (bytes == null) {
            debugPrint('[BLE91] paket modu okunamadı: ${b.file}');
            continue;
          }
          final c = await checkBundled(b, bytes);
          if (!c.ok) {
            debugPrint('[BLE91] paket modu izin listesiyle tutmuyor: ${b.file} (${c.issue?.name})');
            continue;
          }
          found[foreignId(b.uid)] = BundledMod(b, c.module!);
        } catch (e) {
          debugPrint('[BLE91] paket modu okunurken hata: ${b.file} ($e)');
        }
      }
      watch.bundled
        ..clear()
        ..addAll(found);
      _syncSlots();
      notifyListeners();
    } catch (e) {
      debugPrint('[BLE91] paket modları okunamadı: $e');
    }
  }

  /// Paket modunun kurulum sayfaları için önizleme (denetim sayfası yok; parmak izi izin listesinde sabit): saatte görülecek
  /// parmak izi, boy, manifest alanları. Saatte aynı kimlikli mod varsa güncelleme (mod menüdeki yerinde kalır). Paket
  /// yoksa null.
  ImportPreview? bundledPreview(String id) {
    final b = watch.bundled[id];
    if (b == null) return null;
    final m = b.module, mf = b.manifest;
    return ImportPreview(
      label: m.label,
      size: m.image.length,
      watchFp: watchFingerprint(m.authorHash, watchFingerprintLength(watchVersion)),
      fullFp: fullFingerprint(m.authorKey),
      author: authors.status(m.authorKey, m.uid, name: mf.author, watchTagForUid: watch.foreign[id]?.tag),
      update: watch.foreign.containsKey(id),
      check: OpenCheck.ok,
      name: foreignLabel(mf.nameFor(locale)),
      authorName: mf.author,
      github: mf.github,
      version: mf.version,
      manifest: ManifestIssue.ok,
      about: mf.about,
      names: mf.name,
      keys: mf.keys,
    );
  }

  /// Paket modunu kurar: varlıktan okunur, denetlenir ([checkBundled]: checkOpenModule ok, yazar parmak izi ve görüntü özeti
  /// listedekiyle aynı, manifest geçerli; değilse saate hiçbir komut gitmez, [ForeignResult.bundled] nedeni söyler), sonra
  /// [installForeign] yolu: denetim sayfası yok (parmak izi listede sabit), ama saatte parmak izi + kısa A onayı aynen
  /// ([onWaiting], dev22'de [onSending] da). İçe aktarılmış bekleyen dosyaya dokunmaz. Kaynak "BLE91 güncellemesi" olarak
  /// önbelleğe yazılır.
  Future<ForeignResult> installBundled(
    BundledForeign b,
    Where where, {
    void Function(double)? progress,
    void Function()? onWaiting,
    void Function()? onSending,
  }) async {
    if (!bundledForeign.contains(b)) return const ForeignResult(ForeignStatus.blocked, bundled: BundledIssue.notListed);
    final bytes = await bundledLoader(b.asset);
    if (bytes == null) return const ForeignResult(ForeignStatus.blocked, bundled: BundledIssue.missing);
    final c = await checkBundled(b, bytes);
    if (!c.ok) return ForeignResult(ForeignStatus.blocked, bundled: c.issue);
    final m = c.module!;
    if (m.reservedName) return const ForeignResult(ForeignStatus.blocked, bundled: BundledIssue.manifest); // checkBundled zaten reddeder
    return _installOpen(m, where, ForeignSource.bundled, progress: progress, onWaiting: onWaiting, onSending: onSending);
  }

  /// Açık modül kurulumu (dosyadan ya da paketten): liste yeniden okunur, yuva yeniden seçilir, yüklenir, saat onayı
  /// beklenir. Kurulum doğrulanınca yazar ve manifest ([source] ile) hatırlanır.
  Future<ForeignResult> _installOpen(
    OpenModule m,
    Where where,
    ForeignSource source, {
    void Function(double)? progress,
    void Function()? onWaiting,
    void Function()? onSending,
  }) async {
    if (!_foreignOk) return const ForeignResult(ForeignStatus.blocked, fault: OpenFault.old);
    if (_openBusy || _ownInstalls > 0) return const ForeignResult(ForeignStatus.busy, fault: OpenFault.busyWaiting);
    _openBusy = true; // liste okunurken ikinci bir çağrı da geçmesin
    (OpenInstall, String?) res;
    try {
      final have = await link.readModules();
      if (have == null) return const ForeignResult(ForeignStatus.lost);
      if (!link.modulesPaged) return const ForeignResult(ForeignStatus.blocked, fault: OpenFault.old);
      _takeModules(have);
      await _readForeignInfo();
      final t = _openTarget(m);
      final slot = t.slot;
      if (t.fault != null || slot == null) return ForeignResult(ForeignStatus.blocked, fault: t.fault);
      res = await link.installOpenModule(
        m,
        slot: slot,
        progress: progress == null ? null : (done, total) => progress(total <= 0 ? 0 : done / total),
        onWaiting: onWaiting,
        onSending: onSending,
      );
    } finally {
      _openBusy = false;
    }
    final (r, reply) = res;
    switch (r) {
      case OpenInstall.installed:
        break;
      case OpenInstall.cancelled:
        return const ForeignResult(ForeignStatus.cancelled);
      case OpenInstall.busy:
        final b = parseOpenBusy(reply);
        return ForeignResult(ForeignStatus.busy, fault: b?.fault ?? OpenFault.busy, busySeconds: b?.seconds);
      case OpenInstall.lost:
        return const ForeignResult(ForeignStatus.lost);
      case OpenInstall.refused:
        return ForeignResult(ForeignStatus.refused, fault: openReplyFault(reply ?? ''));
    }
    // saat kurulumu doğruladı (liste yeni modu yabancı ve biletin zamanıyla gösterdi): ancak şimdi hatırlanır
    final (mf, _) = m.manifest;
    await authors.remember(m.authorKey, m.uid, name: mf?.author, github: mf?.github);
    _sessionLabels[m.uid] = m.label;
    final tag = Uint8List.fromList(m.tag);
    if (mf != null) {
      _sessionManifests[m.uid] = (time: m.time, tag: tag, manifest: mf);
      // başlığın ham kimliği: önbellekten okurken manifestle yeniden karşılaştırılır
      await manifests.put(m.uid, tag, m.time, mf.json, source, label: String.fromCharCodes(m.image.sublist(36, 38)), slot: m.image[4], flags: m.image[6]);
    } else {
      _sessionManifests.remove(m.uid);
      await manifests.drop(m.uid, tag); // manifestsiz yeni sürüm: eski girdi artık bu modun değil
    }
    if (identical(_openPending, m)) _openPending = null; // paket kurulumu bekleyen içe aktarmaya dokunmaz
    final id = foreignId(m.uid);
    await readInstalled();
    final k = await link.readSettings();
    if (k != null) {
      _seen = k;
      watch.fromKernel(k);
    }
    final f = watch.foreign[id], mode = watch.byId(id);
    notifyListeners();
    if (f == null || mode == null) return ForeignResult(ForeignStatus.unplaced, id: id);
    if (where != Where.off && mode.where == Where.off) {
      if (!watch.hasRoom(where) || !await changeWatch(() => watch.place(mode, where))) {
        return ForeignResult(ForeignStatus.unplaced, id: id, stopped: f.stopped);
      }
    }
    return ForeignResult(ForeignStatus.installed, id: id, stopped: f.stopped);
  }

  /// Yabancı modu saatten kaldırır: menüdeyse önce menüden çıkar (yazılır), sonra 'Y' 'X'. Saatte zaten yoksa true.
  Future<bool> deleteForeign(String id) async {
    if (!isForeign(id)) return false;
    final m = watch.byId(id);
    if (m != null && (m.where == Where.main || m.where == Where.second) && !await changeWatch(() => watch.remove(m))) return false;
    return deleteModule(id);
  }

  /// Yabancı modun yuvasını siler. Liste önce yeniden okunur: yuvada artık başka bir mod varsa ona dokunulmaz.
  Future<bool> _deleteForeignSlot(String id) async {
    final have = await link.readModules();
    if (have == null) return false;
    _takeModules(have);
    final f = watch.foreign[id];
    final uid = int.parse(id.substring(2), radix: 16);
    if (f == null) {
      await _forgetManifest(uid, null);
      notifyListeners();
      return true; // saatte yok: silinecek bir şey kalmadı
    }
    if (!await link.deleteModule(f.slot)) {
      await readInstalled();
      return false;
    }
    await _forgetManifest(uid, f.tag);
    _dropDraft(id);
    _modules.remove(f.slot);
    _infoCache.remove(f.slot);
    _syncSlots();
    notifyListeners();
    return true;
  }

  /// Mod saatten kaldırıldı: önbellek girdisi ve oturumdaki manifest düşer. [tag] bilinmiyorsa (dev19) o uid'in hepsi.
  Future<void> _forgetManifest(int uid, Uint8List? tag) async {
    _sessionManifests.remove(uid);
    await manifests.drop(uid, tag);
  }

  // ---------------------------------------------------------------- yabancı modun ayarları (dev21)
  /// Ayar sayfası açıkken değişiklikler bu kadar durulunca tek 'Y' 'S' ile yazılır (sayfadan çıkınca hemen).
  @visibleForTesting
  Duration foreignSettleDelay = const Duration(seconds: 2);

  /// "ERR YS BUSY"dan sonra bir kez daha denemeden önce beklenen süre (çekirdekte ayar kovası 10 dakikada bir hak verir).
  /// Bu süreden önce bağlantı yeniden kurulursa deneme bağlanınca yapılır.
  @visibleForTesting
  Duration foreignRetryDelay = const Duration(minutes: 10);

  /// Ayar sayfası açılmış yabancı modların taslağı: id -> saatteki son değerler + bekleyen değişiklikler. Yalnız bellekte.
  final Map<String, _ForeignDraft> _drafts = {};

  void _dropDraft(String id) => _drafts.remove(id)?.cancel();

  /// Her modun son 'Y' 'S' denemesinin sonucu (ayar sayfasının üstteki paragrafı için: busy, full). Yalnız bellekte.
  final Map<String, SettingsWrite> _foreignLast = {};

  /// Bu modun ayarlarının son yazma sonucu; bu oturumda yazılmadıysa ya da sayfa yeniden açıldıysa null (busy'de
  /// değişiklik hâlâ beklediği için sayfa yeniden açılınca da kalır).
  SettingsWrite? foreignLastWrite(String id) => _foreignLast[id];

  /// Yabancı modun ayarları ('Y' 'G', sayfa açılınca bir kez): alan id -> değer (bool alan bool, int ve choice tam sayı;
  /// anahtar yoksa ya da bozuksa varsayılanlar). Bekleyen (henüz yazılmamış) değişiklikler üstüne konur. dev21'den eski
  /// saat, bağlantı yok, mod saatte değil, manifesti, ayar şeması ya da yazar etiketi bilinmiyorsa ya da okunamazsa null
  /// (dev21'den eskide hiçbir komut gönderilmez).
  Future<Map<int, Object>?> readForeignSettings(String id) async {
    if (_foreignLast[id] != SettingsWrite.busy) _foreignLast.remove(id); // sayfa yeniden açıldı: eski sonuç gösterilmez
    if (!caps.modSettings || !link.isReady || !isForeign(id)) return null;
    final f = watch.foreign[id];
    final mf = f?.manifest, schema = mf?.settings, tag = f?.tag;
    if (f == null || mf == null || schema == null || schema.isEmpty || tag == null) return null;
    final bytes = await link.readModSettings(f.slot);
    if (bytes == null) return null;
    final values = decodeSettings(schema, bytes);
    final old = _drafts[id];
    if (old != null && old.same(f.slot, f.uid, tag, f.time)) {
      old.values = values;
    } else {
      old?.cancel();
      _drafts[id] = _ForeignDraft(slot: f.slot, uid: f.uid, tag: Uint8List.fromList(tag), time: f.time, manifest: mf, values: values);
    }
    return foreignSettingValues(id);
  }

  /// Sayfanın göstereceği değerler: saatteki son değerler + bekleyen değişiklikler. Sayfa okunmadıysa null.
  Map<int, Object>? foreignSettingValues(String id) {
    final d = _drafts[id];
    return d == null ? null : {...d.values, ...d.pending};
  }

  /// Bir alanı değiştirir: değişiklik birikir, [foreignSettleDelay] durulunca tek 'Y' 'S' ([flushForeignSettings]).
  /// Sayfa okunmadıysa ([readForeignSettings]), alan şemada yoksa ya da değer alanın türünde değilse yok sayılır; int ve
  /// choice sınıra çekilir.
  void setForeignSetting(String id, int field, Object value) {
    final d = _drafts[id];
    final s = d?.manifest.settings!.where((e) => e.id == field).firstOrNull;
    if (d == null || s == null || !settingValueOk(s, value)) return;
    d.pending[field] = clampSetting(s, value);
    d.settle?.cancel();
    d.settle = Timer(foreignSettleDelay, () => unawaited(flushForeignSettings(id)));
    notifyListeners();
  }

  /// Bekleyen değişiklikleri hemen yazar (sayfadan çıkınca da çağrılır). Değişiklik yoksa same, hiçbir şey gönderilmez.
  /// Göndermeden önce saatteki mod yeniden okunur ('Y' 'L', 'Y' 'I'): yuvadaki modun uid'i, yazar etiketi ve bilet zamanı
  /// sayfanın okuduğu modunkiyle, başlıktaki etiket ve bayrak manifestinkiyle tutmazsa (mod silinip yerine başkası kuruldu,
  /// başka sürüm, başka yuva) hiçbir şey gönderilmez, taslak düşer (refused). Kimlik tutunca saatteki değerler de hemen
  /// yeniden okunur ('Y' 'G') ve yük bunların üstüne yalnız bekleyen alanlar konarak kurulur: başka cihazın (Mac, telefon)
  /// arada yazdığı alan ezilmez. Yük yalnız [encodeSettings]'in şemadan ürettiği baytlardır.
  /// Sonuçlar: ok/same: değerler saatte. busy: değişiklik kalır, bir kez daha denenir ([foreignRetryDelay] dolunca ya da
  /// sonraki bağlantıda, hangisi önce). lost (bağlantı yok ya da koptu, ya da saat 'Y' 'L', 'Y' 'I', 'Y' 'G', 'Y' 'S'den
  /// birine cevap vermedi): hiçbir değişiklik düşmez, bir kez daha denenir (bağlantı sürüyorsa [foreignSettleDelay] sonra,
  /// yoksa sonraki bağlantıda). Bağlantı yokken tetiklenen ya da yarıda kopan yeniden deneme hakkı harcamaz: sonraki
  /// bağlantıda yine denenir. full/refused: gönderilen değişiklik düşer, sayfa saatteki değere döner; kendiliğinden
  /// denenmez.
  Future<SettingsWrite> flushForeignSettings(String id) => _flushForeign(id, auto: false);

  Future<SettingsWrite> _flushForeign(String id, {required bool auto}) async {
    final d = _drafts[id];
    if (d == null) return SettingsWrite.same;
    d.settle?.cancel();
    if (auto) {
      d.retry?.cancel();
      if (!d.retryLeft) return SettingsWrite.same;
      if (!link.isReady) return SettingsWrite.lost; // bağlantı yok: hak harcanmaz, sonraki bağlantıda denenir
      d.retryLeft = false;
    }
    while (d.running != null) {
      await d.running;
      if (!identical(_drafts[id], d)) return SettingsWrite.refused;
    }
    if (d.pending.isEmpty) return SettingsWrite.same;
    final run = Completer<void>();
    d.running = run.future;
    try {
      final r = await _writeForeign(id, d);
      _foreignLast[id] = r;
      if (r == SettingsWrite.busy || r == SettingsWrite.lost) {
        if (!auto) {
          d.retryLeft = true;
          d.retry?.cancel();
          if (r == SettingsWrite.busy) {
            d.retry = Timer(foreignRetryDelay, () => unawaited(_flushForeign(id, auto: true)));
          } else if (link.isReady) {
            d.retry = Timer(foreignSettleDelay, () => unawaited(_flushForeign(id, auto: true))); // cevapsız ama bağlı
          }
        } else if (r == SettingsWrite.lost && !link.isReady) {
          d.retryLeft = true; // yeniden deneme yarıda koptu: sayılmaz, sonraki bağlantıda bir kez daha
        }
      } else {
        d.retryLeft = false;
        d.retry?.cancel();
      }
      notifyListeners();
      return r;
    } finally {
      d.running = null;
      run.complete();
    }
  }

  Future<SettingsWrite> _writeForeign(String id, _ForeignDraft d) async {
    if (!caps.modSettings) {
      _dropDraft(id);
      return SettingsWrite.refused;
    }
    if (!link.isReady) return SettingsWrite.lost;
    final have = await link.readModules();
    if (have == null) return SettingsWrite.lost; // geçici okuma hatası: bekleyen düşmez
    final w = have[d.slot];
    final info = w == null || w.ours ? null : await link.readModuleInfo(d.slot);
    if (w != null && !w.ours && info == null) return SettingsWrite.lost; // cevapsız 'Y' 'I' kimlik tutmadı sayılmaz
    final mf = d.manifest, raw = info?.nameBytes, tag = info?.tag;
    final same =
        w != null &&
        !w.ours &&
        w.uid == d.uid &&
        w.time == d.time &&
        info != null &&
        !info.ours &&
        tag != null &&
        _sameBytes(tag, d.tag) &&
        raw != null &&
        raw.length >= 2 &&
        mf.uid == d.uid &&
        mf.label == String.fromCharCodes(raw.sublist(0, 2)) &&
        mf.flags == info.flags;
    if (!same) {
      _dropDraft(id); // saatteki mod sayfanın modu değil: hiçbir şey gönderilmez
      return SettingsWrite.refused;
    }
    final schema = mf.settings!;
    // saattekini hemen yeniden oku: başka cihazın arada yazdığı alan ezilmesin; okunamazsa yazılmaz, bekleyen kalır
    final now = await link.readModSettings(d.slot);
    if (now == null) return SettingsWrite.lost;
    d.values = decodeSettings(schema, now);
    final sent = Map<int, Object>.of(d.pending);
    final bytes = encodeSettings(schema, {...d.values, ...sent});
    final r = await link.writeModSettings(d.slot, bytes);
    switch (r) {
      case SettingsWrite.ok:
      case SettingsWrite.same:
        d.values = decodeSettings(schema, bytes);
        for (final e in sent.entries) {
          if (d.pending[e.key] == e.value) d.pending.remove(e.key); // yazma sürerken gelen yeni değer kalır
        }
      case SettingsWrite.full:
      case SettingsWrite.refused:
        for (final e in sent.entries) {
          if (d.pending[e.key] == e.value) d.pending.remove(e.key);
        }
      case SettingsWrite.busy:
      case SettingsWrite.lost:
        break;
    }
    return r;
  }

  /// Bağlanınca: BUSY ya da kopma yüzünden yazılamamış ayarlar bir kez daha denenir.
  Future<void> _retryForeignSettings() async {
    for (final e in _drafts.entries.toList()) {
      if (e.value.retryLeft && e.value.pending.isNotEmpty) await _flushForeign(e.key, auto: true);
    }
  }

  // ---------------------------------------------------------------- ikinci menü (modüller)
  // Modül verisi 'J' komutuyla modüle gider (modules/*/…c başındaki komut listesi). Eski çekirdek "ERR ?" der:
  // yazma false döner, ekran hata gösterir.

  /// 2F: hesabı saate yazar. [secret] (base32'den çözülmüş anahtar) yalnız saate gider, telefonda saklanmaz.
  /// [label] saatteki ad (en çok 6 izinli karakter), [name] telefondaki uzun ad.
  /// Saat 'N' ile yeni adı bildirmezse yazılmamış sayılır (eski 2F modülü 'S'yi tanımaz ama 'OK J' döner).
  /// [fromLink]: [name] otpauth bağlantısından geldi (verilmezse ad saatteki adtan farklıysa evet).
  Future<bool> addTotp(String label, String name, Uint8List secret, {bool? fromLink}) async {
    final six = cleanTotpName(label);
    if (six == null || watch.totp.length >= kTotpMax || secret.length < 10 || secret.length > 32) return false;
    if (!await writeSettings()) return false; // 2F modülü saatte yoksa burada yüklenir
    if (!await _sendZone()) return false; // cevabındaki 'N' telefondaki listeyi saatinkine eşitler
    final at = watch.totp.length;
    if (at >= kTotpMax) return false;
    final (_, ok) = await _totpCommand(
      [0x53, at, ...totpNameBytes(six), ...secret], // 'S' sıra ad[6] anahtar
      (names) => at < names.length && names[at] == six,
      at: at,
      put: TotpAccount(six, name, DateTime.now(), fromLink: fromLink),
    );
    return ok;
  }

  /// 2F: yalnız saatteki adı değiştirir; anahtar saatte kalır, istenmez. Telefondaki uzun ad saatteki adla aynıysa
  /// (hesap telefonda adsız kurulmuştu) o da yeni adı alır.
  Future<bool> renameTotp(TotpAccount a, String label) async {
    final six = cleanTotpName(label);
    final i = watch.totp.indexOf(a);
    if (six == null || i < 0) return false;
    final name = a.fromLink ? a.name : six;
    final (_, ok) = await _totpCommand(
      [0x52, i, ...totpNameBytes(six)], // 'R' sıra ad[6]
      (names) => i < names.length && names[i] == six,
      at: i,
      put: TotpAccount(six, name, a.added, fromLink: a.fromLink),
      was: a,
    );
    return ok;
  }

  Future<bool> deleteTotp(TotpAccount a) async {
    final i = watch.totp.indexOf(a);
    if (i < 0) return false;
    final n = watch.totp.length;
    // 'D' sıra: saat sonrakileri öne kaydırır. 'N' beklenmez (eski modül de silebilir); geldiyse liste onunla eşitlenir.
    final (sent, seen) = await _totpCommand([0x44, i], (names) => names.length == n - 1, wait: Duration.zero, was: a);
    if (!sent) return false;
    if (!seen && watch.totp.remove(a)) {
      _saveTotp();
      notifyListeners();
    }
    return true;
  }

  /// 'S' ya da 'R'den sonra saatin 'N' cevabı en çok bu kadar beklenir (testler kısaltır).
  Duration totpWait = const Duration(seconds: 2);

  /// Bir 2F komutu 'N' bekliyorken gelen ad listesi buraya gider; listeyi komutun sahibi eşitler.
  void Function(List<String> names)? _totpListener;

  void _onTotpNames(List<String> names) {
    final w = _totpListener;
    if (w != null) return w(names);
    _syncTotp(names);
  }

  /// Komutu 2F'ye gönderir ve [good] diyen 'N' listesini [wait] kadar bekler (önceki komutun geç gelen cevabı
  /// atlanır). Dönen: (saat komutu aldı, istenen 'N' geldi). Gelen son liste telefondakine eşitlenir; istenen geldiyse
  /// [at] yerine [put] konur, [was] eşleştirmeye katılmaz (adı değişen hesabın eski adı başka hesaba gitmesin).
  Future<(bool, bool)> _totpCommand(List<int> cmd, bool Function(List<String> names) good, {Duration? wait, int? at, TotpAccount? put, TotpAccount? was}) {
    // Aynı anda gelen 2F komutları sırayla çalışır: tek bir 'N' dinleyicisi var, biri ötekinin cevabını bozmasın.
    final run = (_totpTail ?? Future<void>.value()).then((_) => _totpCommandNow(cmd, good, wait: wait, at: at, put: put, was: was));
    _totpTail = run.then<void>((_) {}, onError: (_) {});
    return run;
  }

  Future<void>? _totpTail;

  Future<(bool, bool)> _totpCommandNow(
    List<int> cmd,
    bool Function(List<String> names) good, {
    Duration? wait,
    int? at,
    TotpAccount? put,
    TotpAccount? was,
  }) async {
    List<String>? last;
    final hit = Completer<void>();
    _totpListener = (names) {
      last = names;
      if (!hit.isCompleted && good(names)) hit.complete();
    };
    var sent = false;
    try {
      sent = await _toModule('2F', cmd, secret: true); // 'S' anahtar taşır: yalnız doğrulanmış 2F yuvasına
      final w = wait ?? totpWait;
      if (sent && !hit.isCompleted && w > Duration.zero) await hit.future.timeout(w, onTimeout: () {});
    } finally {
      _totpListener = null;
    }
    final ok = sent && hit.isCompleted;
    final names = last;
    if (names != null) _syncTotp(names, at: ok ? at : null, put: put, was: ok ? was : null);
    return (sent, ok);
  }

  /// Saatin bildirdiği adlar geçerlidir. Aynı adlı hesap telefonda varsa uzun adı ve tarihi korunur, yoksa ad = saatteki
  /// ad. Karşılaştırmada iki taraf da sağdan kırpılır (eski hesaplar saatte "GH    ", telefonda "GH").
  void _syncTotp(List<String> names, {int? at, TotpAccount? put, TotpAccount? was}) {
    final left = [...watch.totp];
    if (was != null) left.remove(was);
    final next = <TotpAccount>[];
    for (final (i, s) in names.indexed) {
      if (i == at && put != null) {
        next.add(put);
        continue;
      }
      final j = left.indexWhere((a) => a.label.trimRight() == s);
      next.add(j >= 0 ? left.removeAt(j) : TotpAccount(s, s, DateTime.now(), fromLink: false));
    }
    var same = next.length == watch.totp.length;
    for (var i = 0; same && i < next.length; i++) {
      same = identical(next[i], watch.totp[i]);
    }
    if (same) return;
    watch.totp
      ..clear()
      ..addAll(next);
    _saveTotp();
    notifyListeners();
  }

  /// Hesap adları telefonda kalır (anahtar değil: o yalnız saatte). Saat her bağlanışta adları bildirir ('N').
  void _saveTotp() => prefs.setString(
    'totp',
    jsonEncode([
      for (final a in watch.totp) [a.label, a.name, a.added.millisecondsSinceEpoch, a.fromLink],
    ]),
  );

  @visibleForTesting
  void loadTotpForTest() => _loadTotp();

  void _loadTotp() {
    try {
      final v = jsonDecode(prefs.getString('totp') ?? '[]') as List;
      watch.totp
        ..clear()
        ..addAll([
          for (final e in v)
            TotpAccount(
              e[0] as String,
              e[1] as String,
              DateTime.fromMillisecondsSinceEpoch(e[2] as int),
              fromLink: e.length > 3 ? e[3] as bool : null, // eski kayıt: ad ≠ saatteki ad ise bağlantıdan
            ),
        ]);
    } catch (_) {
      watch.totp.clear();
    }
  }

  /// Ht: dört tuş sırasıyla A, A uzun, L, L uzun.
  List<HttpButton> get httpButtons => [
    for (var i = 0; i < 4; i++)
      switch (prefs.getString('ht$i')) {
        final String j => HttpButton.fromJson(jsonDecode(j) as Map<String, dynamic>),
        _ => const HttpButton(),
      },
  ];

  void setHttpButton(int i, HttpButton b) {
    b.empty ? prefs.remove('ht$i') : prefs.setString('ht$i', jsonEncode(b.toJson()));
    notifyListeners();
  }

  /// Ht: saatten gelen tuş ('K': 1 A, 2 L, 3 A uzun, 4 L uzun) bağlı adrese istek yapar; sonuç ('R' + en çok
  /// 6 karakter) saate döner. Uygulama açıkken çalışır.
  Future<void> _runHttp(int key) async {
    const order = {1: 0, 3: 1, 2: 2, 4: 3}; // httpButtons sırası: A, A uzun, L, L uzun
    final i = order[key];
    if (i == null) return;
    final b = httpButtons[i];
    final text = b.empty ? '----' : await httpResult(b);
    final back = await _toModule('Ht', [0x52, ...latin1.encode(text)]);
    if (!kDebugMode) debugPrint('[BLE91] http tuş $key: $text, saate ${back ? 'gitti' : 'gitmedi'}'); // adres yazılmaz
  }

  /// İsteği yapar; saatte görünecek yazı: durum kodu ya da yanıtın ilk 6 karakteri. Hata "Err".
  static Future<String> httpResult(HttpButton b, {HttpClient? client}) async {
    final c = client ?? HttpClient();
    c.connectionTimeout = const Duration(seconds: 8);
    try {
      final req = await (b.post ? c.postUrl(Uri.parse(b.url)) : c.getUrl(Uri.parse(b.url))).timeout(const Duration(seconds: 8));
      final res = await req.close().timeout(const Duration(seconds: 10));
      if (!b.reply) {
        await res.drain<void>();
        return '${res.statusCode}';
      }
      // Yalnız ilk 4 KB okunur (saat 6 karakter gösterir); bozuk UTF-8 hata değil.
      final head = <int>[];
      await for (final part in res.timeout(const Duration(seconds: 10))) {
        head.addAll(part.take(4096 - head.length));
        if (head.length >= 4096) break;
      }
      return watchText(utf8.decode(head, allowMalformed: true));
    } catch (_) {
      return 'Err';
    } finally {
      if (client == null) c.close(force: true);
    }
  }

  /// Yanıtın saatte gösterilebilecek ilk 6 karakteri: boşluklar teke iner, ASCII dışı atılır.
  static String watchText(String body) {
    final t = body.replaceAll(RegExp(r'\s+'), ' ').trim().replaceAll(RegExp(r'[^\x20-\x7E]'), '');
    return t.isEmpty ? '----' : (t.length > 6 ? t.substring(0, 6) : t);
  }

  /// HA: BTHome anahtarı (16 bayt). Telefon da saklar, kullanıcı Home Assistant'a yeniden girebilsin diye.
  String? get haKey => prefs.getString('haKey');

  /// Yeni anahtar üretir ve saate yazar; eski anahtar o anda geçersiz olur.
  Future<bool> makeHaKey() async {
    final r = Random.secure();
    final key = [for (var i = 0; i < 16; i++) r.nextInt(256).toRadixString(16).padLeft(2, '0')].join();
    if (!await writeSettings()) return false; // HA modülü saatte yoksa burada yüklenir
    if (!await _sendHaKey(key)) return false;
    prefs.setString('haKey', key);
    _haKeyPending = false;
    notifyListeners();
    return true;
  }

  /// PL: saat telefonu çaldırıyor (saatte PL yüzünde A). Çekirdek bu olayı 0.2 ile gönderir.
  bool ringing = false;
  Timer? _ringT;

  static const _ring = MethodChannel('ble91/ring');

  /// Telefon en çok bu kadar çalar, sonra kendisi susar ve saate söyler: kimse susturmazsa (uygulama ekranda
  /// değil, saat bağlantıyı kaybetti) çalma takılı kalıp sonraki "bul" istekleri yutulmasın.
  static const kRingMax = Duration(seconds: 60);
  Timer? _ringEnd;

  void startRing() {
    final was = ringing;
    ringing = true;
    _ringEnd?.cancel();
    _ringEnd = Timer(kRingMax, stopRing);
    if (!kDebugMode) debugPrint('[BLE91] telefonu bul: çal');
    if (!was) notifyListeners();
    if (Platform.isAndroid) {
      // Android: alarm sesi ve tekrarlayan titreşim yerel kodda (Ringer.kt); SystemSound.alert orada sessiz.
      // Zaten çalıyorsa yeniden başlatılır: yeni istek hiçbir zaman yok sayılmaz.
      unawaited(_ring.invokeMethod<bool>('start').catchError((_) => false));
      return;
    }
    if (was) return; // iOS: bip zamanlayıcısı zaten çalışıyor
    void beep() {
      SystemSound.play(SystemSoundType.alert);
      HapticFeedback.vibrate();
    }

    beep();
    _ringT = Timer.periodic(const Duration(milliseconds: 1500), (_) => beep());
  }

  /// Telefonda susturulduysa saate de söylenir: PL yüzündeki "rInG" kalkar.
  void stopRing({bool fromWatch = false}) {
    _ringT?.cancel();
    _ringT = null;
    _ringEnd?.cancel();
    _ringEnd = null;
    if (Platform.isAndroid) unawaited(_ring.invokeMethod<void>('stop').catchError((_) {}));
    final was = ringing;
    ringing = false;
    notifyListeners();
    if (was && !fromWatch) unawaited(_toModule('PL', [0x53]));
  }

  // ---------------------------------------------------------------- Mac kilidi
  /// Saatte PL yüzünde A: Mac kilitlenir, saatteki "rInG" hemen kalkar ('S').
  Future<void> _lockFromWatch() async {
    final ok = await MacLock.lock();
    MacLock.log('saatten Mac kilidi: ${ok ? 'kilitlendi' : 'olmadı'}');
    await _toModule('PL', [0x53]);
  }

  late final AwayGuard _guard = AwayGuard(lock: MacLock.lock, log: MacLock.log);

  Timer? _awayT;

  /// Uzaklaşınca kilit: yalnız Mac'te ve açıksa, bağlantı koptuğu an ([AwayGuard]). Zamanlayıcı yalnız olmayan
  /// kilidi yeniden denemek için çalışır.
  void _syncAway() {
    if (!MacLock.supported) return;
    unawaited(MacLock.keepAwake(macLockAway || macLockFind));
    link.onDropped = macLockAway ? _awayDropped : null;
    if (!macLockAway) _guard.cancel();
    if (!_guard.waiting) {
      _awayT?.cancel();
      _awayT = null;
      return;
    }
    _awayT ??= Timer.periodic(const Duration(seconds: 1), (_) => unawaited(_guard.tick().whenComplete(_syncAway)));
  }

  /// Bağlantı istenmeden koptu. Güncelleme sırasında (autoReconnect kapalı) saat bilerek kapanır: kilitlenmez.
  void _awayDropped() {
    if (!link.autoReconnect) return;
    unawaited(_guard.dropped().whenComplete(_syncAway));
  }

  // ---------------------------------------------------------------- yazılım
  /// Telefonda saatteki sürümden yeni bir yazılım var mı.
  /// Telefonda saklı en yeni saat yazılımının sürümü (uygulamayla gelen ya da dosyadan seçilen).
  String? storedName;

  Future<void> checkPending() async {
    await _importBundled();
    final st = link.status;
    final newest = await store.newest();
    storedName = newest == null ? null : imageVersion(newest.image);
    pending = newest != null && st != null && newest.time > st.buildTime ? newest : null;
    notifyListeners();
  }

  // ---------------------------------------------------------------- uygulamanın yeni sürümü (app_update.dart)
  /// Testler sahte sunucu verir.
  AppUpdater updates = AppUpdater();

  /// Yeni sürüm bu cihazda nasıl kurulur. Testler değiştirir.
  AppInstallWay installWay = !kIsWeb && Platform.isAndroid
      ? AppInstallWay.install
      : (!kIsWeb && Platform.isMacOS ? AppInstallWay.page : AppInstallWay.computer);

  AppRelease? _release;

  /// Kurulu uygulamadan yeni bir yayın; yoksa null. Mac'te yalnız yayında Mac sürümü varsa.
  AppRelease? get appRelease => installWay == AppInstallWay.page && _release?.mac != true ? null : _release;

  /// Son bulunan yayın açılışta ağa çıkmadan gösterilir; imzası yeniden doğrulanır.
  Future<void> _loadAppRelease() async {
    final raw = prefs.getString('appRelease');
    if (raw == null) return;
    try {
      final r = await AppRelease.parse(raw, publicKey: updates.publicKey);
      if (_release != null) return; // bu arada sunucudan okundu
      if (r.newerThan(kAppVersion)) {
        _release = r;
        notifyListeners();
      } else {
        unawaited(prefs.remove('appRelease')); // kuruldu
      }
    } catch (_) {
      unawaited(prefs.remove('appRelease'));
    }
  }

  /// GitHub'daki son yayına bakar. Bilgi alınamadıysa false (önceki bilgi kalır).
  Future<bool> checkApp() async {
    _setTime('appTry', DateTime.now());
    try {
      final r = await updates.fetch();
      _release = r.newerThan(kAppVersion) ? r : null;
      unawaited(_release == null ? prefs.remove('appRelease') : prefs.setString('appRelease', updates.lastRaw!));
      lastCheck = DateTime.now();
      _setTime('appCheck', lastCheck!);
      notifyListeners();
      return true;
    } on UpdateFault {
      return false;
    }
  }

  /// Açılışta ve uygulamaya dönülünce: "Güncelleme kontrolü" açıksa günde bir kez; alınamadıysa saatte bir denenir.
  Future<void> autoCheckApp({DateTime? now}) async {
    if (!updateCheck) return;
    final t = now ?? DateTime.now();
    bool within(DateTime? x, Duration d) => x != null && !x.isAfter(t) && t.difference(x) < d;
    if (within(lastCheck, const Duration(hours: 24)) || within(_time('appTry'), const Duration(hours: 1))) return;
    await checkApp();
  }

  /// Uygulamayla gelen çekirdek sürümü (make release, assets/firmware/ble91.rofw): uygulama her açılışta bir kez
  /// denetleyip sürüm deposuna alır. Saattekinden yeniyse "güncelleme var" olur; değilse depoda bekler.
  bool _bundledDone = false;
  Future<void> _importBundled() async {
    if (_bundledDone) return;
    _bundledDone = true;
    try {
      final d = await rootBundle.load('assets/firmware/ble91.rofw');
      final b = splitBundle(d.buffer.asUint8List(d.offsetInBytes, d.lengthInBytes));
      final t = b == null ? null : UpdateTicket.parse(b.$2);
      if (b == null || t == null || (await store.times()).contains(t.time)) return;
      final bad = await store.add(b.$1, b.$2);
      if (bad.isNotEmpty && kDebugMode) debugPrint('gömülü çekirdek alınmadı: ${bad.join('; ')}');
    } catch (_) {
      // pakette çekirdek yok (ilk derleme ya da test): yalnız dosyadan yükleme kalır
    }
  }

  /// Seçilen dosyaları kontrol edip saklar. Sorun varsa false.
  Future<bool> addFirmware(Uint8List image, Uint8List ticket) async {
    final bad = await store.add(image, ticket);
    if (bad.isNotEmpty) return false;
    await checkPending();
    return true;
  }

  /// Bekleyen yazılımın sürüm adı (görüntünün içindeki derleme bilgisinden); okunamazsa derleme tarihi.
  String pendingName() {
    final p = pending;
    if (p == null) return '';
    return imageVersion(p.image) ?? _date(p.time);
  }

  static String _date(int unix) {
    final d = DateTime.fromMillisecondsSinceEpoch(unix * 1000);
    return '${d.year}.${d.month.toString().padLeft(2, '0')}.${d.day.toString().padLeft(2, '0')}';
  }

  /// Telefonda resmi firmware'e dönüş dosyası var mı (Yazılım sayfası açılınca güncellenir).
  bool hasRestore = false;
  Future<void> checkRestore() async {
    await _importBundledRestore();
    final v = await store.restore() != null;
    if (v != hasRestore) {
      hasRestore = v;
      notifyListeners();
    }
  }

  Future<bool> setRestoreFile(Uint8List image, Uint8List ticket) async {
    final ok = (await store.setRestore(image, ticket)).isEmpty;
    await checkRestore();
    return ok;
  }

  /// Dönüş görüntüsü telefondaki Ollee uygulamasının paketinden alınabilir mi. Yalnız Android: iOS ve macOS başka
  /// uygulamaların paketini okumaya izin vermez (orada dönüş dosyası seçilir). Testler açıp kapatır.
  bool olleeSource = !kIsWeb && Platform.isAndroid;
  static const _ollee = MethodChannel('ble91/ollee');
  static const kRestoreTicketAsset = 'assets/firmware/ollee-resmi-hw1.5.ticket';

  /// Ollee'nin resmi görüntüsü (HW 01.05.00, FW 00.01.11, değiştirilmemiş). Yalnız yerel deneme yapısında bulunur:
  /// Ollee izin verene kadar başkasına giden pakete girmez (restore_ollee_test bunu bekçi olarak denetler, .gitignore'da).
  /// Varsa dönüş ekranı dosya seçmeden hazırdır; uygulamadaki imzalı bilet görüntünün parmak izini doğrular.
  static const kRestoreImageAsset = 'assets/firmware/ollee-resmi-hw1.5.bin';
  bool _bundledRestoreDone = false;
  Future<void> _importBundledRestore() async {
    if (_bundledRestoreDone) return;
    _bundledRestoreDone = true;
    try {
      final t = await rootBundle.load(kRestoreTicketAsset);
      final i = await rootBundle.load(kRestoreImageAsset);
      final ticket = Uint8List.fromList(t.buffer.asUint8List(t.offsetInBytes, t.lengthInBytes));
      final image = matchRestoreImage([Uint8List.fromList(i.buffer.asUint8List(i.offsetInBytes, i.lengthInBytes))], ticket);
      if (image == null) return;
      final had = await store.restore();
      if (had != null && listEquals(had.$2, ticket)) return; // zaten bu paket
      await store.setRestore(image, ticket);
    } catch (_) {
      // bu yapıda gömülü Ollee görüntüsü yok: dönüş dosyası seçilir ya da (Android) Ollee uygulamasından alınır
    }
  }

  /// Ollee'nin yazılımı telefondaki Ollee uygulamasından okunur, uygulamayla gelen imzalı biletle eşleştirilir ve
  /// dönüş paketi olarak saklanır (Ollee uygulaması sonra silinse de kalır). Ollee'nin dosyasını biz dağıtmayız.
  Future<OlleeTake> takeFromOllee() async {
    final Uint8List ticket;
    try {
      final d = await rootBundle.load(kRestoreTicketAsset);
      ticket = Uint8List.fromList(d.buffer.asUint8List(d.offsetInBytes, d.lengthInBytes));
    } catch (_) {
      return OlleeTake.noMatch; // bu derlemede bilet yok
    }
    final List<Uint8List> images;
    try {
      images = await _ollee.invokeListMethod<Uint8List>('images', {'board': kSupportedBoard}) ?? const [];
    } on PlatformException catch (e) {
      return e.code == 'missing' ? OlleeTake.noApp : OlleeTake.failed;
    } on MissingPluginException {
      return OlleeTake.failed;
    }
    final image = matchRestoreImage(images, ticket);
    if (image == null) return OlleeTake.noMatch;
    return await setRestoreFile(image, ticket) ? OlleeTake.ok : OlleeTake.failed;
  }

  /// Saat resmi Ollee firmware'ine döner. Başarıda saat bu uygulamadan çıkar (unutma, ekran sonra yapar).
  Future<UpdateResult> restoreOfficial(void Function(UpdateStep, double) onStep) async {
    final b = await store.restore();
    if (b == null) return UpdateResult.fail(UpdateFailure.nothingStored, 'dönüş dosyası yok');
    // Saat bileti kabul edip silmeye başlayınca hemen yazılır: uygulama yarıda kapanırsa da dönüş bitirilebilsin.
    final r = await updater.restoreOfficial(
      b.$1,
      b.$2,
      onStep: (s, f) {
        if (s == UpdateStep.waitingBootloader) _setReturnHalfway(true);
        onStep(s, f);
      },
    );
    return _afterRestore(r);
  }

  /// bOOt'ta yarıda kalan dönüşü bitirir ([returnHalfway]).
  Future<UpdateResult> finishRestore(void Function(UpdateStep, double) onStep) async {
    if (!returnHalfway) return UpdateResult.fail(UpdateFailure.refused, 'yarıda kalan bir dönüş yok');
    await checkRestore();
    final b = await store.restore();
    if (b == null) return UpdateResult.fail(UpdateFailure.nothingStored, 'dönüş dosyası yok');
    return _afterRestore(await updater.finishRestore(b.$1, b.$2, onStep: onStep));
  }

  Future<UpdateResult> _afterRestore(UpdateResult r) async {
    updateHalfway = r.failure == UpdateFailure.halfway;
    prefs.setBool('halfway', updateHalfway);
    if (r.ok) {
      _setReturnHalfway(false);
      bootSeen = false;
      // Kullanıcının açık isteği; saatte eşleşme deposu da silindi. Yerel kayıt ve wid hemen silinir (öbür işler
      // "Devam et"te, forget).
      await _dropPeer();
      pairedWid = null;
      link.pairedWid = null;
      prefs.remove('pairedWid');
    }
    return r;
  }

  Future<UpdateResult> install(void Function(UpdateStep, double) onStep) async {
    final p = pending;
    if (p == null) return UpdateResult.fail(UpdateFailure.nothingStored, 'bekleyen yok');
    final r = await updater.update(p.image, p.ticket, onStep: onStep);
    _afterUpdate(r);
    return r;
  }

  Future<UpdateResult> recover(void Function(UpdateStep, double) onStep, {Uint8List? image, Uint8List? ticket}) async {
    final r = image != null && ticket != null ? await updater.recoverWith(image, ticket, onStep: _kernelStep(onStep)) : await updater.recover(onStep: _kernelStep(onStep));
    _afterUpdate(r);
    return r;
  }

  /// BLE91 yazılmaya başladı: Ollee'nin yazılımı artık bu alana yazılamaz.
  void Function(UpdateStep, double) _kernelStep(void Function(UpdateStep, double) onStep) => (s, f) {
    if (s == UpdateStep.uploading) _setReturnHalfway(false);
    onStep(s, f);
  };

  void _afterUpdate(UpdateResult r) {
    updateHalfway = r.failure == UpdateFailure.halfway;
    prefs.setBool('halfway', updateHalfway);
    if (r.ok) {
      pending = null;
      bootSeen = false;
    }
    notifyListeners();
  }

  Future<bool> hasStoredFirmware() async => await store.newest() != null;

  /// İlk kurulum, adım 1: resmi yazılımlı saatin kart sürümü. Okunamazsa null.
  Future<String?> stockBoard(String id) async {
    stockFault = null;
    try {
      return (await StockOllee.readVersion(id)).board;
    } catch (e) {
      stockFault = e is StockException ? e.fault : null;
      if (kDebugMode) debugPrint('kart sürümü okunamadı: $e');
      return null;
    }
  }

  /// Ollee uygulamasından son alma denemesinin sonucu; denenmediyse null (Android dışında hep null).
  OlleeTake? lastTake;

  /// İlk kurulumda saat silinmeden önce: dönüş kopyası var mı, yoksa Ollee uygulamasından alınır. Sonuç [hasRestore]
  /// ve [lastTake]; kopya yoksa ekran bunu söyler ve kopyasız kurulumu ayrıca seçtirir.
  Future<void> prepareReturn() async {
    lastTake = null;
    await checkRestore();
    if (!hasRestore && olleeSource) lastTake = await takeFromOllee();
  }

  /// Ollee uygulamasının Play Store sayfasını açar. Açılamadıysa false.
  Future<bool> openOlleeStore() async {
    try {
      return await _ollee.invokeMethod<bool>('store') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// İlk kurulum, adım 2: uygulamayla gelen çekirdek resmi yazılımlı saate yüklenir.
  Future<UpdateResult> firstInstall(String id, void Function(UpdateStep, double) onStep) async {
    await _importBundled();
    final fw = await store.newest();
    if (fw == null) return UpdateResult.fail(UpdateFailure.nothingStored, 'uygulamada çekirdek yok');
    // Saat silinmeden önce Ollee'ye dönüş için bir kopya kenara alınır (Android'de Ollee uygulaması kuruluysa).
    // Alınamazsa kurulum yine sürer: dönüş dosyası sonra da alınabilir ya da seçilebilir.
    if (olleeSource) {
      await checkRestore();
      if (!hasRestore) await takeFromOllee();
    }
    final r = await updater.firstInstall(id, fw.image, fw.ticket, onStep: _kernelStep(onStep));
    updateHalfway = r.failure == UpdateFailure.halfway;
    prefs.setBool('halfway', updateHalfway);
    if (updateHalfway) bootSeen = true;
    notifyListeners();
    return r;
  }

  // ---------------------------------------------------------------- Bluetooth izni ve durumu
  /// İzin yoksa ister (işletim sisteminin penceresi). Reddedilirse false.
  Future<bool> ensurePermission() async {
    try {
      if (!await UniversalBle.hasPermissions()) await UniversalBle.requestPermissions();
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<AvailabilityState> bluetoothState() => UniversalBle.getBluetoothAvailabilityState();

  Stream<AvailabilityState> get bluetoothChanges => UniversalBle.availabilityStream;

  @override
  void dispose() {
    link.removeListener(_onLink);
    _availSub?.cancel();
    _evSub?.cancel();
    _zoneT?.cancel();
    _ringT?.cancel();
    for (final d in _drafts.values) {
      d.cancel();
    }
    super.dispose();
  }
}

/// Yazılım deposunun klasörü (uygulamanın kendi belgeleri).
Future<FirmwareStore> openStore() async {
  final dir = await getApplicationSupportDirectory();
  return FirmwareStore(Directory('${dir.path}/firmware'));
}

/// Ollee uygulamasından dönüş görüntüsü alma sonucu.
/// noApp: Ollee uygulaması kurulu değil; noMatch: içindeki yazılım bu BLE91'in biletine uymuyor; failed: okunamadı.
enum OlleeTake { ok, noApp, noMatch, failed }

/// Bir yabancı modun ayar taslağı ([AppState.readForeignSettings]): sayfanın okuduğu modun kimliği (yuva, uid, yazar
/// etiketi, bilet zamanı) ve manifesti, saatteki son değerler, bekleyen değişiklikler.
class _ForeignDraft {
  _ForeignDraft({required this.slot, required this.uid, required this.tag, required this.time, required this.manifest, required this.values});
  final int slot, uid, time;
  final Uint8List tag;
  final ModManifest manifest;

  /// Saatteki son bilinen değerler.
  Map<int, Object> values;

  /// Henüz yazılmamış değişiklikler: alan id -> değer.
  final Map<int, Object> pending = {};

  /// Durulma zamanlayıcısı ve BUSY'den sonraki yeniden deneme zamanlayıcısı.
  Timer? settle, retry;

  /// Bir kez daha denenecek (BUSY, kopma ya da cevapsız komut).
  bool retryLeft = false;

  /// Süren yazma: ikinci yazma onu bekler.
  Future<void>? running;

  bool same(int s, int u, Uint8List t, int tm) {
    if (s != slot || u != uid || tm != time || t.length != tag.length) return false;
    for (var i = 0; i < t.length; i++) {
      if (t[i] != tag[i]) return false;
    }
    return true;
  }

  void cancel() {
    settle?.cancel();
    retry?.cancel();
  }
}
