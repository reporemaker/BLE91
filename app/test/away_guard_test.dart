// Mac'i bağlantı kopunca kilitleme kararı (saat ve Mac olmadan).
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:ble91/app/away_guard.dart';

void main() {
  test('bağlantı koptu: hemen, bir kez kilitlenir', () async {
    var locks = 0;
    final g = AwayGuard(lock: () async => (locks++, true).$2);
    await g.dropped();
    expect(locks, 1);
    expect(g.waiting, isFalse);
    await g.tick();
    expect(locks, 1);
  });

  test('her kopuş yeniden kilitler', () async {
    var locks = 0;
    final g = AwayGuard(lock: () async => (locks++, true).$2);
    await g.dropped();
    g.cancel(); // saat geri bağlandı
    await g.dropped();
    expect(locks, 2);
  });

  test('kilit olmadıysa yeniden denenir', () async {
    var works = false, tries = 0;
    final g = AwayGuard(lock: () async => (tries++, works).$2);
    await g.dropped();
    expect(g.waiting, isTrue);
    works = true;
    await g.tick();
    expect(tries, 2);
    expect(g.waiting, isFalse);
  });

  test('denemeler sınırlı', () async {
    var tries = 0;
    final g = AwayGuard(lock: () async => (tries++, false).$2);
    await g.dropped();
    for (var i = 0; i < 30; i++) {
      await g.tick();
    }
    expect(tries, AwayGuard.maxTries);
    expect(g.waiting, isFalse);
  });

  test('beklerken saat geri bağlandı: bir daha denenmez', () async {
    var tries = 0;
    final g = AwayGuard(lock: () async => (tries++, false).$2);
    await g.dropped();
    g.cancel();
    await g.tick();
    expect(tries, 1);
  });

  test('kilit sürerken geri bağlandı: olmayan kilit yeniden denenmez', () async {
    final c = Completer<bool>();
    final g = AwayGuard(lock: () => c.future);
    final d = g.dropped();
    g.cancel();
    c.complete(false);
    await d;
    expect(g.waiting, isFalse);
  });
}
