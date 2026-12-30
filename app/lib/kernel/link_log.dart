/// Bağlantı günlüğü: saatle Bluetooth bağlantısının olayları kalıcı bir dosyaya yazılır (sorun olunca sonradan
/// bakılabilsin diye; 23 Aralık 2026'da saat eşleşme penceresinde yayın yapmadığında ne olduğu görülemedi).
///
/// Dosya: uygulama destek klasöründe `logs/link.log` (macOS: `~/Library/Application Support/<paket kimliği>/logs/`,
/// peers.json ile aynı kökte; Android: uygulamanın özel deposu `files/logs/`). 256 KB'yi aşınca `link.log.1` olur
/// (bir eski dosya tutulur). Zaman damgası yerel saat.
///
/// Yazılanlar: tarama, bağlanma isteği, işletim sisteminin bağlantı olayları (hata kodu ve yerel kod), selam (sürüm,
/// wid), oturum, eşleşme aşamaları, KernelLink durumu, kapatma çağrıları. ASLA yazılmayanlar: eşleşme kodu, anahtarlar,
/// NA/NW, çerçeve içeriği ve saatten gelen şifreli satırlar. Yazma hatası uygulamayı bozmaz: satır sessizce düşer.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:universal_ble/universal_ble.dart';

class LinkLog {
  LinkLog(this.file, {this.maxBytes = kMaxBytes, DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  /// Dosyanın en büyük boyu; aşılınca döndürülür.
  static const int kMaxBytes = 256 * 1024;

  /// Uygulamanın günlüğü (main açar). Yoksa (testler, gösterim) satırlar hiçbir yere yazılmaz.
  static LinkLog? current;

  /// [current]'a bir satır ekler; günlük açık değilse hiçbir şey yapmaz.
  static void note(String line) => current?.add(line);

  /// Uygulama destek klasöründeki günlük. Klasör bulunamazsa null.
  static Future<LinkLog?> open() async {
    try {
      final dir = await getApplicationSupportDirectory();
      return LinkLog(File('${dir.path}/logs/link.log'));
    } catch (_) {
      return null;
    }
  }

  final File file;
  final int maxBytes;
  final DateTime Function() _clock;

  /// Döndürülen eski dosya.
  File get previous => File('${file.path}.1');

  Future<void> _tail = Future<void>.value();
  int? _size;

  static String _two(int v) => v.toString().padLeft(2, '0');

  /// Yerel saat: 2026-12-23 14:05:09.123
  String _stamp() {
    final t = _clock();
    return '${t.year}-${_two(t.month)}-${_two(t.day)} ${_two(t.hour)}:${_two(t.minute)}:${_two(t.second)}.${t.millisecond.toString().padLeft(3, '0')}';
  }

  /// Satırı sıraya koyar (zaman damgası şimdi alınır). Satır içindeki satır sonları boşluk olur.
  void add(String line) {
    final text = '${_stamp()}  ${line.replaceAll(RegExp(r'[\r\n]+'), ' ')}\n';
    _tail = _tail.then((_) => _write(text));
  }

  Future<void> _write(String text) async {
    try {
      final bytes = utf8.encode(text);
      await file.parent.create(recursive: true);
      var size = _size ??= await file.exists() ? await file.length() : 0;
      if (size > 0 && size + bytes.length > maxBytes) {
        if (await previous.exists()) await previous.delete();
        await file.rename(previous.path);
        size = 0;
      }
      await file.writeAsBytes(bytes, mode: FileMode.append);
      _size = size + bytes.length;
    } catch (_) {
      _size = null; // bir sonraki satır boyu yeniden okur
    }
  }

  /// Sıradaki bütün satırlar yazılınca biter.
  Future<void> flush() => _tail;

  /// Eski dosya ve şimdiki dosya, eskiden yeniye. Okunamazsa boş.
  Future<String> read() async {
    await flush();
    final out = StringBuffer();
    for (final f in [previous, file]) {
      try {
        if (await f.exists()) out.write(utf8.decode(await f.readAsBytes(), allowMalformed: true));
      } catch (_) {}
    }
    return out.toString();
  }

  /// İşletim sisteminin bütün cihazlar için bağlantı olayları (universal_ble'nin tek genel dinleyicisi): bağlandı,
  /// koptu, hata türü ve yerel kod (macOS CBError, Android GATT/HCI). Uygulamanın beklemediği bir bağlantı da görünür.
  static void watchConnections() {
    UniversalBle.onConnectionChange = (c) {
      final why = [
        if (c.errorCode != null) 'tür ${c.errorCode!.name}',
        if (c.nativeErrorCode != null) 'yerel kod ${c.nativeErrorCode}',
      ];
      // Kodsuz "koptu" çoğu zaman uygulamanın kendi kapatmasıdır (universal_ble zaten kopmuş cihaza disconnect'te de yayar):
      // hemen öncesindeki "Kapatma (…)" satırına bakılır.
      final tail = why.isNotEmpty ? ' (${why.join(', ')})' : (c.isConnected ? '' : ' (kodsuz: uygulamanın kapatması olabilir)');
      note('BLE ${c.deviceId}: ${c.isConnected ? 'bağlandı' : 'koptu'}$tail');
    };
  }
}
