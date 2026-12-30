// Altı alarm, kronometre/geri sayım kumandası ve ayarların saatle birleştirilmesi (çekirdek 0.2.0-dev7).
import 'package:flutter_test/flutter_test.dart';
import 'package:ble91/app/model.dart';
import 'package:ble91/kernel/protocol.dart';

KernelSettings settings({int ah = 7, int am = 30, bool on = true, bool h12 = false, int sleep = 1, int cdM = 5, int cdS = 0}) => KernelSettings(
  alarmH: ah,
  alarmM: am,
  alarmOn: on,
  chimeOn: false,
  sleepMode: sleep,
  sleepDur: 1,
  dayLang: 0,
  h12: h12,
  cdH: 0,
  cdM: cdM,
  cdS: cdS,
  main: const [0, 1, 2, 3],
  second: const [],
);

void main() {
  const a0 = WatchAlarm(h: 7, m: 30);
  const a1 = WatchAlarm(h: 6, m: 45, days: WatchAlarm.weekdays, snooze: false, tune: 3);

  test('alarm tablosu: yazılan baytlar geri okunur', () {
    final cmd = KernelCommands.writeAlarms([a0, a1, null, null, null, null]);
    expect(cmd.length, 26);
    expect(cmd.sublist(0, 10), [0x43, 0x41, 7, 30, 0x7F, 0xC8, 6, 45, 0x3E, 0xC3]);
    final reply = 'C|${cmd.skip(2).map((b) => b.toRadixString(16).padLeft(2, '0')).join()}';
    final back = parseAlarms(reply)!;
    expect(back.map((a) => a?.bytes).toList(), [a0.bytes, a1.bytes, null, null, null, null]);
  });

  test('bozuk ya da eski çekirdek cevabı: null', () {
    for (final r in [null, 'ERR ?', 'C|', 'C|${'0' * 47}', 'C|18${'0' * 46}', 'C|zz${'0' * 46}']) {
      expect(parseAlarms(r), isNull, reason: '$r');
    }
  });

  test('sıradaki çalma', () {
    final mon = DateTime(2026, 12, 21, 7); // pazartesi
    expect(a0.next(mon), DateTime(2026, 12, 21, 7, 30));
    expect(a0.next(DateTime(2026, 12, 21, 7, 30)), DateTime(2026, 12, 22, 7, 30));
    expect(a1.next(DateTime(2026, 12, 25, 12)), DateTime(2026, 12, 28, 6, 45)); // cuma öğlen -> pazartesi
    expect(const WatchAlarm(h: 9, m: 0, days: WatchAlarm.weekend).next(mon), DateTime(2026, 12, 26, 9));
    expect(const WatchAlarm(h: 9, m: 0, days: 1).next(DateTime(2026, 12, 27, 10)), DateTime(2027, 1, 3, 9)); // pazar, bir hafta sonra
    expect(const WatchAlarm(h: 6, m: 0, days: 0).next(mon), DateTime(2026, 12, 22, 6)); // tek sefer
    expect(a0.copy(on: false).next(mon), isNull);
    final w = WatchSettings()..setAlarms([a0, a1, null, null, null, null]);
    expect(w.nextAlarm(DateTime(2026, 12, 21, 8)), DateTime(2026, 12, 22, 6, 45));
    expect([w.ah, w.am, w.alarm], [7, 30, true]);
  });

  test('çalışan süreler okunduğu andan ilerler', () {
    final t = DateTime(2026);
    final r = WatchRun.parse('X|1|61500|2|1|5000', t)!;
    expect(r.sw(t.add(const Duration(seconds: 2))).inMilliseconds, 63500);
    expect(r.left(t.add(const Duration(seconds: 2))).inMilliseconds, 3000);
    expect(r.left(t.add(const Duration(seconds: 9))), Duration.zero);
    expect(WatchRun.parse('X|0|61500|0|2|5000', t)!.left(t.add(const Duration(seconds: 9))).inMilliseconds, 5000);
    expect(WatchRun.parse('ERR X', t), isNull);
  });

  test('saatte tuşla değişen ayar, telefondan yazınca geri alınmaz', () {
    final base = settings();
    final fresh = settings(ah: 6, am: 15, on: false, h12: true); // saatte değişti
    final k = KernelSettings.merge(base, settings(sleep: 2), fresh); // telefonda yalnız uyku değişti
    expect(k.bytes, settings(ah: 6, am: 15, on: false, h12: true, sleep: 2).bytes);
    // telefonda yalnız dakika değiştiyse saat de telefondan gelir
    expect(KernelSettings.merge(base, settings(am: 45), fresh).bytes.sublist(0, 2), [7, 45]);
    expect(KernelSettings.merge(base, settings(cdM: 0, cdS: 30), settings(cdM: 9)).bytes.sublist(8), [0, 0, 30]);
  });
}
