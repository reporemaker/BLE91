// KernelLink: uygulama katmanında eşleşme ve şifreli oturum, sahte saate karşı (test/support/fake_watch.dart).
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ble91/kernel/ble91_proto.dart' as ble91;
import 'package:ble91/kernel/kernel_link.dart';
import 'package:ble91/kernel/link_log.dart';
import 'package:ble91/kernel/module_import.dart';
import 'package:ble91/kernel/peer_store.dart';
import 'package:ble91/kernel/protocol.dart';

import 'support/fake_watch.dart';

const fast = LinkTimings(
  hello: Duration(milliseconds: 200),
  reply: Duration(milliseconds: 600),
  flow: Duration(milliseconds: 400),
  busyWait: Duration(milliseconds: 120),
  windowPoll: Duration(milliseconds: 20),
  windowMax: Duration(seconds: 3),
  pressPoll: Duration(milliseconds: 20),
  pressMax: Duration(seconds: 3),
);

Future<void> until(bool Function() ok, {Duration max = const Duration(seconds: 4)}) async {
  final clock = Stopwatch()..start();
  while (!ok()) {
    if (clock.elapsed > max) throw StateError('koşul gerçekleşmedi');
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

String ascii1(Uint8List b) => latin1.decode(b);

void main() {
  late Directory tmp;
  late PeerStore store;
  late FakeWatch w;
  late KernelLink link;
  final events = <String>[];

  setUp(() {
    tmp = Directory.systemTemp.createTempSync('ble91_link_');
    store = PeerStore(tmp);
    events.clear();
  });

  tearDown(() {
    link.dispose();
    tmp.deleteSync(recursive: true);
  });

  KernelLink make(FakeWatch watch) {
    w = watch;
    link = KernelLink(transport: watch, peers: store, timings: fast)..autoTime = false;
    link.events.listen(events.add);
    return link;
  }

  /// Saatte ve telefonda aynı kayıt (eşleşmiş durum).
  Future<Uint8List> pairedBoth(FakeWatch watch) async {
    final r = Random(3);
    final k = Uint8List.fromList(List.generate(32, (_) => r.nextInt(256)));
    final id = Uint8List.fromList(List.generate(8, (_) => r.nextInt(256)));
    watch.peers[ble91.hexOf(id)] = k;
    await store.put(watch.wid, id, k);
    return k;
  }

  /// Oturum kurulduktan sonraki yazmalar (H, A1, A2'den sonra) şifreli çerçeve ya da onun parçası.
  bool sealedAfterHandshake(List<Uint8List> writes) {
    final i = writes.lastIndexWhere((x) => x.length >= 2 && x[0] == 0x41 && x[1] == 0x32);
    return i >= 0 && writes.skip(i + 1).every((x) => x[0] == 0x5A || x[0] == 0x2B || x[0] == 0x3D);
  }

  test('1. eşleşme: pencere kapalı → açılır → kod → A (önce WAIT) → done; kayıt yazıldı; kod ve K hiçbir yerde yok', () async {
    make(FakeWatch(window: false));
    String? paired;
    link.onPaired = (x) => paired = x;
    final phases = <PairPhase>[];
    link.addListener(() {
      if (phases.isEmpty || phases.last != link.pairPhase) phases.add(link.pairPhase);
    });
    final start = link.startPairing('fake');
    await until(() => link.pairPhase == PairPhase.waitingWindow);
    await Future<void>.delayed(const Duration(milliseconds: 80));
    expect(link.pairPhase, PairPhase.waitingWindow);
    w.window = true;
    expect(await start, isTrue);
    expect(link.pairPhase, PairPhase.enterCode);
    expect(link.pairWid, w.widHex);
    expect(link.isReady, isFalse);
    final code = w.code!;
    w.onWait = w.pressA; // ilk P3 "ERR P WAIT" alır, sonra A'ya basılır
    expect(await link.submitCode(' $code\n'), isTrue);
    expect(link.pairPhase, PairPhase.done);
    expect(link.pairFail, isNull);
    expect(link.isReady, isTrue);
    expect(link.status?.version, '0.2.0-dev16');
    expect(phases, containsAllInOrder([PairPhase.connecting, PairPhase.waitingWindow, PairPhase.enterCode, PairPhase.pressA, PairPhase.done]));
    expect(w.p3Count, 2);
    expect(paired, w.widHex);
    expect(link.pairedWid, w.widHex);
    // Kayıt: bellekte, dosyada ve saattekiyle aynı.
    final rec = store.get(w.wid)!;
    expect(w.peers[ble91.hexOf(rec.id)], rec.k);
    final again = PeerStore(tmp);
    await again.load();
    expect(again.get(w.wid)?.k, rec.k);
    // Oturum: ilk şifreli komut S, sonra her şey şifreli.
    expect(w.received.first, 'S');
    expect(sealedAfterHandshake(w.writes), isTrue);
    // Kod ve K: log, olaylar, hata metni, durum alanlarında yok.
    final kHex = ble91.hexOf(rec.k);
    final seen = [...link.log, ...events, link.lastError ?? '', link.toString(), '${link.pairPhase} ${link.pairFail} ${link.pairWid}'].join('\n');
    expect(seen.contains(code), isFalse);
    expect(seen.contains(kHex), isFalse);
  });

  test('2. yanlış kod: failed/wrongCode, P3 yok, kayıt yok, bağlantı kesildi', () async {
    make(FakeWatch());
    expect(await link.startPairing('fake'), isTrue);
    final code = w.code!;
    final wrong = code == '000000' ? '111111' : '000000';
    expect(await link.submitCode(wrong), isFalse);
    expect(link.pairPhase, PairPhase.failed);
    expect(link.pairFail, PairFail.wrongCode);
    expect(w.p3Count, 0);
    expect(w.writes.any((x) => x.length >= 2 && x[0] == 0x50 && x[1] == 0x33), isFalse);
    expect(store.get(w.wid), isNull);
    expect(File('${tmp.path}/${PeerStore.fileName}').existsSync(), isFalse);
    expect(w.connected, isFalse);
    expect(w.window, isFalse); // saat kopmada denemeyi bitirdi
    expect(await link.submitCode(code), isFalse); // ikinci hak yok
    expect(link.isReady, isFalse);
  });

  test('3. kayıtla bağlantı → oturum → S → ready; komutlar şifreli; uzun cevap parçalı gelir; uzun komut bölünür ve OK + beklenir', () async {
    make(FakeWatch());
    await pairedBoth(w);
    expect(await link.connectTo('fake'), isTrue);
    expect(link.isReady, isTrue);
    expect(link.state, KernelState.ready);
    expect(link.watchWid, w.widHex);
    expect(ascii1(w.writes.first), 'H');
    expect(w.received, ['S']);
    expect(sealedAfterHandshake(w.writes), isTrue);
    expect(w.writes.any((x) => x.length == 1 && x[0] == 0x53), isFalse); // şifresiz S gitmedi

    // 150 baytı aşan cevap: saat '+'/'=' parçalarıyla yollar, uygulama birleştirip açar.
    final long = 'G|${'x' * 300}';
    w.handlers[0x47] = (_) => long;
    expect(await link.command(KernelCommands.settings()), long);
    expect(w.piecesSent, greaterThanOrEqualTo(3));

    // 300+ baytlık komut: çerçeve düzeyinde bölünür, her ara parçadan sonra OK + beklenir.
    final big = Uint8List.fromList([0x59, ...List.filled(320, 0x41)]);
    w.handlers[0x59] = (pt) => 'OK Y${pt.length}';
    final before = w.writes.length;
    expect(await link.command(big), 'OK Y321');
    final sent = w.writes.sublist(before);
    expect(sent.length, greaterThanOrEqualTo(2));
    expect(sent.first[0], 0x2B);
    expect(sent.last[0], 0x3D);
    expect(w.flowViolations, 0);
    expect(w.received.last.length, 321);
    expect(link.isReady, isTrue);
  });

  test('3b. MTU 23: açık A1 ve şifreli çerçeveler 20 baytlık parçalarla gider', () async {
    make(FakeWatch(mtu: 23));
    await pairedBoth(w);
    expect(await link.connectTo('fake'), isTrue);
    expect(w.writes.every((x) => x.length <= 20), isTrue);
    expect(w.flowViolations, 0);
    expect((await link.readStatus())?.version, '0.2.0-dev16');
  });

  test('4. kuyrukta istenmemiş şifreli olay varken komut: olay events\'e, cevap doğru eşlenir, sayaç bozulmaz', () async {
    make(FakeWatch());
    await pairedBoth(w);
    expect(await link.connectTo('fake'), isTrue);
    const battery = 'D|10|50|1|0|9000|100|25';
    w.handlers[0x44] = (_) => battery;
    w.eventBeforeReply = 'J|01|abcd';
    expect(await link.command(KernelCommands.battery()), battery);
    w.eventBeforeReply = '!E|olay';
    expect(await link.command(KernelCommands.battery()), battery);
    w.event('J|02|ff'); // komutsuz olay
    await until(() => events.contains('J|02|ff'));
    expect(events, ['J|01|abcd', '!E|olay', 'J|02|ff']);
    expect((await link.readStatus())?.version, '0.2.0-dev16'); // sayaç sıralı
    expect(link.isReady, isTrue);
  });

  test('5. ERR A UNKNOWN → needsPairing; kayıt dosyası değişmez; yeniden bağlanma durur', () async {
    make(FakeWatch());
    await pairedBoth(w);
    w.peers.clear(); // saat bu cihazı unuttu
    final file = File('${tmp.path}/${PeerStore.fileName}');
    final bytes = file.readAsBytesSync();
    link.autoReconnect = true;
    expect(await link.connectTo('fake'), isFalse);
    expect(link.error, KernelError.needsPairing);
    expect(link.halted, isTrue);
    expect(link.retryScheduled, isFalse);
    expect(w.connected, isFalse);
    expect(file.readAsBytesSync(), bytes);
    expect(store.get(w.wid), isNotNull);
    link.retrySoon(); // uygulama öne gelse de döngü kendiliğinden başlamaz
    expect(link.retryScheduled, isFalse);
  });

  test('5b. kayıt yoksa needsPairing, A1 gönderilmez, döngü durur', () async {
    make(FakeWatch());
    link.autoReconnect = true;
    expect(await link.connectTo('fake'), isFalse);
    expect(link.error, KernelError.needsPairing);
    expect(w.a1Count, 0);
    expect(w.writes.map(ascii1), ['H']);
    expect(link.retryScheduled, isFalse);
  });

  test('6. ERR A BUSY → bekleyip taze NA2/ea ile yeniden', () async {
    make(FakeWatch());
    await pairedBoth(w);
    w.busyLeft = 1;
    final clock = Stopwatch()..start();
    expect(await link.connectTo('fake'), isTrue);
    expect(clock.elapsed, greaterThanOrEqualTo(fast.busyWait));
    expect(w.a1Count, 2);
    expect(w.a1Eas[0], isNot(w.a1Eas[1]));
    final a1s = w.writes.where((x) => x.length == 58 && x[0] == 0x41).toList();
    expect(a1s[0].sublist(10, 26), isNot(a1s[1].sublist(10, 26))); // NA2
    expect(link.error, isNull);
  });

  test('6b. üç kez BUSY → bağlanmaz, döngü sürer', () async {
    make(FakeWatch());
    await pairedBoth(w);
    w.busyLeft = 3;
    link.autoReconnect = true;
    expect(await link.connectTo('fake'), isFalse);
    expect(w.a1Count, 3);
    expect(link.retryScheduled, isTrue);
  });

  test('7. H\'ye ERR ? → oldKernel, şifresiz komut gitmez', () async {
    make(FakeWatch(legacy: true));
    await pairedBoth(w);
    link.autoReconnect = true;
    expect(await link.connectTo('fake'), isFalse);
    expect(link.error, KernelError.oldKernel);
    expect(w.writes.map(ascii1).toSet(), {'H'});
    expect(link.retryScheduled, isFalse);
    // Eşleşmede de aynı: failed/oldKernel.
    expect(await link.startPairing('fake'), isFalse);
    expect(link.pairFail, PairFail.oldKernel);
    expect(w.writes.map(ascii1).toSet(), {'H'});
  });

  test('7b. H\'ye cevap yok → bir kez yeniden, noReply', () async {
    final silent = _SilentWatch(); // H'ye hiç cevap gelmez
    make(silent);
    expect(await link.connectTo('fake'), isFalse);
    expect(link.error, KernelError.noReply);
    expect(silent.writes.map(ascii1), ['H', 'H']);
  });

  test('selam beklenirken olaylar ve bayat satırlar selam sayılmaz', () async {
    make(FakeWatch());
    await pairedBoth(w);
    w.beforeHello = ['!E|olay', 'J|01|aa', 'OK S', 'S|eski|1|1|0|0|0|0|E|1'];
    expect(await link.connectTo('fake'), isTrue);
    expect(w.writes.where((x) => x.length == 1 && x[0] == 0x48).length, 1);
    expect(events, isEmpty);
  });

  test('8. başka wid → otherWatch', () async {
    make(FakeWatch());
    await pairedBoth(w);
    link.pairedWid = 'ffffffffffffffff';
    expect(await link.connectTo('fake'), isFalse);
    expect(link.error, KernelError.otherWatch);
    expect(w.writes.map(ascii1), ['H']);
    expect(w.connected, isFalse);
  });

  test('9. oturumda şifresiz S|… yok sayılır; ERR Z bağlantıyı yeniler', () async {
    make(FakeWatch());
    await pairedBoth(w);
    expect(await link.connectTo('fake'), isTrue);
    w.plainBeforeReply = 'S|sahte|1|1|0|0|0|0|E|1';
    expect((await link.readStatus())?.version, '0.2.0-dev16');
    w.injectPlain('OK T');
    w.injectPlain('ERR AUTH');
    await Future<void>.delayed(const Duration(milliseconds: 20));
    expect(link.isReady, isTrue);
    var dropped = 0;
    link.onDropped = () => dropped++;
    link.autoReconnect = true;
    w.sendErrZ();
    await until(() => !link.isReady);
    expect(w.connected, isFalse);
    expect(dropped, 1);
    expect(link.retryScheduled, isTrue);
    expect(store.get(w.wid), isNotNull); // kayıt şifresiz cevap yüzünden değişmez (F8)
  });

  test('9b. bozuk çerçeve bağlantıyı yeniler; komut null döner', () async {
    make(FakeWatch());
    await pairedBoth(w);
    expect(await link.connectTo('fake'), isTrue);
    w.corruptNext = true;
    expect(await link.readStatus(), isNull);
    expect(link.isReady, isFalse);
    expect(w.connected, isFalse);
  });

  test('9c. 533 baytı aşan parça dizisi oturumu kapatır', () async {
    make(FakeWatch());
    await pairedBoth(w);
    expect(await link.connectTo('fake'), isTrue);
    for (var i = 0; i < 4; i++) {
      w.injectRaw([0x2B, ...List.filled(149, 0x41)]);
    }
    await until(() => !link.isReady);
    expect(w.connected, isFalse);
  });

  test('9d. F5\'e takılan komut gönderilmez, oturum açık kalır', () async {
    make(FakeWatch());
    await pairedBoth(w);
    expect(await link.connectTo('fake'), isTrue);
    final n = w.writes.length;
    expect(await link.command(Uint8List.fromList([0x48])), isNull);
    expect(await link.command(Uint8List.fromList([0x50, 0x31])), isNull);
    expect(await link.command(Uint8List.fromList(List.filled(513, 0x4E))), isNull);
    expect(w.writes.length, n);
    expect((await link.readAccel()), isNull); // 'A' geçer (saat bu sahte saatte ERR ? der)
    expect(w.received.last, 'A');
    expect((await link.readStatus())?.version, '0.2.0-dev16');
  });

  test('açık modül: şifreli oturumda yükleme, A onayı ve kurulum uçtan uca; ayrıca L ve Y I', () async {
    make(FakeWatch()..version = '0.2.0-dev20');
    final open = FakeOpenWatch()..attach(w);
    await pairedBoth(w);
    expect(await link.connectTo('fake'), isTrue);
    expect(link.modulesPaged, isTrue);
    expect(link.moduleInfoOk, isTrue);

    final m = (await checkOpenModule(fakeOpenFile(slot: 6, uid: 0x1234abcd, time: 5000, size: 400))).module!;
    var waits = 0;
    final steps = <int>[];
    open.pressAfterLists = 1;
    final r = await link.installOpenModule(m, slot: 3, progress: (d, _) => steps.add(d), onWaiting: () => waits++);
    expect(r, (OpenInstall.installed, null));
    expect(waits, 1);
    expect(steps.last, 400);
    expect(sealedAfterHandshake(w.writes), isTrue);
    expect(w.flowViolations, 0);
    expect(w.received.where((c) => c.startsWith('YT')).length, 1);
    expect(open.slots[3]!.ours, isFalse);

    final info = await link.readModuleInfo(3);
    expect(info!.label, 'AB12');
    expect(info.ours, isFalse);
    expect(info.tag!.length, 8);
    expect(await link.readModuleInfo(4), isNull); // boş yuva: ERR YI
    expect(await link.readModuleInfo(16), isNull);

    // Saatte kısa L: kurulmaz.
    open.press = 'L';
    open.pressAfterLists = 1;
    final m2 = (await checkOpenModule(fakeOpenFile(slot: 6, uid: 0x2222aaaa, time: 6000))).module!;
    expect((await link.installOpenModule(m2, slot: 8)).$1, OpenInstall.cancelled);
    expect(open.slots.containsKey(8), isFalse);
  });

  test('dev22: approveFirstOk açık; önce onay sonra veri, şifreli oturumda uçtan uca', () async {
    make(FakeWatch()..version = '0.2.0-dev22');
    final open = FakeOpenWatch()
      ..approveFirst = true
      ..attach(w);
    await pairedBoth(w);
    expect(await link.connectTo('fake'), isTrue);
    expect(link.approveFirstOk, isTrue);

    final m = (await checkOpenModule(fakeOpenFile(slot: 6, uid: 0x1234abcd, time: 5000, size: 400))).module!;
    final events = <String>[];
    open.pressAfterLists = 1;
    final r = await link.installOpenModule(
      m,
      slot: 3,
      progress: (d, _) => events.add('progress $d'),
      onWaiting: () => events.add('onWaiting ${open.log.length}'),
      onSending: () => events.add('onSending ${open.log.length}'),
    );
    expect(r, (OpenInstall.installed, null));
    expect(open.slots[3]!.ours, isFalse);
    final yd = open.log.indexOf('YD'), yl = open.log.indexOf('YL');
    expect(yd, greaterThan(yl), reason: 'veri onaydan sonra');
    expect(events.first, 'onWaiting 1', reason: 'yalnız YT gitmişken');
    expect(events[1], startsWith('onSending '));
    expect(int.parse(events[1].split(' ')[1]), allOf(greaterThan(yl), lessThanOrEqualTo(yd)));
    expect(events.last, 'progress 400');
    expect(sealedAfterHandshake(w.writes), isTrue);
    expect(w.flowViolations, 0);

    // L: veri hiç gitmez
    open.press = 'L';
    open.pressAfterLists = 1;
    open.log.clear();
    final m2 = (await checkOpenModule(fakeOpenFile(slot: 6, uid: 0x2222aaaa, time: 6000))).module!;
    expect((await link.installOpenModule(m2, slot: 8)).$1, OpenInstall.cancelled);
    expect(open.log, isNot(contains('YD')));
    expect(open.slots.containsKey(8), isFalse);
  });

  test('dev21: approveFirstOk kapalı; bugünkü sıra (önce veri, sonra A), onSending çağrılmaz', () async {
    make(FakeWatch()..version = '0.2.0-dev21');
    final open = FakeOpenWatch()..attach(w);
    await pairedBoth(w);
    expect(await link.connectTo('fake'), isTrue);
    expect(link.approveFirstOk, isFalse);
    final m = (await checkOpenModule(fakeOpenFile(slot: 6, uid: 0x1234abcd, time: 5000, size: 400))).module!;
    var sending = 0;
    open.pressAfterLists = 1;
    final r = await link.installOpenModule(m, slot: 3, onSending: () => sending++);
    expect(r, (OpenInstall.installed, null));
    expect(sending, 0);
    expect(open.log.indexOf('YF'), lessThan(open.log.indexOf('YL')), reason: 'veri onaydan önce');
  });

  test("dev19'da 'Y' 'I' komut göndermeden null; Caps sürüm kapıları", () async {
    make(FakeWatch()..version = '0.2.0-dev19');
    FakeOpenWatch().attach(w);
    await pairedBoth(w);
    expect(await link.connectTo('fake'), isTrue);
    expect(link.moduleInfoOk, isFalse);
    final before = w.received.length;
    expect(await link.readModuleInfo(3), isNull);
    expect(w.received.length, before, reason: 'komut gönderilmedi');
    expect(versionAtLeast('0.2.0-dev19', kOpenModuleMin), isTrue);
    expect(versionAtLeast('0.2.0-dev12', kOpenModuleMin), isFalse);
    expect(versionAtLeast('0.2.0-dev20', kModuleInfoMin), isTrue);
    expect(versionAtLeast('0.2.0-dev19', kModuleInfoMin), isFalse);
  });

  test("dev21: şifreli oturumda 'Y' 'G', 'Y' 'S' (kova, aynı değer, silme) ve 'Y' 'M' uçtan uca; hepsi mühürlü", () async {
    make(FakeWatch()..version = '0.2.0-dev21');
    final open = FakeOpenWatch()..attach(w);
    open.slots[9] = (state: 1, time: 5000, uid: 0x47415241, ours: false, name: 'G-'.codeUnits + [0, 0], tag: List.filled(8, 3));
    open.slots[0] = (state: 1, time: 1, uid: 0x42390001, ours: true, name: [0, 0, 0, 0], tag: const <int>[]);
    final json = Uint8List.fromList(utf8.encode('{"manifest":1,${'"x":0,' * 40}"y":1}'));
    open.manifests[9] = json;
    await pairedBoth(w);
    expect(await link.connectTo('fake'), isTrue);
    expect(link.modSettingsOk, isTrue);

    expect(await link.readModSettings(9), isEmpty, reason: 'anahtar yok');
    final v = Uint8List.fromList([1, 0x11, 0, 0x22, 0x5a, 0, 0x33, 1]);
    expect(await link.writeModSettings(9, v), SettingsWrite.ok);
    expect(await link.readModSettings(9), v);
    expect(await link.writeModSettings(9, v), SettingsWrite.same);
    expect(await link.writeModSettings(0, v), SettingsWrite.refused, reason: 'bizim modül: ERR YS');
    expect(await link.readModSettings(0), isNull, reason: 'ERR YG');
    expect(await link.writeModSettings(9, Uint8List(0)), SettingsWrite.ok, reason: 'silme');
    expect(await link.readModSettings(9), isEmpty);
    for (var i = 0; i < 6; i++) {
      expect(await link.writeModSettings(9, Uint8List.fromList([1, 0x11, i & 1])), SettingsWrite.ok);
    }
    expect(await link.writeModSettings(9, Uint8List.fromList([1])), SettingsWrite.busy, reason: '9. yazma: kova boş');
    open.refill(9);
    open.quotaFull = true;
    expect(await link.writeModSettings(9, Uint8List.fromList([1])), SettingsWrite.full);
    open.quotaFull = false;
    expect(await link.writeModSettings(9, Uint8List(61)), SettingsWrite.refused, reason: '60 bayttan uzun: gönderilmez');
    expect(w.received.where((c) => c.startsWith('YS') && c.length > 3 + 60), isEmpty);

    expect(await link.readModManifest(9), json);
    expect(w.received.where((c) => c.startsWith('YM')).length, (json.length + 47) ~/ 48);
    open.manifests.remove(9);
    expect(await link.readModManifest(9), isEmpty, reason: 'blok yok');
    expect(await link.readModManifest(0), isNull);

    final info = await link.readModuleInfo(9);
    expect(info!.label, 'G?', reason: 'gösterim için süzülmüş');
    expect(info.nameBytes, 'G-'.codeUnits + [0, 0], reason: 'ham başlık baytları (manifest etiketiyle karşılaştırmak için)');
    expect(sealedAfterHandshake(w.writes), isTrue, reason: 'bütün komutlar şifreli');
    expect(w.flowViolations, 0);
  });

  test("dev20: 'Y' 'S', 'Y' 'G', 'Y' 'M' hiç gönderilmez", () async {
    make(FakeWatch()..version = '0.2.0-dev20');
    final open = FakeOpenWatch()..attach(w);
    open.slots[9] = (state: 1, time: 5000, uid: 0x47415241, ours: false, name: 'GA'.codeUnits + [0, 0], tag: List.filled(8, 3));
    await pairedBoth(w);
    expect(await link.connectTo('fake'), isTrue);
    expect(link.modSettingsOk, isFalse);
    final before = w.received.length;
    expect(await link.readModSettings(9), isNull);
    expect(await link.writeModSettings(9, Uint8List.fromList([1])), SettingsWrite.refused);
    expect(await link.readModManifest(9), isNull);
    expect(w.received.length, before, reason: 'komut gönderilmedi');
  });

  test('10. forgetOnWatch: OK KX → kayıt silinir; başarısızsa kalır', () async {
    make(FakeWatch());
    await pairedBoth(w);
    expect(await link.connectTo('fake'), isTrue);
    w.forgetFails = true;
    expect(await link.forgetOnWatch(), isFalse);
    expect(store.get(w.wid), isNotNull);
    expect(w.peers, isNotEmpty);
    w.forgetFails = false;
    expect(await link.forgetOnWatch(), isTrue);
    expect(store.get(w.wid), isNull);
    expect(w.peers, isEmpty);
    final again = PeerStore(tmp);
    await again.load();
    expect(again.get(w.wid), isNull);
  });

  test('eşleşme: pencere beklerken iptal; kod beklerken kopma → failed/connection', () async {
    make(FakeWatch(window: false));
    final start = link.startPairing('fake');
    await until(() => link.pairPhase == PairPhase.waitingWindow);
    link.cancelPairing();
    expect(await start, isFalse);
    expect(link.pairPhase, PairPhase.idle);
    await until(() => !w.connected);

    w.window = true;
    expect(await link.startPairing('fake'), isTrue);
    w.dropLink();
    await until(() => link.pairPhase == PairPhase.failed);
    expect(link.pairFail, PairFail.connection);
    expect(await link.submitCode('123456'), isFalse);
  });

  test('eşleşme: pencere açılmazsa windowTimeout; A\'ya basılmazsa pressTimeout', () async {
    link = KernelLink(
      transport: w = FakeWatch(window: false),
      peers: store,
      timings: const LinkTimings(
        hello: Duration(milliseconds: 100),
        reply: Duration(milliseconds: 300),
        windowPoll: Duration(milliseconds: 20),
        windowMax: Duration(milliseconds: 300),
        pressPoll: Duration(milliseconds: 20),
        pressMax: Duration(milliseconds: 300),
      ),
    )..autoTime = false;
    expect(await link.startPairing('fake'), isFalse);
    expect(link.pairFail, PairFail.windowTimeout);
    w.window = true;
    expect(await link.startPairing('fake'), isTrue);
    expect(await link.submitCode(w.code!), isFalse);
    expect(link.pairFail, PairFail.pressTimeout);
    expect(store.get(w.wid), isNull);
    expect(w.connected, isFalse);
  });

  test('eşleşme: kayıt yazılamazsa storeWrite', () async {
    final file = File('${tmp.path}/blocked');
    file.writeAsStringSync('x');
    store = PeerStore(Directory(file.path)); // klasör yerine dosya: yazma başarısız
    make(FakeWatch());
    expect(await link.startPairing('fake'), isTrue);
    w.onWait = w.pressA;
    expect(await link.submitCode(w.code!), isFalse);
    expect(link.pairFail, PairFail.storeWrite);
    expect(link.isReady, isFalse);
    expect(w.connected, isFalse);
  });

  // ------------------------------------------------------------------ düzeltme turu
  for (final cancels in [true, false]) {
    test('nesil: bekleyen bağlantı varken startPairing; eski akış yeni denemeyi kesmez (iptal eden disconnect: $cancels)', () async {
      make(FakeWatch());
      w.disconnectCancelsConnect = cancels;
      final gate = w.nextConnectGate = Completer<void>();
      link.autoReconnect = true;
      final old = link.connectTo('fake');
      await until(() => link.state == KernelState.connecting);
      final start = link.startPairing('fake');
      if (!cancels) {
        expect(await start, isTrue);
        gate.complete(); // eski bağlanma geç ve başarıyla döner
      }
      expect(await old, isFalse);
      expect(await start, isTrue);
      expect(link.pairPhase, PairPhase.enterCode);
      expect(w.connected, isTrue);
      w.onWait = w.pressA;
      expect(await link.submitCode(w.code!), isTrue);
      expect(link.isReady, isTrue);
      expect(w.notificationSubs, 1, reason: 'eski akış ikinci abone eklemedi');
      w.event('J|05|01');
      await until(() => events.contains('J|05|01'));
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(events.where((e) => e == 'J|05|01').length, 1, reason: 'bildirim bir kez işlendi');
      expect(link.retryScheduled, isFalse);
    });

    test('nesil: connecting\'de cancelPairing → idle; hemen yeni startPairing kesilmez (iptal eden disconnect: $cancels)', () async {
      make(FakeWatch());
      w.disconnectCancelsConnect = cancels;
      final gate = w.nextConnectGate = Completer<void>();
      final first = link.startPairing('fake');
      await until(() => link.state == KernelState.connecting);
      link.cancelPairing();
      expect(link.pairPhase, PairPhase.idle);
      final second = link.startPairing('fake');
      if (!cancels) {
        expect(await second, isTrue);
        gate.complete();
      }
      expect(await first, isFalse);
      expect(await second, isTrue);
      expect(link.pairPhase, PairPhase.enterCode);
      expect(link.pairFail, isNull);
      expect(w.connected, isTrue);
      expect(w.notificationSubs, 1);
      w.onWait = w.pressA;
      expect(await link.submitCode(w.code!), isTrue);
      expect(link.isReady, isTrue);
    });
  }

  test('nesil: connecting\'de yalnız cancelPairing → idle kalır, failed olmaz', () async {
    make(FakeWatch());
    w.nextConnectGate = Completer<void>();
    final first = link.startPairing('fake');
    await until(() => link.state == KernelState.connecting);
    link.cancelPairing();
    expect(await first, isFalse);
    await until(() => link.state == KernelState.idle);
    expect(link.pairPhase, PairPhase.idle);
    expect(link.pairFail, isNull);
  });

  test('eşleşti ama oturum kurulamadı → pairedNoSession; kayıt ve onPaired duruyor', () async {
    make(FakeWatch());
    String? paired;
    link.onPaired = (x) => paired = x;
    expect(await link.startPairing('fake'), isTrue);
    w.onWait = w.pressA;
    w.busyLeft = 3; // eşleşmeden sonraki A1'ler meşgul
    expect(await link.submitCode(w.code!), isFalse);
    expect(link.pairPhase, PairPhase.failed);
    expect(link.pairFail, PairFail.pairedNoSession);
    expect(paired, w.widHex);
    expect(store.get(w.wid), isNotNull);
    expect(w.connected, isFalse);
  });

  test('anahtar tutmuyor (TW ya da ERR A TAG) → authFailed, döngü durur, kayıt silinmez', () async {
    make(FakeWatch());
    await pairedBoth(w);
    link.autoReconnect = true;
    w.badTw = true;
    expect(await link.connectTo('fake'), isFalse);
    expect(link.error, KernelError.authFailed);
    expect(link.halted, isTrue);
    expect(link.retryScheduled, isFalse);
    expect(w.a1Count, 1);
    w.badTw = false;
    w.rejectA2 = true;
    expect(await link.connectTo('fake'), isFalse);
    expect(link.error, KernelError.authFailed);
    expect(link.retryScheduled, isFalse);
    expect(store.get(w.wid), isNotNull);
  });

  test('tarama: kayıtlı kimlik görünmezse BLE91 adlı saat wid ile doğrulanır (adres değişti)', () async {
    make(FakeWatch());
    await pairedBoth(w);
    String? moved;
    link.onMoved = (x) => moved = x;
    link.onlyId = 'eski-kimlik';
    link.pairedWid = w.widHex;
    w.seenAs = 'yeni-kimlik';
    expect(await link.connect(direct: false), isTrue);
    expect(link.onlyId, 'yeni-kimlik');
    expect(moved, 'yeni-kimlik');
  });

  test('tarama: yedek yoldan bulunan başka saat → otherWatch, döngü sürer; wid bilinmiyorsa yedek yol yok', () async {
    make(FakeWatch());
    await pairedBoth(w);
    link.autoReconnect = true;
    link.onlyId = 'eski-kimlik';
    link.pairedWid = 'ffffffffffffffff';
    w.seenAs = 'komsu-saat';
    expect(await link.connect(direct: false), isFalse);
    expect(link.error, KernelError.otherWatch);
    expect(link.halted, isFalse);
    expect(link.retryScheduled, isTrue);
    expect(link.onlyId, 'eski-kimlik');
    link.pairedWid = null;
    final n = w.writes.length;
    expect(await link.connect(direct: false), isFalse);
    expect(link.error, KernelError.notFound);
    expect(w.writes.length, n);
  });

  // ------------------------------------------------------------------ dev17: bağlanma isteği sızıntısı ve günlük
  test('sızıntı: tarama sürerken eşleşme başlarsa bayat tarama bitince bağlanmaz, duruma dokunmaz', () async {
    make(FakeWatch());
    link.autoReconnect = true;
    final gate = w.nextScanGate = Completer<void>();
    final old = link.connect(direct: false);
    await until(() => link.state == KernelState.scanning);
    expect(await link.startPairing('fake'), isTrue);
    expect(link.pairPhase, PairPhase.enterCode);
    final connects = w.connects;
    gate.complete(); // eski tarama saati şimdi "buldu"
    expect(await old, isFalse);
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(w.connects, connects, reason: 'bayat tarama ikinci bağlanma açmadı');
    expect(w.notificationSubs, 1);
    expect(link.pairPhase, PairPhase.enterCode);
    expect(link.state, KernelState.securing);
    w.onWait = w.pressA;
    expect(await link.submitCode(w.code!), isTrue);
    expect(link.isReady, isTrue);
  });

  test('sızıntı: tarama sürerken kapatma → tarama bitince bağlanılmaz, yeniden deneme yok', () async {
    make(FakeWatch());
    await pairedBoth(w);
    final gate = w.nextScanGate = Completer<void>();
    final old = link.connect(direct: false);
    await until(() => link.state == KernelState.scanning);
    await link.disconnect();
    gate.complete();
    expect(await old, isFalse);
    expect(w.connects, 0);
    expect(w.nativePending, isEmpty);
    expect(link.state, KernelState.idle);
    expect(link.retryScheduled, isFalse);
  });

  test('sızıntı: Dart tarafında süre dolan bağlanma sistemde de iptal edilir (bağlanma ve eşleşme)', () async {
    make(FakeWatch());
    await pairedBoth(w);
    w.nextConnectTimesOut = true;
    expect(await link.connectTo('fake'), isFalse);
    expect(link.error, KernelError.connectFailed);
    expect(w.nativePending, isEmpty, reason: 'yerel istek UniversalBle.disconnect ile iptal edildi');
    expect(w.disconnectCalls, contains('fake'));
    w.nextConnectTimesOut = true;
    expect(await link.startPairing('fake'), isFalse);
    expect(link.pairFail, PairFail.connection);
    expect(w.nativePending, isEmpty);
  });

  for (final cancels in [true, false]) {
    test('sızıntı: bekleyen bağlanmayı iptal eden her yol sistemdeki isteği kapatır (disconnect bekleyeni bitirir: $cancels)', () async {
      make(FakeWatch());
      w.disconnectCancelsConnect = cancels;
      // eşleşme iptali
      var gate = w.nextConnectGate = Completer<void>();
      final first = link.startPairing('fake');
      await until(() => link.state == KernelState.connecting);
      link.cancelPairing();
      if (!cancels) gate.complete();
      expect(await first, isFalse);
      await until(() => link.state == KernelState.idle);
      expect(w.connected, isFalse, reason: 'geç dönen bağlanma açık kalmadı');
      expect(w.nativePending, isEmpty);
      // uygulama kapanıyor
      await pairedBoth(w);
      link.autoReconnect = true;
      gate = w.nextConnectGate = Completer<void>();
      final second = link.connectTo('fake');
      await until(() => link.state == KernelState.connecting);
      await link.shutdown();
      if (!cancels) gate.complete();
      expect(await second, isFalse);
      await until(() => !w.connected);
      expect(w.nativePending, isEmpty);
      expect(link.state, KernelState.idle);
      expect(link.retryScheduled, isFalse);
    });
  }

  test('kapanış: hazır bağlantı kapatılır, yeniden deneme ve yeni bağlanma yok', () async {
    make(FakeWatch());
    await pairedBoth(w);
    link.autoReconnect = true;
    expect(await link.connectTo('fake'), isTrue);
    await link.shutdown();
    expect(w.connected, isFalse);
    expect(link.state, KernelState.idle);
    expect(link.retryScheduled, isFalse);
    expect(await link.connect(direct: false), isFalse);
    expect(await link.connectTo('fake'), isFalse);
    expect(w.connects, 1);
  });

  test('S cevabının sonuna yeni alan eklenmiş çekirdek: bağlantı kurulur', () async {
    make(FakeWatch());
    await pairedBoth(w);
    w.handlers[0x53] = (_) => '${FakeWatch.status}|yeni|alan';
    expect(await link.connectTo('fake'), isTrue);
    expect(link.status?.version, '0.2.0-dev16');
  });

  // ------------------------------------------------------------------ dev17 (5): pencere beklenirken kopma
  for (final silent in [false, true]) {
    test('pencere beklenirken kopma (${silent ? 'olaysız' : 'olayla'}): yeniden taranır, bağlanılır, bekleme sürer → eşleşir', () async {
      make(FakeWatch(window: false));
      final start = link.startPairing('fake');
      await until(() => link.pairPhase == PairPhase.waitingWindow);
      await Future<void>.delayed(const Duration(milliseconds: 60));
      final scans = w.scans;
      silent ? w.dropSilently() : w.dropLink();
      await until(() => w.connects == 2 && link.state == KernelState.securing);
      expect(w.scans, greaterThan(scans), reason: 'saat yeniden tarandı');
      expect(link.pairPhase, PairPhase.waitingWindow);
      expect(link.pairFail, isNull);
      await Future<void>.delayed(const Duration(milliseconds: 60));
      w.window = true;
      expect(await start, isTrue);
      expect(link.pairPhase, PairPhase.enterCode);
      expect(w.notificationSubs, 2, reason: 'eski bağlantının abonesi kaldı, yeni bağlantıda tek abone');
      w.onWait = w.pressA;
      expect(await link.submitCode(w.code!), isTrue);
      expect(link.isReady, isTrue);
      expect(w.nativePending, isEmpty);
    });
  }

  test('pencere açıldıktan sonra P1 sırasında kopma → failed/connection; takılmaz, yeniden deneme ve yeni deneme çalışır', () async {
    make(FakeWatch(window: false));
    await pairedBoth(w);
    link.autoReconnect = true;
    link.onlyId = 'fake';
    final start = link.startPairing('fake');
    await until(() => link.pairPhase == PairPhase.waitingWindow);
    w.dropAtP1 = true;
    w.window = true;
    expect(await start, isFalse);
    expect(link.pairPhase, PairPhase.failed);
    expect(link.pairFail, PairFail.connection, reason: 'ekran hatayı gösterir (iptal sayılmaz)');
    expect(w.connects, 1, reason: 'P1 aşamasında yeniden bağlanılmadı');
    await until(() => link.retryScheduled || link.state != KernelState.idle);
    link.autoReconnect = false;
    await link.disconnect();
    w.window = true;
    expect(await link.startPairing('fake'), isTrue);
    expect(link.pairPhase, PairPhase.enterCode);
  });

  test('pencere beklenirken kopma, yeniden bağlanırken (servis keşfi) yine kopma → döngü sürer, eşleşir', () async {
    make(FakeWatch(window: false));
    final start = link.startPairing('fake');
    await until(() => link.pairPhase == PairPhase.waitingWindow);
    w.dropOnNextDiscover = true;
    w.dropLink();
    await until(() => w.connects >= 3 && link.state == KernelState.securing);
    expect(link.pairPhase, PairPhase.waitingWindow);
    expect(link.pairFail, isNull);
    w.window = true;
    expect(await start, isTrue);
    expect(link.pairPhase, PairPhase.enterCode);
    w.onWait = w.pressA;
    expect(await link.submitCode(w.code!), isTrue);
  });

  test('pencere beklenirken kopma, tarama başlamıyor (Bluetooth kapalı) → hemen connection, windowTimeout değil', () async {
    make(FakeWatch(window: false));
    final start = link.startPairing('fake');
    await until(() => link.pairPhase == PairPhase.waitingWindow);
    w.scanFails = true;
    final clock = Stopwatch()..start();
    w.dropLink();
    expect(await start, isFalse);
    expect(link.pairFail, PairFail.connection);
    expect(clock.elapsed, lessThan(const Duration(seconds: 1)));
  });

  test('küçük tur 1: iptal edilmiş eski deneme geç bitince yeni denemenin pencere beklemesini bozmaz', () async {
    make(FakeWatch(window: false));
    final a = link.startPairing('fake');
    await until(() => link.pairPhase == PairPhase.waitingWindow);
    final gate = w.nextScanGate = Completer<void>();
    w.dropLink(); // A yeniden ararken taramada takılı
    await until(() => link.state == KernelState.scanning);
    link.cancelPairing();
    final b = link.startPairing('fake'); // B pencere yoklamasına girer
    await until(() => link.pairPhase == PairPhase.waitingWindow && link.state == KernelState.securing);
    gate.complete(); // A'nın taraması şimdi biter, A çıkar
    expect(await a, isFalse);
    await Future<void>.delayed(const Duration(milliseconds: 40));
    final connects = w.connects;
    w.dropLink(); // B'nin yoklamasında kopma: yeniden bağlanmalı, hata değil
    await until(() => w.connects > connects && link.state == KernelState.securing);
    expect(link.pairPhase, PairPhase.waitingWindow);
    expect(link.pairFail, isNull);
    w.window = true;
    expect(await b, isTrue);
    expect(link.pairPhase, PairPhase.enterCode);
  });

  test('küçük tur 2: beklemedeki eski deneme, iptalden sonra başlayan yeni akışın bağlantısını kapatmaz', () async {
    w = FakeWatch(window: false);
    link = KernelLink(
      transport: w,
      peers: store,
      timings: const LinkTimings(
        hello: Duration(milliseconds: 200),
        reply: Duration(milliseconds: 600),
        flow: Duration(milliseconds: 400),
        windowPoll: Duration(milliseconds: 250), // eski deneme bu kadar uyur
        windowMax: Duration(seconds: 5),
        pressPoll: Duration(milliseconds: 20),
        pressMax: Duration(seconds: 3),
      ),
    )..autoTime = false;
    final a = link.startPairing('fake');
    await until(() => link.pairPhase == PairPhase.waitingWindow);
    w.seenAs = 'baska'; // A yeniden ararken saati bulamaz ve windowPoll kadar uyur
    final scans = w.scans;
    w.dropLink();
    await until(() => w.scans > scans);
    link.cancelPairing();
    w.window = true;
    w.seenAs = 'fake';
    expect(await link.startPairing('fake'), isTrue); // B
    expect(await a, isFalse);
    await Future<void>.delayed(const Duration(milliseconds: 400)); // A uyandı ve çıktı
    expect(w.connected, isTrue, reason: 'A, B\'nin bağlantısını kapatmadı');
    expect(link.pairPhase, PairPhase.enterCode);
    w.onWait = w.pressA;
    expect(await link.submitCode(w.code!), isTrue);
  });

  test('küçük tur 3: günlük için cevap başı yalnız izinli komutlarda ve yalnız kod', () {
    make(FakeWatch()); // tearDown bağlantıyı kapatır
    expect(KernelLink.headForLog('S|0.2.0|2980|100', 'S'), 'S (16 karakter)');
    expect(KernelLink.headForLog('OK T', 'T'), 'OK T (4 karakter)');
    expect(KernelLink.headForLog('ERR KX', 'K'), 'ERR KX (6 karakter)');
    expect(KernelLink.headForLog('GIZLIDEGER123456', 'S'), '(16 karakter)', reason: 'kod olmayan cevabın içeriği yazılmaz');
    expect(KernelLink.headForLog('OK N', 'N'), '(4 karakter)', reason: 'listede olmayan komut: yalnız boy');
    expect(KernelLink.headForLog('Q|JBSWY3DPEHPK3PXP', 'Q'), '(18 karakter)');
  });

  test('pencere beklenirken kopma, saat geri gelmez → toplam süre dolunca windowTimeout', () async {
    make(FakeWatch(window: false));
    final clock = Stopwatch()..start();
    final start = link.startPairing('fake');
    await until(() => link.pairPhase == PairPhase.waitingWindow);
    w.seenAs = 'baska'; // taramada görünmüyor
    w.dropLink();
    expect(await start, isFalse);
    expect(link.pairFail, PairFail.windowTimeout);
    expect(clock.elapsed, lessThan(fast.windowMax + const Duration(seconds: 1)), reason: 'bekleme baştan başlamadı');
    expect(link.state, KernelState.idle);
    expect(w.connected, isFalse);
  });

  test('pencere beklenirken kopma sonrası yeniden ararken iptal → idle, bir daha bağlanılmaz', () async {
    make(FakeWatch(window: false));
    final start = link.startPairing('fake');
    await until(() => link.pairPhase == PairPhase.waitingWindow);
    final gate = w.nextScanGate = Completer<void>();
    w.dropLink();
    await until(() => link.state == KernelState.scanning);
    link.cancelPairing();
    gate.complete();
    expect(await start, isFalse);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(w.connects, 1);
    expect(link.pairPhase, PairPhase.idle);
    expect(link.state, KernelState.idle);
  });

  test('kod sorulurken ve A beklenirken kopma bugünkü gibi hata (yeniden bağlanılmaz)', () async {
    make(FakeWatch());
    expect(await link.startPairing('fake'), isTrue);
    w.dropLink();
    await until(() => link.pairPhase == PairPhase.failed);
    expect(link.pairFail, PairFail.connection);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(w.connects, 1);
    w.window = true; // saat kopmada denemeyi bitirip pencereyi kapattı; kullanıcı yeniden açar
    expect(await link.startPairing('fake'), isTrue);
    final sub = Future<bool>(() => link.submitCode(w.code!)); // A'ya basılmıyor: ERR P WAIT
    await until(() => link.pairPhase == PairPhase.pressA);
    w.dropLink();
    expect(await sub, isFalse);
    expect(link.pairPhase, PairPhase.failed);
    expect(link.pairFail, PairFail.connection);
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(w.connects, 2);
  });

  test('günlük: bağlantı ve eşleşme olayları dosyaya yazılır; kod, K ve saatin satırları yazılmaz', () async {
    final log = LinkLog(File('${tmp.path}/logs/link.log'));
    LinkLog.current = log;
    addTearDown(() => LinkLog.current = null);
    make(FakeWatch(window: false));
    final start = link.startPairing('fake');
    await until(() => link.pairPhase == PairPhase.waitingWindow);
    await Future<void>.delayed(const Duration(milliseconds: 80));
    w.window = true;
    expect(await start, isTrue);
    final code = w.code!;
    w.onWait = w.pressA;
    expect(await link.submitCode(code), isTrue);
    w.event('J|05|01');
    await until(() => events.contains('J|05|01'));
    await link.disconnect(by: 'test');
    final text = await log.read();
    final k = ble91.hexOf(store.get(w.wid)!.k);
    for (final want in [
      'Bağlanılıyor: fake (autoConnect false, süre 20 sn)',
      'Selam: sürüm',
      'wid ${w.widHex}',
      'pencere kapalı',
      'Eşleşme aşaması: waitingWindow',
      'Eşleşme: saatte pencere açıldı',
      'Eşleşme aşaması: enterCode',
      'Eşleşme aşaması: pressA',
      'Eşleşme aşaması: done',
      'Oturum kuruluyor',
      'Bağlandı (şifreli)',
      'Durum: securing -> ready',
      'Kapatma (test): fake',
    ]) {
      expect(text, contains(want));
    }
    expect('Selam:'.allMatches(text).length, 1, reason: 'pencere yoklaması her saniye satır yazmaz');
    expect(text.contains(code), isFalse);
    expect(text.contains(k), isFalse);
    expect(text.contains('J|05|01'), isFalse, reason: 'saatten gelen şifreli satır dosyaya girmez');
    expect(RegExp(r'^\d{4}-\d\d-\d\d \d\d:\d\d:\d\d\.\d{3}  ', multiLine: true).allMatches(text).length, text.trim().split('\n').length);
  });

  group('saatin ışığı (dev22, Görev 9.6)', () {
    test("dev21: readLight ve writeLight komut göndermez (null, false)", () async {
      make(FakeWatch()..version = '0.2.0-dev21');
      await pairedBoth(w);
      expect(await link.connectTo('fake'), isTrue);
      expect(link.lightOk, isFalse);
      final before = w.received.length;
      expect(await link.readLight(), isNull);
      expect(await link.writeLight(1, 5), isFalse);
      expect(w.received.length, before, reason: 'eski saate ışık komutu gitmez');
    });

    test("dev22: şifreli oturumda 'G' 'L' ve 'E' 'L'; OK EL -> true, ERR EL -> false", () async {
      make(FakeWatch()..version = '0.2.0-dev22');
      await pairedBoth(w);
      expect(await link.connectTo('fake'), isTrue);
      expect(link.lightOk, isTrue);
      expect(await link.readLight(), (dur: 1, color: 6), reason: 'saatin varsayılanı 2 sn beyaz');
      expect(w.received.last, 'GL');
      expect(await link.writeLight(3, 5), isTrue);
      expect(w.received.last, latin1.decode([0x45, 0x4C, 3, 5]));
      expect((w.lightDur, w.lightColor), (3, 5));
      expect(await link.readLight(), (dur: 3, color: 5));
      w.lightFails = true;
      expect(await link.writeLight(0, 0), isFalse);
      expect((w.lightDur, w.lightColor), (3, 5), reason: 'ERR EL: değer değişmez');
      // sınır dışı değer gönderilmez
      final before = w.received.length;
      expect(await link.writeLight(4, 0), isFalse);
      expect(await link.writeLight(0, 7), isFalse);
      expect(await link.writeLight(-1, 0), isFalse);
      expect(w.received.length, before);
      expect(sealedAfterHandshake(w.writes), isTrue);
    });
  });
}

/// Hiç cevap vermeyen saat (bağlanır, yazmaları alır).
class _SilentWatch extends FakeWatch {
  @override
  Future<void> write(String id, Uint8List data, {Duration? timeout}) async => writes.add(Uint8List.fromList(data));
}
