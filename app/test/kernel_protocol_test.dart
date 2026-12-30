import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ble91/kernel/kernel_link.dart';
import 'package:ble91/kernel/protocol.dart';

void main() {
  test('durum satırı (saatten alınan gerçek cevap)', () {
    final s = WatchStatus.parse('S|0.1.0-dev20|2580|6|0|0|0|0|E|1797705742')!;
    expect(s.version, '0.1.0-dev20');
    expect(s.batteryMv, 2580);
    expect(s.batteryPct, 6);
    expect(s.secondMenu, false);
    expect(s.lost, false);
    expect(s.crashes, 0);
    expect(s.clockSource, 'E');
    expect(s.buildTime, 1797705742);
    expect(s.isProbe, false);
    expect(WatchStatus.parse('S|probe-4|2600|8|0|0|0|0|E|1')!.isProbe, true);
  });

  test('bozuk durum satırı reddedilir', () {
    expect(WatchStatus.parse(''), isNull);
    expect(WatchStatus.parse('OK T'), isNull);
    expect(WatchStatus.parse('S|x|2580|6|0|0|0|0|E'), isNull); // alan eksik
    // yeni çekirdek sona alan ekleyebilir (dev17): bilinen alanlar okunur, fazlası yok sayılır
    final more = WatchStatus.parse('S|0.2.0-dev17|2580|6|0|0|0|0|E|1797705742|L3|x')!;
    expect(more.version, '0.2.0-dev17');
    expect(more.buildTime, 1797705742);
    expect(WatchStatus.parse('S|x|abc|6|0|0|0|0|E|1'), isNull); // sayı değil
    expect(WatchStatus.parse('D|5|6|7050|7050|7500|300|35'), isNull); // başka komutun cevabı
  });

  test('pil defteri (saatten alınan gerçek cevap)', () {
    final b = BatteryLedger.parse('D|5|6|7060|7050|7500|300|35')!;
    expect(b.days, 5);
    expect(b.pct, 6);
    expect(b.usedMah, closeTo(70.60, 1e-9));
    expect(b.seedMah, closeTo(70.50, 1e-9));
    expect(b.capacityMah, 75);
    expect(b.age, const Duration(minutes: 5));
    expect(b.rateUa, 35);
    expect(BatteryLedger.parse('D|-1|100|0|0|7500|0|35')!.days, isNull); // saat henüz bilmiyor
    expect(BatteryLedger.parse('D|5|6'), isNull);
  });

  test('ivmeölçer ve depo', () {
    final a = AccelStatus.parse('A|1|0|0|12|3|1')!;
    expect([a.ok, a.taps, a.lastSequence, a.radioOn], [true, 12, 3, true]);
    final k = StoreStatus.parse('K|1|120|0|0')!;
    expect([k.ok, k.usedBytes, k.compactions, k.errors], [true, 120, 0, 0]);
    expect(AccelStatus.parse('A|1|0'), isNull);
    expect(StoreStatus.parse('K|1|x|0|0'), isNull);
  });

  test('saat komutu', () {
    expect(KernelCommands.time(DateTime(2026, 12, 19, 19, 43, 13)), [0x54, 26, 12, 19, 19, 43, 13]);
    expect(KernelCommands.time(DateTime(2030, 1, 2, 3, 4, 5)), [0x54, 30, 1, 2, 3, 4, 5]);
  });

  test('kayıp numarası kuralı çekirdekle aynı', () {
    expect(lostNumberOk('+00 12 345 67 89'), true);
    expect(lostNumberOk('0-1 2'), true);
    expect(lostNumberOk(''), false);
    expect(lostNumberOk('1' * 36), true);
    expect(lostNumberOk('1' * 37), false);
    expect(lostNumberOk('+00 (76)'), false);
    expect(lostNumberOk('abc'), false);
    expect(KernelCommands.lostNumber('abc'), isNull);
    expect(KernelCommands.lostNumber('+1 2')!, [0x4E, 0x2B, 0x31, 0x20, 0x32]);
  });

  test('kısa komut tek parça, uzun komut + ve = ile bölünür', () {
    expect(packets(KernelCommands.status()), [
      [0x53],
    ]);
    final twenty = Uint8List.fromList(List.filled(20, 0x41));
    expect(packets(twenty).length, 1);

    final cmd = KernelCommands.update(Uint8List.fromList(List.generate(112, (i) => i)));
    final p = packets(cmd);
    expect(cmd.length, 113);
    expect(p.length, 7); // 6 × 18 + 5
    for (final part in p.take(6)) {
      expect(part[0], 0x2B);
      expect(part.length, 19);
    }
    expect(p.last[0], 0x3D);
    expect(p.last.length, 6);
    expect([for (final part in p) ...part.skip(1)], cmd); // birleşince aynı komut
    for (final part in p) {
      expect(part.length <= kMaxPacket, true);
    }
    // tam 18'in katı: son parça yine '=' ile gider
    final exact = packets(Uint8List.fromList(List.filled(36, 1)));
    expect([exact.length, exact[0][0], exact[1][0]], [2, 0x2B, 0x3D]);
    // '+' ya da '=' ile başlayan kısa komut parça sanılmasın diye sarılır
    expect(packets(Uint8List.fromList([0x2B, 1])), [
      [0x3D, 0x2B, 1],
    ]);
  });

  test('bilet cevapları', () {
    expect(ticketReplyText('OK U'), contains('kabul'));
    expect(ticketReplyText('ERR U OLD'), contains('yeni'));
    expect(ticketReplyText('???'), contains('Beklenmeyen'));
  });

  test('cevap yalnız kendi komutuna eşlenir (geç gelen eski cevap atlanır)', () {
    expect(KernelLink.answers('OK J', 'J'), isTrue);
    expect(KernelLink.answers('OK J', 'O'), isFalse); // 'O' komutu, geç gelmiş 'J' cevabını almaz
    expect(KernelLink.answers('OK O', 'O'), isTrue);
    expect(KernelLink.answers('ERR E', 'E'), isTrue);
    expect(KernelLink.answers('ERR J BUSY', 'E'), isFalse);
    expect(KernelLink.answers('S|0.2|3000', 'S'), isTrue);
    expect(KernelLink.answers('Y', 'Y'), isTrue);
    expect(KernelLink.answers('AR|1|2', 'A'), isTrue);
    expect(KernelLink.answers('V|3|', 'S'), isFalse);
    expect(KernelLink.answers('OK +', '+'), isTrue);
    expect(KernelLink.answers('ERR ?', 'Q'), isTrue); // eski çekirdek komutu tanımaz
    expect(KernelLink.answers('ERR LONG', '+'), isTrue);
  });

  group('saatin ışığı (dev22, Görev 9.6)', () {
    test('komut baytları ve sabitler', () {
      expect(KernelCommands.lightGet(), [0x47, 0x4C]);
      expect(KernelCommands.lightSet(1, 5), [0x45, 0x4C, 1, 5]);
      expect(kLightMin, '0.2.0-dev22');
      expect(kLightSeconds, [1, 2, 3, 5]);
      expect(kLightColors, 7);
      expect(kLightDefault, (dur: 1, color: 6), reason: 'bugünkü saat: 2 sn beyaz (light_init)');
      expect(versionAtLeast('0.2.0-dev22', kLightMin), isTrue);
      expect(versionAtLeast('0.2.0-dev21', kLightMin), isFalse);
    });

    test('parseLight: yalnız "GL|süre|renk" ve sınır içi', () {
      expect(parseLight('GL|1|0'), (dur: 1, color: 0));
      expect(parseLight('GL|3|6'), (dur: 3, color: 6));
      expect(parseLight('GL|0|0'), (dur: 0, color: 0));
      for (final bad in ['GL|4|0', 'GL|0|7', 'G|1|0', 'ERR EL', 'OK EL', 'GL|1', 'GL|1|0|2', 'GL|-1|0', 'GL||0', 'GL|a|0', 'ERR ?', '']) {
        expect(parseLight(bad), isNull, reason: bad);
      }
      expect(parseLight(null), isNull);
      // eski saatin 'G' 'L' cevabı ayar satırıdır
      expect(parseLight('G|7|30|1|0|1|1|0|0|0|5|0|0102|'), isNull);
    });

    test('cevap eşleme: GL ışık komutuna, OK EL / ERR EL yazmaya', () {
      expect(KernelLink.answers('GL|1|6', 'G'), isTrue);
      expect(KernelLink.answers('OK EL', 'E'), isTrue);
      expect(KernelLink.answers('ERR EL', 'E'), isTrue);
    });
  });
}
