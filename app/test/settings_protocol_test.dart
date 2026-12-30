// Çekirdek 0.2 ayar komutları ('G', 'E', 'O') ve telefondaki kopya (model) arasındaki çeviri.
import 'package:flutter_test/flutter_test.dart';
import 'package:ble91/app/model.dart';
import 'package:ble91/kernel/protocol.dart';

void main() {
  test('G cevabı çözülür (main.c ble_on_cmd biçimi)', () {
    final k = KernelSettings.parse('G|7|30|1|0|1|1|0|0|0|5|0|00010203|')!;
    expect(
      [k.alarmH, k.alarmM, k.alarmOn, k.chimeOn, k.sleepMode, k.sleepDur, k.dayLang, k.h12, k.cdH, k.cdM, k.cdS],
      [7, 30, true, false, 1, 1, 0, false, 0, 5, 0],
    );
    expect(k.main, [0, 1, 2, 3]);
    expect(k.second, isEmpty);
    expect(KernelSettings.parse('G|7|30|1|0|1|1|0|0|0|5|0|0001020|'), isNull, reason: 'tek sayıda hane');
    expect(KernelSettings.parse('ERR ?'), isNull);
    expect(KernelSettings.parse('S|0.1.0|2980|100|0|0|0|0|L|1'), isNull);
  });

  test('Almanca gün adı (2) ve sürüm karşılaştırması', () {
    final k = KernelSettings.parse('G|7|30|1|0|1|1|2|0|0|5|0|0003|')!;
    expect(k.dayLang, 2);
    expect(k.valid, isTrue);
    expect(KernelCommands.writeSettings(k)[7], 2);
    expect(KernelSettings.parse('G|7|30|1|0|1|1|3|0|0|5|0|0003|')!.dayLang, 0, reason: 'bilinmeyen dil Türkçe sayılır');
    expect(versionAtLeast('0.2.0-dev6', '0.2.0-dev6'), isTrue);
    expect(versionAtLeast('0.2.0-dev5', '0.2.0-dev6'), isFalse);
    expect(versionAtLeast('0.2.0-dev10', '0.2.0-dev6'), isTrue);
    expect(versionAtLeast('0.2.0', '0.2.0-dev6'), isTrue, reason: 'yayın, devlerinden yeni');
    expect(versionAtLeast('0.1.9', '0.2.0-dev6'), isFalse);
    expect(versionAtLeast('0.9.0', '0.2.0-dev24'), isTrue, reason: 'dev numaralarından yeni sıraya geçiş');
    expect(versionAtLeast('0.9.10', '0.9.2'), isTrue, reason: 'alanlar sayı olarak karşılaştırılır');
    expect(versionAtLeast('0.9.9', '1.0.0'), isFalse);
    expect(versionAtLeast(null, '0.2.0-dev6'), isFalse);
    final w = WatchSettings()..dayLang = 2;
    expect(w.day(DateTime(2026, 12, 23)), 'MI');
    expect(w.day(DateTime(2026, 12, 24)), 'dO');
  });

  test('E ve O baytları', () {
    final k = KernelSettings.parse('G|23|59|1|1|2|3|1|1|9|59|59|000314|0211')!;
    expect(KernelCommands.writeSettings(k), [0x45, 23, 59, 1, 1, 2, 3, 1, 1, 9, 59, 59]);
    expect(KernelCommands.writeMenu(k.main, k.second), [0x4F, 3, 0, 3, 0x14, 2, 2, 0x11]);
    expect(k.valid, isTrue);
    expect(KernelSettings.parse('G|7|30|1|0|1|1|0|0|0|0|0|0003|')!.valid, isFalse, reason: 'sıfır süreli geri sayım');
    expect(KernelSettings.parse('G|24|0|1|0|1|1|0|0|0|5|0|0003|')!.valid, isFalse);
  });

  test('menü yerleşimi kuralı (core/menu.c ile aynı)', () {
    expect(menuLayoutOk([0, 1, 2, 3], []), isTrue);
    expect(menuLayoutOk([0, 1], [3]), isTrue, reason: '00 ikinci menüde olabilir');
    expect(menuLayoutOk([1, 0, 3], []), isFalse, reason: 'saat ilk değil');
    expect(menuLayoutOk([0, 1], []), isFalse, reason: '00 yok');
    expect(menuLayoutOk([0, 3], [3]), isFalse, reason: 'iki kez');
    expect(menuLayoutOk([0, 3, 4], []), isFalse, reason: 'WA listede durmaz');
    expect(menuLayoutOk([0, 3], [0]), isFalse);
    expect(menuLayoutOk([0, 3, 0x20], []), isFalse);
    expect(menuLayoutOk([0, 3, 0x10, 0x11, 0x12, 0x13, 0x14, 0x15, 0x16], []), isFalse, reason: 'en çok 8');
  });

  test('model: saatten okunan yerleşim ve geri yazılan', () {
    final w = WatchSettings();
    expect(w.toKernel().main, [0, 1, 2, 3]);
    w.fromKernel(KernelSettings.parse('G|6|45|0|1|2|0|1|1|1|0|0|0003|0214')!);
    expect(w.inMenu(Where.main).map((m) => m.id), ['saat', '00']);
    expect(w.inMenu(Where.second).map((m) => m.id), ['st', '8']);
    expect(w.byId('al')!.where, Where.off);
    expect(w.byId('wa')!.where, Where.lost, reason: 'WA yerinde kalır');
    expect(w.catalog.contains('8'), isFalse, reason: 'saatte duran modül eklenmiş sayılır');
    expect([w.ah, w.am, w.alarm, w.chime, w.sleep, w.dur, w.dayLang, w.fmt, w.ch], [6, 45, false, true, 2, 0, 1, 1, 1]);
    final k = w.toKernel();
    expect(k.main, [0, 3]);
    expect(k.second, [2, 0x14]);
    expect(menuLayoutOk(k.main, k.second), isTrue);
  });

  test('model: anlık kopya geri yüklenir', () {
    final w = WatchSettings();
    final s = w.snapshot();
    w.add('2F');
    w.place(w.byId('al')!, Where.off);
    w.alarm = false;
    w.reorder(Where.main, ['saat', '00', 'st']);
    w.restore(s);
    expect(w.toKernel().main, [0, 1, 2, 3]);
    expect(w.toKernel().second, isEmpty);
    expect(w.alarm, isTrue);
    expect(w.catalog.contains('2F'), isTrue);
    expect(w.byId('2F'), isNull);
  });
}
