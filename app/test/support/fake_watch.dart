/// Yalnız test: Bluetooth'suz sahte BLE91 saati. BleTransport'u uygular; saat tarafını 5.1'in vektörlerle sınanmış
/// türetmeleriyle (ble91_proto.dart) Dart'ta yürütür. ble_app.c gibi davranır: gelen '+'/'=' parçaları birleştirir ve
/// ara parçaya "OK +" der (533 sınırı); 'Z' çerçevesini açar (oturum yoksa ERR AUTH, açılamazsa ERR Z); açık komutların
/// (H, P1-P3, A1, A2) cevabı her zaman şifresiz (N4); şifreli cevap 150 baytı aşarsa 149 baytlık '+'/'=' parçalarıyla.
/// Yazma ≤ min(MTU-3, 200), bildirim ≤ 150 bayt denetlenir.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as hash;
import 'package:ble91/kernel/ble91_proto.dart' as ble91;
import 'package:ble91/kernel/ble_fault.dart';
import 'package:ble91/kernel/ble_transport.dart';
import 'package:ble91/kernel/protocol.dart' show versionAtLeast, kLightMin;

enum _P { idle, sentP1, sentP2, confirmed }

class _Hs {
  _Hs(this.id, this.k, this.na2, this.nw2, this.ea, this.ew, this.ewp, this.ad);
  final Uint8List id, k, na2, nw2, ea, ew, ewp, ad;
}

String _hex(List<int> b) => ble91.hexOf(b);

class FakeWatch implements BleTransport {
  FakeWatch({List<int>? uid, this.mtu = 185, this.window = true, this.legacy = false}) : uid = Uint8List.fromList(uid ?? const [1, 2, 3, 4, 5, 6, 7, 8]);

  final Uint8List uid;
  late final Uint8List wid = ble91.wid(uid);
  String get widHex => _hex(wid);

  int mtu;

  /// Saatte eşleşme penceresi açık mı (00 yüzünde L uzun).
  bool window;

  /// Eski çekirdek: `H` ve bilinmeyen her şeye "ERR ?".
  bool legacy;

  /// Çekirdeğin sürümü (selamda ve 'S' cevabında).
  String version = '0.2.0-dev16';

  /// Açık 'O' '?'in (tam 2 bayt) ham cevabı (sahip kartı, UTF-8); null: çekirdek bilmiyor, "ERR AUTH".
  List<int>? openOwner;

  /// Saatin ışığı (dev22, core/light.h): süre sırası 0..3, renk 0..6; çekirdeğin light_init'i gibi 2 sn beyaz. Yalnız
  /// [version] [kLightMin] ve üstüyse 'G' 'L' ve 'E' 'L' (4 bayt) bunları okur ve yazar; eskisinde [handlers]a düşer.
  int lightDur = 1, lightColor = 6;

  /// 'E' 'L'ye "ERR EL" (depo yazılamadı gibi); değer değişmez.
  bool lightFails = false;

  /// Saatin kayıtları: id (onaltılık) → K.
  final Map<String, Uint8List> peers = {};

  // ---------------------------------------------------------------- kancalar
  /// Bu kadar A1'e "ERR A BUSY".
  int busyLeft = 0;

  /// 'K' 'X'e "ERR KX".
  bool forgetFails = false;

  /// Bir sonraki şifreli cevaptan önce şifreli olay / şifresiz satır.
  String? eventBeforeReply;
  String? plainBeforeReply;

  /// Bir sonraki connect bu Completer tamamlanana kadar bekler (bekleyen bağlantı).
  Completer<void>? nextConnectGate;

  /// disconnect bekleyen bağlanmaları hatayla bitirir (gerçek yığın gibi); false: bekleyen bağlanma sonra yine biter.
  bool disconnectCancelsConnect = true;

  /// Bir sonraki connect, işletim sistemindeki istek açık kalırken Dart tarafında süre dolmuş gibi hata verir
  /// (universal_ble'nin connect(timeout)'u yerel isteği iptal etmez).
  bool nextConnectTimesOut = false;

  /// İşletim sisteminde iptal edilmemiş bağlanma isteği olan kimlikler (sızıntı denetimi): disconnect siler.
  final Set<String> nativePending = {};

  /// Bütün disconnect çağrıları (bağlı olsun olmasın), sırayla.
  final List<String> disconnectCalls = [];

  /// P1 gelince cevap yerine bağlantıyı bırak (pencere açıldıktan sonra kopma).
  bool dropAtP1 = false;

  /// Bir sonraki servis keşfinde bağlantıyı bırak (bağlanır bağlanmaz kopma).
  bool dropOnNextDiscover = false;

  /// Tarama başlamasın (Bluetooth kapalı): findKernel hata atar.
  bool scanFails = false;

  /// Bir sonraki tarama bu Completer tamamlanana kadar sürer.
  Completer<void>? nextScanGate;
  int scans = 0;

  /// A1 cevabında bozuk TW / A2'ye "ERR A TAG".
  bool badTw = false, rejectA2 = false;

  /// Bir sonraki selam cevabından önce şifresiz satırlar (olay, bayat cevap).
  List<String> beforeHello = [];

  /// Bir sonraki şifreli bildirimin etiketini boz.
  bool corruptNext = false;

  /// "ERR P WAIT" verilince (test burada A'ya basabilir).
  void Function()? onWait;

  /// "OK +" bu kadar gecikir (bu sürede gelen yazma, akış denetimine uyulmadığını gösterir).
  Duration flowDelay = const Duration(milliseconds: 20);

  /// Şifreli komutların işleyicileri (ilk bayt → cevap). Yoksa: S, T, KX; gerisi "ERR ?".
  final Map<int, String Function(Uint8List pt)> handlers = {};

  // ---------------------------------------------------------------- kayıtlar
  final List<Uint8List> writes = [];

  /// Saatin açtığı şifreli komutlar (latin1).
  final List<String> received = [];
  int notificationSubs = 0;
  int connects = 0, disconnects = 0, p3Count = 0, a1Count = 0, flowViolations = 0, piecesSent = 0;
  final List<Uint8List> a1Eas = [];
  bool connected = false;

  /// Saatin ekranındaki kod (P2'den sonra).
  String? code;

  // ---------------------------------------------------------------- iç durum
  final _rnd = Random(7);
  final List<Completer<void>> _pendingConnects = [];
  StreamController<Uint8List>? _notif;
  StreamController<bool>? _conn;
  final _msg = BytesBuilder();
  bool _flowPending = false;

  _P _pst = _P.idle;
  Uint8List? _pa, _pw, _cw, _nw, _na, _dh;
  _Hs? _hs;
  Uint8List? _kaw, _kwa, _sessId;
  int _cin = 0, _cout = 0;
  bool get sessionOpen => _kaw != null;

  Uint8List _rand(int n) => Uint8List.fromList(List.generate(n, (_) => _rnd.nextInt(256)));

  static const status = 'S|0.2.0-dev16|2980|100|0|0|0|0|E|1765000000';

  // ---------------------------------------------------------------- BleTransport
  @override
  Future<void> connect(String id, {required Duration timeout, bool autoConnect = false}) async {
    nativePending.add(id);
    if (nextConnectTimesOut) {
      nextConnectTimesOut = false;
      throw TimeoutException('bağlanma süresi doldu', timeout);
    }
    final gate = nextConnectGate;
    nextConnectGate = null;
    if (gate != null) {
      _pendingConnects.add(gate);
      try {
        await gate.future;
      } finally {
        _pendingConnects.remove(gate);
      }
    }
    connects++;
    nativePending.remove(id); // istek bağlantıyla bitti
    if (connected) return; // aynı bağlantı: yeni bildirim akışı yok
    connected = true;
    _notif = StreamController<Uint8List>.broadcast();
    _conn = StreamController<bool>.broadcast();
  }

  @override
  Future<void> disconnect(String id) async {
    disconnectCalls.add(id);
    nativePending.remove(id);
    if (disconnectCancelsConnect) {
      for (final g in [..._pendingConnects]) {
        if (!g.isCompleted) g.completeError(StateError('bağlanma iptal edildi'));
      }
    }
    if (!connected) return;
    disconnects++;
    _lost();
  }

  /// Bağlantı kendiliğinden koptu (uzaklaşma).
  void dropLink() {
    if (!connected) return;
    _conn?.add(false);
    _lost();
  }

  /// Bağlantı kopma olayı gelmeden düştü (yazmalar hata verir, olay hiç gelmez).
  void dropSilently() {
    if (!connected) return;
    _lost();
  }

  void _lost() {
    connected = false;
    _msg.clear();
    _flowPending = false;
    if (_pst != _P.idle) {
      _wipeAttempt(); // deneme sürerken kopma: deneme biter, pencere kapanır (N5)
      window = false;
    }
    _endSession();
    _hs = null;
  }

  @override
  Stream<bool> connectionStream(String id) => _conn!.stream;

  @override
  Future<void> discoverServices(String id) async {
    if (dropOnNextDiscover) {
      dropOnNextDiscover = false;
      dropLink();
    }
  }

  @override
  Future<int> requestMtu(String id, int mtu) async => this.mtu;

  @override
  Stream<Uint8List> notifications(String id) {
    notificationSubs++;
    return _notif!.stream;
  }

  @override
  Future<void> subscribe(String id) async {}

  @override
  Future<void> write(String id, Uint8List data, {Duration? timeout}) async {
    if (!connected) throw StateError('bağlı değil');
    final limit = min(mtu - 3, 200);
    if (data.length > limit) throw StateError('yazma ${data.length} bayt, sınır $limit');
    if (_flowPending) flowViolations++; // önceki ara parçanın "OK +"u beklenmeden yazıldı
    final d = Uint8List.fromList(data);
    if (d.isNotEmpty && d[0] == 0x2B) _flowPending = true;
    writes.add(d);
    unawaited(Future(() => _rx(d)));
  }

  /// Taramada görünen kimlik (adres değişince farklı).
  String seenAs = 'fake';

  @override
  Future<String?> findKernel(String? only, Duration timeout, {bool fallback = false}) async {
    scans++;
    if (scanFails) throw StateError('Bluetooth kapalı');
    final gate = nextScanGate;
    nextScanGate = null;
    if (gate != null) await gate.future;
    return only == null || only == seenAs || fallback ? seenAs : null;
  }

  /// Testin verdiği işletim sistemi hatası (ekranın hata dili için).
  BleFault? fault;

  @override
  BleFault? faultOf(String id) => fault;

  // ---------------------------------------------------------------- saat tarafı
  void _notify(List<int> b) {
    if (b.length > 150) throw StateError('bildirim ${b.length} bayt');
    if (connected) _notif?.add(Uint8List.fromList(b));
  }

  void _raw(String s) => _notify(latin1.encode(s));

  /// Test: saatin şifreli olayı.
  void event(String line) => _sealed(line);

  /// Test: araya sokulan şifresiz satır / ham bildirim.
  void injectPlain(String line) => _raw(line);
  void injectRaw(List<int> b) => _notify(b);

  /// Test: saat oturumu kapattı.
  void sendErrZ() {
    _endSession();
    _raw('ERR Z');
  }

  void pressA() {
    if (_pst == _P.sentP2) _pst = _P.confirmed;
  }

  void _sealed(String line) {
    if (!sessionOpen) return;
    _cout++;
    final f = ble91.seal(_kwa!, _cout, latin1.encode(line));
    if (corruptNext) {
      f[f.length - 1] ^= 1;
      corruptNext = false;
    }
    if (f.length <= 150) {
      _notify(f);
      return;
    }
    for (var o = 0; o < f.length;) {
      final k = min(149, f.length - o);
      _notify([if (o + k < f.length) 0x2B else 0x3D, ...f.sublist(o, o + k)]);
      piecesSent++;
      o += k;
    }
  }

  void _endSession() {
    _kaw = _kwa = _sessId = null;
    _cin = _cout = 0;
  }

  void _rx(Uint8List d) {
    if (!connected || d.isEmpty) return;
    Uint8List b;
    if (d[0] == 0x2B || d[0] == 0x3D) {
      if (_msg.length + d.length - 1 > 533) {
        _msg.clear();
        _flowPending = false;
        if (sessionOpen) {
          _endSession();
          _raw('ERR Z');
        } else {
          _raw('ERR LONG');
        }
        return;
      }
      _msg.add(d.sublist(1));
      if (d[0] == 0x2B) {
        Future<void>.delayed(flowDelay, () {
          _flowPending = false;
          _raw('OK +');
        });
        return;
      }
      b = _msg.takeBytes();
    } else {
      _msg.clear();
      b = d;
    }
    if (b[0] == 0x5A) {
      if (!sessionOpen) return _raw('ERR AUTH');
      final r = ble91.unseal(_kaw!, b);
      if (r == null || r.$1 != _cin + 1 || ble91.f5Forbidden(r.$2)) {
        _endSession();
        return _raw('ERR Z');
      }
      _cin = r.$1;
      return _command(r.$2);
    }
    _open(b);
  }

  void _open(Uint8List b) {
    if (legacy) return _raw('ERR ?');
    if (b.length == 1 && b[0] == 0x48) {
      for (final l in beforeHello) {
        _raw(l);
      }
      beforeHello = [];
    }
    if (b.length == 1 && b[0] == 0x48) return _raw('H|1|$version|$widHex|${window ? 1 : 0}|${sessionOpen ? 1 : 0}');
    if (b.length == 2 && b[0] == 0x4F && b[1] == 0x3F && openOwner != null) return _notify(openOwner!);
    if (b[0] == 0x50) {
      if (sessionOpen || _hs != null) return _raw('ERR P STATE');
      return _pair(b);
    }
    if (b[0] == 0x41 && b.length >= 2 && (b[1] == 0x31 || b[1] == 0x32)) return _auth(b);
    _raw('ERR AUTH');
  }

  void _wipeAttempt() {
    _pst = _P.idle;
    _pa = _pw = _cw = _nw = _na = _dh = null;
    code = null;
  }

  void _pair(Uint8List b) {
    final op = b.length >= 2 ? b[1] : 0;
    if (op == 0x31 && b.length == 34 && _pst == _P.idle) {
      if (!window) return _raw('ERR P CLOSED');
      if (dropAtP1) {
        dropAtP1 = false;
        return dropLink();
      }
      _pa = b.sublist(2);
      final skw = _rand(32);
      _nw = _rand(16);
      _pw = ble91.x25519Base(skw);
      _dh = ble91.x25519(skw, _pa!);
      _cw = ble91.commit(_nw!, _pw!, _pa!);
      _pst = _P.sentP1;
      return _raw('P1|${_hex(_pw!)}|${_hex(_cw!)}');
    }
    if (op == 0x32 && b.length == 18 && _pst == _P.sentP1) {
      _na = b.sublist(2);
      code = ble91.sas(wid, _pa!, _pw!, _na!, _nw!);
      _pst = _P.sentP2;
      return _raw('P2|${_hex(_nw!)}');
    }
    if (op == 0x33 && b.length == 18 && (_pst == _P.sentP2 || _pst == _P.confirmed)) {
      p3Count++;
      if (_pst == _P.sentP2) {
        _raw('ERR P WAIT');
        onWait?.call();
        return;
      }
      final (k, id) = ble91.pairKey(wid, _dh!, _pa!, _pw!, _na!, _nw!);
      if (!ble91.ctEqual(b.sublist(2), ble91.tag(k, 'CONF_A'))) {
        _wipeAttempt();
        window = false;
        return _raw('ERR P TAG');
      }
      peers[_hex(id)] = k;
      _wipeAttempt();
      window = false;
      return _raw('P3|${_hex(ble91.tag(k, 'CONF_W'))}');
    }
    _wipeAttempt();
    window = false;
    _raw('ERR P STATE');
  }

  void _auth(Uint8List b) {
    if (sessionOpen) return _raw('ERR A STATE');
    if (b[1] == 0x31) {
      if (b.length != 58) return _raw('ERR A STATE');
      a1Count++;
      a1Eas.add(b.sublist(26, 58));
      if (busyLeft > 0) {
        busyLeft--;
        return _raw('ERR A BUSY');
      }
      final id = b.sublist(2, 10), na2 = b.sublist(10, 26), ea = b.sublist(26, 58);
      final k = peers[_hex(id)];
      if (k == null) {
        _hs = null;
        return _raw('ERR A UNKNOWN');
      }
      final nw2 = _rand(16), ew = _rand(32);
      final ewp = ble91.x25519Base(ew);
      final ad = Uint8List.fromList([...id, ...na2, ...nw2, ...ea, ...ewp]);
      _hs = _Hs(id, k, na2, nw2, ea, ew, ewp, ad);
      final tw = ble91.tag(k, 'AUTH_W', ad);
      if (badTw) tw[0] ^= 1;
      return _raw('A1|${_hex(nw2)}|${_hex(ewp)}|${_hex(tw)}');
    }
    final hs = _hs;
    _hs = null;
    if (hs == null || b.length != 18) return _raw('ERR A STATE');
    if (rejectA2) return _raw('ERR A TAG');
    if (!ble91.ctEqual(b.sublist(2), ble91.tag(hs.k, 'AUTH_A', hs.ad))) return _raw('ERR A TAG');
    final z = ble91.x25519(hs.ew, hs.ea);
    final (kaw, kwa) = ble91.sessKeys(hs.k, z, hs.na2, hs.nw2, hs.ea, hs.ewp);
    _kaw = kaw;
    _kwa = kwa;
    _sessId = hs.id;
    _cin = _cout = 0;
    _raw('A2|OK');
  }

  void _command(Uint8List pt) {
    received.add(latin1.decode(pt));
    final plain = plainBeforeReply, ev = eventBeforeReply;
    plainBeforeReply = eventBeforeReply = null;
    if (plain != null) _raw(plain);
    if (ev != null) _sealed(ev);
    final h = pt.isEmpty ? null : handlers[pt[0]];
    final light = versionAtLeast(version, kLightMin);
    String? r;
    if (light && pt.length == 2 && pt[0] == 0x47 && pt[1] == 0x4C) {
      r = 'GL|$lightDur|$lightColor';
    } else if (light && pt.length == 4 && pt[0] == 0x45 && pt[1] == 0x4C) {
      // main.c: sınır dışı ya da yazılamadı -> "ERR EL", hiçbir şey değişmez; aynı değer de "OK EL"
      if (lightFails || pt[2] > 3 || pt[3] > 6) {
        r = 'ERR EL';
      } else {
        lightDur = pt[2];
        lightColor = pt[3];
        r = 'OK EL';
      }
    } else if (h != null) {
      r = h(pt);
    } else if (pt.isNotEmpty && pt[0] == 0x53) {
      r = status.replaceFirst('0.2.0-dev16', version);
    } else if (pt.isNotEmpty && pt[0] == 0x54) {
      r = 'OK T';
    } else if (pt.length == 2 && pt[0] == 0x4B && pt[1] == 0x58) {
      if (forgetFails) {
        r = 'ERR KX';
      } else {
        peers.remove(_hex(_sessId!));
        r = 'OK KX';
      }
    } else if (pt.isNotEmpty) {
      r = 'ERR ?';
    }
    if (r != null) _sealed(r);
  }
}

// ---------------------------------------------------------------------------- açık modül yolu ('Y' komutları)

/// Açık modül dosyası (ROM2, 144 baytlık bilet + görüntü). İmza geçersizdir (saatsiz testte yalnız ayrıştırma gerekir);
/// görüntü başlığı: "ROM1", yuva, API 2, [label] 36..39. baytlarda, uid 44..47. baytlarda.
Uint8List fakeOpenFile({int slot = 6, int uid = 0x1234abcd, int time = 5000, int size = 48, int keySeed = 7, String label = 'AB12'}) {
  final b = Uint8List(144 + size);
  final bd = ByteData.sublistView(b);
  b.setAll(0, 'ROM2'.codeUnits);
  b[4] = slot;
  b[5] = 2;
  bd.setUint32(8, time, Endian.little);
  bd.setUint32(12, size, Endian.little);
  for (var i = 0; i < 32; i++) {
    b[48 + i] = keySeed + i;
  }
  b.setAll(144, 'ROM1'.codeUnits);
  b[148] = slot;
  b[149] = 2;
  b.setAll(144 + 36, label.codeUnits.take(4));
  bd.setUint32(144 + 44, uid, Endian.little);
  return b;
}

/// Saatin açık yükleme tarafı: 'Y' 'T' / 'D' / 'F' (açık bilet "OK YF ONAY"), 'Y' 'L' (sayfalı, `U<n>W`), 'Y' 'I' ve dev21'in
/// 'Y' 'S' / 'G' / 'M'si.
/// Saat tuşları: [pressA] kurar, [pressL] iptal eder, [expire] 30 sn dolmasıdır. [pressAfterLists] sayıda son sayfa
/// okunduktan sonra [press] ('A', 'L', 'T' zaman aşımı) kendiliğinden uygulanır; null ise kimse basmaz.
/// [approveFirst] (dev22): önce saatte onay, sonra veri; 'Y' 'T' "OK YT ONAY", [pressA] yalnız onaylar, 'Y' 'F' kurar.
class FakeOpenWatch {
  /// dev22 sırası (main.c 'Y' 'T'/'D'/'F', core/upgate.c): açık bilet "OK YT ONAY" ve A beklenir (işaret `U<n>W`); A gelince
  /// onaylı (işaret `U<n>`, W'siz); onaysız 'Y' 'D' "ERR YD", 'Y' 'F' "ERR YF"; onaylı 'Y' 'F' yuvaya kurar, işareti kaldırır,
  /// "OK YF". L ve süre bileti ve işareti siler. false: bugünkü sıra (önce veri, 'Y' 'F' "OK YF ONAY", A kurar).
  bool approveFirst = false;

  /// dev22: bu bilet için A verildi; yeni 'Y' 'T', L ve süre siler.
  bool _approved = false;

  /// Dolu yuvalar: yuva -> (durum, zaman, uid, bizim mi, ad 4 bayt, yazar etiketi 8 bayt).
  final Map<int, ({int state, int time, int uid, bool ours, List<int> name, List<int> tag})> slots = {};

  /// Bir sayfadaki en çok girdi (küçük değer çok sayfalı listeyi zorlar).
  int pageSize = 16;

  /// Kısa L'den sonra 60 sn engel: 'Y' 'T' "ERR Y BUSY".
  bool busy = false;

  /// Bu alt komutlara cevap verilmez (null): 0x54 T, 0x44 D, 0x46 F, 0x4C L, 0x49 I, 0x53 S, 0x47 G, 0x4D M.
  final Set<int> silent = {};

  /// Bu alt komutun cevabı yerine bu metin döner.
  final Map<int, String> replies = {};

  int? pressAfterLists;

  /// Her sayfa okuması sayılır (son sayfa olması gerekmez); bu sayıdan sonra [press] o cevabın ardından uygulanır.
  int? pressAfterPages;
  int pages = 0;
  String press = 'A';
  int lists = 0;
  final List<String> log = [];

  // dev21: yabancı modülün ayarı ('Y' 'S', 'Y' 'G') ve manifest okuması ('Y' 'M'); main.c ve core/modlimit.c gibi.
  /// false: dev20 gibi bu üç alt komuta "ERR Y".
  bool dev21 = true;

  /// Yuvaların 6. depo anahtarı (yalnız uygulamanın 'Y' 'S' ile yazdığı değerler).
  final Map<int, List<int>> settings = {};

  /// Yuvadaki görüntünün manifest JSON'u (yoksa "YM|yuva|-").
  final Map<int, Uint8List> manifests = {};

  /// Yuva başına ayar kovası (MOD_CFG_CAP 8): kalan hak; başta dolu.
  final Map<int, int> _cfg = {};
  static const cfgCap = 8;

  /// Süre doldu: yuvanın kovası yeniden dolu.
  void refill(int slot) => _cfg.remove(slot);

  /// Modülün kotası ya da yabancı havuz dolu: "ERR YS FULL".
  bool quotaFull = false;

  /// Saatin kabul ettiği her 'Y' 'S' yazması: (yuva, değer).
  final List<(int, List<int>)> settingsWrites = [];

  bool _foreignAt(int slot) {
    final s = slots[slot];
    return s != null && !s.ours && s.state != 3;
  }

  String? _settingsCmd(Uint8List c) {
    if (!dev21) return 'ERR Y';
    switch (c[1]) {
      case 0x53:
        if (c.length < 3 || !_cmdAllowed(0x53) || !_foreignAt(c[2]) || c.length - 3 > 60) return 'ERR YS';
        final slot = c[2], v = c.sublist(3);
        final had = settings[slot] ?? const <int>[];
        if (had.length == v.length && Iterable<int>.generate(v.length).every((i) => had[i] == v[i])) return 'OK YS =';
        final left = _cfg[slot] ?? cfgCap;
        if (left == 0) return 'ERR YS BUSY';
        if (quotaFull) return 'ERR YS FULL';
        _cfg[slot] = left - 1;
        if (v.isEmpty) {
          settings.remove(slot);
        } else {
          settings[slot] = v;
        }
        settingsWrites.add((slot, v));
        return 'OK YS';
      case 0x47:
        if (c.length != 3 || !_foreignAt(c[2])) return 'ERR YG';
        final v = settings[c[2]];
        return 'YG|${c[2]}|${v == null || v.isEmpty ? '-' : v.map((e) => _h(e, 2)).join()}';
      default: // 0x4D
        if (c.length != 5 || !_foreignAt(c[2])) return 'ERR YM';
        final j = manifests[c[2]];
        if (j == null) return 'YM|${c[2]}|-';
        final off = c[3] | c[4] << 8;
        if (off >= j.length) return 'ERR YM';
        final k = j.length - off < 48 ? j.length - off : 48;
        return 'YM|${c[2]}|$off|${j.length}|${j.sublist(off, off + k).map((e) => _h(e, 2)).join()}';
    }
  }

  int? _slot;
  Uint8List? _ticket;
  final List<int> _img = [];
  bool waiting = false;

  /// Çekirdeğin upReady'si: görüntü alındı (bizim bilette 'Y' 'F' ya da A onayı), kurulum ana döngüde bekleniyor.
  bool upReady = false;

  /// Çekirdeğin mod_cmd_allowed'ı (core/module.c): onay ya da kurulum beklerken T, D, F, X ve S kapalı; L, I, G, M serbest.
  bool _cmdAllowed(int cmd) => (!waiting && !upReady) || !const {0x54, 0x44, 0x46, 0x58, 0x53}.contains(cmd);

  /// Kayıtlı komutların ilk iki baytı ("YT", "YD", …) sırayla.
  String describe(Uint8List c) => String.fromCharCodes(c.take(2));

  void pressA() {
    if (!waiting) return;
    if (approveFirst) {
      // dev22: A yalnız onaylar; veri bundan sonra gelir, kurulum 'Y' 'F'de. İşaret W'siz kalır.
      waiting = false;
      _approved = true;
      return;
    }
    _install();
    _end();
  }

  /// Bileti ve alınan görüntüyü hedef yuvaya yazar (bugünkü pressA'nın ve dev22'de onaylı 'Y' 'F'nin girdisi).
  void _install() {
    final t = _ticket!;
    final bd = ByteData.sublistView(t);
    final key = t.sublist(48, 80);
    final tag = hash.sha256.convert(key).bytes.sublist(0, 8);
    slots[_slot!] = (
      state: 1,
      time: bd.getUint32(8, Endian.little) & 0x7fffffff,
      uid: ByteData.sublistView(Uint8List.fromList(_img)).getUint32(44, Endian.little),
      ours: false,
      name: _img.sublist(36, 40),
      tag: tag,
    );
  }

  /// Kısa L: çekirdek açık bilette 60 sn engel koyar (approve_open_ok), 'Y' 'T' "ERR Y BUSY".
  void pressL() {
    _end();
    busy = true;
  }
  void expire() => _end();
  void _end() {
    waiting = false;
    _slot = null;
    if (approveFirst) {
      // dev22: bilet ve onay da düşer (upLen = -1); veri artık kabul edilmez.
      _ticket = null;
      _approved = false;
      _img.clear();
    }
  }

  static String _h(int v, int n) => v.toRadixString(16).padLeft(n, '0');

  /// Bir komutun cevabı (null: cevap yok).
  String? handle(Uint8List c) {
    log.add(describe(c));
    if (c.length < 2 || c[0] != 0x59) return 'ERR ?';
    if (silent.contains(c[1])) return null;
    final fixed = replies[c[1]];
    if (fixed != null) return fixed;
    if (c[1] == 0x53 || c[1] == 0x47 || c[1] == 0x4D) return _settingsCmd(c);
    switch (c[1]) {
      case 0x54:
        if (busy || !_cmdAllowed(0x54)) return 'ERR Y BUSY'; // onay ya da kurulum bekleniyorsa ya da L'den sonra 60 sn
        final body = c.length - 2;
        if (body != 144 && body != 145) return 'ERR Y LEN';
        _ticket = Uint8List.fromList(c.sublist(2, 146));
        _slot = body == 145 ? c[146] : c[6]; // işaret ("U<n>") 'Y' 'T' kabulünden itibaren görünür (upLen >= 0)
        _img.clear();
        if (approveFirst) {
          // dev22: bilet doğrulandı, parmak izi saatte; veri A'dan sonra. Yeni bilet eski onayı siler.
          waiting = true;
          _approved = false;
          return 'OK YT ONAY';
        }
        return 'OK YT';
      case 0x44:
        if (_ticket == null || !_cmdAllowed(0x44) || (approveFirst && !_approved)) return 'ERR YD';
        final off = (c[2] << 8) | c[3];
        if (off != _img.length) return 'ERR YD';
        _img.addAll(c.sublist(4));
        return 'OK YD ${_img.length}';
      case 0x46:
        final t = _ticket;
        if (t == null || !_cmdAllowed(0x46) || _img.length != ByteData.sublistView(t).getUint32(12, Endian.little)) return 'ERR YF';
        if (approveFirst) {
          if (!_approved) return 'ERR YF';
          _install();
          _end();
          return 'OK YF';
        }
        waiting = true;
        return 'OK YF ONAY';
      case 0x49:
        if (c.length != 3 || c[2] >= 16) return 'ERR Y';
        final s = slots[c[2]];
        if (s == null) return 'ERR YI';
        final tag = s.ours ? '-' : s.tag.map((e) => _h(e, 2)).join();
        return 'YI|${c[2]}|${s.name.map((e) => _h(e, 2)).join()}|$tag|48|00|${s.ours ? 'o' : 'y'}';
      case 0x4C:
        final from = c.length == 3 ? c[2] : 0;
        final ids = slots.keys.where((i) => i >= from).toList()..sort();
        final page = ids.take(pageSize).toList();
        final more = ids.length > page.length;
        final parts = [
          for (final i in page)
            '$i:${slots[i]!.state}:${_h(slots[i]!.time, 8)}:${_h(slots[i]!.uid, 8)}:${slots[i]!.ours ? 'o' : 'y'}',
          if (more) '+${ids[page.length]}' else if (_slot != null) 'U$_slot${waiting ? 'W' : ''}',
        ];
        final np = pressAfterPages;
        if (np != null && ++pages >= np && waiting) {
          pressAfterPages = null;
          final out = 'Y${parts.map((e) => '|$e').join()}';
          if (press == 'A') {
            pressA();
          } else {
            _end();
          }
          return out;
        }
        if (!more) {
          lists++;
          final n = pressAfterLists;
          if (n != null && lists >= n && waiting) {
            pressAfterLists = null;
            // Bu cevapta işaret hâlâ var; tuş sonraki okumadan önce uygulanır.
            final out = 'Y${parts.map((e) => '|$e').join()}';
            if (press == 'A') {
              pressA();
            } else {
              _end();
            }
            return out;
          }
        }
        return 'Y${parts.map((e) => '|$e').join()}';
    }
    return 'ERR Y';
  }

  /// FakeWatch'ın şifreli komut işleyicisine bağlar ('Y' ve komut).
  void attach(FakeWatch w) {
    w.handlers[0x59] = (pt) => handle(pt) ?? 'ERR ?';
  }
}
