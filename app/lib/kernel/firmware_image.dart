/// Çekirdek görüntüsü ve güncelleme bileti: göndermeden önce telefonda yapılan kontroller.
/// Yanlış dosyayı durduran yer burasıdır.
/// Kaynak: watch/ota/sign.py ve ollee_ota.py (aynı kurallar).
library;

import 'dart:typed_data';

import 'package:crypto/crypto.dart' as hash;
import 'package:cryptography/cryptography.dart';

import 'pubkey.dart';

const int kAppBase = 0x08007000;
const int kOtaMagic = 0x94448A29;
const int kTicketLength = 112;
const int kFlagRestore = 1;
const List<int> _ticketMagic = [0x52, 0x4F, 0x54, 0x31]; // "ROT1"
const List<int> _buildMagic = [0x52, 0x4F, 0x42, 0x54, 0xA5, 0x5A, 0x01, 0x00]; // "ROBT" A5 5A 01 00

int _u32(Uint8List d, int off) => ByteData.sublistView(d).getUint32(off, Endian.little);

/// Bootloader bu görüntüyü kabul eder mi. Boş liste: uygun.
List<String> checkImage(Uint8List data) {
  if (data.length < 0x150) return ['çok küçük (${data.length} bayt)'];
  final problems = <String>[];
  if (data.length % 8 != 0) problems.add("boyut 8'in katı değil (${data.length} bayt)");
  if (data.length > 400 * 1024) problems.add('400 KB\'lık uygulama alanından büyük (${data.length} bayt)');
  final sp = _u32(data, 0), reset = _u32(data, 4);
  if (sp < 0x20000000 || sp > 0x20030000) problems.add('yığın işaretçisi RAM\'de değil');
  if ((reset & ~1) < kAppBase || (reset & ~1) >= kAppBase + data.length) problems.add('reset vektörü görüntünün dışında');
  final off = _u32(data, 0x140) - kAppBase;
  if (off != data.length - 4) {
    problems.add("0x140'taki işaretçi son kelimeyi göstermiyor");
  } else if (_u32(data, off) != kOtaMagic) {
    problems.add('son kelime bootloader işareti değil');
  }
  return problems;
}

/// Görüntünün içindeki derleme bilgisi; bizim çekirdek değilse null.
class BuildInfo {
  BuildInfo(this.time, this.hwMajor, this.hwMinor);
  final int time;
  final int hwMajor;
  final int hwMinor;

  static BuildInfo? find(Uint8List image) {
    int at = -1;
    for (var i = 0; i + _buildMagic.length <= image.length; i++) {
      var hit = true;
      for (var k = 0; k < _buildMagic.length && hit; k++) {
        hit = image[i + k] == _buildMagic[k];
      }
      if (!hit) continue;
      if (at >= 0) return null; // iki kez geçiyor: güvenme
      at = i;
    }
    if (at < 0 || at + 14 > image.length) return null;
    return BuildInfo(_u32(image, at + 8), image[at + 12], image[at + 13]);
  }
}

/// 112 bayt: "ROT1" | kart (2) | bayraklar | 0 | zaman u32 | boyut u32 | SHA-256 (32) | imza (64).
/// İmza ilk 48 baytın üzerindedir.
class UpdateTicket {
  UpdateTicket._(this.bytes);
  final Uint8List bytes;

  int get hwMajor => bytes[4];
  int get hwMinor => bytes[5];
  bool get isRestore => bytes[6] & kFlagRestore != 0;
  int get time => _u32(bytes, 8);
  int get size => _u32(bytes, 12);
  Uint8List get sha256 => bytes.sublist(16, 48);
  Uint8List get body => bytes.sublist(0, 48);
  Uint8List get signature => bytes.sublist(48);

  static UpdateTicket? parse(Uint8List t) {
    if (t.length != kTicketLength) return null;
    for (var i = 0; i < 4; i++) {
      if (t[i] != _ticketMagic[i]) return null;
    }
    return UpdateTicket._(Uint8List.fromList(t));
  }

  Future<bool> signatureOk([List<int> publicKey = signPublicKey]) async {
    try {
      return await Ed25519().verify(
        body,
        signature: Signature(signature, publicKey: SimplePublicKey(publicKey, type: KeyPairType.ed25519)),
      );
    } catch (_) {
      return false;
    }
  }
}

/// Bilet bu görüntüye ait mi ve bu saate gönderilebilir mi. Boş liste: gönder.
/// [watchBuildTime] saatteki çekirdeğin derleme zamanı (durum satırından); bilinmiyorsa null.
Future<List<String>> checkUpdate({
  required Uint8List image,
  required Uint8List ticket,
  required int hwMajor,
  required int hwMinor,
  int? watchBuildTime,
  List<int> publicKey = signPublicKey,
}) async {
  final bad = <String>[...checkImage(image)];
  final t = UpdateTicket.parse(ticket);
  if (t == null) return [...bad, 'bilet biçimi yanlış'];
  if (!await t.signatureOk(publicKey)) bad.add('imza tutmuyor');
  final digest = hash.sha256.convert(image).bytes;
  var same = t.size == image.length;
  for (var i = 0; i < 32 && same; i++) {
    same = digest[i] == t.bytes[16 + i];
  }
  if (!same) bad.add('bilet başka bir görüntü için');
  if (t.hwMajor != hwMajor || t.hwMinor != hwMinor) bad.add('bilet başka bir kart sürümü için (${t.hwMajor}.${t.hwMinor})');
  final info = BuildInfo.find(image);
  if (info != null && (info.time != t.time || info.hwMajor != t.hwMajor || info.hwMinor != t.hwMinor)) {
    bad.add('bilet ile görüntünün derleme zamanı ya da kart sürümü farklı');
  }
  if (info == null && !t.isRestore) bad.add('bizim olmayan görüntü, ama bilet geri dönüş bileti değil');
  if (watchBuildTime != null && t.time <= watchBuildTime) bad.add('saatteki sürüm aynı ya da daha yeni');
  return bad;
}

/// Görüntünün sürüm adı: durum cevabının kalıbı (`S|sürüm|`) görüntünün içinde düz yazı olarak durur.
/// Bulunamazsa null (ekran derleme tarihini gösterir).
String? imageVersion(Uint8List image) {
  for (var i = 0; i + 4 < image.length; i++) {
    if (image[i] != 0x53 || image[i + 1] != 0x7C) continue; // "S|"
    final start = i + 2;
    var end = start;
    while (end < image.length && end - start <= 24 && image[end] >= 0x21 && image[end] <= 0x7E && image[end] != 0x7C) {
      end++;
    }
    if (end < image.length && image[end] == 0x7C && end > start && image[start] >= 0x30 && image[start] <= 0x39) {
      return String.fromCharCodes(image.sublist(start, end));
    }
  }
  return null;
}

/// Tek dosyalık paket (make release / make restore-bundle): 112 baytlık bilet + görüntü. Paket değilse null.
(Uint8List image, Uint8List ticket)? splitBundle(Uint8List f) {
  if (f.length <= 112 + 0x150 || f[0] != 0x52 || f[1] != 0x4F || f[2] != 0x54 || f[3] != 0x31) return null; // "ROT1"
  return (Uint8List.sublistView(f, 112), Uint8List.sublistView(f, 0, 112));
}

/// Telefondaki resmi Ollee uygulamasının paketinden okunan görüntülerden, uygulamayla gelen imzalı dönüş biletine
/// (boyut ve SHA-256) uyanı. Ollee'nin dosyası bu uygulamada durmaz; yalnız bilet durur. Uyan yoksa null.
Uint8List? matchRestoreImage(Iterable<Uint8List> images, Uint8List ticket) {
  final t = UpdateTicket.parse(ticket);
  if (t == null || !t.isRestore) return null;
  for (final im in images) {
    if (im.length != t.size) continue;
    final digest = hash.sha256.convert(im).bytes;
    var same = true;
    for (var i = 0; i < 32 && same; i++) {
      same = digest[i] == t.bytes[16 + i];
    }
    if (same) return im;
  }
  return null;
}
