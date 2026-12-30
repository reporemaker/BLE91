/// Resmi Ollee yazılımıyla konuşma: yalnız ilk kurulumun gerektirdiği iki komut.
///
/// Çerçeve (Nordic UART üzerinden): `00 LEN AA 55 CRC_hi CRC_lo 02 HEDEF yük…`
/// LEN, kendisinden sonraki bayt sayısıdır (AA 55, CRC ve iç kısım); CRC, iç kısmın (02 HEDEF yük)
/// CRC-16/CCITT-FALSE değeridir. Cevabın hedefi isteğinkinden 0x20 büyüktür; uzun cevaplar birkaç bildirime bölünür.
/// Kaynak: watch/ota/ollee_ota.py.
///
/// - 0x2A sürüm: cevap 0x4A, ilk 32 bayt ASCII `DEADBEEF` + kart (`01.05.00`) + yazılım (`00.01.11`) + `DEADBEEF`.
/// - 0x21 güncelleme modu: kimlik doğrulamasız; saat yeniden başlar ve STM_OTA olarak görünür.
library;

import 'dart:async';
import 'dart:typed_data';

import 'package:universal_ble/universal_ble.dart';

import 'ble_fault.dart';
import 'link_log.dart';

const String _nusService = '6e400001-b5a3-f393-e0a9-e50e24dcca9e';
const String _nusRx = '6e400002-b5a3-f393-e0a9-e50e24dcca9e';
const String _nusTx = '6e400003-b5a3-f393-e0a9-e50e24dcca9e';

/// Bizim yazılımın denendiği tek kart. Öbür ikisi (01.04, 02.02) denenmeden kurulmaz.
const String kSupportedBoard = '01.05.00';

/// Resmi yazılımlı saat: yayındaki ad "Ollee…". Yalnız yayının kendi adına bakılır: işletim sistemi bir kez
/// bağlandığı cihaza önbellekten eski adı verebilir (bizim saat de bir zamanlar "Ollee Watch" idi).
bool isStockOllee(BleDevice d) => (d.rawName ?? '').toLowerCase().startsWith('ollee');

int crc16(List<int> bytes) {
  var v = 0xFFFF;
  for (final b in bytes) {
    v ^= b << 8;
    for (var i = 0; i < 8; i++) {
      v = (v & 0x8000) != 0 ? ((v << 1) ^ 0x1021) & 0xFFFF : (v << 1) & 0xFFFF;
    }
  }
  return v;
}

Uint8List stockFrame(int target, [List<int> payload = const []]) {
  final inner = [0x02, target, ...payload];
  final c = crc16(inner);
  return Uint8List.fromList([0x00, inner.length + 4, 0xAA, 0x55, c >> 8, c & 0xFF, ...inner]);
}

/// Bildirimleri biriktirip CRC'si tutan çerçevelerin iç kısmını (02 HEDEF yük) çıkarır.
class StockReader {
  final _buf = <int>[];

  List<List<int>> add(List<int> data) {
    _buf.addAll(data);
    final out = <List<int>>[];
    while (_buf.length >= 6) {
      if (_buf[0] != 0 || _buf[2] != 0xAA || _buf[3] != 0x55) {
        _buf.removeAt(0);
        continue;
      }
      final size = _buf[1] + 2;
      if (size < 8) {
        _buf.removeAt(0);
        continue;
      }
      if (_buf.length < size) break;
      final packet = _buf.sublist(0, size);
      _buf.removeRange(0, size);
      final inner = packet.sublist(6);
      if (crc16(inner) == (packet[4] << 8 | packet[5])) out.add(inner);
    }
    return out;
  }
}

/// Sürüm cevabından kart ve yazılım sürümü; biçim tutmazsa null.
({String board, String firmware})? parseVersion(List<int> inner) {
  if (inner.length < 34 || inner[0] != 0x02 || inner[1] != 0x4A) return null;
  final id = String.fromCharCodes(inner.sublist(2, 34));
  if (!id.startsWith('DEADBEEF') || !id.endsWith('DEADBEEF')) return null;
  final board = id.substring(8, 16), fw = id.substring(16, 24);
  final ok = RegExp(r'^\d\d\.\d\d\.\d\d$');
  if (!ok.hasMatch(board) || !ok.hasMatch(fw)) return null;
  return (board: board, firmware: fw);
}

class StockException implements Exception {
  StockException(this.message, [this.fault]);
  final String message;

  /// Bağlanılamadıysa işletim sisteminin hata kodu (ekran gerçek sebebi söyler); yoksa null.
  final BleFault? fault;
  @override
  String toString() => message;
}

class StockOllee {
  /// Kart sürümünü okur. Bağlanamazsa ya da cevap gelmezse [StockException].
  static Future<({String board, String firmware})> readVersion(String id) async {
    final reader = StockReader();
    final got = Completer<({String board, String firmware})>();
    StreamSubscription? sub;
    try {
      trackBleFaults(id);
      LinkLog.note('Resmi yazılım: sürüm okunuyor, bağlanılıyor: $id (autoConnect false, süre 20 sn)');
      await UniversalBle.connect(id, timeout: const Duration(seconds: 20));
      await UniversalBle.discoverServices(id);
      sub = UniversalBle.characteristicValueStream(id, _nusTx, serviceId: _nusService).listen((v) {
        for (final inner in reader.add(v)) {
          final r = parseVersion(inner);
          if (r != null && !got.isCompleted) got.complete(r);
        }
      });
      await UniversalBle.subscribeNotifications(id, _nusService, _nusTx);
      await UniversalBle.write(id, _nusService, _nusRx, stockFrame(0x2A));
      final v = await got.future.timeout(const Duration(seconds: 8));
      LinkLog.note('Resmi yazılım: kart ${v.board}, yazılım ${v.firmware}');
      return v;
    } on TimeoutException {
      LinkLog.note('Resmi yazılım: sürüm sorusuna cevap yok');
      throw StockException('Saat sürüm sorusuna cevap vermedi.');
    } catch (e) {
      LinkLog.note('Resmi yazılım: bağlanılamadı: $e (${bleFaultOf(id) ?? 'yerel kod yok'})');
      throw StockException('Saate bağlanılamadı: $e', bleFaultOf(id));
    } finally {
      untrackBleFaults(id); // hata kodu istisnaya alındı; abonelik açık kalmaz
      await sub?.cancel();
      LinkLog.note('Kapatma (resmi yazılım sürümü okundu): $id');
      try {
        await UniversalBle.disconnect(id);
      } catch (_) {}
    }
  }

  /// Saati güncelleme moduna alır. Saat komutla hemen yeniden başladığı için yazmanın cevabı gelmeyebilir:
  /// sonuç bootloader'ın yayında görünmesiyle anlaşılır.
  static Future<void> enterUpdateMode(String id) async {
    try {
      LinkLog.note('Resmi yazılım: güncelleme moduna alınıyor, bağlanılıyor: $id (autoConnect false, süre 20 sn)');
      await UniversalBle.connect(id, timeout: const Duration(seconds: 20));
      await UniversalBle.discoverServices(id);
      await UniversalBle.write(id, _nusService, _nusRx, stockFrame(0x21), timeout: const Duration(seconds: 5));
      LinkLog.note('Resmi yazılım: güncelleme komutu yazıldı');
    } catch (e) {
      // saat yeniden başlarken bağlantı koparsa yazma hata verir; bu beklenen
      LinkLog.note('Resmi yazılım: güncelleme komutunda hata (saat yeniden başlıyorsa beklenen): ${e.runtimeType}');
    } finally {
      LinkLog.note('Kapatma (resmi yazılım güncelleme modu): $id');
      try {
        await UniversalBle.disconnect(id);
      } catch (_) {}
    }
  }
}
