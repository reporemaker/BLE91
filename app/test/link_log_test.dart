// Bağlantı günlüğü dosyası (lib/kernel/link_log.dart): yerel saat damgası, sıra, döndürme, okunma, yazma hatası.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ble91/kernel/link_log.dart';

void main() {
  late Directory tmp;

  setUp(() async => tmp = await Directory.systemTemp.createTemp('linklog'));
  tearDown(() async {
    LinkLog.current = null;
    await tmp.delete(recursive: true);
  });

  test('satırlar sırayla, yerel saat damgasıyla; satır sonu tek satıra iner; klasör yoksa açılır', () async {
    final log = LinkLog(File('${tmp.path}/logs/link.log'), clock: () => DateTime(2026, 12, 23, 9, 5, 7, 42));
    log.add('bir');
    log.add('iki\nüç\r\n');
    await log.flush();
    expect(log.file.readAsStringSync(), '2026-12-23 09:05:07.042  bir\n2026-12-23 09:05:07.042  iki üç \n');
    expect(await log.read(), log.file.readAsStringSync());
  });

  test('sınırı aşınca döndürülür: bir eski dosya tutulur, okuma eskiden yeniye', () async {
    final log = LinkLog(File('${tmp.path}/link.log'), maxBytes: 200, clock: () => DateTime(2026));
    for (var i = 0; i < 20; i++) {
      log.add('satır $i ${'x' * 20}');
    }
    await log.flush();
    expect(log.file.lengthSync(), lessThanOrEqualTo(200));
    expect(log.previous.existsSync(), isTrue);
    expect(log.previous.lengthSync(), lessThanOrEqualTo(200));
    expect(tmp.listSync().length, 2, reason: 'yalnız bir eski dosya');
    final text = await log.read();
    final nums = RegExp(r'satır (\d+)').allMatches(text).map((m) => int.parse(m.group(1)!)).toList();
    expect(nums.last, 19);
    expect(nums, [for (var i = nums.first; i <= 19; i++) i], reason: 'kesintisiz ve sıralı');
  });

  test('var olan dosyaya eklenir; boyu yeniden açılışta da sayılır', () async {
    final f = File('${tmp.path}/link.log')..writeAsStringSync('${'y' * 150}\n');
    final log = LinkLog(f, maxBytes: 200);
    log.add('z' * 60);
    await log.flush();
    expect(log.previous.readAsStringSync(), '${'y' * 150}\n');
    expect(f.readAsStringSync(), endsWith('${'z' * 60}\n'));
  });

  test('yazma hatası hiçbir şeyi bozmaz; sonra yazılabilir olunca devam eder', () async {
    final blocker = File('${tmp.path}/logs')..writeAsStringSync('dosya'); // klasörün yerinde dosya
    final log = LinkLog(File('${tmp.path}/logs/link.log'));
    log.add('düşer');
    await log.flush();
    expect(await log.read(), '');
    blocker.deleteSync();
    log.add('yazılır');
    await log.flush();
    expect(await log.read(), contains('yazılır'));
  });

  test('günlük açık değilse note hiçbir şey yapmaz', () {
    LinkLog.current = null;
    LinkLog.note('boşa');
  });
}
