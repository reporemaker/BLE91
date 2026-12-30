/// BLE91 protokolü (sürüm 1), uygulama tarafı: türetmeler, eşleşme istemcisi ve oturum.
/// Bluetooth'a dokunmaz: saate gidecek baytları üretir, saatin cevaplarını alır (test/ble91_proto_test.dart).
/// Başvuru: watch/ota/ble91proto.py;
/// davranış ona birebir uyar, belirsiz yerde saatin core/proto.c davranışı esastır.
///
/// Kripto: `cryptography` paketinin saf Dart uygulamaları (DartX25519, DartHmac, DartChacha20.poly1305Aead) ve
/// SHA-256 için `crypto`. Hepsi eşzamanlı (sync) çağrılır: durum makinesi Python'daki gibi adım adım ilerler,
/// araya başka bir çağrı giremez; Android ve macOS'ta aynı kod çalışır. HKDF (RFC 5869) aynı DartHmac üzerinde
/// burada yazılı, çünkü paketin DartHkdf'i yalnız Future döner; test DartHkdf ile aynı sonucu verdiğini gösterir.
///
/// Gizli değerler (K, oturum anahtarları, efemer anahtarlar, kod) toString'e ve hata mesajlarına girmez.
library;

import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as crypto;
import 'package:cryptography/cryptography.dart';
import 'package:cryptography/dart.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;

// ---------------------------------------------------------------------------------------------------------------------
// Türetmeler (ble91proto.py ile bayt bayt aynı)

const int kAeadMax = 600; // core/aead.h
const int kAadMax = 16; // core/aead.c
const int kHkdfMax = 64; // core/kdf.c
const int kPtMax = 512; // PROTO_PT_MAX
const int kFrameMin = 21; // 'Z' + ctr(4) + etiket(16)
const int kFrameMax = kPtMax + kFrameMin;

/// Etiketler (ASCII, sonlandırıcı yok). Adlar Python'daki `L` sözlüğüyle aynı.
const Map<String, String> kLabels = {
  'ADDR': 'BLE91 adres v1',
  'WID': 'BLE91 saat v1',
  'COMMIT': 'BLE91 taahhut v1',
  'SAS': 'BLE91 kod v1',
  'PAIR': 'BLE91 esles v1',
  'DEVID': 'BLE91 cihaz v1',
  'CONF_A': 'BLE91 onay a v1',
  'CONF_W': 'BLE91 onay s v1',
  'AUTH_A': 'BLE91 oturum a v1',
  'AUTH_W': 'BLE91 oturum s v1',
  'SESS': 'BLE91 oturum anahtar v1',
};

Uint8List _label(String name) {
  final s = kLabels[name];
  if (s == null) throw ArgumentError('bilinmeyen etiket: $name');
  return Uint8List.fromList(ascii.encode(s));
}

Uint8List _cat(List<List<int>> parts) {
  final b = BytesBuilder(copy: false);
  for (final p in parts) {
    b.add(p);
  }
  return b.toBytes();
}

void _need(List<int> v, int n, String name) {
  if (v.length != n) throw ArgumentError('$name: $n bayt olmalı, ${v.length} geldi');
}

Uint8List sha256(List<int> b) => Uint8List.fromList(crypto.sha256.convert(b).bytes);

const DartHmac _hmac = DartHmac(DartSha256());

Uint8List hmac256(List<int> k, List<int> m) => Uint8List.fromList(_hmac.calculateMacSync(m, secretKeyData: SecretKeyData(k), nonce: const <int>[]).bytes);

/// RFC 5869 (SHA-256). Çıktı 0..64 bayt (C sınırı).
Uint8List hkdf(List<int> salt, List<int> ikm, List<int> info, int n) {
  if (n < 0 || n > kHkdfMax) throw ArgumentError('hkdf: çıktı 0..64 bayt olmalı (C sınırı)');
  final prk = hmac256(salt, ikm);
  final out = BytesBuilder();
  var t = Uint8List(0);
  for (var i = 1; out.length < n; i++) {
    t = hmac256(
      prk,
      _cat([
        t,
        info,
        [i],
      ]),
    );
    out.add(t);
  }
  prk.fillRange(0, prk.length, 0);
  return Uint8List.sublistView(out.takeBytes(), 0, n);
}

final Uint8List _nine = Uint8List(32)..[0] = 9;
const DartX25519 _x25519 = DartX25519();

/// RFC 7748 X25519. Sonuç sıfırsa ArgumentError (C bu durumda 0 döner, Python ValueError).
Uint8List x25519(List<int> sk, List<int> pk) {
  _need(sk, 32, 'x25519 sk');
  _need(pk, 32, 'x25519 pk');
  // Açık anahtar alanı hesapta kullanılmaz (paket yalnız türünü denetler); ortak sır sk ve pk'den hesaplanır.
  final kp = SimpleKeyPairData(
    sk,
    publicKey: SimplePublicKey(_nine, type: KeyPairType.x25519),
    type: KeyPairType.x25519,
  );
  final out = Uint8List.fromList(
    (_x25519.sharedSecretSync(
              keyPairData: kp,
              remotePublicKey: SimplePublicKey(List<int>.of(pk), type: KeyPairType.x25519),
            )
            as SecretKeyData)
        .bytes,
  );
  var acc = 0;
  for (final x in out) {
    acc |= x;
  }
  if (acc == 0) throw ArgumentError('x25519: sıfır sonuç (düşük dereceli nokta)');
  return out;
}

Uint8List x25519Base(List<int> sk) => x25519(sk, _nine);

/// Sabit zamanlı eşitlik (F14): uzunluklar eşitse bütün baytlar üzerinden XOR toplamı.
bool ctEqual(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  var acc = 0;
  for (var i = 0; i < a.length; i++) {
    acc |= a[i] ^ b[i];
  }
  return acc == 0;
}

Uint8List addr(List<int> uid) {
  _need(uid, 8, 'addr uid');
  final a = Uint8List.fromList(sha256(_cat([_label('ADDR'), uid])).sublist(0, 6));
  a[5] |= 0xC0;
  final rest = [a[0], a[1], a[2], a[3], a[4], a[5] & 0x3F];
  if (rest.every((x) => x == 0) || (rest.take(5).every((x) => x == 0xFF) && rest[5] == 0x3F)) {
    a[0] ^= 1;
  }
  return a;
}

Uint8List wid(List<int> uid) {
  _need(uid, 8, 'wid uid');
  return sha256(_cat([_label('WID'), uid])).sublist(0, 8);
}

Uint8List commit(List<int> nw, List<int> pw, List<int> pa) {
  _need(nw, 16, 'commit nw');
  _need(pw, 32, 'commit pw');
  _need(pa, 32, 'commit pa');
  return hmac256(nw, _cat([_label('COMMIT'), pw, pa])).sublist(0, 16);
}

/// 6 haneli eşleşme kodu (1. ve 3. hanede 7 yok).
String sas(List<int> w, List<int> pa, List<int> pw, List<int> na, List<int> nw) {
  _need(w, 8, 'sas w');
  _need(pa, 32, 'sas pa');
  _need(pw, 32, 'sas pw');
  _need(na, 16, 'sas na');
  _need(nw, 16, 'sas nw');
  final h = sha256(_cat([_label('SAS'), w, pa, pw, na, nw]));
  final v = ((h[0] << 24) | (h[1] << 16) | (h[2] << 8) | h[3]) % 810000;
  final low = v % 1000;
  var t = v ~/ 1000;
  final d2 = t % 9;
  t = t ~/ 9;
  const s9 = '012345689';
  return '${s9[t ~/ 10]}${t % 10}${s9[d2]}${low.toString().padLeft(3, '0')}';
}

/// Kalıcı anahtar K ve cihaz kimliği ID.
(Uint8List, Uint8List) pairKey(List<int> w, List<int> dh, List<int> pa, List<int> pw, List<int> na, List<int> nw) {
  _need(w, 8, 'pair_key w');
  _need(dh, 32, 'pair_key dh');
  _need(pa, 32, 'pair_key pa');
  _need(pw, 32, 'pair_key pw');
  _need(na, 16, 'pair_key na');
  _need(nw, 16, 'pair_key nw');
  final k = hkdf(_cat([na, nw]), dh, _cat([_label('PAIR'), w, pa, pw]), 32);
  return (k, sha256(_cat([_label('DEVID'), k])).sublist(0, 8));
}

Uint8List tag(List<int> k, String label, [List<int> d = const <int>[]]) {
  _need(k, 32, 'tag k');
  return hmac256(k, _cat([_label(label), d])).sublist(0, 16);
}

/// Oturum anahtarları (kAW: uygulamadan saate, kWA: saatten uygulamaya).
(Uint8List, Uint8List) sessKeys(List<int> k, List<int> z, List<int> na, List<int> nw, List<int> ea, List<int> ew) {
  _need(k, 32, 'sess_keys k');
  _need(z, 32, 'sess_keys z');
  _need(na, 16, 'sess_keys na');
  _need(nw, 16, 'sess_keys nw');
  _need(ea, 32, 'sess_keys ea');
  _need(ew, 32, 'sess_keys ew');
  final o = hkdf(_cat([na, nw]), _cat([k, z]), _cat([_label('SESS'), ea, ew]), 64);
  return (Uint8List.fromList(o.sublist(0, 32)), Uint8List.fromList(o.sublist(32)));
}

/// 12 bayt: 00 00 00 00 || ctr (küçük uçlu) || 00 00 00 00.
Uint8List nonce(int ctr) => Uint8List(12)..buffer.asByteData().setUint32(4, ctr, Endian.little);

const DartChacha20 _aead = DartChacha20.poly1305Aead();

/// 'Z' || ctr(4, küçük uçlu) || ChaCha20-Poly1305(şifreli metin) || etiket(16). AAD = ilk 5 bayt.
Uint8List seal(List<int> key, int ctr, List<int> pt) {
  _need(key, 32, 'seal key');
  if (pt.length > kPtMax) throw ArgumentError('seal: metin en çok 512 bayt (PROTO_PT_MAX)');
  if (ctr < 1 || ctr > 0xFFFFFFFE) throw ArgumentError('seal: sayaç 1..0xFFFFFFFE olmalı');
  final head = Uint8List(5)
    ..[0] = 0x5A
    ..buffer.asByteData().setUint32(1, ctr, Endian.little);
  final box = _aead.encryptSync(pt, secretKey: SecretKeyData(key), nonce: nonce(ctr), aad: head);
  return _cat([head, box.cipherText, box.mac.bytes]);
}

/// Çerçeveyi açar: (ctr, düz metin) ya da doğrulanamazsa null (karşıdan gelen veri reddedilir, program düşmez).
(int, Uint8List)? unseal(List<int> key, List<int> frame) {
  _need(key, 32, 'unseal key');
  if (frame.length < kFrameMin || frame.length > kFrameMax || frame[0] != 0x5A) return null;
  final f = Uint8List.fromList(frame);
  final ctr = f.buffer.asByteData().getUint32(1, Endian.little);
  final ct = f.sublist(5, f.length - 16);
  if (ct.length > kAeadMax) return null;
  try {
    final pt = _aead.decryptSync(
      SecretBox(ct, nonce: nonce(ctr), mac: Mac(f.sublist(f.length - 16))),
      secretKey: SecretKeyData(key),
      aad: f.sublist(0, 5),
    );
    return (ctr, Uint8List.fromList(pt));
  } on SecretBoxAuthenticationError {
    return null;
  }
}

// ---------------------------------------------------------------------------------------------------------------------
// İstemci motoru. Hata bildirimi istisnalarla; mesajlarda gizli değer yok. Bütün karşılaştırmalar ctEqual.

/// Protokol hatası (üst tür). reason: saatin hata kodu (ör. 'STATE') ya da yerel neden (FORMAT, ORDER, COMMIT ...).
class ProtoError implements Exception {
  ProtoError(this.message, [this.reason = '']);
  final String message;
  final String reason;

  @override
  String toString() => '$runtimeType($reason): $message';
}

/// Eşleşme denemesi kalıcı olarak bitti; sürdürülmez, yeniden deneme 1. adımdan (saatte pencere yeniden açılır).
/// Kullanıcıya: "Saatte M'ye bas, saatteki kodu onaylama".
class PairFailed extends ProtoError {
  PairFailed(super.message, [super.reason]);
}

/// ERR P WAIT: saatte henüz A'ya basılmadı. Deneme sürer; P3 saniyede bir, en çok 60 sn yeniden gönderilir.
class Wait extends ProtoError {
  Wait(super.message, [super.reason]);
}

/// ERR A BUSY: iki A1 arası 2 sn dolmadı. Hata değil: 2 sn bekle, yeni A1 (yeni NA2 ve ea) gönder (N7).
class Busy extends ProtoError {
  Busy(super.message, [super.reason]);
}

/// ERR A UNKNOWN: saat bu cihazı tanımıyor. Yalnız yeniden eşleşme önerilir; yerel kayıt silinmez (F8).
class Unknown extends ProtoError {
  Unknown(super.message, [super.reason]);
}

/// Oturum el sıkışması tutmadı (TW, Z, ERR A TAG/KEY/STATE ...). Oturum kapandı.
class AuthFailed extends ProtoError {
  AuthFailed(super.message, [super.reason]);
}

/// Şifreli çerçeve reddedildi (etiket, sayaç, biçim). Oturum kapandı; yeniden bağlanılır.
class FrameError extends ProtoError {
  FrameError(super.message, [super.reason]);
}

/// Oturum kapalı ya da henüz kurulmadı.
class Closed extends ProtoError {
  Closed(super.message, [super.reason]);
}

/// Bu düz metin mühürlenemez (F5 ya da 512 baytı aşıyor). Çerçeve üretilmedi, sayaç ilerlemedi, oturum açık kalır.
class Forbidden extends ProtoError {
  Forbidden(super.message, [super.reason]);
}

/// Rastgele bayt kaynağı. Üretimde Random.secure(); testte tohumlanmış bir kaynak verilir (Python'daki `rand=`).
typedef RandomBytes = Uint8List Function(int n);

final Random _secure = Random.secure();

Uint8List secureRandomBytes(int n) {
  final b = Uint8List(n);
  for (var i = 0; i < n; i++) {
    b[i] = _secure.nextInt(256);
  }
  return b;
}

void _zero(Uint8List? b) => b?.fillRange(0, b.length, 0);

bool _isHex(int c) => (c >= 0x30 && c <= 0x39) || (c >= 0x61 && c <= 0x66);

Uint8List _fromHex(List<int> s) {
  final out = Uint8List(s.length ~/ 2);
  for (var i = 0; i < out.length; i++) {
    out[i] = int.parse(String.fromCharCodes(s.sublist(2 * i, 2 * i + 2)), radix: 16);
  }
  return out;
}

String hexOf(List<int> b) => b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();

/// Saatin açık cevabı: String ya da bayt. ASCII dışı String hiçbir biçime uymayan bir bayta döner (Python _line).
Uint8List _line(Object line) {
  if (line is String) {
    if (line.codeUnits.any((c) => c > 0x7F)) return Uint8List.fromList([0xFF]);
    return Uint8List.fromList(line.codeUnits);
  }
  if (line is List<int>) return Uint8List.fromList(line);
  throw ArgumentError('cevap String ya da bayt olmalı');
}

List<List<int>> _split(List<int> b) {
  final parts = <List<int>>[];
  var start = 0;
  for (var i = 0; i < b.length; i++) {
    if (b[i] == 0x7C) {
      parts.add(b.sublist(start, i));
      start = i + 1;
    }
  }
  parts.add(b.sublist(start));
  return parts;
}

bool _eqAscii(List<int> b, String s) => b.length == s.length && String.fromCharCodes(b) == s;

/// 'HEAD|hex|hex…' satırını ayrıştırır; her alan tam uzunlukta küçük harf onaltılık olmalı (saat böyle yazar).
List<Uint8List>? _fields(List<int> b, String head, List<int> sizes) {
  final parts = _split(b);
  if (parts.length != 1 + sizes.length || !_eqAscii(parts[0], head)) return null;
  final out = <Uint8List>[];
  for (var i = 0; i < sizes.length; i++) {
    final p = parts[i + 1];
    if (p.length != 2 * sizes[i] || !p.every(_isHex)) return null;
    out.add(_fromHex(p));
  }
  return out;
}

String? _err(List<int> b) {
  if (b.length < 4 || !_eqAscii(b.sublist(0, 4), 'ERR ')) return null;
  return ascii.decode(b.sublist(4), allowInvalid: true);
}

/// `H` cevabı: `H|1|<sürüm>|<wid>|<pencere>|<oturum>`.
class Ble91Hello {
  const Ble91Hello({required this.ver, required this.wid, required this.window, required this.session});
  final String ver;
  final Uint8List wid;
  final bool window;
  final bool session;

  @override
  String toString() => 'Ble91Hello(ver: $ver, wid: ${hexOf(wid)}, window: $window, session: $session)';
}

/// Biçim tutmazsa ProtoError (FORMAT ya da VERSION). PROBE yapısı 'ERR ?' döner: çağıran önce önekine bakabilir.
Ble91Hello parseHello(Object line) {
  final p = _split(_line(line));
  if (p.length != 6 || !_eqAscii(p[0], 'H')) throw ProtoError('H cevabı bozuk', 'FORMAT');
  if (!_eqAscii(p[1], '1')) throw ProtoError('desteklenmeyen protokol sürümü', 'VERSION');
  bool bit(List<int> v) => _eqAscii(v, '0') || _eqAscii(v, '1');
  if (p[3].length != 16 || !p[3].every(_isHex) || !bit(p[4]) || !bit(p[5]) || p[2].length > 40) {
    throw ProtoError('H cevabı bozuk', 'FORMAT');
  }
  return Ble91Hello(ver: ascii.decode(p[2], allowInvalid: true), wid: _fromHex(p[3]), window: _eqAscii(p[4], '1'), session: _eqAscii(p[5], '1'));
}

/// F5 (uygulamadan saate): açık eşleşme/oturum komutu biçimindeki düz metin mühürlenmez. core/proto.c ile aynı:
/// `H` ya da `P` ile başlayan, ya da `A` ile başlayıp ikinci baytı `1`/`2` olan. `A`, `AR…`, `AW…` geçer.
bool f5Forbidden(List<int> pt) => pt.isNotEmpty && (pt[0] == 0x48 || pt[0] == 0x50 || (pt[0] == 0x41 && pt.length >= 2 && (pt[1] == 0x31 || pt[1] == 0x32)));

/// Başarılı eşleşmenin sonucu. toString K'yi göstermez.
class PairResult {
  PairResult(this.wid, this.id, this.k);
  final Uint8List wid;
  final Uint8List id;
  final Uint8List k;

  @override
  String toString() => 'PairResult(wid: ${hexOf(wid)}, id: ${hexOf(id)})';
}

enum PairState { idle, p1, got1, p2, code, ok, p3, done, failed }

/// Eşleşme istemcisi (plan "Eşleşme", uygulamanın sıra kuralları F1). Python PairClient ile aynı durum makinesi.
/// Kullanım: p1() → saate; reply(cevap) → p2() → saate; reply(cevap) → codeReady: kullanıcıdan kod iste →
/// checkCode(yazılan) → tuttuysa "saatte A'ya bas" → p3() → saate; reply(cevap) → PairResult. Wait gelirse p3() yeniden.
/// Her istekten sonra tam bir cevap beklenir; fazladan, erken, sıra dışı ya da bozuk cevap ve her 'ERR P …'
/// (P3'ten sonraki WAIT hariç) denemeyi kalıcı olarak bitirir (PairFailed). Kod hesaplanır ama hiçbir yoldan dışarı verilmez.
/// Deneme nesnesi tek kullanımlık: her denemede yeni nesne (taze ska ve NA).
class PairingClient {
  PairingClient(List<int> wid, {RandomBytes? rand}) : wid = Uint8List.fromList(wid), _rand = rand ?? secureRandomBytes {
    _need(wid, 8, 'PairingClient wid');
  }

  /// wid aynı bağlantıdaki `H` cevabından gelir.
  factory PairingClient.fromHello(Object helloLine, {RandomBytes? rand}) => PairingClient(parseHello(helloLine).wid, rand: rand);

  final Uint8List wid;
  final RandomBytes _rand;
  PairState _st = PairState.idle;
  Uint8List? _ska, _pa, _pw, _cw, _na, _nw, _dh, _code, _k, _id;

  PairState get state => _st;

  /// Kod hesaplandı: kullanıcıdan saatteki 6 haneli kodu isteme zamanı.
  bool get codeReady => _st == PairState.code;

  @override
  String toString() => 'PairingClient(durum: ${_st.name})';

  void _wipe() {
    for (final b in [_ska, _pa, _pw, _cw, _na, _nw, _dh, _code, _k, _id]) {
      _zero(b);
    }
    _ska = _pa = _pw = _cw = _na = _nw = _dh = _code = _k = _id = null;
  }

  Never _fail(String msg, String reason) {
    _st = PairState.failed;
    _wipe();
    throw PairFailed(msg, reason);
  }

  Uint8List _fresh(int n) {
    final v = Uint8List.fromList(_rand(n));
    if (v.length != n) _fail('rastgele sayı üretilemedi', 'RAND');
    return v;
  }

  /// 'P' '1' PA (34 bayt). Taze ska.
  Uint8List p1() {
    if (_st != PairState.idle) _fail('P1 yalnız denemenin başında gönderilir', 'ORDER');
    _ska = _fresh(32);
    _pa = x25519Base(_ska!);
    _st = PairState.p1;
    return _cat([ascii.encode('P1'), _pa!]);
  }

  /// 'P' '2' NA (18 bayt). Ancak P1 cevabı (PW, CW) saklandıktan sonra; NA o an üretilir.
  Uint8List p2() {
    if (_st != PairState.got1) _fail('P2 yalnız P1 cevabından sonra gönderilir', 'ORDER');
    _na = _fresh(16);
    _st = PairState.p2;
    return _cat([ascii.encode('P2'), _na!]);
  }

  /// Kullanıcının yazdığı kodu sabit zamanda karşılaştırır. Tek hak: yanlış kod, ikinci çağrı ya da zamansız
  /// çağrı denemeyi bitirir (false) ve P3 üretilemez. Baştaki/sondaki boşluk (Enter) atılır.
  bool checkCode(String typed) {
    if (_st != PairState.code) {
      if (_st != PairState.failed) {
        _st = PairState.failed;
        _wipe();
      }
      return false;
    }
    final t = utf8.encode(typed.trim());
    final ok = ctEqual(t, _code!);
    _zero(_code);
    _code = null;
    if (ok) {
      _st = PairState.ok;
    } else {
      _st = PairState.failed;
      _wipe();
    }
    return ok;
  }

  /// 'P' '3' TAGA (18 bayt). Yalnız kod tuttuktan sonra; Wait'ten sonra yeniden çağrılabilir (aynı TAGA).
  Uint8List p3() {
    if (_st != PairState.ok) _fail('P3 yalnız doğru koddan sonra gönderilir', 'ORDER');
    if (_k == null) {
      final (k, id) = pairKey(wid, _dh!, _pa!, _pw!, _na!, _nw!);
      _k = k;
      _id = id;
    }
    _st = PairState.p3;
    return _cat([ascii.encode('P3'), tag(_k!, 'CONF_A')]);
  }

  /// Saatin açık cevabı (String ya da bayt). P1/P2 cevabından sonra null, P3 cevabından sonra PairResult döner.
  PairResult? reply(Object line) {
    if (_st == PairState.failed || _st == PairState.done) throw PairFailed('deneme bitti', 'DONE');
    final b = _line(line);
    final e = _err(b);
    if (e != null) {
      if (e == 'P WAIT' && _st == PairState.p3) {
        _st = PairState.ok;
        throw Wait('saatte henüz A\'ya basılmadı', 'WAIT');
      }
      _fail('saat reddetti: ERR $e', e.startsWith('P ') ? e.substring(2) : e);
    }
    switch (_st) {
      case PairState.p1:
        final f = _fields(b, 'P1', const [32, 16]);
        if (f == null) _fail('P1 cevabı bozuk ya da sıra dışı', 'FORMAT');
        _pw = f[0];
        _cw = f[1];
        _st = PairState.got1;
        return null;
      case PairState.p2:
        final f = _fields(b, 'P2', const [16]);
        if (f == null) _fail('P2 cevabı bozuk ya da sıra dışı', 'FORMAT');
        _nw = f[0];
        if (!ctEqual(commit(_nw!, _pw!, _pa!), _cw!)) _fail('taahhüt tutmadı (aradaki biri)', 'COMMIT'); // hiçbir koşulda atlanmaz
        try {
          _dh = x25519(_ska!, _pw!);
        } on ArgumentError {
          _fail('geçersiz açık anahtar (DH sıfır)', 'KEY');
        }
        _zero(_ska);
        _ska = null;
        _code = Uint8List.fromList(ascii.encode(sas(wid, _pa!, _pw!, _na!, _nw!)));
        _st = PairState.code;
        return null;
      case PairState.p3:
        final f = _fields(b, 'P3', const [16]);
        if (f == null) _fail('P3 cevabı bozuk ya da sıra dışı', 'FORMAT');
        if (!ctEqual(f[0], tag(_k!, 'CONF_W'))) _fail('saatin onay etiketi tutmadı', 'TAG');
        final out = PairResult(Uint8List.fromList(wid), Uint8List.fromList(_id!), Uint8List.fromList(_k!));
        _wipe();
        _st = PairState.done;
        return out;
      default:
        _fail('beklenmeyen cevap (istek yokken)', 'ORDER');
    }
  }
}

enum SessionState { idle, a1, a2, open, closed }

/// Oturumdaki şifresiz satırın türü (N4).
enum PlainLine {
  /// 'OK +': ara parçanın akış denetimi.
  flow,

  /// 'ERR Z': saat oturumu kapattı; burada da kapandı, yeniden bağlanılır.
  errz,
}

/// Oturum istemcisi (plan "Oturum" ve "Şifreli çerçeve"). Python Session ile aynı. Kayıtlı (id, k) ile:
/// a1() → saate (58 bayt); reply(A1 cevabı) → A2 mesajı (18 bayt) → saate; reply('A2|OK') → açık.
/// Sonra seal(düz metin) → çerçeve, unseal(çerçeve) → düz metin. Busy'de 2 sn bekleyip a1() yeniden (yeni NA2, ea).
/// A2|OK yalnız ipucudur: `verified`, saatten gelen ilk şifreli çerçeve doğrulanınca true olur (F8).
/// Bağlantı başına tek kullanımlık: her bağlantıda yeni Session.
class Session {
  Session(List<int> id, List<int> k, {RandomBytes? rand}) : id = Uint8List.fromList(id), _k = Uint8List.fromList(k), _rand = rand ?? secureRandomBytes {
    _need(id, 8, 'Session id');
    _need(k, 32, 'Session k');
  }

  static const int ctrMax = 0xFFFFFFFF;

  final Uint8List id;
  final RandomBytes _rand;
  Uint8List? _k, _ea, _eap, _na2, _kaw, _kwa;
  SessionState _st = SessionState.idle;
  int _cout = 0, _cin = 0;
  bool _verified = false;
  bool get verified => _verified;

  SessionState get state => _st;
  bool get isOpen => _st == SessionState.open;

  @override
  String toString() => 'Session(durum: ${_st.name}, gönderilen: $_cout, alınan: $_cin)';

  /// Yalnız test: sayaç sınırlarını denemek için (Python testinde saatin shim_set_ctr'ı gibi).
  @visibleForTesting
  void debugSetCounters({int? sent, int? received}) {
    if (sent != null) _cout = sent;
    if (received != null) _cin = received;
  }

  void close() {
    _st = SessionState.closed;
    for (final b in [_k, _ea, _eap, _na2, _kaw, _kwa]) {
      _zero(b);
    }
    _k = _ea = _eap = _na2 = _kaw = _kwa = null;
  }

  void _ephClear() {
    _zero(_ea);
    _zero(_na2);
    _ea = _eap = _na2 = null;
  }

  Never _closing(ProtoError err) {
    close();
    throw err;
  }

  /// 'A' '1' ID NA2 EA (58 bayt); her çağrıda taze ea ve NA2.
  Uint8List a1() {
    if (_st != SessionState.idle) throw ProtoError('A1 yalnız oturum kurulmadan önce gönderilir', 'ORDER');
    final ea = Uint8List.fromList(_rand(32));
    final na2 = Uint8List.fromList(_rand(16));
    if (ea.length != 32 || na2.length != 16) throw ProtoError('rastgele sayı üretilemedi', 'RAND');
    _ea = ea;
    _na2 = na2;
    _eap = x25519Base(ea);
    _st = SessionState.a1;
    return _cat([ascii.encode('A1'), id, na2, _eap!]);
  }

  /// El sıkışması cevabı. A1 cevabından sonra saate gidecek A2 mesajını, 'A2|OK'tan sonra null döner.
  Uint8List? reply(Object line) {
    final b = _line(line);
    if (_st != SessionState.a1 && _st != SessionState.a2) throw ProtoError('el sıkışması cevabı beklenmiyordu', 'ORDER');
    final e = _err(b);
    if (e != null) {
      if (e == 'A BUSY' && _st == SessionState.a1) {
        _ephClear();
        _st = SessionState.idle;
        throw Busy('saat meşgul: 2 sn bekle, A1\'i yeniden gönder', 'BUSY');
      }
      if (e == 'A UNKNOWN' && _st == SessionState.a1) _closing(Unknown('saat bu cihazı tanımıyor: yeniden eşleştir', 'UNKNOWN'));
      if (e.startsWith('A ')) _closing(AuthFailed('saat reddetti: ERR $e', e.substring(2)));
      _closing(ProtoError('saat reddetti: ERR $e', e));
    }
    if (_st == SessionState.a2) {
      if (!_eqAscii(b, 'A2|OK')) _closing(AuthFailed('A2 cevabı bozuk', 'FORMAT'));
      _st = SessionState.open;
      return null;
    }
    if (b.length != 133) _closing(AuthFailed('A1 cevabı yanlış uzunlukta', 'FORMAT'));
    final f = _fields(b, 'A1', const [16, 32, 16]);
    if (f == null) _closing(AuthFailed('A1 cevabı bozuk', 'FORMAT'));
    final nw2 = f[0], ewp = f[1], tw = f[2];
    final ad = _cat([id, _na2!, nw2, _eap!, ewp]);
    if (!ctEqual(tw, tag(_k!, 'AUTH_W', ad))) _closing(AuthFailed('saatin oturum etiketi tutmadı', 'TAG')); // saatin kimliği
    final Uint8List z;
    try {
      z = x25519(_ea!, ewp);
    } on ArgumentError {
      _closing(AuthFailed('geçersiz geçici anahtar (Z sıfır)', 'KEY'));
    }
    final (kaw, kwa) = sessKeys(_k!, z, _na2!, nw2, _eap!, ewp);
    _zero(z);
    _kaw = kaw;
    _kwa = kwa;
    final ta = tag(_k!, 'AUTH_A', ad);
    _zero(_k); // oturum anahtarları türetildi; kalıcı anahtarın bu nesnedeki kopyası gerekmez
    _k = null;
    _ephClear();
    _st = SessionState.a2;
    return _cat([ascii.encode('A2'), ta]);
  }

  /// Oturum varken gelen şifresiz satır (N4): flow (OK +), errz (ERR Z: burada da kapanır), null (yok sayılır).
  /// Kayıt hiçbir şifresiz cevap yüzünden değişmez (F8).
  PlainLine? plain(Object line) {
    final b = _line(line);
    if (_eqAscii(b, 'OK +')) return PlainLine.flow;
    if (_eqAscii(b, 'ERR Z')) {
      close();
      return PlainLine.errz;
    }
    return null;
  }

  /// Uygulamadan saate çerçeve. İlk ctr 1. F5 ya da 512 baytı aşan metin Forbidden (sayaç ilerlemez).
  Uint8List seal(List<int> pt) {
    if (_st != SessionState.open) throw Closed('oturum açık değil', 'CLOSED');
    if (pt.length > kPtMax) throw Forbidden('düz metin en çok 512 bayt', 'LENGTH');
    if (f5Forbidden(pt)) throw Forbidden('açık komut biçimindeki düz metin mühürlenmez (F5)', 'F5');
    if (_cout >= ctrMax - 1) _closing(Closed('gönderme sayacı sınırda: oturum kapandı', 'COUNTER')); // proto.c: 0xFFFFFFFE son
    _cout += 1;
    return _sealTop(_kaw!, _cout, pt);
  }

  /// Saatten gelen çerçeve. Yalnız ctr == alınan + 1; doğrulanamayan çerçeve oturumu kapatır (FrameError).
  /// Çağıran yalnız 'Z' ile başlayan birleştirilmiş mesajı verir; şifresiz satırlar için plain().
  Uint8List unseal(List<int> frame) {
    if (_st != SessionState.open) throw Closed('oturum açık değil', 'CLOSED');
    if (_cin == ctrMax) _closing(FrameError('alma sayacı doldu', 'COUNTER'));
    final r = _unsealTop(_kwa!, frame);
    if (r == null) _closing(FrameError('çerçeve doğrulanamadı', 'TAG'));
    final (ctr, pt) = r;
    if (ctr != _cin + 1) _closing(FrameError('çerçeve sayacı sıra dışı', 'COUNTER'));
    _cin = ctr;
    _verified = true;
    return pt;
  }
}

// Session.seal/unseal üst düzey işlevleri gölgelediği için adlar burada sabitlenir.
const _sealTop = seal;
const _unsealTop = unseal;
