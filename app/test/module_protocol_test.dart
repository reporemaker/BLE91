// Modül komutları, .romod çözücü ve yükleme sırası (çekirdek 0.2, core/module.h). Saatsiz.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ble91/kernel/module_import.dart';
import 'package:ble91/kernel/protocol.dart';

import 'support/fake_watch.dart';

Uint8List fakeBundle({int id = 4, int size = 40, int time = 1000}) {
  final b = Uint8List(112 + size);
  final bd = ByteData.sublistView(b);
  b.setAll(0, 'ROM1'.codeUnits);
  b[4] = id;
  b[5] = 1;
  bd.setUint32(8, time, Endian.little);
  bd.setUint32(12, size, Endian.little);
  b.setAll(112, 'ROM1'.codeUnits);
  b[116] = id;
  for (var i = 120; i < b.length; i++) {
    b[i] = i & 0xFF;
  }
  return b;
}

void main() {
  test('komut baytları', () {
    expect(KernelCommands.modules(), [0x59, 0x4C]);
    expect(KernelCommands.moduleFinish(), [0x59, 0x46]);
    expect(KernelCommands.moduleDelete(4), [0x59, 0x58, 4]);
    expect(KernelCommands.moduleEnable(2), [0x59, 0x45, 2]);
    expect(KernelCommands.moduleData(0x0123, [9, 8]), [0x59, 0x44, 0x01, 0x23, 9, 8]);
    expect(KernelCommands.toModule(1, [0xAA]), [0x4A, 1, 0xAA]);
    final t = KernelCommands.moduleTicket(Uint8List(112));
    expect(t.length, 114);
    expect(packets(t).length, greaterThan(1)); // uzun mesaj: parçalara bölünür
    expect(packets(KernelCommands.moduleData(0, List.filled(kModuleChunk, 0))).length, 1); // parça tek yazmaya sığar
  });

  test('.romod çözücü', () {
    final b = ModuleBundle.parse(fakeBundle())!;
    expect(b.id, 4);
    expect(b.item, 0x14);
    expect(b.time, 1000);
    expect(b.image.length, 40);
    expect(b.ticket.length, 112);
    expect(ModuleBundle.parse(fakeBundle(size: 44)), isNull); // 8'in katı değil
    final bad = fakeBundle()..[0] = 0x58;
    expect(ModuleBundle.parse(bad), isNull);
    final other = fakeBundle()..[116] = 3; // görüntü başka kimlikte
    expect(ModuleBundle.parse(other), isNull);
    final short = fakeBundle().sublist(0, 150);
    expect(ModuleBundle.parse(short), isNull);
  });

  test('uygulamadaki imzalı karar topu', () {
    final f = File('assets/modules/ball.romod');
    final b = ModuleBundle.parse(f.readAsBytesSync())!;
    expect(b.item, 0x14);
    expect(b.image.length % 8, 0);
  });

  test('modül listesi', () {
    expect(parseModules('Y'), isEmpty);
    final m = parseModules('Y|4:1:1797759870|1:2:5|U2')!;
    expect(m.length, 2);
    expect(m[4]!.state, ModuleState.running);
    expect(m[4]!.time, 1797759870);
    expect(m[1]!.state, ModuleState.crashed);
    expect(parseModules('ERR ?'), isNull);
    expect(parseModules('Y|4:9:1'), isNull);
  });

  test('yükleme sırası: bilet, parçalar, bitiş, liste', () async {
    final b = ModuleBundle.parse(fakeBundle(size: 40))!;
    final sent = <List<int>>[];
    var got = 0;
    Future<String?> watch(Uint8List c) async {
      sent.add(c);
      switch (String.fromCharCodes(c.sublist(0, 2))) {
        case 'YT':
          return 'OK YT';
        case 'YD':
          final off = c[2] << 8 | c[3];
          expect(off, got); // sırayla
          got += c.length - 4;
          return 'OK YD $got';
        case 'YF':
          return got == 40 ? 'OK YF' : 'ERR YF';
        case 'YL':
          return 'Y|4:1:1000';
      }
      return 'ERR ?';
    }

    final steps = <int>[];
    expect(await uploadModule(b, watch, progress: (d, _) => steps.add(d), poll: Duration.zero), isNull);
    expect(steps, [16, 32, 40]);
    expect(sent.first.sublist(0, 2), 'YT'.codeUnits);
  });

  test('yükleme: saat bileti reddederse durur', () async {
    final b = ModuleBundle.parse(fakeBundle())!;
    var n = 0;
    final r = await uploadModule(b, (c) async {
      n++;
      return 'ERR Y SIG';
    });
    expect(r, 'ERR Y SIG');
    expect(n, 1);
  });

  test('yükleme: kurulan modül çökmüş görünürse başarı sayılmaz', () async {
    final b = ModuleBundle.parse(fakeBundle(size: 16 + 24))!;
    var got = 0;
    final r = await uploadModule(b, (c) async {
      final k = String.fromCharCodes(c.sublist(0, 2));
      if (k == 'YT') return 'OK YT';
      if (k == 'YD') return 'OK YD ${got += c.length - 4}';
      if (k == 'YF') return 'OK YF';
      return 'Y|4:3:1000';
    }, poll: Duration.zero);
    expect(r, 'durum broken');
  });

  group('bekleme işareti (U<n>W)', () {
    test('U9W waiting olur; U9 olmaz; işaret yalnız son sayfada', () {
      final w = parseModulePage('Y|1:1:00000010:00000001:o|U9W')!;
      expect(w.uploading, 9);
      expect(w.waiting, isTrue);
      final n = parseModulePage('Y|1:1:00000010:00000001:o|U9')!;
      expect(n.uploading, 9);
      expect(n.waiting, isFalse);
      // "+" varken işaret sayılmaz (zaten "+" son alandır): bekleme ancak son sayfada.
      expect(parseModulePage('Y|1:1:00000010:00000001:o|+4')!.waiting, isFalse);
      expect(parseModulePage('Y|U9X'), isNull);
      expect(parseModulePage('Y|U16W'), isNull);
    });

    test('7 modül, üç sayfa, işaret son sayfada: bütün sayfalar okununca bekleme anlaşılır', () async {
      final f = FakeOpenWatch()..pageSize = 3;
      for (var i = 0; i < 7; i++) {
        f.slots[i + 5] = (state: 1, time: 10 + i, uid: 100 + i, ours: true, name: [65, 66, 67, 68], tag: const []);
      }
      f.handle(Uint8List.fromList([0x59, 0x54, ...fakeOpenFile(slot: 12).sublist(0, 144), 3]));
      final img = fakeOpenFile(slot: 12).sublist(144);
      f.handle(Uint8List.fromList([0x59, 0x44, 0, 0, ...img]));
      expect(f.handle(Uint8List.fromList([0x59, 0x46])), 'OK YF ONAY');
      final calls = <String>[];
      final p = await readModulePages((c) async {
        calls.add(f.describe(c) + (c.length > 2 ? c[2].toString() : ''));
        return f.handle(c);
      }, paged: true);
      expect(calls.length, 3); // üç sayfa
      expect(p!.modules.length, 7);
      expect(p.uploading, 3);
      expect(p.waiting, isTrue);
      // Yalnız ilk sayfaya bakan eski yoklama bunu kaçırırdı:
      expect(parseModulePage(f.handle(Uint8List.fromList([0x59, 0x4C]))!)!.waiting, isFalse);
    });
  });

  group('ModuleInfo.parse', () {
    test('yabancı kayıt', () {
      final i = ModuleInfo.parse('YI|9|41423132|0102030405060708|1232|00|y')!;
      expect(i.slot, 9);
      expect(i.label, 'AB12');
      expect(i.tag, [1, 2, 3, 4, 5, 6, 7, 8]);
      expect(i.size, 1232);
      expect(i.flags, 0);
      expect(i.ours, isFalse);
    });

    test('bizim kayıt, etiket yok; ad temizlenir', () {
      final i = ModuleInfo.parse('YI|0|41007c20|-|40|a5|o')!;
      expect(i.ours, isTrue);
      expect(i.tag, isNull);
      expect(i.label, 'A??'); // 0x7c '?' olur, sondaki boşluk atılır
      expect(i.flags, 0xa5);
      expect(ModuleInfo.parse('YI|3|00000000|-|8|00|o')!.label, '');
    });

    test('bozuk girdiler null', () {
      const bad = [
        'ERR YI',
        '',
        'YI|9|41423132|0102030405060708|1232|00', // alan eksik
        'YI|9|41423132|0102030405060708|1232|00|y|x', // fazla alan
        'YI|16|41423132|0102030405060708|1232|00|y', // yuva >= 16
        'YI|x|41423132|0102030405060708|1232|00|y',
        'YI|9|4142313|0102030405060708|1232|00|y', // ad 7 hane
        'YI|9|4142313g|0102030405060708|1232|00|y', // onaltılık değil
        'YI|9|41423132|01020304050607|1232|00|y', // etiket kısa
        'YI|9|41423132|010203040506070g|1232|00|y',
        'YI|9|41423132|-|1232|00|y', // yabancı kayıt etiketsiz
        'YI|9|41423132|0102030405060708|1232|00|o', // bizim kayıt etiketli
        'YI|9|41423132|0102030405060708|12x2|00|y',
        'YI|9|41423132|0102030405060708|1232|0|y',
        'YI|9|41423132|0102030405060708|1232|zz|y',
        'YI|9|41423132|0102030405060708|1232|00|z',
        'Y|9|41423132|0102030405060708|1232|00|y',
      ];
      for (final r in bad) {
        expect(ModuleInfo.parse(r), isNull, reason: r);
      }
    });

    test("komut baytları", () {
      expect(KernelCommands.moduleInfo(9), [0x59, 0x49, 9]);
    });
  });

  group('openReplyFault', () {
    test('saatin metinleri', () {
      expect(openReplyFault('ERR Y yuva dolu'), OpenFault.slotBusy);
      expect(openReplyFault('ERR Y UID 3'), OpenFault.uidTaken);
      expect(openReplyFault('ERR Y UID 15'), OpenFault.uidTaken);
      expect(openReplyFault('ERR Y UID'), OpenFault.uid);
      expect(openReplyFault('ERR Y STORE'), OpenFault.store);
      expect(openReplyFault('ERR Y BUSY'), OpenFault.busy);
      expect(openReplyFault('ERR Y KEY'), OpenFault.key);
      expect(openReplyFault('ERR Y SIG'), OpenFault.sig);
      expect(openReplyFault('ERR Y HASH'), OpenFault.hash);
      expect(openReplyFault('ERR Y HEADER'), OpenFault.header);
      expect(openReplyFault('ERR Y OLD'), OpenFault.other);
      expect(openReplyFault('ERR Y UID x'), OpenFault.other);
      expect(openReplyFault('OK YF'), OpenFault.other);
    });

    test('parseOpenBusy (dev23): kalan saniye, başka kurulum, yalın cevap', () {
      expect(parseOpenBusy('ERR Y BUSY 42'), (fault: OpenFault.busyCool, seconds: 42));
      expect(parseOpenBusy('ERR Y BUSY 60'), (fault: OpenFault.busyCool, seconds: 60));
      expect(parseOpenBusy('ERR Y BUSY W'), (fault: OpenFault.busyWaiting, seconds: null));
      expect(parseOpenBusy('ERR Y BUSY'), (fault: OpenFault.busy, seconds: null));
      for (final r in ['ERR Y BUSY 0', 'ERR Y BUSY 61', 'ERR Y BUSY 123', 'ERR Y BUSY x', 'ERR Y BUSYW', 'ERR YS BUSY', 'ERR J BUSY', '', null]) {
        expect(parseOpenBusy(r), isNull, reason: '$r');
      }
      expect(openReplyFault('ERR Y BUSY 42'), OpenFault.busyCool);
      expect(openReplyFault('ERR Y BUSY W'), OpenFault.busyWaiting);
      expect(openReplyFault('ERR Y BUSY'), OpenFault.busy);
    });
  });

  group('uploadOpenModule', () {
    late FakeOpenWatch f;
    late OpenModule m;
    const quick = Duration(milliseconds: 1);

    setUp(() async {
      f = FakeOpenWatch();
      m = (await checkOpenModule(fakeOpenFile(slot: 6, uid: 0x1234abcd, time: 5000, size: 400))).module!;
    });

    Future<(OpenInstall, String?)> run({int slot = 9, bool paged = true, void Function(int, int)? progress, void Function()? onWaiting, Duration limit = const Duration(seconds: 5)}) =>
        uploadOpenModule(m, (c) async => f.handle(c), slot: slot, paged: paged, progress: progress, onWaiting: onWaiting, poll: quick, limit: limit);

    test('kuruldu: A basılınca hedef yuvada yabancı, uid ve zaman tutar', () async {
      f.pressAfterLists = 3;
      var waited = 0;
      final steps = <int>[];
      final r = await run(progress: (d, _) => steps.add(d), onWaiting: () => waited++);
      expect(r, (OpenInstall.installed, null));
      expect(waited, 1);
      expect(steps.last, 400);
      expect(f.log.take(2), ['YT', 'YD']);
      expect(f.slots[9]!.ours, isFalse);
    });

    test('kuruldu: 16 yuva, çok sayfalı listede işaret son sayfada', () async {
      f.pageSize = 3;
      for (var i = 0; i < 5; i++) {
        f.slots[i] = (state: 1, time: 1, uid: 50 + i, ours: true, name: const [], tag: const []);
      }
      f.pressAfterLists = 2;
      expect((await run(slot: 12)).$1, OpenInstall.installed);
    });

    test('hedef yuva bilete eklenir (146 + 1 bayt); paged false iken eklenmez', () async {
      final sent = <Uint8List>[];
      f.pressAfterLists = 1;
      await uploadOpenModule(m, (c) async {
        sent.add(c);
        return f.handle(c);
      }, slot: 9, paged: true, poll: quick);
      expect(sent.first.length, 2 + 144 + 1);
      expect(sent.first.last, 9);
      sent.clear();
      f = FakeOpenWatch()..pressAfterLists = 1;
      f.slots.clear();
      final r = await uploadOpenModule(m, (c) async {
        sent.add(c);
        return f.handle(c);
      }, slot: 9, paged: false, poll: quick);
      expect(sent.first.length, 2 + 144);
      // Eski liste uid taşımaz: saat bileti kimliğine (6) kurar, yalnız zaman karşılaştırılır.
      expect(r.$1, OpenInstall.installed);
    });

    test('L: bekleme biter, yuva değişmez -> cancelled', () async {
      f.press = 'L';
      f.pressAfterLists = 2;
      final r = await run();
      expect(r, (OpenInstall.cancelled, null));
      expect(f.slots, isEmpty);
    });

    test('güncelleme: aynı yuvada eski sürüm, L ile eski kalır -> cancelled', () async {
      f.slots[9] = (state: 1, time: 4000, uid: 0x1234abcd, ours: false, name: const [65, 66, 49, 50], tag: const [1, 2, 3, 4, 5, 6, 7, 8]);
      f.press = 'L';
      f.pressAfterLists = 1;
      expect((await run()).$1, OpenInstall.cancelled);
    });

    test('zaman aşımı: saat hep bekliyor -> cancelled (üst süre)', () async {
      final r = await run(limit: const Duration(milliseconds: 60));
      expect(r, (OpenInstall.cancelled, null));
    });

    test('bekleme sırasında liste okunamıyorsa üst süre sonunda lost', () async {
      var n = 0;
      final r = await uploadOpenModule(m, (c) async => (++n > 4 && c[1] == 0x4C) ? null : f.handle(c), slot: 9, paged: true, poll: quick, limit: const Duration(milliseconds: 40));
      expect(r.$1, OpenInstall.lost);
    });

    test('ERR Y BUSY -> busy', () async {
      f.busy = true;
      expect(await run(), (OpenInstall.busy, 'ERR Y BUSY'));
      expect(f.log, ['YT']);
    });

    test('dev23 meşgul cevapları da busy (ham cevap korunur)', () async {
      f.replies[0x54] = 'ERR Y BUSY 42';
      expect(await run(), (OpenInstall.busy, 'ERR Y BUSY 42'));
      f.replies[0x54] = 'ERR Y BUSY W';
      expect(await run(), (OpenInstall.busy, 'ERR Y BUSY W'));
    });

    test('ERR Y UID 3 (Y F) -> refused, cevapla', () async {
      f.replies[0x46] = 'ERR Y UID 3';
      final r = await run();
      expect(r, (OpenInstall.refused, 'ERR Y UID 3'));
      expect(openReplyFault(r.$2!), OpenFault.uidTaken);
    });

    test('Y T reddi: ERR Y KEY refused', () async {
      f.replies[0x54] = 'ERR Y KEY';
      expect(await run(), (OpenInstall.refused, 'ERR Y KEY'));
    });

    test("'Y' 'D'de cevapsız komut -> lost", () async {
      f.silent.add(0x44);
      expect(await run(), (OpenInstall.lost, null));
    });

    test("'Y' 'T'de cevapsız komut -> lost; 'Y' 'F'de de", () async {
      f.silent.add(0x54);
      expect((await run()).$1, OpenInstall.lost);
      f = FakeOpenWatch()..silent.add(0x46);
      expect((await run()).$1, OpenInstall.lost);
    });

    test('"OK YF" (beklenmeyen) -> refused', () async {
      f.replies[0x46] = 'OK YF';
      expect(await run(), (OpenInstall.refused, 'OK YF'));
    });


    test('yarış: A, ilk sayfa ile son sayfa arasında basılır (hedef ilk sayfada) -> yine installed', () async {
      f.pageSize = 6;
      for (final i in [0, 1, 2, 3, 4, 10, 11]) {
        f.slots[i] = (state: 1, time: 1, uid: 50 + i, ours: true, name: const [], tag: const []);
      }
      f.pressAfterPages = 3; // ikinci yoklamanın ilk sayfası okunur okunmaz
      final r = await run(slot: 5);
      expect(r, (OpenInstall.installed, null));
      expect(f.slots[5]!.ours, isFalse);
    });

    test('bekleme sürerken yeni Y T/D/F reddedilir; L sonrası 60 sn engel', () {
      f.handle(Uint8List.fromList([0x59, 0x54, ...fakeOpenFile().sublist(0, 144)]));
      f.handle(Uint8List.fromList([0x59, 0x44, 0, 0, ...fakeOpenFile().sublist(144)]));
      expect(f.handle(Uint8List.fromList([0x59, 0x46])), 'OK YF ONAY');
      expect(f.handle(Uint8List.fromList([0x59, 0x54, ...fakeOpenFile().sublist(0, 144)])), 'ERR Y BUSY');
      expect(f.handle(Uint8List.fromList([0x59, 0x46])), 'ERR YF');
      f.pressL();
      expect(f.handle(Uint8List.fromList([0x59, 0x54, ...fakeOpenFile().sublist(0, 144)])), 'ERR Y BUSY');
    });

    test('bağlantı koptu: art arda okunamayan turlarda 45 sn beklenmez, lost', () async {
      var reads = 0;
      final r = await uploadOpenModule(m, (c) async {
        if (c[1] == 0x4C) {
          reads++;
          return null;
        }
        return f.handle(c);
      }, slot: 9, paged: true, poll: quick);
      expect(r.$1, OpenInstall.lost);
      expect(reads, 3);
    });

    test('bizim uploadModule yoklaması bütün sayfaları okur (16 yuva, hedef son sayfada)', () async {
      final b = ModuleBundle.parse(fakeBundle(id: 4, size: 40, time: 1000))!;
      var got = 0;
      var polls = 0;
      final r = await uploadModule(b, (c) async {
        final k = String.fromCharCodes(c.sublist(0, 2));
        if (k == 'YT') return 'OK YT';
        if (k == 'YD') return 'OK YD ${got += c.length - 4}';
        if (k == 'YF') return 'OK YF';
        polls++;
        if (c.length == 2) return 'Y|0:1:00000001:0000000a:o|1:1:00000001:0000000b:o|+4';
        return 'Y|4:1:000003e8:0000000c:o';
      }, poll: Duration.zero, slot: 4);
      expect(r, isNull);
      expect(polls, 2); // iki sayfa
    });
  });


  // ---------------------------------------------------------------- Faz 9 (dev22): önce saatte onay, sonra veri
  group('uploadOpenModule, dev22 sırası (approveFirst)', () {
    late FakeOpenWatch f;
    late OpenModule m;
    const quick = Duration(milliseconds: 1);

    setUp(() async {
      f = FakeOpenWatch()..approveFirst = true;
      m = (await checkOpenModule(fakeOpenFile(slot: 6, uid: 0x1234abcd, time: 5000, size: 400))).module!;
    });

    // Geri çağrılar komut günlüğüne yazılır: sıra tek listede denetlenir.
    Future<(OpenInstall, String?)> run({
      int slot = 9,
      Future<String?> Function(Uint8List c)? cmd,
      void Function(int, int)? progress,
      Duration limit = const Duration(seconds: 5),
    }) =>
        uploadOpenModule(
          m,
          cmd ?? (c) async => f.handle(c),
          slot: slot,
          paged: true,
          approveFirst: true,
          progress: progress,
          onWaiting: () => f.log.add('onWaiting'),
          onSending: () => f.log.add('onSending'),
          poll: quick,
          limit: limit,
        );

    test('sürüm eşiği', () {
      expect(kApproveFirstMin, '0.2.0-dev22');
      expect(versionAtLeast('0.2.0-dev22', kApproveFirstMin), isTrue);
      expect(versionAtLeast('0.2.0-dev21', kApproveFirstMin), isFalse);
      expect(versionAtLeast('0.2.0', kApproveFirstMin), isTrue);
    });

    test('onaylı akış: bilet, onay beklenir, A, veri, bitiş -> installed', () async {
      f.pressAfterLists = 1;
      final steps = <int>[];
      final r = await run(progress: (d, _) => steps.add(d));
      expect(r, (OpenInstall.installed, null));
      final log = f.log;
      expect(log.first, 'YT');
      expect(log.where((e) => e == 'onWaiting').length, 1);
      expect(log.where((e) => e == 'onSending').length, 1);
      final yd = log.indexOf('YD'), yl = log.indexOf('YL');
      expect(yl, greaterThan(0));
      expect(yd, greaterThan(yl), reason: 'veri ancak onay listesinden sonra');
      expect(log.indexOf('onWaiting'), lessThan(yl));
      expect(log.indexOf('onSending'), greaterThan(yl));
      expect(log.indexOf('onSending'), lessThan(yd));
      expect(log.indexOf('YF'), greaterThan(log.lastIndexOf('YD')));
      expect(steps.last, 400, reason: 'ilerleme 1e ulaşır');
      expect(f.slots[9]!.ours, isFalse);
      expect(f.slots[9]!.uid, 0x1234abcd);
      expect(f.slots[9]!.time, 5000);
    });

    test('L: veriden önce biter -> cancelled; YD ve YF yok, onSending yok', () async {
      f.press = 'L';
      f.pressAfterLists = 1;
      final r = await run();
      expect(r, (OpenInstall.cancelled, null));
      expect(f.log, isNot(contains('YD')));
      expect(f.log, isNot(contains('YF')));
      expect(f.log, isNot(contains('onSending')));
      expect(f.log.where((e) => e == 'onWaiting').length, 1);
      expect(f.slots, isEmpty);
    });

    test('süre dolması: veriden önce biter -> cancelled; YD yok', () async {
      f.press = 'T';
      f.pressAfterLists = 2;
      final r = await run();
      expect(r, (OpenInstall.cancelled, null));
      expect(f.log, isNot(contains('YD')));
      expect(f.log, isNot(contains('onSending')));
    });

    test('kimse basmazsa üst süre sonunda cancelled; YD yok', () async {
      final r = await run(limit: const Duration(milliseconds: 60));
      expect(r, (OpenInstall.cancelled, null));
      expect(f.log, isNot(contains('YD')));
    });

    test('onaydan sonra red: ERR Y UID 3 (Y F) -> refused, cevapla', () async {
      f.pressAfterLists = 1;
      f.replies[0x46] = 'ERR Y UID 3';
      final r = await run();
      expect(r, (OpenInstall.refused, 'ERR Y UID 3'));
      expect(f.log, contains('YD'));
      expect(f.slots, isEmpty);
    });

    test('saat "OK YT" der (eski sıra): refused, veri gitmez', () async {
      f.replies[0x54] = 'OK YT';
      final r = await run();
      expect(r, (OpenInstall.refused, 'OK YT'));
      expect(f.log, isNot(contains('YD')));
      expect(f.log, isNot(contains('onWaiting')));
    });

    test('onay beklerken liste cevapsız -> lost; YD yok', () async {
      f.silent.add(0x4C);
      final r = await run();
      expect(r, (OpenInstall.lost, null));
      expect(f.log.where((e) => e == 'YL').length, 3, reason: 'art arda 3 okunamayan tur');
      expect(f.log, isNot(contains('YD')));
    });

    test('onay beklerken işaret başka yuvaya geçti -> cancelled', () async {
      final r = await run(cmd: (c) async {
        final out = f.handle(c);
        return c[1] == 0x4C ? 'Y|U4W' : out;
      });
      expect(r, (OpenInstall.cancelled, null));
      expect(f.log, isNot(contains('YD')));
    });

    test('"OK YF ONAY" (eski bitiş) -> refused', () async {
      f.pressAfterLists = 1;
      f.replies[0x46] = 'OK YF ONAY';
      expect(await run(), (OpenInstall.refused, 'OK YF ONAY'));
    });

    test("'Y' 'D'de cevapsız -> lost; 'Y' 'F'de de", () async {
      f.pressAfterLists = 1;
      f.silent.add(0x44);
      expect(await run(), (OpenInstall.lost, null));
      f = FakeOpenWatch()
        ..approveFirst = true
        ..pressAfterLists = 1
        ..silent.add(0x46);
      expect(await run(), (OpenInstall.lost, null));
    });

    test('"OK YF" ama işaret kalkınca hedef yuvada modül yok -> refused', () async {
      f.pressAfterLists = 1;
      final r = await run(cmd: (c) async {
        if (c[1] == 0x46) {
          f.expire(); // kurulum düştü: işaret kalkar, yuva boş
          return 'OK YF';
        }
        return f.handle(c);
      });
      expect(r, (OpenInstall.refused, null));
    });

    test('kurulum sürerken işaret kalır; kalkınca installed', () async {
      f.pressAfterLists = 1;
      var held = 0;
      final r = await run(cmd: (c) async {
        final out = f.handle(c);
        // 'Y' 'F'den sonra iki liste boyunca işaret sürer (ana döngü kuruyor)
        if (c[1] == 0x4C && f.log.contains('YF') && held++ < 2) return '${out!}|U9';
        return out;
      });
      expect(r, (OpenInstall.installed, null));
      expect(held, greaterThanOrEqualTo(2));
    });

    test('ERR Y BUSY -> busy', () async {
      f.busy = true;
      expect(await run(), (OpenInstall.busy, 'ERR Y BUSY'));
      expect(f.log, ['YT']);
    });
  });

  group('FakeOpenWatch dev22 kipi', () {
    Uint8List t() => Uint8List.fromList([0x59, 0x54, ...fakeOpenFile().sublist(0, 144)]);
    Uint8List d() => Uint8List.fromList([0x59, 0x44, 0, 0, ...fakeOpenFile().sublist(144)]);
    final fin = Uint8List.fromList([0x59, 0x46]);
    final list = Uint8List.fromList([0x59, 0x4C]);

    test('onaysız veri ve bitiş reddedilir; A sonrası işaret W\'siz; bitiş kurar ve işareti kaldırır', () {
      final f = FakeOpenWatch()..approveFirst = true;
      expect(f.handle(t()), 'OK YT ONAY');
      expect(f.handle(list), endsWith('|U6W'));
      expect(f.handle(d()), 'ERR YD');
      expect(f.handle(fin), 'ERR YF');
      f.pressA();
      expect(f.handle(list), endsWith('|U6'));
      expect(f.handle(d()), startsWith('OK YD '));
      expect(f.handle(fin), 'OK YF');
      expect(f.handle(list), isNot(contains('|U')));
      expect(f.slots[6]!.ours, isFalse);
    });

    test('L bileti ve işareti siler; yeni bilet eski onayı siler', () {
      final f = FakeOpenWatch()..approveFirst = true;
      f.handle(t());
      f.pressL();
      expect(f.handle(list), isNot(contains('|U')));
      expect(f.handle(d()), 'ERR YD');
      expect(f.handle(fin), 'ERR YF');
      final g = FakeOpenWatch()..approveFirst = true;
      g.handle(t());
      g.pressA();
      expect(g.handle(t()), 'OK YT ONAY');
      expect(g.handle(d()), 'ERR YD');
      g.expire();
      expect(g.handle(d()), 'ERR YD');
      expect(g.handle(list), isNot(contains('|U')));
    });

    test('dev22 ve eski kipte kurulan girdi aynı', () {
      final a = FakeOpenWatch()..approveFirst = true;
      a.handle(t());
      a.pressA();
      a.handle(d());
      a.handle(fin);
      final b = FakeOpenWatch();
      b.handle(t());
      b.handle(d());
      b.handle(fin);
      b.pressA();
      final x = a.slots[6]!, y = b.slots[6]!;
      expect((x.state, x.time, x.uid, x.ours), (y.state, y.time, y.uid, y.ours));
      expect(x.name, y.name);
      expect(x.tag, y.tag);
    });
  });


  // ---------------------------------------------------------------- Faz 8 (dev21): 'Y' 'S', 'Y' 'G', 'Y' 'M'
  group('yabancı modun ayarları (dev21)', () {
    test("sürüm eşiği ve komut baytları: 'Y' 'S' yuva + değerler, 'Y' 'G' yuva, 'Y' 'M' yuva + ofset u16 LE", () {
      expect(kModSettingsMin, '0.2.0-dev21');
      expect(versionAtLeast('0.2.0-dev21', kModSettingsMin), isTrue);
      expect(versionAtLeast('0.2.0-dev20', kModSettingsMin), isFalse);
      expect(versionAtLeast('0.2.0', kModSettingsMin), isTrue);
      expect(KernelCommands.modSettingsSet(9, Uint8List.fromList([1, 0x11, 0])), [0x59, 0x53, 9, 1, 0x11, 0]);
      expect(KernelCommands.modSettingsSet(5, Uint8List(0)), [0x59, 0x53, 5], reason: '0 bayt: anahtarı siler');
      expect(KernelCommands.modSettingsGet(15), [0x59, 0x47, 15]);
      expect(KernelCommands.modManifestRead(9, 0), [0x59, 0x4D, 9, 0, 0]);
      expect(KernelCommands.modManifestRead(9, 0x0130), [0x59, 0x4D, 9, 0x30, 0x01]);
      // en uzun 'Y' 'S' (63 bayt) oturumda gider (F5'e takılmaz)
      expect(KernelCommands.modSettingsSet(9, Uint8List(60)).length, 63);
    });

    test("'Y' 'S' cevapları: OK, aynı, meşgul, dolu; geri kalan her şey ret, cevapsız kopma", () {
      expect(settingsWriteResult('OK YS'), SettingsWrite.ok);
      expect(settingsWriteResult('OK YS ='), SettingsWrite.same);
      expect(settingsWriteResult('ERR YS BUSY'), SettingsWrite.busy);
      expect(settingsWriteResult('ERR YS FULL'), SettingsWrite.full);
      expect(settingsWriteResult(null), SettingsWrite.lost);
      for (final r in ['ERR YS', 'ERR Y STORE', 'ERR Y', 'ERR ?', 'OK YS  ', 'OK YS=', 'ok ys', '', 'OK YSX', 'ERR YS BUSY ', 'YG|9|-']) {
        expect(settingsWriteResult(r), SettingsWrite.refused, reason: r);
      }
    });

    test("'Y' 'G' cevabı: onaltılık değer, '-' (anahtar yok: 0 bayt); bozuk her şey null", () {
      expect(parseModSettings('YG|9|011100225a003301', 9), [1, 0x11, 0, 0x22, 0x5a, 0, 0x33, 1]);
      expect(parseModSettings('YG|9|-', 9), isEmpty);
      expect(parseModSettings('YG|15|${'ab' * 60}', 15)!.length, 60);
      expect(parseModSettings('YG|9|0A', 9), [10], reason: 'büyük harf de onaltılık');
      for (final r in [
        null,
        'ERR YG',
        'ERR Y',
        'ERR Y STORE',
        'YG|8|01', // başka yuvanın cevabı
        'YG|09|01', // baştaki sıfır
        'YG|9|', // boş değer ('-' olmalı)
        'YG|9|0', // tek hane
        'YG|9|0g',
        'YG|9|${'ab' * 61}', // 60 bayttan uzun
        'YG|9|01|02',
        'YG|9',
        'YS|9|01',
        'YG| 9|01',
      ]) {
        expect(parseModSettings(r, 9), isNull, reason: r);
      }
    });

    test("'Y' 'M' cevabı: parça (ofset, toplam, en çok 48 bayt; boyu tam min(48, toplam - ofset)), blok yok; bozuk null", () {
      final c = parseManifestChunk('YM|9|0|50|${'7b' * 48}', 9, 0)!;
      expect(c.none, isFalse);
      expect(c.total, 50);
      expect(c.bytes.length, 48);
      final last = parseManifestChunk('YM|9|48|50|227d', 9, 48)!;
      expect(last.bytes, [0x22, 0x7d]);
      final none = parseManifestChunk('YM|9|-', 9, 0)!;
      expect(none.none, isTrue);
      expect(none.bytes, isEmpty);
      for (final r in [
        'ERR YM',
        'ERR Y',
        'YM|8|0|50|${'7b' * 48}', // başka yuva
        'YM|9|48|50|${'7b' * 2}', // istenmeyen ofset (0 istendi)
        'YM|9|0|50|${'7b' * 47}', // kısa parça
        'YM|9|0|50|${'7b' * 49}', // 48'den uzun
        'YM|9|0|2049|${'7b' * 48}', // 2048'den uzun JSON
        'YM|9|0|0|', // boş JSON
        'YM|9|0|50|${'7g' * 48}',
        'YM|9|0|50',
        'YM|9|0|050|${'7b' * 48}',
        'YM|9|-|1',
      ]) {
        expect(parseManifestChunk(r, 9, 0), isNull, reason: r);
      }
      expect(parseManifestChunk('YM|9|0|2|7b7d', 9, 0)!.bytes, [0x7b, 0x7d]);
    });

    test('readManifestJson: parçaları ofset sırasıyla okur ve birleştirir; blok yoksa 0 bayt; kesik, tutarsız ya da cevapsızsa null', () async {
      final json = Uint8List.fromList(List.generate(647, (i) => 0x41 + i % 26));
      final f = FakeOpenWatch()..manifests[9] = json;
      f.slots[9] = (state: 1, time: 5000, uid: 0x47415241, ours: false, name: 'GA'.codeUnits + [0, 0], tag: List.filled(8, 3));
      final asked = <int>[];
      final got = await readManifestJson((c) async {
        asked.add(c[3] | c[4] << 8);
        return f.handle(c);
      }, 9);
      expect(got, json);
      expect(asked, [for (var o = 0; o < 647; o += 48) o], reason: '14 parça, sırayla');
      // 2048 baytlık JSON 43 cevapta
      f.manifests[9] = Uint8List(2048);
      var n = 0;
      expect((await readManifestJson((c) async {
        n++;
        return f.handle(c);
      }, 9))!.length, 2048);
      expect(n, 43);
      // blok yok
      f.manifests.remove(9);
      expect(await readManifestJson((c) async => f.handle(c), 9), isEmpty);
      // ikinci parçada toplam değişti
      var k = 0;
      expect(await readManifestJson((c) async => k++ == 0 ? 'YM|9|0|50|${'7b' * 48}' : 'YM|9|48|51|${'7b' * 3}', 9), isNull);
      // ikinci parçada blok kayboldu (yuvaya başka modül kuruldu)
      k = 0;
      expect(await readManifestJson((c) async => k++ == 0 ? 'YM|9|0|50|${'7b' * 48}' : 'YM|9|-', 9), isNull);
      // cevapsız
      expect(await readManifestJson((c) async => null, 9), isNull);
      // yabancı olmayan yuva
      expect(await readManifestJson((c) async => f.handle(c), 4), isNull);
    });

    test("sahte saat 'Y' 'S'/'Y' 'G'/'Y' 'M'yi tanır: yalnız yabancı yuva, aynı değer, 0 bayt siler, kova 8 hak, dolu kota; dev20 'ERR Y'", () {
      final f = FakeOpenWatch();
      f.slots[9] = (state: 1, time: 5000, uid: 0x47415241, ours: false, name: 'GA'.codeUnits + [0, 0], tag: List.filled(8, 3));
      f.slots[0] = (state: 1, time: 1, uid: 0x42390001, ours: true, name: [0, 0, 0, 0], tag: const <int>[]);
      f.slots[7] = (state: 3, time: 1, uid: 0x51000007, ours: false, name: 'XX'.codeUnits + [0, 0], tag: List.filled(8, 4));
      Uint8List ys(int slot, List<int> v) => KernelCommands.modSettingsSet(slot, Uint8List.fromList(v));
      expect(f.handle(KernelCommands.modSettingsGet(9)), 'YG|9|-');
      expect(f.handle(ys(9, [1, 0x11, 0])), 'OK YS');
      expect(f.handle(KernelCommands.modSettingsGet(9)), 'YG|9|011100');
      expect(f.handle(ys(9, [1, 0x11, 0])), 'OK YS =', reason: 'aynı değer: hak harcanmaz');
      expect(f.handle(ys(0, [1])), 'ERR YS', reason: 'bizim modül');
      expect(f.handle(ys(4, [1])), 'ERR YS', reason: 'boş yuva');
      expect(f.handle(ys(7, [1])), 'ERR YS', reason: 'bozuk yuva');
      expect(f.handle(ys(9, List.filled(61, 1))), 'ERR YS', reason: 'boy');
      expect(f.handle(KernelCommands.modSettingsGet(0)), 'ERR YG');
      expect(f.handle(KernelCommands.modManifestRead(0, 0)), 'ERR YM');
      expect(f.handle(KernelCommands.modManifestRead(9, 0)), 'YM|9|-');
      for (var i = 0; i < 6; i++) {
        expect(f.handle(ys(9, [1, 0x11, (i + 1) & 1])), 'OK YS');
      }
      expect(f.handle(ys(9, [])), 'OK YS', reason: '8. hak: siler');
      expect(f.handle(KernelCommands.modSettingsGet(9)), 'YG|9|-');
      expect(f.handle(ys(9, [])), 'OK YS =', reason: 'olmayan anahtarı silmek aynı değer');
      expect(f.handle(ys(9, [1])), 'ERR YS BUSY', reason: '9. yazma');
      expect(f.settingsWrites.length, 8);
      f.refill(9);
      f.quotaFull = true;
      expect(f.handle(ys(9, [1])), 'ERR YS FULL');
      f.quotaFull = false;
      f.waiting = true;
      expect(f.handle(ys(9, [1])), 'ERR YS', reason: 'onay beklerken');
      f.waiting = false;
      f.dev21 = false;
      expect(f.handle(ys(9, [1])), 'ERR Y');
      expect(f.handle(KernelCommands.modSettingsGet(9)), 'ERR Y');
      expect(f.handle(KernelCommands.modManifestRead(9, 0)), 'ERR Y');
    });

    test("sahte saat 'Y' 'S'yi çekirdek yüklemesi sürerken (upReady) de reddeder; 'Y' 'G' / 'Y' 'M' serbest (mod_cmd_allowed)", () {
      final f = FakeOpenWatch();
      f.slots[9] = (state: 1, time: 5000, uid: 0x47415241, ours: false, name: 'GA'.codeUnits + [0, 0], tag: List.filled(8, 3));
      Uint8List ys(List<int> v) => KernelCommands.modSettingsSet(9, Uint8List.fromList(v));
      f.upReady = true;
      expect(f.handle(ys([1, 0x11, 0])), 'ERR YS', reason: 'kurulum bekleniyor');
      expect(f.settingsWrites, isEmpty);
      expect(f.handle(KernelCommands.modSettingsGet(9)), 'YG|9|-');
      expect(f.handle(KernelCommands.modManifestRead(9, 0)), 'YM|9|-');
      expect(f.handle(Uint8List.fromList([0x59, 0x54, ...List.filled(144, 0)])), 'ERR Y BUSY', reason: "'Y' 'T' de kapalı");
      f.upReady = false;
      expect(f.handle(ys([1, 0x11, 0])), 'OK YS');
    });
  });
}
