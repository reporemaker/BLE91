/// BLE91 çekirdeğiyle bağlantı: tarama, bağlanma, uygulama katmanında eşleşme, şifreli oturum, komut-cevap,
/// saat eşitleme, kendiliğinden yeniden bağlanma.
///
/// "Yol 1": işletim sisteminin Bluetooth eşleşmesi yok. Her bağlantıda önce `H` (selam) gider; saat kayıtlıysa
/// A1/A2 ile ileri gizlilikli oturum kurulur ve bütün komutlar, cevaplar ve olaylar ChaCha20-Poly1305 çerçeveleriyle
/// gider (ble91_proto.dart). Kayıt yoksa eşleşme gerekir: kullanıcı saatteki 6 haneli kodu uygulamaya yazar
/// (startPairing / submitCode), kod tutunca saatte A'ya basar. Kod, K ve oturum anahtarları hiçbir yere yazılmaz.
/// Davranış başvurusu: watch/ota/probe.py (Watch sınıfı). Bluetooth çağrıları BleTransport üzerinden.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;
import 'dart:math' show max, min;
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:universal_ble/universal_ble.dart';

import 'ble91_proto.dart' as ble91;
import 'ble_fault.dart';
import 'ble_scan.dart';
import 'ble_transport.dart';
import 'link_log.dart';
import 'mod_settings.dart' show kSettingsMax;
import 'module_import.dart';
import 'peer_store.dart';
import 'protocol.dart';
import 'stock_ollee.dart';

enum KernelState {
  /// Bağlı değil, denenmiyor.
  idle,

  /// Android: eşleşilmiş saat için bekleyen bağlantı açık; telefon saati görünce kendisi bağlanır (tarama yok).
  waiting,
  scanning,
  connecting,

  /// Bağlandı; selam, eşleşme ya da şifreli oturum kuruluyor.
  securing,

  /// Bağlı, şifreli oturum doğrulandı, komut kabul ediyor.
  ready,
}

/// Bağlantı hatasının türü; ekran metni dile göre bundan seçilir.
enum KernelError {
  /// Taramada saat görünmedi.
  notFound,

  /// Bağlandı ama saat cevap vermedi (selam, oturum ya da ilk şifreli komut).
  noReply,

  /// Saat beklenmeyen bir cevap verdi (başka yazılım, bilinmeyen protokol sürümü, oturum doğrulanamadı).
  unexpected,

  /// Bağlantı kurulamadı (saat başka cihaza bağlı olabilir).
  connectFailed,

  /// Saat `H`'ye protokol 1 ile cevap vermedi: eski çekirdek (dev15 ya da başka). Şifresiz komut gönderilmedi.
  oldKernel,

  /// Bağlanan saat, uygulamanın eşleştiği saat değil (başka wid).
  otherWatch,

  /// Bu saat için kayıt yok ya da saat bu cihazı tanımıyor (ERR A UNKNOWN): yeniden eşleşme gerekir.
  /// Yerel kayıt silinmez (F8); kendiliğinden yeniden bağlanma durur.
  needsPairing,

  /// Oturum el sıkışmasında anahtar tutmadı (saatin TW'si ya da saatin ERR A TAG/KEY cevabı): kayıtlı anahtar bu
  /// saatinkiyle uyuşmuyor ya da aradaki biri. Yeniden eşleşme önerilir; kayıt silinmez, döngü durur.
  authFailed,
}

/// Eşleşmenin adımı (ekran bunu gösterir).
enum PairPhase {
  /// Eşleşme yok ya da iptal edildi.
  idle,

  /// Saate bağlanılıyor, selam bekleniyor.
  connecting,

  /// Saatte eşleşme penceresi kapalı: kullanıcı 00 yüzünde L'ye uzun basmalı. `H` saniyede bir yoklanır (en çok 120 sn).
  waitingWindow,

  /// Kod saatte: kullanıcı saatteki 6 haneli kodu yazmalı ([KernelLink.submitCode]).
  enterCode,

  /// Kod tuttu: kullanıcı saatte A'ya basmalı (en çok 60 sn).
  pressA,

  /// Eşleşti; şifreli oturum kuruldu, saat hazır.
  done,

  /// Deneme bitti; sebebi [KernelLink.pairFail].
  failed,
}

/// Eşleşmenin neden bittiği. Hepsinde saatteki deneme de biter; yeniden deneme 1. adımdan (saatte pencere yeniden açılır).
enum PairFail {
  /// Yazılan kod saattekiyle tutmadı (tek hak). P3 gönderilmedi, bağlantı kesildi.
  wrongCode,

  /// Saatte pencere 120 sn içinde açılmadı.
  windowTimeout,

  /// Kod tuttu ama 60 sn içinde saatte A'ya basılmadı.
  pressTimeout,

  /// Saat reddetti (`ERR P …`), sıra dışı ya da bozuk cevap, taahhüt veya onay etiketi tutmadı.
  rejected,

  /// Bağlantı kurulamadı, koptu ya da saat cevap vermedi (eşleşme tamamlanmadan).
  connection,

  /// Eşleşme tamamlandı (P3 doğrulandı, kayıt yazıldı, onPaired çağrıldı) ama ardından oturum kurulamadı ya da
  /// bağlantı koptu. Saat eşleşmiştir; ekran "eşleşti, bağlantı yeniden kurulacak" der ve pairedWith çağırır.
  pairedNoSession,

  /// Saatte eski çekirdek: protokol 1'i bilmiyor.
  oldKernel,

  /// Eşleşme kaydı telefona yazılamadı.
  storeWrite,
}

/// Bekleme süreleri. Varsayılanlar plan ve probe.py ile aynı; testler kısaltır.
class LinkTimings {
  const LinkTimings({
    this.hello = const Duration(seconds: 3),
    this.reply = const Duration(seconds: 5),
    this.flow = const Duration(seconds: 5),
    this.busyWait = const Duration(seconds: 2),
    this.windowPoll = const Duration(seconds: 1),
    this.windowMax = const Duration(seconds: 120),
    this.pressPoll = const Duration(milliseconds: 500),
    this.pressMax = const Duration(seconds: 60),
  });

  /// `H` cevabı için; gelmezse `H` bir kez yeniden (toplam ≥ 6 sn).
  final Duration hello;

  /// Açık komutların (P1-P3, A1, A2) ve ilk şifreli `S`'nin cevabı için.
  final Duration reply;

  /// Ara parçadan sonra `OK +` için.
  final Duration flow;

  /// ERR A BUSY: iki A1 arası (N7).
  final Duration busyWait;

  /// Pencere kapalıyken `H` yoklaması ve en uzun bekleme.
  final Duration windowPoll;
  final Duration windowMax;

  /// ERR P WAIT: P3 yeniden gönderme aralığı ve en uzun bekleme.
  final Duration pressPoll;
  final Duration pressMax;
}

/// Taramada görülen bir saat.
class FoundWatch {
  FoundWatch(this.id, this.rssi);
  final String id;

  /// Sinyal gücü (dBm); büyük olan daha yakın.
  final int? rssi;
}

/// Bağlantı kurulamadı; [halt]: kendiliğinden yeniden bağlanma durur (kullanıcı bir şey yapmalı).
class _LinkFail implements Exception {
  _LinkFail(this.error, this.message, {this.halt = false});
  final KernelError error;
  final String message;
  final bool halt;
}

/// Eşleşme kullanıcıya bağlı bir sebeple bitti.
class _PairStop implements Exception {
  _PairStop(this.fail, this.message);
  final PairFail fail;
  final String message;
}

/// Bu akışın bağlantısı başka biri tarafından kapatıldı (kopma, iptal, yenileme): sessizce çıkılır.
class _Stale implements Exception {
  const _Stale();
}

class KernelLink extends ChangeNotifier {
  KernelLink({BleTransport? transport, this.peers, LinkTimings timings = const LinkTimings()})
    : _ble = transport ?? const UniversalBleTransport(),
      _t = timings;

  final BleTransport _ble;
  final LinkTimings _t;

  /// Eşleşme kayıtları (wid → id, K). Yoksa hiçbir saat kayıtlı sayılmaz.
  PeerStore? peers;

  KernelState state = KernelState.idle;
  String? deviceId;
  WatchStatus? status;

  /// Son hata, kayıt için (Türkçe, ekranda gösterilmez); yoksa null.
  String? lastError;

  /// Son hatanın türü; ekran bunu kullanır.
  KernelError? error;

  /// Son bağlanma denemesinin işletim sistemi hatası (macOS CBError, Android GATT durumu); yoksa null. Ekran
  /// connectFailed ve eşleşmede bağlantı hatası görünce gerçek sebebi bununla söyler. Bağlantı mantığı buna bakmaz.
  BleFault? get connectFault => _faultId == null ? null : _ble.faultOf(_faultId!);
  String? _faultId;

  /// Bağlantı koparsa yeniden dene (güncelleme sırasında yükleyici kapatır). Eşleşme bitene kadar kapalı.
  bool autoReconnect = false;

  /// Her bağlantıda saat bu cihazın saatine ayarlanır; kapalıysa saatte elle kurulan zaman kalır.
  bool autoTime = true;

  /// Eşleşilmiş saatin işletim sistemindeki kimliği: kendiliğinden bağlanma yalnız ona olur.
  String? onlyId;

  /// Uygulamanın eşleştiği saatin wid'i (16 küçük harf onaltılık). Bağlanan saatin wid'i farklıysa otherWatch.
  String? pairedWid;

  /// Eşleşme başarıyla bitip kayıt yazılınca saatin wid'iyle çağrılır (uygulama pairedWid'i saklar).
  void Function(String wid)? onPaired;

  StreamSubscription? _avail;

  final List<String> log = [];
  final _events = StreamController<String>.broadcast();

  /// Saatin kendiliğinden gönderdiği satırlar (bir komutun cevabı olmayanlar), şifreli çerçeveden açılmış.
  Stream<String> get events => _events.stream;

  /// Gösterim bağlantısı ve testler: saatten gelmiş gibi bir olay satırı ("J|01|…").
  @protected
  void emitEvent(String line) => _events.add(line);

  final _subs = <StreamSubscription>[];
  Completer<String>? _waiting;
  Future<void> _queue = Future.value();
  Timer? _retry;
  int _retryDelay = 5;
  bool _disposed = false;

  /// Bağlanan saatin wid'i (`H`'den); bağlı değilken null.
  Uint8List? _wid;
  String? get watchWid => _wid == null ? null : ble91.hexOf(_wid!);

  /// Bu bağlantının oturumu: el sıkışması başında atanır, kopunca silinir.
  ble91.Session? _sess;
  final _rx = BytesBuilder(); // saatin '+'/'=' parçalarının birleştirme arabelleği
  Completer<Uint8List>? _plainWait; // açık komutun (H, P, A) cevabı
  bool _wantHello = false; // 'H|' satırları yalnız selam beklenirken cevaptır
  Completer<void>? _flowWait; // ara parçanın 'OK +'u
  int _mtu = 23;

  /// Her bağlantı kapanışında artar: eski bir akış (bekleme, yoklama) yeni bağlantıya karışmaz.
  int _gen = 0;

  /// Kendiliğinden yeniden bağlanma kullanıcı bir şey yapana kadar durdu (needsPairing, oldKernel, otherWatch).
  bool _halted = false;

  bool get isReady => state == KernelState.ready;

  @visibleForTesting
  bool get retryScheduled => _retry?.isActive ?? false;

  @visibleForTesting
  bool get halted => _halted;

  void _log(String m) {
    final t = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    log.insert(0, '${two(t.hour)}:${two(t.minute)}:${two(t.second)}  $m');
    if (log.length > 300) log.removeLast();
    // Sürüm derlemesinde de bağlantı olayları telefonun sistem günlüğüne düşer (hata ayıklamak için);
    // saatten gelen satırların içeriği yalnız hata ayıklama derlemesinde (kişisel veri olabilir).
    if (kDebugMode || !m.startsWith('saat →')) debugPrint('[BLE91] $m');
    // Bağlantı günlüğü dosyası (link_log.dart): saatten gelen satırlar (şifreli oturumun içeriği) yazılmaz.
    if (!m.startsWith('saat →')) LinkLog.note(m);
    if (!_disposed) notifyListeners();
  }

  void _set(KernelState s) {
    if (s != state) _log('Durum: ${state.name} -> ${s.name}'); // ASCII ok: uygulamanın yazı tipinde → yok
    state = s;
    if (!_disposed) notifyListeners();
  }

  // ------------------------------------------------------------------ eşleşme durumu
  PairPhase pairPhase = PairPhase.idle;
  PairFail? pairFail;

  /// Eşleşilen saatin wid'i (`H`'den öğrenilince); yoksa null.
  String? pairWid;

  bool _pairing = false;
  bool _pairDone = false; // P3 doğrulandı ve kayıt yazıldı (bu denemede)
  ble91.PairingClient? _pc;

  bool get _pairActive => _pairing && pairPhase != PairPhase.idle && pairPhase != PairPhase.done && pairPhase != PairPhase.failed;

  /// Eşleşme adımını değiştirir (gösterim bağlantısı da kullanır).
  @protected
  void setPairPhase(PairPhase p, {PairFail? fail}) {
    final was = pairPhase;
    pairPhase = p;
    pairFail = p == PairPhase.failed ? fail : null;
    if (p != was || p == PairPhase.failed) _log('Eşleşme aşaması: ${p.name}${pairFail == null ? '' : ' (${pairFail!.name})'}');
    if (!_disposed) notifyListeners();
  }

  // ------------------------------------------------------------------ bağlanma
  /// Saati bulur, bağlanır, oturumu kurar, saati eşitler ve durumu okur. Başarıda true.
  /// [pairingWait] artık kullanılmıyor (eşleşme startPairing ile); imza eski çağıranlar için duruyor.
  /// Android'de eşleşilmiş saate taramadan, bekleyen bağlantıyla gidilir ([direct]): telefon saati arka planda
  /// bekler ve görünür görünmez bağlanır; bağlantı koparsa yeniden bekler. Güncelleyici doğrulamada taramayla
  /// gider ([direct] false), süresi belli olsun diye.
  Future<bool> connect({Duration scan = const Duration(seconds: 15), Duration pairingWait = const Duration(seconds: 90), bool direct = true}) async {
    if (state != KernelState.idle) return isReady;
    _halted = false; // açıkça istendi (kendiliğinden deneme durmuşken zamanlayıcı bunu çağırmaz)
    _retry?.cancel();
    lastError = null;
    error = null;
    if (_closing) return false;
    final id = onlyId;
    if (direct && id != null && _directOk) return _attach(id, wait: kDirectWait);
    // Taramanın nesli: tarama sürerken bağlantı kapatılırsa (iptal, eşleşme başladı, saati unut) bu akış bayattır;
    // tarama bitince bulduğu saate bağlanmaz, duruma dokunmaz (eskiden iptal edilmiş tarama sonradan bağlanıyordu).
    final g = _gen;
    _set(KernelState.scanning);
    String? found;
    final only = onlyId;
    try {
      // Eşleşilen saatin wid'i biliniyorsa kimlik görünmediğinde BLE91 adlı başka bir cihaza da gidilir (adres
      // değişmiş olabilir); saat H'deki wid ile doğrulanır.
      found = await _ble.findKernel(only, scan, fallback: pairedWid != null);
    } catch (e) {
      if (_gen != g) return false;
      // Bluetooth kapalı ya da izin yok: tarama başlamaz. Açılınca _avail yeniden dener.
      lastError = 'Tarama başlamadı: $e';
      error = KernelError.notFound;
      _log(lastError!);
      _set(KernelState.idle);
      _scheduleRetry();
      return false;
    }
    if (_gen != g) {
      _log('Tarama bitti ama bağlantı bu arada kapatıldı: ${found ?? 'saat yok'}, bağlanılmıyor');
      return false;
    }
    if (found == null) {
      lastError = 'Saat bulunamadı. Yakında mı, Bluetooth\'u açık mı (cama 3 vuruş)?';
      error = KernelError.notFound;
      _log(lastError!);
      _set(KernelState.idle);
      _scheduleRetry();
      return false;
    }
    return _attach(found, moved: only != null && found != only, gen: g);
  }

  /// Saat yeni bir cihaz kimliğiyle bulundu ve wid'i doğrulandı (adres değişti): uygulama yeni kimliği saklar.
  void Function(String id)? onMoved;

  /// Taramada seçilmiş, kayıtlı saate bağlanır. Başarıda true. Kayıt yoksa needsPairing (eşleşme: startPairing).
  /// [pairingWait] artık kullanılmıyor.
  Future<bool> connectTo(String id, {Duration pairingWait = const Duration(seconds: 60)}) async {
    if (state != KernelState.idle) return isReady;
    if (_closing) return false;
    _halted = false;
    _retry?.cancel();
    lastError = null;
    error = null;
    return _attach(id);
  }

  /// Son taramada görülen, resmi Ollee yazılımıyla çalışan saatler (ilk kurulum için).
  List<FoundWatch> lastStock = const [];

  /// [window] boyunca tarar, görülen bütün saatleri yakından uzağa sıralı verir.
  /// İlk saat görüldükten sonra [settle] kadar daha bekler (birden çok saat varsa hepsi görünsün).
  Future<List<FoundWatch>> scanWatches({Duration window = const Duration(seconds: 20), Duration settle = const Duration(milliseconds: 1500)}) async {
    try {
      final found = await findDevices((d) => isKernel(d) || (isStockOllee(d) && !isBootloader(d)), window: window, settle: settle);
      lastStock = [
        for (final d in found)
          if (!isKernel(d)) FoundWatch(d.deviceId, d.rssi),
      ];
      return [
        for (final d in found)
          if (isKernel(d)) FoundWatch(d.deviceId, d.rssi),
      ];
    } catch (e) {
      _log('Tarama başlamadı: $e');
      return [];
    }
  }

  /// Bekleyen bağlantının bir turu. Süre dolunca kısa aradan sonra yenisi açılır: bekleme hiç bitmez.
  static const kDirectWait = Duration(minutes: 30);

  /// Bekleyen bağlantı yalnız Android'de (iOS'ta kimlikle bağlanmak için önce taramada görülmek gerekebilir; denenmedi).
  static bool get _directOk => !kIsWeb && Platform.isAndroid;

  /// Son bekleyen bağlantı hemen düştüyse (Bluetooth kapandı, cihaz tanınmadı) yeniden açmak seyrelir: döngü olmasın.
  bool _quickFail = false;
  bool _btOn = true;

  /// Bağlanır, servisleri bulur, MTU ister, bildirimleri açar (bugünkü sıra ve süreler).
  /// [g0]: akışın nesli. Bu sırada bağlantı kapatıldıysa (nesil değişti) akış bayattır: _Stale, hiçbir şeye dokunmaz;
  /// geç dönen eski bağlanma yeni bağlantıya ikinci abone eklemez.
  /// [limit]: bağlanma süresi (verilmezse 20 sn); [wait] verilirse bekleyen bağlantı onun süresince.
  Future<void> _open(String id, int g0, {Duration? wait, Duration? limit}) async {
    deviceId = id;
    _faultId = id;
    void alive() {
      if (_gen != g0) {
        // Bayat akışın açtığı bağlantı, şimdiki bağlantı o kimlikte değilse kapatılır (yeni akış aynı kimlikteyse dokunulmaz).
        if (deviceId != id) {
          _log('Bayat akış: $id bağlantısı kapatılıyor');
          unawaited(_ble.disconnect(id).catchError((_) {}));
        }
        throw const _Stale();
      }
      if (deviceId != id) throw StateError('bağlantı kurulurken koptu');
    }

    _set(wait != null ? KernelState.waiting : KernelState.connecting);
    final until = wait ?? limit ?? const Duration(seconds: 20);
    _log('${wait != null ? 'Saat bekleniyor' : 'Bağlanılıyor'}: $id (autoConnect ${wait != null}, süre ${until.inSeconds} sn)');
    await _ble.connect(id, timeout: until, autoConnect: wait != null);
    alive();
    _set(KernelState.connecting);
    _subs.add(
      _ble.connectionStream(id).listen((up) {
        if (!up) _dropped();
      }),
    );
    await _ble.discoverServices(id);
    alive();
    try {
      _mtu = await _ble.requestMtu(id, 185); // Android 13 ve öncesi 23'te kalır: 20 baytı aşan cevaplar kesilir
    } catch (_) {}
    alive();
    _subs.add(_ble.notifications(id).listen(_onBytes));
    await _ble.subscribe(id);
    alive();
    _set(KernelState.securing);
  }

  /// [moved]: saat kayıtlı kimlikle görünmedi, BLE91 adıyla bulundu; wid tutmazsa otherWatch ama döngü sürer
  /// (yakındaki başka bir BLE91 saati olabilir), tutarsa oturumdan sonra yeni kimlik [onMoved] ile bildirilir.
  /// [gen]: taramayla gelindiyse taramadan önceki nesil (tarama sürerken kapatılmışsa akış bayattır).
  Future<bool> _attach(String id, {Duration? wait, bool moved = false, int? gen}) async {
    final started = DateTime.now();
    final g = gen ?? _gen;
    _quickFail = false;
    try {
      await _open(id, g, wait: wait);
      final h = await _greet(g);
      final w = ble91.hexOf(h.wid);
      final paired = pairedWid;
      if (paired != null && w != paired) throw _LinkFail(KernelError.otherWatch, 'Bu saat eşleşilen saat değil ($w)', halt: !moved);
      final rec = peers?.get(h.wid);
      if (rec == null) throw _LinkFail(KernelError.needsPairing, 'Bu saat için kayıt yok: eşleşme gerekiyor', halt: true);
      try {
        await _secure(rec, g);
      } on _LinkFail catch (e) {
        // Yedek tarama yolunda wid H'de açık gider: onu taklit eden bir cihaz TAG/KEY ile döngüyü durduramasın.
        if (moved && e.error == KernelError.authFailed) throw _LinkFail(e.error, e.message);
        rethrow;
      }
      final st = await _firstStatus(g);
      if (moved) {
        _log('Saat yeni bir cihaz kimliğiyle bulundu; wid ve oturum doğrulandı');
        onlyId = id;
        onMoved?.call(id);
      }
      await _becomeReady(st);
      return true;
    } on _Stale {
      return false;
    } on _LinkFail catch (f) {
      if (_gen != g) return false; // bayat akış yeni bağlantıya dokunmaz
      error = f.error;
      lastError = f.message;
      _log('${f.message} [${f.error.name}]');
      if (f.halt) _halted = true;
      await disconnect(keepRetry: !f.halt, by: 'bağlanma bitti: ${f.error.name}');
      return false;
    } catch (e) {
      if (_gen != g) return false; // bağlantı başka biri tarafından kapatıldı (iptal, eşleşme): bayat akış çıkar
      final waited = state == KernelState.waiting; // bekleme süresi doldu: saat görünmedi
      _quickFail = DateTime.now().difference(started) < const Duration(seconds: 10);
      lastError = waited ? 'Saat görünmedi, beklemeye devam' : 'Bağlantı hatası: $e';
      error = waited ? KernelError.notFound : KernelError.connectFailed;
      _log('${lastError!} [${error!.name}]');
      await disconnect(keepRetry: true, by: waited ? 'bekleme süresi doldu' : 'bağlanma hatası');
      return false;
    }
  }

  void _still(int g) {
    if (g != _gen) throw const _Stale();
  }

  /// `H` (cevap gelmezse bir kez yeniden). Protokol 1 değilse şifresiz hiçbir komut gönderilmez.
  /// [quiet]: pencere yoklaması; selam her saniye gelir, yalnız değişiklik yazılır (startPairing).
  Future<ble91.Ble91Hello> _greet(int g, {bool quiet = false}) async {
    Uint8List? r;
    for (var i = 0; i < 2 && r == null; i++) {
      r = await _plainExchange(Uint8List.fromList([0x48]), _t.hello, g, hello: true);
      _still(g);
    }
    if (r == null) throw _LinkFail(KernelError.noReply, 'Saat selama (H) cevap vermedi');
    if (!_starts(r, 'H|')) throw _LinkFail(KernelError.oldKernel, 'Saat eski çekirdekle çalışıyor (H: ${_show(r)}); şifresiz komut gönderilmedi', halt: true);
    try {
      final h = ble91.parseHello(r);
      _wid = h.wid;
      if (!quiet) {
        _log('Selam: sürüm ${h.ver}, wid ${ble91.hexOf(h.wid)}, pencere ${h.window ? 'açık' : 'kapalı'}, oturum bayrağı ${h.session ? 1 : 0}');
      }
      return h;
    } on ble91.ProtoError catch (e) {
      throw _LinkFail(KernelError.unexpected, 'Saatin selam cevabı tanınmadı (${e.reason}); şifresiz komut gönderilmedi', halt: true);
    }
  }

  /// A1/A2 (bağlantı başına yeni Session). ERR A BUSY: bekle, taze NA2 ve ea ile yeniden, en çok 3 A1 (N7).
  /// ERR A UNKNOWN: needsPairing, kayıt silinmez (F8).
  Future<void> _secure(PeerRecord rec, int g) async {
    _log('Oturum kuruluyor (A1/A2)');
    final s = ble91.Session(rec.id, rec.k);
    _sess = s;
    _rx.clear(); // birleştirme arabelleği oturum başında boş
    try {
      Uint8List? a2;
      for (var i = 0; i < 3 && a2 == null; i++) {
        final r = await _plainExchange(s.a1(), _t.reply, g);
        _still(g);
        if (r == null) throw _LinkFail(KernelError.noReply, 'Saat oturum isteğine (A1) cevap vermedi');
        try {
          a2 = s.reply(r);
          if (a2 == null) throw _LinkFail(KernelError.unexpected, 'Oturum el sıkışması sıra dışı');
        } on ble91.Busy {
          if (i == 2) throw _LinkFail(KernelError.noReply, 'Saat meşgul (ERR A BUSY), oturum kurulamadı');
          _log('Saat meşgul (ERR A BUSY): bekleyip yeniden');
          await Future<void>.delayed(_t.busyWait);
          _still(g);
        }
      }
      final r = await _plainExchange(a2!, _t.reply, g);
      _still(g);
      if (r == null) throw _LinkFail(KernelError.noReply, 'Saat oturum isteğine (A2) cevap vermedi');
      s.reply(r);
    } on ble91.Unknown {
      throw _LinkFail(KernelError.needsPairing, 'Saat bu cihazı tanımıyor (ERR A UNKNOWN): yeniden eşleşme gerekiyor; kayıt silinmedi', halt: true);
    } on ble91.AuthFailed catch (e) {
      // Anahtar tutmuyor (saatin TW'si ya da saatin ERR A TAG/KEY cevabı): yeniden denemek aynı sonucu verir.
      if (e.reason == 'TAG' || e.reason == 'KEY') {
        throw _LinkFail(KernelError.authFailed, 'Oturum doğrulanamadı (${e.reason}): anahtar tutmuyor, yeniden eşleşme gerekiyor; kayıt silinmedi', halt: true);
      }
      throw _LinkFail(KernelError.unexpected, 'Oturum kurulamadı (${e.reason}): sıra bozuldu');
    } on ble91.ProtoError catch (e) {
      throw _LinkFail(KernelError.unexpected, 'Oturum kurulamadı (${e.reason}): saatin kimliği doğrulanamadı ya da sıra bozuldu');
    }
  }

  /// Oturumun ilk şifreli komutu `S`. Saatten gelen ilk doğrulanmış çerçeve oturumu kurulmuş sayar (A2|OK yalnız ipucu).
  Future<WatchStatus> _firstStatus(int g) async {
    final r = await _sealedExchange(KernelCommands.status(), _t.reply, 'S');
    _still(g);
    if (r == null || !(_sess?.verified ?? false)) throw _LinkFail(KernelError.noReply, 'Saat şifreli oturumda cevap vermedi');
    final st = WatchStatus.parse(r);
    if (st == null) throw _LinkFail(KernelError.unexpected, 'Beklenmeyen cevap: ${_head(r, 'S')}');
    return st;
  }

  Future<void> _becomeReady(WatchStatus st) async {
    status = st;
    _set(KernelState.ready);
    _retryDelay = 5;
    _log('Bağlandı (şifreli): ${st.version}, pil ${st.batteryMv} mV');
    if (autoTime) await syncTime();
  }

  // ------------------------------------------------------------------ eşleşme
  /// Eşleşmeyi başlatır: bağlan, `H`; pencere kapalıysa `H` saniyede bir yoklanır (waitingWindow, en çok 120 sn);
  /// P1, P2. Kod saatin ekranına gelince enterCode olur ve true döner; olmazsa failed ve false ([pairFail]).
  /// Bağlıysa önce bağlantı kesilir. İptal: [cancelPairing].
  Future<bool> startPairing(String id) async {
    if (state != KernelState.idle) await disconnect(by: 'eşleşme başlıyor');
    var g = _gen; // bu akışın nesli: ilk kapatmadan sonra (pencere beklenirken yeniden bağlanınca yenilenir)
    final run = ++_pairRun; // bu deneme: açık kapatma (iptal, yeni deneme) bunu bitirir, kopma bitirmez
    _retry?.cancel();
    _halted = false;
    _pairing = true;
    _pairDone = false;
    _pc = null;
    lastError = null;
    error = null;
    pairWid = null;
    setPairPhase(PairPhase.connecting);
    try {
      await _open(id, g);
      var h = await _greet(g);
      pairWid = ble91.hexOf(h.wid);
      if (!h.window) {
        _log('Eşleşme: saatte pencere kapalı (00 yüzünde L uzun)');
        setPairPhase(PairPhase.waitingWindow);
        final clock = Stopwatch()..start();
        _pollRun = run; // yalnız bu denemenin bu döngüsünde kopma deneme hatası sayılmaz (P1/P2 sırasında sayılır)
        try {
          while (!h.window) {
            if (clock.elapsed >= _t.windowMax) throw _PairStop(PairFail.windowTimeout, 'Eşleşme penceresi ${_t.windowMax.inSeconds} sn içinde açılmadı');
            await Future<void>.delayed(_t.windowPoll);
            try {
              _still(g);
              h = await _greet(g, quiet: true);
            } catch (e) {
              // Saat oturumsuz bağlantıyı bir süre sonra keser (çekirdekte 90 sn). Pencere beklenirken kopma deneme
              // hatası değildir: saat yeniden aranır, bağlanılır, bekleme kalan süreyle sürer.
              if (!_windowLost(e, run)) rethrow;
              try {
                g = await _windowReconnect(id, run, clock, why: e is _Stale ? 'bağlantı koptu' : 'selam cevapsız');
              } finally {
                if (run == _pairRun) g = max(g, _gen); // zaman aşımı hatası bu akışınki sayılsın (bayat değil)
              }
              // selam döngünün bir sonraki turunda; o da koparsa yine buraya gelinir
            }
          }
        } finally {
          if (_pollRun == run) _pollRun = null; // iptal edilmiş eski deneme yenisinin bayrağını silmez
        }
        _log('Eşleşme: saatte pencere açıldı (${clock.elapsed.inSeconds} sn sonra)');
      }
      final pc = _pc = ble91.PairingClient(h.wid);
      for (final step in [pc.p1, pc.p2]) {
        final r = await _plainExchange(step(), _t.reply, g);
        _still(g);
        if (r == null) throw _PairStop(PairFail.connection, 'Saat eşleşme isteğine cevap vermedi');
        pc.reply(r);
      }
      _log('Eşleşme: kod saatin ekranında, kullanıcıdan bekleniyor');
      setPairPhase(PairPhase.enterCode);
      return true;
    } on _Stale {
      // Akış bayatladı ama deneme hâlâ bu akışınsa (iptal ya da yeni deneme değil) bağlantı koptu: ekran takılı
      // kalmasın, deneme bağlantı hatasıyla biter.
      if (run == _pairRun && _pairing && !_closing && !_disposed) return _pairFailed(PairFail.connection, 'Eşleşme sırasında bağlantı koptu');
      return false;
    } catch (e) {
      if (_gen != g || run != _pairRun) return false; // bayat akış (iptal edildi ya da yeni deneme başladı): hiçbir şeye dokunmaz
      return _pairCaught(e);
    }
  }

  /// Eşleşme denemesinin sırası: her startPairing ve her açık kapatma (disconnect) artırır. Bağlantının kendiliğinden
  /// kopması artırmaz: pencere beklenirken kopmada akış sürer.
  int _pairRun = 0;

  /// Pencere yoklama döngüsünde olan deneme ([_pairRun] değeri); yoksa null. Bu sırada kopma denemeyi bitirmez,
  /// yeniden bağlanılır. Denemeye bağlı: iptal edilip geç biten eski bir akış yeni denemenin bayrağına dokunamaz.
  int? _pollRun;

  bool get _windowPolling => _pollRun != null && _pollRun == _pairRun;

  /// Pencere beklenirken gelen hata bağlantının kopması mı (akış hâlâ bu denemenin ve pencere bekleniyor)?
  /// Kopma olayı önce gelirse akış bayatlar (_Stale); yazma önce düşerse selam cevapsız kalır (noReply).
  bool _windowLost(Object e, int run) =>
      run == _pairRun && _pollRun == run && _pairing && !_closing && !_disposed && (e is _Stale || (e is _LinkFail && e.error == KernelError.noReply));

  /// Pencere beklenirken kopan bağlantıyı yeniden kurar: eski bağlantı kapatılır, saat taranır, bağlanılır. Yeni nesli
  /// döner. Toplam bekleme [LinkTimings.windowMax]'ı aşarsa windowTimeout; deneme bu arada bittiyse _Stale.
  /// [why]: günlük için (kopma olayı geldi ya da selam cevapsız kaldı). Tarama başlamazsa (Bluetooth kapalı) deneme
  /// bağlantı hatasıyla biter: ekran "pencere açılmadı" değil gerçek sebebi söylesin.
  Future<int> _windowReconnect(String id, int run, Stopwatch clock, {String why = 'bağlantı koptu'}) async {
    _log('Eşleşme: pencere beklenirken $why; saat yeniden aranıyor');
    void current() {
      if (run != _pairRun || !_pairing || _closing || _disposed) throw const _Stale();
    }

    void check() {
      current();
      if (clock.elapsed >= _t.windowMax) throw _PairStop(PairFail.windowTimeout, 'Eşleşme penceresi ${_t.windowMax.inSeconds} sn içinde açılmadı');
    }

    while (true) {
      current(); // önce: iptal edilmiş deneme, bu arada başlamış yeni akışın bağlantısını kapatmasın
      if (state != KernelState.idle) await _close(by: 'eşleşme: pencere beklenirken koptu', keepPair: true);
      check();
      _set(KernelState.scanning);
      String? found;
      try {
        final left = _t.windowMax - clock.elapsed;
        found = await _ble.findKernel(id, left < const Duration(seconds: 15) ? left : const Duration(seconds: 15));
      } catch (e) {
        check();
        throw _PairStop(PairFail.connection, 'Eşleşme: tarama başlamadı (Bluetooth kapalı olabilir): $e');
      }
      check();
      if (found == null) {
        if (state == KernelState.scanning) _set(KernelState.idle);
        await Future<void>.delayed(_t.windowPoll);
        continue;
      }
      final g = _gen;
      try {
        // bağlanma kalan bekleme süresini aşmasın (en çok 20 sn)
        final left = _t.windowMax - clock.elapsed;
        await _open(found, g, limit: left < const Duration(seconds: 20) ? left : const Duration(seconds: 20));
        return g;
      } on _Stale {
        check(); // deneme iptal edildiyse çıkılır; bağlanırken kopma ise yeniden denenir (toplam süre içinde)
        _log('Eşleşme: yeniden bağlanırken bağlantı koptu');
        await Future<void>.delayed(_t.windowPoll);
      } catch (e) {
        _log('Eşleşme: yeniden bağlanılamadı: $e');
        await Future<void>.delayed(_t.windowPoll);
      }
    }
  }

  /// Kullanıcının yazdığı kod (tek hak). Yanlışsa failed/wrongCode: P3 gönderilmez, bağlantı kesilir (saat kopmada
  /// denemeyi bitirir). Doğruysa pressA: P3, ERR P WAIT geldikçe yeniden (en çok 60 sn). P3 doğrulanınca kayıt yazılır,
  /// [onPaired] çağrılır, aynı bağlantıda oturum ve `S` → done, ready. Kod hiçbir yere yazılmaz.
  Future<bool> submitCode(String typed) async {
    final pc = _pc;
    if (pairPhase != PairPhase.enterCode || pc == null) return false;
    final g = _gen;
    if (!pc.checkCode(typed)) return _pairFailed(PairFail.wrongCode, 'Kod tutmadı: deneme bitti, P3 gönderilmedi');
    _log('Eşleşme: kod tuttu, saatte A bekleniyor');
    setPairPhase(PairPhase.pressA);
    try {
      final clock = Stopwatch()..start();
      ble91.PairResult? res;
      while (res == null) {
        final r = await _plainExchange(pc.p3(), _t.reply, g);
        _still(g);
        if (r == null) throw _PairStop(PairFail.connection, 'Saat onaya (P3) cevap vermedi');
        try {
          res = pc.reply(r);
        } on ble91.Wait {
          if (clock.elapsed >= _t.pressMax) throw _PairStop(PairFail.pressTimeout, '${_t.pressMax.inSeconds} sn içinde saatte A\'ya basılmadı');
          await Future<void>.delayed(_t.pressPoll);
          _still(g);
        }
      }
      _pc = null;
      final w = ble91.hexOf(res.wid);
      final store = peers;
      if (store == null) {
        res.k.fillRange(0, res.k.length, 0);
        throw _PairStop(PairFail.storeWrite, 'Eşleşme kaydı yazılamadı: kayıt deposu yok');
      }
      try {
        await store.put(res.wid, res.id, res.k);
      } catch (e) {
        _log('Eşleşme kaydı yazılamadı: ${e.runtimeType}');
        throw _PairStop(PairFail.storeWrite, 'Eşleşme kaydı telefona yazılamadı');
      } finally {
        res.k.fillRange(0, res.k.length, 0);
      }
      _log('Eşleşti: $w');
      pairedWid = w;
      _pairDone = true; // bundan sonraki her hata pairedNoSession
      onPaired?.call(w);
      _still(g);
      await _secure(store.get(res.wid)!, g);
      final st = await _firstStatus(g);
      _pairing = false;
      setPairPhase(PairPhase.done);
      await _becomeReady(st);
      return true;
    } on _Stale {
      return false;
    } catch (e) {
      if (_gen != g) return false;
      return _pairCaught(e);
    }
  }

  /// Eşleşmeyi iptal eder, bağlantıyı keser (saat kopmada denemeyi bitirir).
  void cancelPairing() {
    if (!_pairing) {
      if (pairPhase != PairPhase.idle) setPairPhase(PairPhase.idle); // biten denemenin sonucu temizlenir
      return;
    }
    _pairing = false;
    _pc = null;
    setPairPhase(PairPhase.idle);
    _log('Eşleşme iptal edildi');
    unawaited(disconnect(by: 'eşleşme iptal'));
  }

  Future<bool> _pairCaught(Object e) {
    if (_pairDone) return _pairFailed(PairFail.pairedNoSession, 'Eşleşti ama oturum kurulamadı: ${e is _LinkFail ? e.message : e.runtimeType}');
    if (e is _PairStop) return _pairFailed(e.fail, e.message);
    if (e is ble91.PairFailed) return _pairFailed(PairFail.rejected, 'Eşleşme başarısız (${e.reason})');
    if (e is _LinkFail) {
      final f = switch (e.error) {
        KernelError.oldKernel => PairFail.oldKernel,
        KernelError.unexpected || KernelError.needsPairing || KernelError.authFailed => PairFail.rejected,
        _ => PairFail.connection,
      };
      return _pairFailed(f, e.message);
    }
    return _pairFailed(PairFail.connection, 'Bağlantı hatası: $e');
  }

  Future<bool> _pairFailed(PairFail f, String message) async {
    _pairing = false;
    _pc = null;
    lastError = message;
    _log('Eşleşme bitti: $message');
    setPairPhase(PairPhase.failed, fail: f);
    await disconnect(by: 'eşleşme bitti: ${f.name}');
    return false;
  }

  /// "Saati unut": oturumda `K` `X`; saat "OK KX" derse yerel kayıt silinir ve true döner. false: saat silmedi ya da
  /// bağlı değil (yerel kayıt durur; çağıran kullanıcıya sorar) veya yerel kayıt silinemedi.
  Future<bool> forgetOnWatch() async {
    final w = _wid;
    final store = peers;
    if (!isReady || w == null || store == null) return false;
    final r = await command(KernelCommands.forgetMe());
    if (r != 'OK KX') {
      _log('Saat kaydı silmedi: ${r == null ? 'cevap yok' : _head(r, 'K')}');
      return false;
    }
    try {
      await store.remove(w);
    } catch (e) {
      _log('Yerel kayıt silinemedi: ${e.runtimeType}');
      return false;
    }
    _log('Saat bu cihazı unuttu; yerel kayıt silindi');
    return true;
  }

  // ------------------------------------------------------------------ kapanma ve yeniden bağlanma
  /// Bağlantıyı kapatır. Bekleyen bir bağlanma da işletim sisteminde iptal edilir (UniversalBle.disconnect): Dart
  /// tarafı vazgeçince istek sistemde açık kalırsa saat görünür görünmez bağlanır ve başka cihaza yayın yapmaz.
  /// [by]: kimin kapattığı, yalnız bağlantı günlüğü için.
  Future<void> disconnect({bool keepRetry = false, String by = 'uygulama'}) {
    _pairRun++; // açık kapatma: süren eşleşme akışı yeniden bağlanmaz
    return _close(keepRetry: keepRetry, by: by);
  }

  /// [keepPair]: pencere beklenirken kopan bağlantının artığı kapatılıyor; eşleşme denemesi sürer (failed olmaz).
  Future<void> _close({bool keepRetry = false, String by = 'uygulama', bool keepPair = false}) async {
    if (!keepRetry) _retry?.cancel();
    final g = ++_gen; // bekleyen akışlar (bağlanma, eşleşme, komut) hemen bayatlar, bu bağlantıya bir daha dokunmaz
    final id = deviceId;
    _log('Kapatma ($by): ${id ?? 'bağlantı yok'}${keepRetry ? ', yeniden denenecek' : ''}');
    final subs = [..._subs];
    _subs.clear();
    for (final s in subs) {
      await s.cancel();
    }
    if (id != null) {
      final clock = Stopwatch()..start();
      try {
        await _ble.disconnect(id);
      } catch (e) {
        _log('Kapatma hatası: $id ${e.runtimeType}');
      }
      if (clock.elapsedMilliseconds >= 1000) _log('Kapatma uzun sürdü: $id ${clock.elapsedMilliseconds} ms');
    }
    if (g != _gen) return; // bu arada başka bir kapatma bitirdi; onun ardından açılmış bağlantıya dokunulmaz
    _finish(retry: keepRetry, keepPair: keepPair);
  }

  /// Uygulama kapanıyor (macOS: Çık, son pencere; main.dart onExitRequested). Yeniden deneme durur, bağlı ya da bekleyen
  /// saat bağlantısı kapatılır: işletim sistemi uygulamasız bir bağlantıyı tutmasın. Bundan sonra bağlanılmaz.
  Future<void> shutdown() async {
    _closing = true;
    _retry?.cancel();
    await disconnect(by: 'uygulama kapanıyor');
  }

  bool _closing = false;

  /// Saatle bağlantı istenmeden koptu: kendisi düştü (uzaklaşma, saat kapandı) ya da saat cevap vermediği için
  /// uygulama kesti. Mac kilidi dinler.
  void Function()? onDropped;

  /// Saat cevap vermiyor: bağlantı kesilip yeniden kurulur.
  void _renew() {
    if (!isReady) return;
    unawaited(disconnect(keepRetry: true, by: 'saat cevap vermiyor'));
    onDropped?.call();
  }

  /// Oturum bozuldu (çerçeve açılamadı, ERR Z, 533 baytı aşan parça): bağlantı yenilenir.
  void _broken(String why) {
    if (state == KernelState.idle) return;
    final wasReady = isReady;
    _sess?.close();
    _log('$why: oturum kapandı, bağlantı yenileniyor');
    unawaited(disconnect(keepRetry: true, by: 'oturum bozuldu'));
    if (wasReady) onDropped?.call();
  }

  void _dropped() {
    if (state == KernelState.idle) return;
    final wasReady = isReady;
    final id = deviceId;
    for (final s in _subs) {
      unawaited(s.cancel());
    }
    _subs.clear();
    _log('Bağlantı kesildi: ${id ?? '?'} (saat ya da sistem kopardı); bağlantı nesnesi kapatılıyor');
    // Eski bağlantı nesnesi kapatılır; yeniden bekleme temiz bir bağlantıyla açılır (_scheduleRetry).
    if (id != null) unawaited(_ble.disconnect(id).catchError((_) {}));
    _finish(retry: true, keepPair: _windowPolling);
    if (wasReady) onDropped?.call();
  }

  /// [keepPair]: süren eşleşme denemesi bitirilmez (pencere beklenirken kopma: startPairing yeniden bağlanır).
  void _finish({required bool retry, bool keepPair = false}) {
    _gen++;
    final w = _waiting;
    _waiting = null;
    if (w != null && !w.isCompleted) w.completeError(StateError('bağlantı kesildi'));
    final p = _plainWait;
    _plainWait = null;
    if (p != null && !p.isCompleted) p.completeError(StateError('bağlantı kesildi'));
    final f = _flowWait;
    _flowWait = null;
    if (f != null && !f.isCompleted) f.completeError(StateError('bağlantı kesildi'));
    _sess?.close(); // oturum anahtarları silinir
    _sess = null;
    _rx.clear();
    _mtu = 23;
    _wid = null;
    deviceId = null;
    if (_pairActive && keepPair) {
      _log('Eşleşme: pencere beklenirken bağlantı kapandı, deneme sürüyor');
    } else if (_pairActive) {
      // Eşleşme sürerken bağlantı koptu: saat de denemeyi bitirdi (N5).
      _pairing = false;
      _pc = null;
      lastError = _pairDone ? 'Eşleşti ama oturum kurulmadan bağlantı koptu' : 'Eşleşme sırasında bağlantı koptu';
      pairFail = _pairDone ? PairFail.pairedNoSession : PairFail.connection;
      pairPhase = PairPhase.failed;
      _log('Eşleşme aşaması: failed (${pairFail!.name}): $lastError');
    }
    _set(KernelState.idle);
    if (retry) _scheduleRetry();
  }

  /// Bluetooth açılınca (kapalıyken bekleyen) yeniden bağlanmayı hemen dener. Bir kez çağrılır (main).
  void watchBluetooth() {
    AvailabilityState? last;
    _avail ??= UniversalBle.availabilityStream.listen((s) {
      if (s != last) _log('Bluetooth: ${s.name}');
      last = s;
      _btOn = s == AvailabilityState.poweredOn;
      if (s == AvailabilityState.poweredOn) _quickFail = false;
      if (s == AvailabilityState.poweredOn && state == KernelState.idle && autoReconnect && !_halted && !_pairing && !_disposed && !_closing) {
        _retry?.cancel();
        _retryDelay = 5;
        unawaited(connect());
      }
    }, onError: (_) {});
  }

  /// Güncelleyici işini bitirince ya da uygulama öne gelince: bağlı değilse kısa süre sonra yeniden dener.
  void retrySoon() {
    if (isReady) return;
    _retryDelay = 5;
    _scheduleRetry();
  }

  void _scheduleRetry() {
    if (!autoReconnect || _disposed || _halted || _pairing || _closing) return;
    _retry?.cancel();
    // Bekleyen bağlantı tarama yapmaz, pil harcamaz: hep kısa aralıkla yeniden açılır. Tarama yolu seyrelir.
    if (!_btOn) return; // Bluetooth açılınca watchBluetooth yeniden başlatır
    final direct = onlyId != null && _directOk && !_quickFail;
    _retry = Timer(Duration(seconds: direct ? 3 : _retryDelay), () => unawaited(connect()));
    if (!direct) _retryDelay = nextRetryDelay(_retryDelay);
  }

  /// Telefon pili için: 5 sn'den 60 sn'ye ikiye katlanır, sonra 5 dk'ya kadar yavaşlar (her deneme 15 sn tarar).
  /// Saat 2 saat telefonsuz kalınca radyosunu kapatır; o sırada sık taramak boşuna. Uygulama öne gelince
  /// ya da Bluetooth açılınca bekleme 5 sn'ye döner.
  static int nextRetryDelay(int s) => s < 60 ? s * 2 : (s * 3 ~/ 2).clamp(60, 300);

  // ------------------------------------------------------------------ gelen bildirimler
  static bool _starts(List<int> b, String p) {
    if (b.length < p.length) return false;
    for (var i = 0; i < p.length; i++) {
      if (b[i] != p.codeUnitAt(i)) return false;
    }
    return true;
  }

  static bool _isFlow(List<int> b) => b.length == 4 && _starts(b, 'OK +');

  /// Günlükte cevabın başı yazılabilen komutlar: cevapları gizli bilgi taşımaz (S durum, K saat kaydı silme, T saat).
  /// 2F, HA anahtarı, kayıp numarası, modül verisi gibi gizli olabilen cevaplar için kullanılmaz: listede olmayan komutta
  /// yalnız boy yazılır.
  static const Set<String> _headCmds = {'S', 'K', 'T'};

  /// Şifreli oturumdan açılmış cevabın günlük için kısa hali: yalnız [_headCmds]'teki komutlarda ve yalnız komut harfi ya
  /// da OK/ERR kodu (ilk alan, en çok 12 karakter); başka her şeyde yalnız boy. İçerik günlüğe girmez.
  static String _head(String r, String cmd) {
    final n = '(${r.length} karakter)';
    if (!_headCmds.contains(cmd)) return n;
    final f = r.split('|').first;
    final code = r.startsWith('OK $cmd') || r.startsWith('ERR ') || f == cmd;
    return code ? '${f.length > 12 ? f.substring(0, 12) : f} $n' : n;
  }

  @visibleForTesting
  static String headForLog(String r, String cmd) => _head(r, cmd);

  /// Kayıt için kısa gösterim (açık satırlar; gizli değer taşımaz).
  static String _show(List<int> b) => latin1.decode(b.length > 40 ? b.sublist(0, 40) : b);

  /// Bildirim (ham bayt). Oturum varken (el sıkışması dahil) saatin '+'/'=' parçaları birleştirilir; parça olmayan
  /// bildirim arabelleği boşaltır (ble_app.c gibi). Birleşik mesaj 533 baytı aşarsa oturum kapanır.
  void _onBytes(Uint8List b) {
    if (_sess == null || b.isEmpty || (b[0] != 0x2B && b[0] != 0x3D)) {
      _rx.clear();
      _onMessage(b);
      return;
    }
    if (_rx.length + b.length - 1 > ble91.kFrameMax) {
      _rx.clear();
      _broken('Saatten gelen parçalı mesaj 533 baytı aştı');
      return;
    }
    _rx.add(Uint8List.sublistView(b, 1));
    if (b[0] == 0x3D) _onMessage(_rx.takeBytes());
  }

  void _onMessage(Uint8List m) {
    final s = _sess;
    if (s != null && s.isOpen) {
      // Oturumda: her 'Z' çerçevesi geliş sırasıyla açılır (sayaç). Şifresiz satırlar yok sayılır; yalnız 'OK +'
      // (akış denetimi) ve 'ERR Z' (oturum kapandı) işlenir (N4).
      if (m.isNotEmpty && m[0] == 0x5A) {
        final Uint8List pt;
        try {
          pt = s.unseal(m);
        } on ble91.ProtoError {
          _broken('Saatten gelen şifreli çerçeve doğrulanamadı');
          return;
        }
        _onLine(latin1.decode(pt));
        return;
      }
      switch (s.plain(m)) {
        case ble91.PlainLine.flow:
          _flowDone();
        case ble91.PlainLine.errz:
          _broken('Saat oturumu kapattı (ERR Z)');
        case null:
          if (kDebugMode) _log('saat → (şifresiz, yok sayıldı) ${_show(m)}');
      }
      return;
    }
    if (s != null && s.state == ble91.SessionState.closed) return; // oturum bozuldu; bağlantı kapanıyor
    // Oturumdan önce (selam, eşleşme, el sıkışması): açık cevaplar.
    if (_isFlow(m)) {
      _flowDone();
      return;
    }
    final w = _plainWait;
    if (w != null && !w.isCompleted && _plainAccept(m)) {
      _plainWait = null;
      w.complete(m);
    }
    // Beklenmeyen açık satırlar (geç gelen selam, bayat cevap) atlanır: saat oturumsuz olay göndermez.
  }

  bool _plainAccept(Uint8List m) {
    if (_wantHello) return _starts(m, 'H|') || _starts(m, 'ERR');
    if (_starts(m, 'H|') || _starts(m, 'J|') || (m.isNotEmpty && m[0] == 0x21)) return false; // geç selam, olay
    return true;
  }

  void _flowDone() {
    final f = _flowWait;
    _flowWait = null;
    if (f != null && !f.isCompleted) f.complete();
  }

  /// Açılmış düz metin: beklenen komutun cevabıysa onu tamamlar, değilse olay olarak yayımlanır.
  void _onLine(String line) {
    final w = _waiting;
    // "J|…" modülden gelen olaydır, cevap değil. Beklenen komutun cevabı olmayan satır (zaman aşımından sonra
    // gelen eski cevap) bir sonraki komuta yanlışlıkla eşlenmesin diye atlanır.
    if (w != null && !w.isCompleted && !line.startsWith('J|') && answers(line, _expect)) {
      _waiting = null;
      w.complete(line);
    } else {
      _log('saat → ${line.startsWith('O|') ? '(sahip kartı, ${line.length} karakter)' : line}'); // kartın içeriği günlüğe girmez
      if (!kDebugMode && line.startsWith('J|') && line.length >= 7) debugPrint('[BLE91] olay ${line.substring(0, 7)}');
      _events.add(line);
    }
  }

  /// Çekirdeğin cevapları komut harfiyle başlar: "OK c…", "ERR c…" ya da "c…" (ör. "S|", "V|", "Y|…").
  /// Komutu tanımayan ya da paketi taşan çekirdek "ERR ?" / "ERR LONG" der.
  static bool answers(String line, String c) {
    if (line == 'ERR ?' || line.startsWith('ERR LONG')) return true;
    if (line.startsWith('OK ') || line.startsWith('ERR ')) return line.startsWith('OK $c') || line.startsWith('ERR $c');
    return line.startsWith(c);
  }

  // ------------------------------------------------------------------ gönderme
  /// Tek yazmanın boyu: MTU - 3, en az 20, saatin RX tamponundan (200) büyük değil.
  int get _piece => max(20, min(_mtu - 3, 200));

  /// Mesajı yazar; tek yazmaya sığmıyorsa '+' (ara) ve '=' (son) önekli parçalarla, her ara parçadan sonra 'OK +'
  /// beklenir. Oturumda mesaj mühürlü çerçevedir (bölme çerçeve düzeyinde, şifrelemenin altında).
  Future<void> _send(String id, Uint8List data, Duration timeout) async {
    final n = _piece;
    if (data.length <= n) {
      await _ble.write(id, data, timeout: timeout);
      return;
    }
    for (var o = 0; o < data.length; o += n - 1) {
      final end = min(o + n - 1, data.length);
      final last = end == data.length;
      final part = Uint8List(end - o + 1)
        ..[0] = last ? 0x3D : 0x2B
        ..setRange(1, end - o + 1, data, o);
      if (last) {
        await _ble.write(id, part, timeout: timeout);
        return;
      }
      final f = _flowWait = Completer<void>();
      f.future.ignore();
      try {
        await _ble.write(id, part, timeout: timeout);
        await f.future.timeout(_t.flow);
      } finally {
        if (identical(_flowWait, f)) _flowWait = null;
      }
    }
  }

  /// Açık komut (H, P1-P3, A1, A2): şifresiz gider, cevabı ham satır; cevap yoksa ya da bağlantı gittiyse null.
  Future<Uint8List?> _plainExchange(Uint8List data, Duration timeout, int g, {bool hello = false}) async {
    final id = deviceId;
    if (id == null || g != _gen) return null;
    _wantHello = hello;
    final w = _plainWait = Completer<Uint8List>();
    w.future.ignore(); // yazma sürerken bağlantı koparsa (_finish hatayla bitirir) yakalanmamış hata sayılmasın
    try {
      await _send(id, data, timeout);
      return await w.future.timeout(timeout);
    } catch (_) {
      return null;
    } finally {
      if (identical(_plainWait, w)) _plainWait = null;
      if (hello) _wantHello = false;
    }
  }

  String _expect = '';

  /// Düz metni mühürler, gönderir, açılmış cevabı bekler. Mühürleme ile yazma arasında bekleme yok (sayaç sırası).
  Future<String?> _sealedExchange(Uint8List pt, Duration timeout, String expect) async {
    final id = deviceId;
    final s = _sess;
    if (id == null || s == null || !s.isOpen) return null;
    final Uint8List frame;
    try {
      frame = s.seal(pt);
    } on ble91.Forbidden catch (e) {
      _log('Komut oturumda gönderilemez (${e.reason})');
      return null;
    } on ble91.ProtoError catch (e) {
      _broken('Komut mühürlenemedi (${e.reason})');
      return null;
    }
    _expect = expect;
    final w = _waiting = Completer<String>();
    w.future.ignore(); // yazma sürerken kopma: yakalanmamış hata sayılmasın (cevap yine aşağıda beklenir)
    try {
      await _send(id, frame, timeout);
      return await w.future.timeout(timeout);
    } catch (_) {
      if (identical(_waiting, w)) _waiting = null;
      return null;
    }
  }

  /// Komutu şifreli gönderir, cevabı bekler. Bağlı değilse, komut oturumda gönderilemiyorsa (F5, 512 baytı aşıyor)
  /// ya da cevap gelmezse null. Komutlar sıraya girer; uzun çerçeve '+'/'=' ile bölünür.
  Future<String?> command(Uint8List cmd, {Duration timeout = const Duration(seconds: 5)}) {
    if (cmd.isEmpty || cmd.length > ble91.kPtMax || ble91.f5Forbidden(cmd)) {
      _log('Komut oturumda gönderilemez (${cmd.length} bayt)');
      return Future.value(null);
    }
    final done = Completer<String?>();
    Future<void> run() async {
      if (!isReady) {
        done.complete(null);
        return;
      }
      String? reply;
      try {
        reply = await _sealedExchange(cmd, timeout, String.fromCharCode(cmd[0]));
      } finally {
        if (!done.isCompleted) done.complete(reply);
      }
      _noteReply(reply != null);
    }

    // Kuyruk hiçbir durumda ölmez ya da takılmaz: bir komutun hatası ya da bitmeyen bir yazma sonrakileri
    // bekletmez (eskiden hata kuyruğu kalıcı bozuyordu, uygulama yeniden açılana kadar komut gitmiyordu).
    final pieces = (cmd.length + ble91.kFrameMin) ~/ (_piece - 1) + 1;
    final limit = timeout * 2 + Duration(seconds: 10 + _t.flow.inSeconds * pieces);
    _queue = _queue
        .then((_) => run())
        .timeout(
          limit,
          onTimeout: () {
            _log('Komut takıldı: bağlantı yenileniyor');
            if (!done.isCompleted) done.complete(null);
            _renew(); // takılan yazma bir sonrakiyle karışmasın
          },
        )
        .catchError((Object e) {
          _log('Komut hatası: $e');
          if (!done.isCompleted) done.complete(null);
        });
    return done.future;
  }

  /// Bağlantı açık görünüp saat üst üste cevap vermiyorsa bağlantı yarı ölüdür (olaylar da gelmez):
  /// kapatılıp yeniden kurulur. Tek bir zaman aşımı yetmez (saat o an meşgul olabilir).
  int _missed = 0;
  void _noteReply(bool ok) {
    if (ok) {
      _missed = 0;
      return;
    }
    if (!isReady || ++_missed < 2) return;
    _missed = 0;
    _log('Saat iki komuta cevap vermedi: bağlantı yenileniyor');
    _renew();
  }

  // ------------------------------------------------------------------ hazır işler
  /// Saati telefonun yerel saatine ayarlar (bir sonraki saniyeye yuvarlar).
  Future<bool> syncTime() async {
    final now = DateTime.now();
    await Future<void>.delayed(Duration(milliseconds: 1000 - now.millisecond));
    return setTime(DateTime.now());
  }

  /// Saati verilen zamana ayarlar (elle ayar).
  Future<bool> setTime(DateTime t) async {
    final r = await command(KernelCommands.time(t));
    if (r != 'OK T') _log('Saat ayarlanamadı: ${r == null ? 'cevap yok' : _head(r, 'T')}');
    return r == 'OK T';
  }

  /// Altı alarm yeri (çekirdek 0.2.0-dev7). Eski çekirdek ya da bağlantı yoksa null.
  Future<List<WatchAlarm?>?> readAlarms() async => parseAlarms(await command(KernelCommands.alarms()));
  Future<bool> writeAlarms(List<WatchAlarm?> v) async => await command(KernelCommands.writeAlarms(v)) == 'OK C';

  /// Alarm ritmini saatte 2 sn çalar.
  Future<bool> playTune(int tune) async => await command(KernelCommands.playTune(tune)) == 'OK C';

  /// Kronometre ve geri sayım: [cmd] verilmezse yalnız durum okunur.
  /// Son 'X' komutunu saat "ERR X" ile reddetti mi (dev18'de ST kapalıyken başlatma reddedilir).
  bool runRefused = false;

  Future<WatchRun?> run([Uint8List? cmd]) async {
    final r = await command(cmd ?? KernelCommands.run());
    runRefused = r != null && r.startsWith('ERR X');
    return WatchRun.parse(r, DateTime.now());
  }

  Future<WatchStatus?> readStatus() async {
    final r = await command(KernelCommands.status());
    final st = r == null ? null : WatchStatus.parse(r);
    if (st != null) {
      status = st;
      notifyListeners();
    }
    return st;
  }

  Future<BatteryLedger?> readBattery() async {
    final r = await command(KernelCommands.battery());
    return r == null ? null : BatteryLedger.parse(r);
  }

  Future<AccelStatus?> readAccel() async {
    final r = await command(KernelCommands.accel());
    return r == null ? null : AccelStatus.parse(r);
  }

  Future<StoreStatus?> readStore() async {
    final r = await command(KernelCommands.store());
    return r == null ? null : StoreStatus.parse(r);
  }

  /// Saatteki ayarlar ve menü (çekirdek 0.2). Eski çekirdek "ERR ?" der: null.
  Future<KernelSettings?> readSettings() async {
    final r = await command(KernelCommands.settings());
    return r == null ? null : KernelSettings.parse(r);
  }

  /// Ayarları ve menü yerleşimini yazar; ikisi de onaylanırsa true.
  Future<bool> writeSettings(KernelSettings v) async {
    if (!v.valid || !menuLayoutOk(v.main, v.second)) return false;
    if (await command(KernelCommands.writeSettings(v)) != 'OK E') return false;
    return await command(KernelCommands.writeMenu(v.main, v.second)) == 'OK O';
  }

  /// Kayıp ekranındaki numarayı yazar. Numara saatten geri okunamaz.
  Future<bool> setLostNumber(String number) async {
    final c = KernelCommands.lostNumber(number);
    if (c == null) return false;
    return await command(c) == 'OK N';
  }

  /// Bağlı saat kayıp ekranı anahtarını biliyor mu. Eski çekirdek (dev17) 'W'den sonraki baytı yok sayıp kayıp
  /// denemesini kurar: ona 'W' + bayt hiç gitmez.
  bool get _lostSwitchOk => versionAtLeast(status?.version, kLostSwitchMin);

  /// Kayıp ekranını açar ya da kapatır (çekirdek 0.2.0-dev18). Eski çekirdekte gönderilmez, false.
  Future<bool> setLostSwitch(bool on) async => _lostSwitchOk && await command(KernelCommands.lostSwitch(on)) == 'OK W';

  /// Kayıp ekranı ayarı ve numaranın saatte olup olmadığı. Eski çekirdek ya da bağlantı yoksa null (gönderilmez).
  Future<LostSwitch?> readLostSwitch() async => _lostSwitchOk ? LostSwitch.parse(await command(KernelCommands.lostQuery())) : null;

  // ------------------------------------------------------------------ saatin ışığı (çekirdek 0.2.0-dev22)
  /// Bağlı saat 'G' 'L' ve 'E' 'L'yi bilir mi. Eskisine ışık komutu gitmez.
  bool get lightOk => versionAtLeast(status?.version, kLightMin);

  /// Saatin ışığı ('G' 'L'): süre sırası (0..3) ve renk (0..6). dev22'den eskide komut gönderilmez (null); bozuk cevap ya da
  /// bağlantı yoksa null.
  Future<({int dur, int color})?> readLight() async => lightOk ? parseLight(await command(KernelCommands.lightGet())) : null;

  /// Saatin ışığını yazar ('E' 'L'); saat "OK EL" derse true. dev22'den eskide ya da değer sınır dışıysa gönderilmez: false.
  Future<bool> writeLight(int dur, int color) async {
    if (!lightOk || dur < 0 || dur >= kLightSeconds.length || color < 0 || color >= kLightColors) return false;
    return await command(KernelCommands.lightSet(dur, color)) == 'OK EL';
  }

  // ------------------------------------------------------------------ sahip kartı (çekirdek 0.2.0-dev19)
  /// Bağlı saat sahip kartını biliyor mu. Eski çekirdeğe hiçbir sahip komutu gitmez.
  bool get ownerOk => versionAtLeast(status?.version, kOwnerMin);

  /// Oturumda şifreli 'O' '?' (oturumda şifresiz satırlar yok sayılır). Eski çekirdek, bağlantı yok ya da cevap
  /// çözülemezse null.
  Future<OwnerCard?> readOwner() async => ownerOk ? OwnerCard.parse(await command(KernelCommands.ownerRead())) : null;

  /// Kartın bir alanını yazar (boş değer siler). Uygulama göndermeden saatin denetimini yapar: uymuyorsa gönderilmez.
  Future<OwnerWrite> writeOwnerField(OwnerField field, String value) async {
    if (!ownerOk) return OwnerWrite.unsupported;
    final c = KernelCommands.ownerWrite(field, value);
    if (c == null) return OwnerWrite.invalid;
    return ownerWriteResult(await command(c));
  }

  /// Eşleşmemiş cihaz (saati bulan kişi): saate oturumsuz bağlanır, selamdaki sürüm [kOwnerMin] ve üstüyse açık 'O' '?'
  /// gönderir, sonra bağlantıyı kapatır. Eski çekirdek, cevapsız saat ya da bozuk cevap: null (eski saate 'O' gitmez).
  /// Bağlıysa önce kapatılır. Bu sırada bağlantı başka biri tarafından kapatılırsa (vazgeç, eşleşme) sessizce null.
  /// Kartın içeriği günlüğe yazılmaz.
  Future<OwnerCard?> peekOwner(String id) async {
    if (state != KernelState.idle) await disconnect(by: 'sahip kartı okunacak');
    final g = _gen;
    OwnerCard? card;
    try {
      await _open(id, g);
      final h = await _greet(g);
      if (!versionAtLeast(h.ver, kOwnerMin)) {
        _log('Sahip kartı: saat ${h.ver}, kartı bilmiyor; okunmadı');
        return null;
      }
      final r = await _plainExchange(KernelCommands.ownerRead(), _t.reply, g);
      _still(g);
      card = r == null ? null : OwnerCard.parseBytes(r);
      _log('Sahip kartı: ${card == null ? 'okunamadı' : (card.isEmpty ? 'boş' : 'dolu')}');
      return card;
    } catch (e) {
      if (_gen == g) _log('Sahip kartı okunamadı: ${e is _LinkFail ? e.message : e.runtimeType}');
      return null;
    } finally {
      if (_gen == g) await disconnect(by: 'sahip kartı okundu');
    }
  }

  // ------------------------------------------------------------------ modüller (çekirdek 0.2)
  /// Bağlı saat sayfalı, uid'li listeyi ve hedef yuvayı biliyor mu (çekirdek 0.2.0-dev18).
  bool get modulesPaged => versionAtLeast(status?.version, kModulesPagedMin);

  /// Saatteki modüller (yuva -> modül). dev18'de bütün sayfalar okunup birleşir; eski çekirdekte tek istek. Eski çekirdek,
  /// bozuk ya da eksik liste ya da bağlantı yoksa null.
  Future<Map<int, WatchModule>?> readModules() async => (await readModulePages(command, paged: modulesPaged))?.modules;

  /// İmzalı modülü yükler. Başarıda null, yoksa saatin cevabı. Bilet doğrulaması 1-3 sn sürer. [slot]: hedef yuva
  /// (yalnız dev18 ve API 2 modülde gönderilir; yoksa çekirdek biletteki kimliğe, tercih edilen yuvaya kurar).
  Future<String?> installModule(ModuleBundle b, {void Function(int done, int total)? progress, int? slot}) {
    final target = modulesPaged && b.api == 2 ? slot : null;
    _log('Modül ${b.id} yükleniyor (${b.image.length} bayt${target == null ? '' : ', yuva $target'})');
    return uploadModule(
      b,
      (c) => command(c, timeout: Duration(seconds: c[1] == 0x54 ? 20 : 5)),
      progress: progress,
      slot: target,
    );
  }

  /// Saat 'Y' 'I'yı bilir mi (dev20).
  bool get moduleInfoOk => versionAtLeast(status?.version, kModuleInfoMin);

  /// Yuvanın kaydı ve başlığı ('Y' 'I'). dev20'den eskide komut gönderilmez (null); boş yuva, bozuk cevap ya da başka
  /// yuvanın cevabı da null.
  Future<ModuleInfo?> readModuleInfo(int slot) async {
    if (!moduleInfoOk || slot < 0 || slot >= kModuleSlots) return null;
    final i = ModuleInfo.parse(await command(KernelCommands.moduleInfo(slot)) ?? '');
    return i != null && i.slot == slot ? i : null;
  }

  /// Saat açık modülde önce onayı, sonra veriyi bilir mi (dev22). Eskisinde bugünkü sıra (önce veri, sonra A).
  bool get approveFirstOk => versionAtLeast(status?.version, kApproveFirstMin);

  /// Başka yazarın açık modülünü yükler (saatte kısa A onayı gerekir): ayrıntı için [uploadOpenModule]. 'Y' 'T' en çok
  /// 20 sn bekler (doğrulama 1-3 sn). Sıra saat sürümüne göre ([approveFirstOk]): dev22'de [onWaiting] bilet doğrulanınca
  /// (parmak izi saatte, veri gitmedi), [onSending] A'dan sonra veri gönderilmeden önce; eskisinde [onWaiting] görüntü
  /// saatteyken, [onSending] çağrılmaz.
  Future<(OpenInstall, String?)> installOpenModule(
    OpenModule m, {
    required int slot,
    void Function(int done, int total)? progress,
    void Function()? onWaiting,
    void Function()? onSending,
  }) {
    final first = approveFirstOk;
    _log('Açık modül yükleniyor (${m.image.length} bayt, yuva $slot, ${first ? 'önce onay sonra veri' : 'önce veri sonra onay'})');
    return uploadOpenModule(
      m,
      (c) => command(c, timeout: Duration(seconds: c[1] == 0x54 ? 20 : 5)),
      slot: slot,
      paged: modulesPaged,
      approveFirst: first,
      progress: progress,
      onWaiting: onWaiting,
      onSending: onSending,
    );
  }

  // ------------------------------------------------------------------ yabancı modun ayarları (çekirdek 0.2.0-dev21)
  /// Saat 'Y' 'S', 'Y' 'G' ve 'Y' 'M'yi bilir mi. Eskisine bu komutların hiçbiri gitmez.
  bool get modSettingsOk => versionAtLeast(status?.version, kModSettingsMin);

  /// Yabancı yuvanın 6. anahtarı ('Y' 'G'): baytlar, anahtar yoksa 0 bayt. dev21'den eskide komut gönderilmez (null); bozuk
  /// cevap, başka yuvanın cevabı, "ERR YG" ya da bağlantı yoksa null.
  Future<Uint8List?> readModSettings(int slot) async {
    if (!modSettingsOk || slot < 0 || slot >= kModuleSlots) return null;
    return parseModSettings(await command(KernelCommands.modSettingsGet(slot)), slot);
  }

  /// Yabancı yuvanın 6. anahtarına yazar ('Y' 'S'). [v] yalnız encodeSettings'in çıktısı (0 bayt siler). dev21'den eskide,
  /// yuva aralık dışıysa ya da 60 bayttan uzunsa gönderilmez: refused.
  Future<SettingsWrite> writeModSettings(int slot, Uint8List v) async {
    if (!modSettingsOk || slot < 0 || slot >= kModuleSlots || v.length > kSettingsMax) return SettingsWrite.refused;
    return settingsWriteResult(await command(KernelCommands.modSettingsSet(slot, v)));
  }

  /// Yabancı yuvanın manifest JSON'u ('Y' 'M', [readManifestJson]): baytlar, blok yoksa 0 bayt. dev21'den eskide komut
  /// gönderilmez (null); okuma yarıda kalırsa null. Doğrulanmamıştır: ModManifest.fromBytes ve kimlik denetimi çağıranda.
  Future<Uint8List?> readModManifest(int slot) async {
    if (!modSettingsOk || slot < 0 || slot >= kModuleSlots) return null;
    return readManifestJson(command, slot);
  }

  Future<bool> deleteModule(int id) async => await command(KernelCommands.moduleDelete(id)) == 'OK YX';
  Future<bool> enableModule(int id) async => await command(KernelCommands.moduleEnable(id)) == 'OK YE';
  Future<bool> sendToModule(int id, List<int> data) async => await command(KernelCommands.toModule(id, data)) == 'OK J';

  @override
  void dispose() {
    _disposed = true;
    _retry?.cancel();
    unawaited(_avail?.cancel());
    unawaited(_events.close());
    unawaited(disconnect(by: 'kapanış'));
    super.dispose();
  }
}
