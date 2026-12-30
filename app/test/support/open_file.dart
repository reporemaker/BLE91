/// Yalnız test: gerçekten imzalı açık modül dosyası ("ROM2" bilet + "ROM1" görüntü), ota/sign.py sign-module-open gibi.
/// Anahtar tohumdan türetilir (her çalıştırmada aynı); uygulamaya hiçbir yazar anahtarı ya da görüntüsü girmez.
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as hash;
import 'package:cryptography/cryptography.dart';

Future<Uint8List> signedOpenFile({int slot = 9, int uid = 0x1234abcd, int time = 5000, int seed = 1, String label = 'AB', int size = 48}) async {
  final kp = await Ed25519().newKeyPairFromSeed(List.filled(32, seed));
  final pk = (await kp.extractPublicKey()).bytes;
  final img = Uint8List(size);
  final ib = ByteData.sublistView(img);
  img.setAll(0, 'ROM1'.codeUnits);
  img[4] = slot;
  img[5] = 2;
  img.setAll(36, label.codeUnits.take(4));
  ib.setUint32(44, uid, Endian.little);
  final t = Uint8List(144);
  final tb = ByteData.sublistView(t);
  t.setAll(0, 'ROM2'.codeUnits);
  t[4] = slot;
  t[5] = 2;
  tb.setUint32(8, time, Endian.little);
  tb.setUint32(12, size, Endian.little);
  t.setAll(16, hash.sha256.convert(img).bytes);
  t.setAll(48, pk);
  final sig = await Ed25519().sign(t.sublist(0, 80), keyPair: kp);
  t.setAll(80, sig.bytes);
  return Uint8List.fromList([...t, ...img]);
}

/// Ortak manifest vektörlerindeki imzalı açık modül dosyası (test/data/module_manifest_vectors.json, "images" bölümü,
/// Görev 7.3): "good" Garaj (yazar "Ayse K."), "reserved_author" yazarı "BLE91". Yalnız testte okunur.
Uint8List vectorOpenFile(String name) {
  final v = jsonDecode(File('test/data/module_manifest_vectors.json').readAsStringSync()) as Map<String, dynamic>;
  final c = (v['images'] as List).cast<Map<String, dynamic>>().firstWhere((e) => e['name'] == name);
  final s = c['file'] as String;
  return Uint8List.fromList([for (var i = 0; i < s.length; i += 2) int.parse(s.substring(i, i + 2), radix: 16)]);
}
