import 'package:flutter_test/flutter_test.dart';
import 'package:ble91/kernel/stock_ollee.dart';

/// Resmi Ollee yazılımının çerçevesi: güncelleme modu komutu saatte denenmiş baytlarla aynı olmalı
/// (watch/ota/ollee_ota.py UPDATE_MODE).
void main() {
  test('güncelleme modu çerçevesi bilinen baytlarla aynı', () {
    expect(stockFrame(0x21), [0x00, 0x06, 0xAA, 0x55, 0x4F, 0x2E, 0x02, 0x21]);
  });

  test('sürüm cevabı bölünmüş bildirimlerden okunur, kart ve yazılım ayrılır', () {
    final id = 'DEADBEEF01.05.0000.01.11DEADBEEF'.codeUnits;
    final frame = stockFrame(0x4A, [...id, 0x00, 0x00, 0x0B, 0x3F]);
    final r = StockReader();
    expect(r.add(frame.sublist(0, 20)), isEmpty);
    expect(r.add(frame.sublist(20, 40)), isEmpty);
    final got = r.add(frame.sublist(40));
    expect(got, hasLength(1));
    final v = parseVersion(got.single);
    expect(v?.board, '01.05.00');
    expect(v?.firmware, '00.01.11');
  });

  test('CRC tutmayan ya da biçimi bozuk cevap kabul edilmez', () {
    final frame = stockFrame(0x4A, 'DEADBEEF01.05.0000.01.11DEADBEEF'.codeUnits);
    final bad = [...frame]..[10] ^= 1;
    expect(StockReader().add(bad), isEmpty);
    expect(parseVersion(stockFrame(0x4A, 'XXXXXXXX01.05.0000.01.11DEADBEEF'.codeUnits).sublist(6)), isNull);
    expect(parseVersion([0x02, 0x4A, 1, 2, 3]), isNull);
  });

  test('yalnız denenmiş kart kabul edilir', () {
    expect(kSupportedBoard, '01.05.00');
  });
}
