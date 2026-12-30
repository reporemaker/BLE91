/// Telefonda saklanan çekirdek sürümleri (görüntü + bilet) ve "son iyi sürüm" işareti.
/// Saat güncelleme modunda kalırsa geri dönüş buradan yapılır (0.1: geri dönüşü telefon yapar).
///
/// Dosyalar: `<derleme zamanı>.bin`, `<derleme zamanı>.ticket`, `last_good` (içinde derleme zamanı).
/// Depoya yalnız checkUpdate'ten geçen çiftler girer.
library;

import 'dart:io';
import 'dart:typed_data';

import 'firmware_image.dart';
import 'pubkey.dart';

class StoredFirmware {
  StoredFirmware(this.time, this.image, this.ticket);

  /// Derleme zamanı (Unix saniyesi); sürümleri sıralar.
  final int time;
  final Uint8List image;
  final Uint8List ticket;
}

class FirmwareStore {
  FirmwareStore(this.dir, {this.hwMajor = 1, this.hwMinor = 5, this.keep = 3, this.publicKey = signPublicKey});

  /// İmza anahtarı (testte sahte anahtar verilir).
  final List<int> publicKey;

  final Directory dir;
  final int hwMajor;
  final int hwMinor;

  /// Saklanan sürüm sayısı; son iyi sürüm silinmez.
  final int keep;

  File _f(int time, String ext) => File('${dir.path}/$time.$ext');
  File get _last => File('${dir.path}/last_good');

  /// Çifti kontrol edip saklar. Sorun varsa liste döner ve hiçbir şey yazılmaz.
  Future<List<String>> add(Uint8List image, Uint8List ticket) async {
    // Geri dönüş (resmi firmware) dosyası sürüm deposuna girmez: "güncelle" onu yükleyip saati silmesin.
    if (UpdateTicket.parse(ticket)?.isRestore == true) return const ['geri dönüş dosyası: sürüm deposuna girmez'];
    final bad = await checkUpdate(image: image, ticket: ticket, hwMajor: hwMajor, hwMinor: hwMinor, publicKey: publicKey);
    if (bad.isNotEmpty) return bad;
    final t = UpdateTicket.parse(ticket)!.time;
    await dir.create(recursive: true);
    await _f(t, 'bin').writeAsBytes(image, flush: true);
    await _f(t, 'ticket').writeAsBytes(ticket, flush: true);
    await _prune();
    return const [];
  }

  // ---------------------------------------------------------------- resmi firmware'e dönüş
  File get _restore => File('${dir.path}/restore.rofw');

  /// Resmi firmware'e dönüş paketi (geri dönüş bileti + resmi görüntü) saklanır. Sorun yoksa boş liste.
  Future<List<String>> setRestore(Uint8List image, Uint8List ticket) async {
    if (UpdateTicket.parse(ticket)?.isRestore != true) return const ['geri dönüş bileti değil'];
    final bad = await checkUpdate(image: image, ticket: ticket, hwMajor: hwMajor, hwMinor: hwMinor, publicKey: publicKey);
    if (bad.isNotEmpty) return bad;
    await dir.create(recursive: true);
    await _restore.writeAsBytes([...ticket, ...image], flush: true);
    return const [];
  }

  /// Saklı dönüş paketi (yeniden denetlenir); yoksa ya da bozulduysa null.
  Future<(Uint8List image, Uint8List ticket)?> restore() async {
    if (!await _restore.exists()) return null;
    final b = splitBundle(await _restore.readAsBytes());
    if (b == null || UpdateTicket.parse(b.$2)?.isRestore != true) return null;
    final bad = await checkUpdate(image: b.$1, ticket: b.$2, hwMajor: hwMajor, hwMinor: hwMinor, publicKey: publicKey);
    return bad.isEmpty ? b : null;
  }

  Future<List<int>> times() async {
    if (!await dir.exists()) return [];
    final out = <int>[];
    await for (final e in dir.list()) {
      final name = e.uri.pathSegments.last;
      if (!name.endsWith('.bin')) continue;
      final t = int.tryParse(name.substring(0, name.length - 4));
      if (t != null && await _f(t, 'ticket').exists()) out.add(t);
    }
    out.sort();
    return out;
  }

  /// Saklanan çift; dosya bozulmuşsa (kontrol tutmuyorsa) null.
  Future<StoredFirmware?> get(int time) async {
    final b = _f(time, 'bin'), k = _f(time, 'ticket');
    if (!await b.exists() || !await k.exists()) return null;
    final image = await b.readAsBytes(), ticket = await k.readAsBytes();
    final bad = await checkUpdate(image: image, ticket: ticket, hwMajor: hwMajor, hwMinor: hwMinor, publicKey: publicKey);
    return bad.isEmpty ? StoredFirmware(time, image, ticket) : null;
  }

  Future<StoredFirmware?> newest() async {
    final t = await times();
    return t.isEmpty ? null : get(t.last);
  }

  Future<int?> lastGoodTime() async {
    if (!await _last.exists()) return null;
    return int.tryParse((await _last.readAsString()).trim());
  }

  /// Saatte çalıştığı görülen sürüm (güncellemeden sonra saat bu derleme zamanını bildirdi).
  Future<void> markGood(int time) async {
    await dir.create(recursive: true);
    await _last.writeAsString('$time', flush: true);
    await _prune();
  }

  Future<StoredFirmware?> lastGood() async {
    final t = await lastGoodTime();
    return t == null ? null : get(t);
  }

  Future<void> _prune() async {
    final all = await times();
    final good = await lastGoodTime();
    final drop = all.where((t) => t != good).toList();
    while (drop.length > keep - (good != null && all.contains(good) ? 1 : 0) && drop.isNotEmpty) {
      final t = drop.removeAt(0);
      for (final ext in ['bin', 'ticket']) {
        try {
          await _f(t, ext).delete();
        } catch (_) {}
      }
    }
  }
}
