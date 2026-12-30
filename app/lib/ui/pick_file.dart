/// Dosya seçici: telefonun ya da bilgisayarın kendi penceresi (file_picker). Saat yazılımı dosyaları ve başka yazarın mod
/// dosyası buradan seçilir. Testler seçiciyi [debugPickFiles] ile değiştirir.
library;

import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;

/// Seçilen dosya: adı, boyu ve baytları. Baytlar [pickFiles]'ın sınırından büyükse okunmaz (null).
typedef PickedFile = ({String name, int size, Uint8List? bytes});

/// Testlerde dosya seçicinin yerine geçer ([many]: birden çok dosya istendi).
@visibleForTesting
Future<List<PickedFile>> Function({bool many})? debugPickFiles;

/// Dosya penceresini açar. [many] false ise yalnız bir dosya seçilir. [maxBytes]: bundan büyük dosya okunmaz (baytlar
/// null, boyu bilinir ya da bilinmiyorsa sınırı aşan ilk okuma boyu). Dosya okunamazsa boy -1, baytlar null. Vazgeçilirse
/// boş liste.
Future<List<PickedFile>> pickFiles({bool many = true, int? maxBytes}) async {
  final fake = debugPickFiles;
  if (fake != null) return fake(many: many);
  final files = many ? await FilePicker.pickFiles() : [?await FilePicker.pickFile()];
  final out = <PickedFile>[];
  for (final f in files) {
    try {
      final size = await f.length();
      if (maxBytes != null && size != null && size > maxBytes) {
        out.add((name: f.name, size: size, bytes: null));
        continue;
      }
      // boy bilinmese de okuma sınırda durur: büyük dosya bütünüyle belleğe alınmaz
      final buf = BytesBuilder(copy: false);
      var over = false;
      await for (final chunk in f.readAsByteStream()) {
        buf.add(chunk);
        if (maxBytes != null && buf.length > maxBytes) {
          over = true;
          break;
        }
      }
      out.add((name: f.name, size: buf.length, bytes: over ? null : buf.takeBytes()));
    } catch (_) {
      out.add((name: f.name, size: -1, bytes: null));
    }
  }
  return out;
}
