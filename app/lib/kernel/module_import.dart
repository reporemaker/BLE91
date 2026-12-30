/// Başka yazarların açık modül dosyasını (.romod, "ROM2") uygulamada saatle aynı sırayla denetler ve parmak izini üretir.
/// Sıra ve kurallar çekirdekteki core/module.c ve core/ed25519.c ile aynıdır. Derin başlık denetimini (düzeltme tablosu,
/// giriş adresi) saat yapar, burada yalnız ilk başlık denetimi var. Uygulama hiçbir yazar görüntüsü ya da anahtarı gömmez.
library;

import 'dart:typed_data';

import 'package:crypto/crypto.dart' as hash;
import 'package:cryptography/cryptography.dart';

import 'module_manifest.dart';
import 'pubkey.dart';

/// Saatin 'Y' 'T' / 'Y' 'F' cevaplarıyla aynı adlar (core/module.c mod_error).
enum OpenCheck { ok, len, magic, id, api, size, key, sig, hash, header, uid }

const int _ticketLen = 144;

/// Açık modül dosyasının en büyük boyu: bilet + en büyük görüntü (16 KB). Daha büyük dosya okunmadan reddedilir.
const int kOpenFileMax = _ticketLen + 0x4000;

Uint8List _sha256(List<int> b) => Uint8List.fromList(hash.sha256.convert(b).bytes);

int _le32(Uint8List b, int o) => ByteData.sublistView(b).getUint32(o, Endian.little);

/// Açık modül dosyası: 144 baytlık "ROM2" bilet + görüntü (ota/sign.py sign-module-open).
class OpenModule {
  OpenModule._(this.ticket, this.image);
  final Uint8List ticket;
  final Uint8List image;

  /// Tercih edilen yuva (bilet[4]).
  int get prefSlot => ticket[4];
  int get time => _le32(ticket, 8) & 0x7fffffff;
  int get size => _le32(ticket, 12);
  int get flags => ticket[6];

  /// Görüntü başlığındaki uid (görüntü[44..48]); görüntü kısaysa 0.
  int get uid => image.length >= 48 ? _le32(image, 44) : 0;

  /// Görüntü[36..40]: yalnız [0-9A-Za-z], gerisi '?'; sondaki 0 ve boşluk atılır.
  String get label {
    if (image.length < 40) return '';
    var end = 40;
    while (end > 36 && (image[end - 1] == 0 || image[end - 1] == 0x20)) {
      end--;
    }
    final out = StringBuffer();
    for (var i = 36; i < end; i++) {
      final c = image[i];
      final ok = (c >= 0x30 && c <= 0x39) || (c >= 0x41 && c <= 0x5a) || (c >= 0x61 && c <= 0x7a);
      out.writeCharCode(ok ? c : 0x3f);
    }
    return out.toString();
  }

  Uint8List get authorKey => Uint8List.sublistView(ticket, 48, 80);
  Uint8List get authorHash => _sha256(authorKey);

  /// authorHash'in ilk 8 baytı (saatteki yazar etiketi).
  Uint8List get tag => Uint8List.sublistView(authorHash, 0, 8);

  /// checkOpenModule'ün bu dosya için kararı (dönüşte yazılır).
  OpenCheck? _check;
  (ModManifest?, ManifestIssue)? _manifest;

  /// Görüntünün manifesti (Faz 7). checkOpenModule "ok" kararını yazarken (imza ve özet tuttuktan hemen sonra, araya
  /// bekleme girmeden) aynı baytlardan bir kez okunur ve saklanır; sonradan çağıranın tamponu değişse de bu sonuç
  /// değişmez (ModManifest görüntüye bağlı kalmaz: ham metin çözülmüş bir dizgidir). Başka bir kararda (null, none):
  /// manifest yok sayılır.
  (ModManifest?, ManifestIssue) get manifest {
    if (_check != OpenCheck.ok) return (null, ManifestIssue.none);
    return _manifest ?? (null, ManifestIssue.none);
  }

  /// Yazar adı ayrılmış (BLE91 ya da benzeri): uygulama kurulumu başlatmaz.
  bool get reservedName => manifest.$2 == ManifestIssue.reserved;
}

class OpenParse {
  const OpenParse(this.module, this.result);

  /// Dosya en az ayrıştırılabildiyse (uzunluk ve sihir tamam) dolu.
  final OpenModule? module;

  /// Çekirdeğin sırasıyla ilk başarısız denetim.
  final OpenCheck result;
}

final BigInt _p = (BigInt.one << 255) - BigInt.from(19);
final BigInt _d = (-BigInt.from(121665) * _inv(BigInt.from(121666))) % _p;
final BigInt _sqrtM1 = BigInt.two.modPow((_p - BigInt.one) ~/ BigInt.from(4), _p);
// Grup mertebesi L = 2^252 + 27742317777372353535851937790883648493.
final BigInt _l = (BigInt.one << 252) + BigInt.parse('27742317777372353535851937790883648493');

BigInt _inv(BigInt a) => a.modPow(_p - BigInt.two, _p);

BigInt _leInt(List<int> b) {
  var r = BigInt.zero;
  for (var i = b.length - 1; i >= 0; i--) {
    r = (r << 8) | BigInt.from(b[i]);
  }
  return r;
}

(BigInt, BigInt) _add((BigInt, BigInt) a, (BigInt, BigInt) b) {
  final t = _d * a.$1 * b.$1 * a.$2 * b.$2 % _p;
  final x = (a.$1 * b.$2 + b.$1 * a.$2) * _inv((BigInt.one + t) % _p) % _p;
  final y = (a.$2 * b.$2 + a.$1 * b.$1) * _inv((BigInt.one - t) % _p) % _p;
  return (x, y);
}

/// core/ed25519.c ed25519_pk_ok: kanonik y, eğride, 8·A özdeşlik değil.
bool edPublicKeyOk(Uint8List pk) {
  if (pk.length != 32) return false;
  final sign = pk[31] >> 7;
  final y = _leInt(pk) & ((BigInt.one << 255) - BigInt.one);
  if (y >= _p) return false;
  final y2 = y * y % _p;
  final num = (y2 - BigInt.one) % _p;
  final den = (_d * y2 + BigInt.one) % _p;
  if (den == BigInt.zero) return false;
  final x2 = num * _inv(den) % _p;
  var x = x2.modPow((_p + BigInt.from(3)) ~/ BigInt.from(8), _p);
  if (x * x % _p != x2) x = x * _sqrtM1 % _p;
  if (x * x % _p != x2) return false;
  if (x == BigInt.zero && sign == 1) return false;
  var q = (x, y);
  for (var i = 0; i < 3; i++) {
    q = _add(q, q);
  }
  return !(q.$1 == BigInt.zero && q.$2 == BigInt.one);
}

/// Çekirdeğin imza ön denetimi: s (imza[32..64], küçük uçlu) L'den büyükse ret; eşitlik geçer (core/ed25519.c).
bool _sBelowOrEqualL(Uint8List sig) => _leInt(sig.sublist(32, 64)) <= _l;

bool _same(List<int> a, List<int> b) {
  if (a.length != b.length) return false;
  var r = 0;
  for (var i = 0; i < a.length; i++) {
    r |= a[i] ^ b[i];
  }
  return r == 0;
}

/// Çekirdeğin sırası: uzunluk, sihirli, kimlik, API, boyut, anahtar, imza, özet, başlık, uid.
Future<OpenParse> checkOpenModule(Uint8List file, {Uint8List? ourKey}) async {
  if (file.length < _ticketLen) return const OpenParse(null, OpenCheck.len);
  if (file[0] != 0x52 || file[1] != 0x4f || file[2] != 0x4d || file[3] != 0x32) {
    return const OpenParse(null, OpenCheck.magic);
  }
  final t = Uint8List.sublistView(file, 0, _ticketLen);
  final img = Uint8List.sublistView(file, _ticketLen);
  final m = OpenModule._(t, img);
  OpenParse r(OpenCheck c) {
    m._check = c;
    // Manifest yalnız ok kararında ve hemen şimdi okunur: denetlenen baytlar, çağıranın tamponu sonra değişmeden önce.
    if (c == OpenCheck.ok) m._manifest = ModManifest.fromImage(img);
    return OpenParse(m, c);
  }

  if (t[4] >= 16) return r(OpenCheck.id);
  if (t[5] != 2) return r(OpenCheck.api);
  final size = _le32(t, 12);
  if (size < 48 || size > 0x4000 || size % 8 != 0) return r(OpenCheck.size);
  final ours = ourKey ?? Uint8List.fromList(signPublicKey);
  final pk = m.authorKey;
  if (_same(pk, ours) || !edPublicKeyOk(pk)) return r(OpenCheck.key);
  final sig = Uint8List.sublistView(t, 80, 144);
  var sigOk = _sBelowOrEqualL(sig);
  if (sigOk) {
    try {
      sigOk = await Ed25519().verify(
        t.sublist(0, 80),
        signature: Signature(sig, publicKey: SimplePublicKey(pk, type: KeyPairType.ed25519)),
      );
    } catch (_) {
      sigOk = false;
    }
  }
  if (!sigOk) return r(OpenCheck.sig);
  if (size != img.length) return r(OpenCheck.size);
  if (!_same(_sha256(img), t.sublist(16, 48))) return r(OpenCheck.hash);
  // Görüntü başlığı: "ROM1" ve tercih edilen yuva ile API biletle aynı; derin denetimi saat yapar.
  if (img.length < 48 || img[0] != 0x52 || img[1] != 0x4f || img[2] != 0x4d || img[3] != 0x31 || img[4] != t[4] || img[5] != t[5]) {
    return r(OpenCheck.header);
  }
  final uid = m.uid;
  if (uid == 0 || (uid & 0xffff0000) == 0x42390000) return r(OpenCheck.uid);
  return r(OpenCheck.ok);
}

const String _fpAlpha = '012345689CEGHhnr';

/// Saatin yazar parmak izi: baytların her yarım baytı bir karakter, ortadan ikiye bölünür ("xxxxxx xxxxxx").
String watchFingerprint(Uint8List hashOrTag, int length) {
  final s = StringBuffer();
  for (var i = 0; i < length; i++) {
    final b = hashOrTag[i ~/ 2];
    s.write(_fpAlpha[i.isEven ? b >> 4 : b & 15]);
  }
  final t = s.toString();
  final h = length ~/ 2;
  return '${t.substring(0, h)} ${t.substring(h)}';
}

/// Tam parmak izi: SHA-256(açık anahtar), 64 onaltılık hane, dörderli 16 grup.
String fullFingerprint(Uint8List pk) {
  final h = _sha256(pk).map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  return [for (var i = 0; i < 64; i += 4) h.substring(i, i + 4)].join(' ');
}

/// Saatin gösterdiği parmak izi uzunluğu; her sürümde 12. İleride uzarsa sürüm kapısı burada olur.
int watchFingerprintLength(String? kernelVersion) => 12;
