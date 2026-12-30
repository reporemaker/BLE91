// dev18 modül listesi ve yuva eşlemesi (16 modül stres incelemesi B4, B5, B6, B10): sayfalı, uid'li 'Y' 'L', iki biçimin
// ayrıştırıcısı, modülün gerçek yuvası uid'den, kurulum hedefi, gizli verinin yalnız doğrulanmış yuvaya gitmesi, durmuş
// modülün "Durdu" ve silik görünmesi, ERR Y UID / ERR Y STORE metinleri, Kapalı AL/ST metninin sürüme göre seçimi.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart' hide Tab;
import 'package:flutter_test/flutter_test.dart';
import 'package:ble91/app/app_state.dart';
import 'package:ble91/app/demo.dart';
import 'package:ble91/app/model.dart';
import 'package:ble91/kernel/firmware_store.dart';
import 'package:ble91/kernel/kernel_link.dart';
import 'package:ble91/kernel/module_import.dart';
import 'package:ble91/kernel/protocol.dart';
import 'package:ble91/l10n/app_localizations_tr.dart';
import 'package:ble91/main.dart';
import 'package:ble91/ui/parts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_watch.dart' show fakeOpenFile;
import 'mod_flow_test.dart' show RecLink, realApp, kset, boot, end, settle, tap, shows, page;

final tr = AppLocalizationsTr();

/// Çekirdek gibi küçük harf (core/module.c put_hex8).
String hex8(int v) => v.toRadixString(16).padLeft(8, '0');

/// dev18 girdisi: yuva:durum:zaman:uid:k.
String e18(int slot, int uid, {int st = 1, int time = 0x10, bool ours = true}) => '$slot:$st:${hex8(time)}:${hex8(uid)}:${ours ? 'o' : 'y'}';

/// API 2 modül dosyası: uid görüntü başlığının 44. baytında.
Uint8List bundle2({int id = 1, int uid = 0x42393102, int time = 1000, int size = 48}) {
  final b = Uint8List(112 + size);
  final bd = ByteData.sublistView(b);
  b.setAll(0, 'ROM1'.codeUnits);
  b[4] = id;
  b[5] = 2;
  bd.setUint32(8, time, Endian.little);
  bd.setUint32(12, size, Endian.little);
  b.setAll(112, 'ROM1'.codeUnits);
  b[116] = id;
  b[117] = 2;
  bd.setUint32(112 + 44, uid, Endian.little);
  return b;
}

/// Sayfaları gerçek çekirdek gibi veren bağlantı: komutları kaydeder; 'Y' 'L' [başlangıç] cevabını [page] üretir.
class PageLink extends KernelLink {
  PageLink(String version) {
    state = KernelState.ready;
    status = WatchStatus(
      version: version,
      batteryMv: 2980,
      batteryPct: 100,
      secondMenu: false,
      face: 0,
      lost: false,
      crashes: 0,
      clockSource: 'E',
      buildTime: 1765000000,
    );
    autoReconnect = false;
  }
  final List<List<int>> sent = [];
  String? Function(Uint8List cmd) reply = (_) => null;

  @override
  Future<String?> command(Uint8List cmd, {Duration timeout = const Duration(seconds: 5)}) async {
    sent.add(List.of(cmd));
    return reply(cmd);
  }
}

/// 16 yuvayı 6'şar girdilik sayfalarla veren çekirdek taklidi (son sayfada yükleme işareti).
String? sixteen(Uint8List c) {
  if (c[0] != 0x59 || c[1] != 0x4C) return null;
  final start = c.length > 2 ? c[2] : 0;
  final out = StringBuffer('Y');
  var s = start;
  for (; s < 16 && s < start + 6; s++) {
    out.write('|${e18(s, 0x50000000 + s, ours: false)}');
  }
  out.write(s < 16 ? '|+$s' : '|U3');
  return out.toString();
}

/// Yüklemesi saatin verdiği nedenle olmayan gösterim.
class FaultState extends DemoState {
  FaultState({required super.link, required super.prefs, required super.store});
  ModuleFault? fault;
  @override
  Future<bool> installMode(String id, {void Function(double)? progress}) async {
    if (fault == null) return super.installMode(id, progress: progress);
    moduleFault = fault;
    return false;
  }
}

Future<(FaultState, Directory)> bootFault(WidgetTester t, ModuleFault f) async {
  t.view.physicalSize = const Size(390 * 3, 844 * 3);
  t.view.devicePixelRatio = 3;
  addTearDown(t.view.reset);
  SharedPreferences.setMockInitialValues({'locale': 'tr'});
  final prefs = await SharedPreferences.getInstance();
  final tmp = Directory.systemTemp.createTempSync('reollee');
  final app = FaultState(link: DemoLink(), prefs: prefs, store: FirmwareStore(tmp))..fault = f;
  await t.runAsync(app.refreshWatch);
  await t.pumpWidget(Ble91App(app: app, start: 'modyer', debugInit: (s) => s.curMode = 'Ht'));
  await t.pump(const Duration(milliseconds: 300));
  return (app, tmp);
}

/// Çekirdeğin test_core.c 7. bölümündeki 16 kayıt (mod_list_format), aynı sayfalarla: yuva 0 uid'siz, 4 çökmüş, 9 bozuk,
/// 12-15 yabancı; zaman 0x69500000 + yuva. Son sayfa test_core'daki dizginin aynısı.
const kernelPages = {
  0: 'Y|0:1:69500000:00000000:o|1:1:69500001:42393101:o|2:1:69500002:42393102:o|3:1:69500003:42393103:o'
      '|4:2:69500004:42393104:o|5:1:69500005:42393105:o|+6',
  6: 'Y|6:1:69500006:42393106:o|7:1:69500007:42393107:o|8:1:69500008:42393108:o|9:3:69500009:42393109:o'
      '|10:1:6950000a:4239310a:o|11:1:6950000b:4239310b:o|+12',
  12: 'Y|12:1:6950000c:4239310c:y|13:1:6950000d:4239310d:y|14:1:6950000e:4239310e:y|15:1:6950000f:4239310f:y|U15W',
};

/// AppState'i gerçek sayfalı ayrıştırıcıdan geçiren bağlantı: [modules] çekirdeğin biçimlendiricisi gibi 6'şar girdilik,
/// küçük harfli sayfalara dökülür ve `readModulePages` ile okunur. Silme kaydedilir.
class KernelStyleLink extends RecLink {
  KernelStyleLink(super.version);
  final List<int> deleted = [];

  String page(int start) {
    final ids = modules.keys.where((k) => k >= start).toList()..sort();
    final out = StringBuffer('Y');
    for (final id in ids.take(6)) {
      final m = modules[id]!;
      out.write('|$id:${m.state.index + 1}:${hex8(m.time)}:${hex8(m.uid ?? 0)}:${m.ours ? 'o' : 'y'}');
    }
    if (ids.length > 6) out.write('|+${ids[6]}');
    return out.toString();
  }

  @override
  Future<Map<int, WatchModule>?> readModules() async =>
      (await readModulePages((c) async => page(c.length > 2 ? c[2] : 0), paged: modulesPaged))?.modules;

  @override
  Future<bool> deleteModule(int id) async {
    deleted.add(id);
    return modules.remove(id) != null;
  }
}

Future<(AppState, KernelStyleLink, Directory)> kernelApp() async {
  SharedPreferences.setMockInitialValues({'locale': 'tr'});
  final prefs = await SharedPreferences.getInstance();
  final tmp = Directory.systemTemp.createTempSync('reollee');
  final link = KernelStyleLink('0.2.0-dev18');
  final app = AppState(link: link, prefs: prefs, store: FirmwareStore(tmp))..watchVersion = '0.2.0-dev18';
  link.settings = kset([kItemClock, kItemAlarm, kItemCountdown, kItemSleep], []);
  await app.readSettings();
  return (app, link, tmp);
}

/// Bu yuvayı silmeye izin vermeyen gösterim (iki kopya: belirsiz).
class NoDeleteState extends DemoState {
  NoDeleteState({required super.link, required super.prefs, required super.store});
  @override
  bool canDelete(String modeId) {
    moduleFault = ModuleFault.unverified;
    return false;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('ayrıştırıcı', () {
    test('eski biçim (dev17): uid yok, sayfa yok, yükleme işareti', () {
      final p = parseModulePage('Y|4:1:1797759870|1:2:5|U2')!;
      expect(p.paged, isFalse);
      expect(p.next, isNull);
      expect(p.uploading, 2);
      expect(p.modules[4]!.time, 1797759870);
      expect(p.modules[4]!.uid, isNull);
      expect(p.modules[1]!.state, ModuleState.crashed);
      expect(p.modules[1]!.stopped, isTrue);
      expect(parseModulePage('Y')!.modules, isEmpty);
    });

    test('dev18 biçimi: zaman ve uid onaltılık, bizim/yabancı, uid\'siz eski kayıt 00000000', () {
      final p = parseModulePage('Y|0:1:6A1B2C3D:42393101:o|7:3:00000010:42393104:o|9:1:00000001:12345678:y|3:1:00000002:00000000:o')!;
      expect(p.paged, isTrue);
      expect(p.modules[0]!.time, 0x6A1B2C3D);
      expect(p.modules[0]!.uid, 0x42393101);
      expect(p.modules[7]!.state, ModuleState.broken);
      expect(p.modules[9]!.ours, isFalse);
      expect(p.modules[3]!.uid, 0);
      expect(parseModulePage('Y|0:1:FFFFFFFF:42393101:o')!.modules[0]!.time, 0x7FFFFFFF, reason: 'zaman 31 bit');
    });

    test("kesilen sayfa: '+' sonraki yuva; yükleme işareti yalnız son sayfada sayılır", () {
      final p = parseModulePage('Y|${e18(0, 1)}|${e18(1, 2)}|+6')!;
      expect(p.next, 6);
      expect(p.modules.keys, [0, 1]);
      expect(parseModulePage('Y|${e18(0, 1)}|U3|+6')!.uploading, isNull, reason: "'+' olan sayfa son sayfa değil");
      expect(parseModulePage('Y|${e18(12, 1)}|U3W')!.uploading, 3);
    });

    test('bozuk girdi: null', () {
      for (final bad in [
        'ERR ?',
        'Y|4:9:1',
        'Y|16:1:5', // yuva 0..15
        'Y|4:1:1|4:1:2', // aynı yuva iki kez
        'Y|4:1:1|${e18(5, 1)}', // iki biçim karışık
        'Y|${e18(0, 1)}|+0',
        'Y|${e18(0, 1)}|+16',
        'Y|${e18(0, 1)}|+x',
        'Y|${e18(0, 1)}|+6|${e18(6, 2)}', // '+'dan sonra alan
        'Y|0:1:0000001:42393101:o', // 7 hane
        'Y|0:1:00000001:4239310G:o',
        'Y|0:1:00000001:42393101:x',
        'Y|0:1:00000001:42393101',
        'Y|1:1:abc',
        'Y|UX',
      ]) {
        expect(parseModulePage(bad), isNull, reason: bad);
      }
    });
  });

  group('sayfalı okuma', () {
    test('16 modül: üç sayfa birleşir, sonraki sayfa "+" yuvasından istenir, U son sayfadan', () async {
      final sent = <List<int>>[];
      final p = (await readModulePages((c) async {
        sent.add(List.of(c));
        return sixteen(c);
      }, paged: true))!;
      expect(p.modules.length, 16);
      expect(p.uploading, 3);
      expect(sent, [
        [0x59, 0x4C],
        [0x59, 0x4C, 6],
        [0x59, 0x4C, 12],
      ]);
    });

    test('sonsuz döngüye karşı: geri giden ya da duran "+", 4 sayfa sınırı, tekrar eden yuva: null', () async {
      var n = 0;
      expect(await readModulePages((c) async => 'Y|+6', paged: true), isNull, reason: 'hep aynı yuvayı gösteren +');
      expect(
        await readModulePages((c) async {
          n++;
          final s = c.length > 2 ? c[2] : 0;
          return 'Y|+${s + 1}';
        }, paged: true),
        isNull,
      );
      expect(n, kModulePagesMax, reason: 'en çok 4 istek');
      expect(await readModulePages((c) async => c.length > 2 ? 'Y|${e18(0, 1)}' : 'Y|${e18(0, 1)}|+3', paged: true), isNull, reason: 'istenen yuvadan önceki girdi');
      expect(await readModulePages((c) async => null, paged: true), isNull, reason: 'cevap yok');
    });

    test('eski çekirdek: tek istek, başlangıç baytı yok; "+" bilinmez', () async {
      final sent = <List<int>>[];
      final p = await readModulePages((c) async {
        sent.add(List.of(c));
        return 'Y|1:1:5';
      }, paged: false);
      expect(p!.modules.keys, [1]);
      expect(sent, [
        [0x59, 0x4C],
      ]);
      expect(await readModulePages((c) async => 'Y|1:1:5|+6', paged: false), isNull);
    });

    test('KernelLink: dev18 sayfalı okur, dev17 tek istek gönderir', () async {
      final l18 = PageLink('0.2.0-dev18')..reply = sixteen;
      expect((await l18.readModules())!.length, 16);
      expect(l18.sent, hasLength(3));
      final l17 = PageLink('0.2.0-dev17')..reply = (c) => 'Y|1:1:5|4:2:7';
      expect((await l17.readModules())!.keys, [1, 4]);
      expect(l17.sent, [
        [0x59, 0x4C],
      ]);
      l18.dispose();
      l17.dispose();
    });
  });

  group('kurulum hedefi ve yükleme', () {
    WatchModule ours(int slot, int uid) => WatchModule(slot, ModuleState.running, 1, uid: uid);
    test('tercih edilen yuva boşsa o, doluysa ilk boş yuva; aynı uid varsa onun yuvası; yer yoksa null', () {
      expect(installSlot({}, 1, 0x42393102), 1);
      expect(installSlot({1: ours(1, 0x42393104)}, 1, 0x42393102), 0);
      expect(installSlot({0: ours(0, 0x42393101), 1: ours(1, 0x42393104)}, 1, 0x42393102), 2);
      expect(installSlot({1: ours(1, 0x42393104), 9: ours(9, 0x42393102)}, 1, 0x42393102), 9, reason: 'güncelleme kendi yuvasına: iki kopya olmaz');
      final foreign = {9: WatchModule(9, ModuleState.running, 1, uid: 0x42393102, ours: false)};
      expect(installSlot(foreign, 1, 0x42393102), 1, reason: 'yabancı kayıt uid tutsa da bizim sayılmaz');
      final full = {for (var s = 0; s < 16; s++) s: ours(s, 0x50000000 + s)};
      expect(installSlot(full, 1, 0x42393102), isNull);
    });

    test('dev18: bilet hedef yuvayla gider, liste baştan, bütün sayfalar yoklanır; dev17: bugünkü gibi', () async {
      final b = ModuleBundle.parse(bundle2(id: 1, time: 1000))!;
      expect(b.api, 2);
      expect(b.uid, 0x42393102);
      Future<(List<List<int>>, String?)> run(String version, {int? slot}) async {
        final l = PageLink(version)
          ..reply = (c) {
            final k = String.fromCharCodes(c.sublist(0, 2));
            if (k == 'YT') return 'OK YT';
            if (k == 'YD') return 'OK YD ${(c[2] << 8 | c[3]) + c.length - 4}';
            if (k == 'YF') return 'OK YF';
            if (k == 'YL') return 'Y|${e18(slot ?? 1, 0x42393102, time: 1000)}';
            return null;
          };
        final r = await uploadModule(b, l.command, poll: Duration.zero, slot: version.endsWith('18') ? slot : null);
        final sent = [...l.sent];
        l.dispose();
        return (sent, r);
      }

      final (s18, r18) = await run('0.2.0-dev18', slot: 7);
      expect(r18, isNull);
      expect(s18.first.length, 2 + 112 + 1);
      expect(s18.first.last, 7, reason: 'hedef yuva biletin ardında');
      expect(s18.last, [0x59, 0x4C], reason: 'yoklama bütün sayfaları baştan okur (Görev 4.6)');
      final (s17, r17) = await run('0.2.0-dev17');
      expect(r17, isNull);
      expect(s17.first.length, 2 + 112, reason: 'eski çekirdeğe hedef baytı gitmez');
      expect(s17.last, [0x59, 0x4C]);
    });

    test('KernelLink.installModule hedefi yalnız dev18 ve API 2 modülde gönderir', () async {
      final b = ModuleBundle.parse(bundle2())!;
      for (final (v, want) in [('0.2.0-dev18', 115), ('0.2.0-dev17', 114)]) {
        final l = PageLink(v)..reply = (c) => 'ERR Y STORE';
        expect(await l.installModule(b, slot: 5), 'ERR Y STORE');
        expect(l.sent.single.length, want, reason: v);
        l.dispose();
      }
    });

    test('uygulamadaki modüllerin uid\'i build.py MODULES ile aynı', () {
      for (final e in kModuleAsset.entries) {
        final b = ModuleBundle.parse(File('assets/modules/${e.value}.romod').readAsBytesSync())!;
        expect(b.id, kModulePref[e.key], reason: e.key);
        if (b.uid != null) expect(b.uid, kModuleUid[e.key], reason: e.key);
      }
    });
  });

  group('yuva eşlemesi (AppState, dev18)', () {
    WatchModule at(int slot, String id, {ModuleState st = ModuleState.running, int time = 0x7FFFFFFF}) =>
        WatchModule(slot, st, time, uid: kModuleUid[id]);

    test('modül tercih dışı yuvada: menü öğesi 0x10 + gerçek yuva, J gerçek yuvaya, yabancı öğe eşlenmez', () async {
      final (app, link, tmp) = await realApp('0.2.0-dev18');
      link.modules = {
        1: at(1, 'HA'), // HA tercih ettiği 3'te değil
        3: WatchModule(3, ModuleState.running, 1, uid: 0x51000001, ours: false),
      };
      link.settings = kset([kItemClock, kItemAlarm, kItemCountdown, kItemSleep, 0x11], [0x13]);
      await app.readInstalled();
      await app.readSettings();
      expect(app.slotOf('HA'), 1);
      expect(app.watch.itemOf('HA'), 0x11);
      expect(app.watch.status('HA'), ModeStatus.main);
      expect(app.watch.byId('2F'), isNull, reason: '0x11 2F\'nin tercih yuvası ama orada HA var');
      // Görev 4.7: yabancı öğe atılmaz (atılırsa sonraki menü yazımı onu saatin menüsünden siler), yabancı mod olarak kalır
      expect(app.watch.inMenu(Where.second).map((m) => m.id), [foreignId(0x51000001)], reason: 'yuva 3 yabancı: HA sanılmaz');
      await app.prefs.setString('haKey', '00112233445566778899aabbccddeeff');
      expect(await app.installMode('HA'), isTrue);
      expect(link.installed, isEmpty, reason: 'HA saatte: yeniden yüklenmez, iki kopya olmaz');
      expect(link.toModule.last.$1, 1, reason: 'anahtar HA\'nın gerçek yuvasına');
      expect(link.toModule.last.$2.first, 0x4B);
      // yerleşim yazımı gerçek yuvayla
      expect(await app.changeWatch(() => app.watch.place(app.watch.byId('HA')!, Where.second)), isTrue);
      expect(link.written.last.second, [0x13, 0x11], reason: 'yabancı öğe yerinde kalır, HA sonuna');
      link.dispose();
      tmp.deleteSync(recursive: true);
    });

    test('kurulum: tercih edilen yuva doluysa ilk boş yuva; dilim oraya gider; olay o yuvadan 2F sayılır', () async {
      final (app, link, tmp) = await realApp('0.2.0-dev18');
      link.modules = {0: at(0, 'PL'), 1: at(1, 'HA')};
      link.settings = kset([kItemClock, kItemAlarm, kItemCountdown, kItemSleep], []);
      await app.readInstalled();
      await app.readSettings();
      expect(await app.installMode('2F'), isTrue);
      expect(link.installSlots, [2]);
      expect(app.slotOf('2F'), 2);
      expect(link.sentTo(2).where((d) => d.first == 0x5A), hasLength(1), reason: "'Z' 2F'nin yuvasına");
      expect(link.sentTo(1).where((d) => d.first == 0x5A), isEmpty, reason: 'tercih yuvasındaki HA\'ya gitmez');
      expect(app.watch.status('2F'), ModeStatus.off);
      link.fire('J|02|${[0x4E, 1, ...'GH    '.codeUnits].map((v) => v.toRadixString(16).padLeft(2, '0')).join()}');
      await Future<void>.delayed(Duration.zero);
      expect(app.watch.totp.map((a) => a.label), ['GH']);
      link.fire('J|01|${[0x4E, 1, ...'XX    '.codeUnits].map((v) => v.toRadixString(16).padLeft(2, '0')).join()}');
      await Future<void>.delayed(Duration.zero);
      expect(app.watch.totp.map((a) => a.label), ['GH'], reason: 'yuva 1 HA: onun olayı 2F listesi sayılmaz');
      link.dispose();
      tmp.deleteSync(recursive: true);
    });

    test('gizli veri yanlış yuvaya gitmez: iki kopya ya da uid\'siz kayıt belirsiz sayılır', () async {
      final (app, link, tmp) = await realApp('0.2.0-dev18');
      link.modules = {1: at(1, '2F'), 6: at(6, '2F'), 3: WatchModule(3, ModuleState.running, 0x7FFFFFFF, uid: 0)};
      link.settings = kset([kItemClock, kItemAlarm, kItemCountdown, kItemSleep], []);
      await app.readInstalled();
      await app.readSettings();
      expect(app.slotOf('2F', secret: true), isNull);
      expect(app.slotOf('2F'), 1, reason: 'gizli olmayan iş ilk kopyaya');
      expect(app.slotOf('HA', secret: true), isNull, reason: 'uid\'siz eski kayıt doğrulanamaz');
      expect(app.slotOf('HA'), 3);
      app.totpWait = Duration.zero;
      final ok = await app.addTotp('GH', 'GitHub', Uint8List.fromList(List.filled(10, 7)));
      expect(ok, isFalse);
      expect(link.toModule.where((m) => m.$2.first == 0x5A), isNotEmpty, reason: 'yazma buraya kadar geldi (dilim gizli değil)');
      expect(link.toModule.where((m) => m.$2.first == 0x53), isEmpty, reason: "'S' (anahtar) hiçbir yuvaya gitmedi");
      await app.prefs.setString('haKey', '00112233445566778899aabbccddeeff');
      expect(link.toModule.where((m) => m.$2.first == 0x4B), isEmpty);
      // Saate yükle uid'siz kaydı önce yerinde yeniden kurar (uid kazanır); anahtar ancak ondan sonra, o yuvaya gider
      expect(await app.installMode('HA'), isTrue);
      expect(link.installSlots, [3]);
      expect(link.toModule.where((m) => m.$2.first == 0x4B).map((m) => m.$1), [3]);
      link.dispose();
      tmp.deleteSync(recursive: true);
    });

    test('dev17: yuva tercih edilen yuvadır, hedef gönderilmez', () async {
      final (app, link, tmp) = await realApp('0.2.0-dev17');
      link.settings = kset([kItemClock, kItemAlarm, kItemCountdown, kItemSleep], []);
      await app.readSettings();
      expect(await app.installMode('8'), isTrue);
      expect(link.installSlots, [null]);
      expect(app.slotOf('8'), AppState.kBall);
      expect(app.watch.itemOf('8'), 0x14);
      link.dispose();
      tmp.deleteSync(recursive: true);
    });

    test('ERR Y UID: liste yeniden okunur, neden saklanır; ERR Y STORE; boş yuva yok', () async {
      final (app, link, tmp) = await realApp('0.2.0-dev18');
      link.settings = kset([kItemClock, kItemAlarm, kItemCountdown, kItemSleep], []);
      await app.readSettings();
      link.installFails = 'ERR Y UID 6';
      link.modules = {6: at(6, '8', time: 1)}; // başka bir uygulama 8'i yuva 6'ya kurmuş (eski sürüm)
      expect(await app.installMode('8'), isFalse);
      expect(app.moduleFault, ModuleFault.uid);
      expect(app.slotOf('8'), 6, reason: 'liste okundu: yeniden deneme yuva 6\'yı günceller');
      link.modules = {};
      link.installFails = 'ERR Y STORE';
      expect(await app.installMode('8'), isFalse);
      expect(app.moduleFault, ModuleFault.store);
      link.installFails = null;
      link.modules = {for (var s = 0; s < 16; s++) s: WatchModule(s, ModuleState.running, 1, uid: 0x51000000 + s, ours: false)};
      expect(await app.installMode('8'), isFalse);
      expect(app.moduleFault, ModuleFault.noSlot);
      expect(link.installed, isEmpty);
      await app.readInstalled();
      expect(app.watch.status('8'), ModeStatus.notInstalled, reason: '16 yuva yabancı: 8 saatte değil');
      link.dispose();
      tmp.deleteSync(recursive: true);
    });

    test('durmuş modül (çöktü ya da bozuk) "durdu": menüdeyse yeri durur ve yere sayılır', () async {
      final (app, link, tmp) = await realApp('0.2.0-dev18');
      link.modules = {0: at(0, 'PL', st: ModuleState.broken), 4: at(4, '8', st: ModuleState.crashed)};
      link.settings = kset([kItemClock, kItemAlarm, kItemCountdown, kItemSleep, 0x10], []);
      await app.readInstalled();
      await app.readSettings();
      expect(app.watch.status('PL'), ModeStatus.stopped);
      expect(app.watch.byId('PL')!.where, Where.main);
      expect(app.watch.free(Where.main), 0, reason: 'durmuş modül yer tutar');
      expect(app.watch.status('8'), ModeStatus.stopped);
      expect(app.watch.inMenu(Where.second), isEmpty);
      // yeniden başlatma: bozuk yeniden yüklenir (aynı yuvaya), çökmüş açılır
      expect(await app.installMode('PL'), isTrue);
      expect(link.installSlots, [0]);
      expect(await app.installMode('8'), isTrue);
      expect(link.enabled, [4]);
      expect(app.watch.stopped, isEmpty);
      link.dispose();
      tmp.deleteSync(recursive: true);
    });
  });

  group('kapalı ST (dev18)', () {
    test("başlatma 'ERR X' ile reddedilirse neden kapalı ST'dir; ST menüdeyken ya da dev17'de genel hata", () async {
      final (app, link, tmp) = await realApp('0.2.0-dev18');
      link.settings = kset([kItemClock, kItemAlarm, kItemSleep], []);
      await app.readSettings();
      expect(app.watch.byId('st')!.where, Where.off);
      link.replies[0x58] = 'ERR X';
      expect(await app.readRun(KernelCommands.stopwatch(1)), isFalse);
      expect(app.runStOff, isTrue);
      link.replies[0x58] = 'X|0|0|0|0|0';
      expect(await app.readRun(KernelCommands.stopwatch(1)), isTrue);
      expect(app.runStOff, isFalse);
      app.watch.place(app.watch.byId('st')!, Where.main);
      link.replies[0x58] = 'ERR X';
      expect(await app.readRun(KernelCommands.countdown(1)), isFalse);
      expect(app.runStOff, isFalse, reason: 'ST menüde: anlık ret (süre yazılıyor), kapalı ST değil');
      link.dispose();
      tmp.deleteSync(recursive: true);
      final (old, l17, t17) = await realApp('0.2.0-dev17');
      l17.settings = kset([kItemClock, kItemAlarm, kItemSleep], []);
      await old.readSettings();
      l17.replies[0x58] = 'ERR X';
      expect(await old.readRun(KernelCommands.stopwatch(1)), isFalse);
      expect(old.runStOff, isFalse, reason: 'dev17 kapalı ST\'yi durdurmaz');
      l17.dispose();
      t17.deleteSync(recursive: true);
    });
  });

  group('düzeltme turu (inceleme Ö1-Ö3, K1-K5)', () {
    test('K1: çekirdeğin gerçek sayfaları (küçük harf) okunur ve birleşir', () async {
      final sent = <List<int>>[];
      final p = (await readModulePages((c) async {
        sent.add(List.of(c));
        return kernelPages[c.length > 2 ? c[2] : 0];
      }, paged: true))!;
      expect(p.modules.length, 16);
      expect(p.uploading, 15);
      expect(p.modules[0]!.uid, 0, reason: 'uid\'siz eski kayıt');
      expect(p.modules[4]!.state, ModuleState.crashed);
      expect(p.modules[9]!.state, ModuleState.broken);
      expect(p.modules[10]!.time, 0x6950000a);
      expect(p.modules[12]!.ours, isFalse);
      expect(sent.map((c) => c.length > 2 ? c[2] : 0), [0, 6, 12]);
    });

    test('K5: U yuvası 0..15; sayfalar arasında biçim karışmaz', () async {
      expect(parseModulePage('Y|U16'), isNull);
      expect(parseModulePage('Y|U15W')!.uploading, 15);
      expect(await readModulePages((c) async => c.length > 2 ? 'Y|6:1:5' : 'Y|${e18(0, 1)}|+6', paged: true), isNull);
    });

    test('Ö1: uid\'siz eski kayıt + daha yeni paket: yerinde güncellenir (ikinci kopya yok), sonra uid\'li', () async {
      final (app, link, tmp) = await kernelApp();
      link.modules = {3: const WatchModule(3, ModuleState.running, 1, uid: 0)}; // eski HA, uid'siz, eski sürüm
      link.settings = kset([kItemClock, kItemAlarm, kItemCountdown, kItemSleep, 0x13], []);
      await app.readSettings();
      await app.readInstalled();
      expect(app.watch.status('HA'), ModeStatus.main);
      expect(app.slotOf('HA', secret: true), isNull, reason: 'kurulumdan önce gizli veri gitmez');
      expect(await app.changeWatch(() => app.watch.alarm = false), isTrue);
      expect(link.installSlots, [3], reason: 'tercih yuvasındaki eski kayıt yerinde güncellendi');
      expect(link.modules.keys, [3]);
      expect(app.slotOf('HA', secret: true), 3, reason: 'kayıt uid kazandı');
      expect(link.written.last.main.last, 0x13);
      link.dispose();
      tmp.deleteSync(recursive: true);
    });

    test('Ö1: uid\'siz kayıt sürümü güncel olsa da Saate yükle onu yerinde yeniden kurar; anahtar sonra gider', () async {
      final (app, link, tmp) = await kernelApp();
      link.modules = {3: const WatchModule(3, ModuleState.running, 0x7FFFFFFF, uid: 0)};
      await app.prefs.setString('haKey', '00112233445566778899aabbccddeeff');
      expect(await app.installMode('HA'), isTrue);
      expect(link.installSlots, [3]);
      expect(link.sentTo(3).last.first, 0x4B, reason: 'anahtar doğrulanmış yuvaya');
      expect(app.haReady, isTrue);
      link.dispose();
      tmp.deleteSync(recursive: true);
    });

    test('Ö2: anahtar gönderilemiyorsa ayar yazmaları engellenmez; HA sayfası ve Saate yükle nedeni söyler', () async {
      final (app, link, tmp) = await kernelApp();
      // uid'siz HA, yerinde kurulum da olmuyor (depo): kimlik doğrulanamaz
      link.modules = {3: const WatchModule(3, ModuleState.running, 0x7FFFFFFF, uid: 0)};
      link.settings = kset([kItemClock, kItemAlarm, kItemCountdown, kItemSleep, 0x13], []);
      await app.readSettings();
      await app.prefs.setString('haKey', '00112233445566778899aabbccddeeff');
      link.installFails = 'ERR Y STORE';
      expect(await app.installMode('HA'), isFalse);
      expect(app.moduleFault, ModuleFault.store);
      await app.prefs.setBool('haKeyPending', true);
      final again = AppState(link: link, prefs: app.prefs, store: FirmwareStore(tmp))..watchVersion = '0.2.0-dev18';
      await again.readSettings();
      await again.readInstalled();
      expect(again.haKeyUnverified, isTrue);
      for (var i = 0; i < 3; i++) {
        expect(await again.changeWatch(() => again.watch.alarm = i.isEven), isTrue, reason: 'yazma $i düşmedi');
      }
      expect(link.installSlots.where((s) => s == 3).length, lessThanOrEqualTo(1), reason: 'uid kazandırma oturumda bir kez denenir');
      expect(link.toModule.where((m) => m.$2.first == 0x4B), isEmpty, reason: 'anahtar doğrulanmamış yuvaya gitmedi');
      // iki uid'li kopya: Saate yükle yükleme yapmaz, anahtarı göndermez, nedeni "doğrulanamadı"
      link.installFails = null;
      link.modules = {3: WatchModule(3, ModuleState.running, 0x7FFFFFFF, uid: kModuleUid['HA']), 7: WatchModule(7, ModuleState.running, 0x7FFFFFFF, uid: kModuleUid['HA'])};
      expect(await again.installMode('HA'), isFalse);
      expect(again.moduleFault, ModuleFault.unverified);
      expect(link.toModule.where((m) => m.$2.first == 0x4B), isEmpty);
      link.dispose();
      tmp.deleteSync(recursive: true);
    });

    test('Ö3: uid\'siz kayıt silinir; iki kopyada silme false, hiçbir şey gitmez, mod listede kalır', () async {
      final (app, link, tmp) = await kernelApp();
      link.modules = {1: const WatchModule(1, ModuleState.running, 5, uid: 0)};
      await app.readInstalled();
      expect(app.canDelete('2F'), isTrue);
      expect(await app.deleteModule('2F'), isTrue);
      expect(link.deleted, [1]);
      link.modules = {1: WatchModule(1, ModuleState.running, 5, uid: kModuleUid['2F']), 6: WatchModule(6, ModuleState.running, 5, uid: kModuleUid['2F'])};
      await app.readInstalled();
      expect(app.canDelete('2F'), isFalse);
      expect(app.moduleFault, ModuleFault.unverified);
      app.watch.remove(app.watch.byId('2F')!);
      expect(await app.deleteModule('2F'), isFalse);
      expect(link.deleted, [1], reason: 'belirsiz yuvaya silme gitmedi');
      expect(app.watch.status('2F'), ModeStatus.off, reason: 'liste yeniden okundu: mod saatte, görünür');
      link.dispose();
      tmp.deleteSync(recursive: true);
    });

    test('K4: menüde durup saatte olmayan modül (boş tercih yuvası) yazmadan önce kurulur; dolu yuva yabancıdır', () async {
      final (app, link, tmp) = await kernelApp();
      link.modules = {2: const WatchModule(2, ModuleState.running, 1, uid: 0x51000002, ours: false)};
      link.settings = kset([kItemClock, kItemAlarm, kItemCountdown, kItemSleep], [0x14, 0x12]);
      await app.readInstalled();
      await app.readSettings();
      expect(app.watch.byId('8')!.where, Where.second, reason: 'yuva 4 boş: 0x14 8\'dir');
      expect(app.watch.byId('Ht'), isNull, reason: 'yuva 2 yabancı: Ht sanılmaz');
      expect(await app.writeSettings(), isTrue);
      expect(link.installSlots, [4]);
      link.dispose();
      tmp.deleteSync(recursive: true);
    });

    test('K2/K4: dev17 saate geçilince önceki saatin yuva haritası kalmaz', () async {
      final (app, link, tmp) = await kernelApp();
      link.modules = {1: WatchModule(1, ModuleState.running, 0x7FFFFFFF, uid: kModuleUid['HA'])};
      await app.readInstalled();
      expect(app.slotOf('HA'), 1);
      link.modules = {3: const WatchModule(3, ModuleState.running, 0x7FFFFFFF)};
      link.status = WatchStatus(
        version: '0.2.0-dev17',
        batteryMv: 2980,
        batteryPct: 100,
        secondMenu: false,
        face: 0,
        lost: false,
        crashes: 0,
        clockSource: 'E',
        buildTime: 1765000000,
      );
      link.state = KernelState.idle;
      link.notifyListeners();
      link.state = KernelState.ready;
      link.notifyListeners();
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(app.watch.slotsExact, isFalse);
      expect(app.slotOf('HA'), 3, reason: 'dev17: tercih yuvası');
      link.dispose();
      tmp.deleteSync(recursive: true);
    });
  });

  group('ekran', () {
    testWidgets('durmuş modül menüde silik, "durdu" der ve yer tutar; dokununca Durdu sayfası', (t) async {
      final (app, _, tmp) = await boot(
        t,
        setup: (s) {
          s.watch.add('PL', Where.main);
          s.watch.stopped.add('PL');
        },
      );
      expect(app.watch.free(Where.main), 0);
      expect(find.text(tr.menuFill(tr.menuMain, 5, 5)), findsOneWidget, reason: '5 yerin hepsi dolu: durmuş PL de sayılır');
      expect(find.text(tr.menuAddHint), findsNothing);
      expect(find.text(tr.valueStopped), findsOneWidget);
      final chip = t.widget<Inv>(find.widgetWithText(Inv, 'PL'));
      expect(chip.dim, isTrue);
      await tap(t, tr.modeFind);
      expect(page(t), 'modyer');
      expect(shows(tr.modStoppedTitle), isTrue);
      expect(shows(tr.modStoppedMenuBody), isTrue);
      expect(shows(tr.actionRestart), isTrue);
      await end(t, tmp);
    });

    testWidgets('Modlar: durmuş modül "durdu", kapalı değil', (t) async {
      final (_, _, tmp) = await boot(
        t,
        start: 'modlar',
        setup: (s) {
          s.watch.add('8', Where.off);
          s.watch.stopped.add('8');
        },
      );
      expect(find.text(tr.valueStopped), findsOneWidget);
      await end(t, tmp);
    });

    testWidgets('ERR Y UID / ERR Y STORE / boş yuva yok: Olmadı sayfası tek cümleyle nedenini söyler', (t) async {
      for (final (f, text) in [(ModuleFault.uid, tr.modFaultUid), (ModuleFault.store, tr.modFaultStore), (ModuleFault.noSlot, tr.modFaultNoSlot)]) {
        final (app, tmp) = await bootFault(t, f);
        await tap(t, tr.menuMain); // modun sayfasında Yer: Ana menü (yükle + yerleştir)
        await settle(t);
        expect(page(t), 'wrfail');
        expect(shows(text), isTrue, reason: '$f');
        expect(shows(tr.writeFailBody), isFalse);
        // yeniden dene modun sayfasına döner: akış bozulmaz
        app.fault = null;
        await tap(t, tr.actionRetry);
        expect(page(t), 'modyer');
        await end(t, tmp);
      }
    });

    testWidgets('Ö3: belirsiz silmede Olmadı sayfası nedeni söyler, başarı gösterilmez', (t) async {
      t.view.physicalSize = const Size(390 * 3, 844 * 3);
      t.view.devicePixelRatio = 3;
      addTearDown(t.view.reset);
      SharedPreferences.setMockInitialValues({'locale': 'tr'});
      final prefs = await SharedPreferences.getInstance();
      final tmp = Directory.systemTemp.createTempSync('reollee');
      final app = NoDeleteState(link: DemoLink(), prefs: prefs, store: FirmwareStore(tmp));
      app.watch.add('2F', Where.off);
      await t.runAsync(app.refreshWatch);
      await t.pumpWidget(Ble91App(app: app, start: 'modsil', debugInit: (s) => s.curMode = '2F'));
      await t.pump(const Duration(milliseconds: 300));
      await tap(t, tr.actionRemoveFromWatch);
      await settle(t);
      expect(page(t), 'wrfail');
      expect(shows(tr.modFaultUnverified), isTrue);
      expect(app.watch.byId('2F'), isNotNull, reason: 'mod telefonda da kaldı');
      await end(t, tmp);
    });

    testWidgets('Kapalı AL ve ST metni çekirdeğe göre: dev18 susar, dev17 çalmaya devam eder', (t) async {
      void offAlSt(DemoState s) {
        s.watch.place(s.watch.byId('al')!, Where.off);
        s.watch.place(s.watch.byId('st')!, Where.off);
      }

      var (app, _, tmp) = await boot(t, start: 'modyer', setup: offAlSt, init: (s) => s.curMode = 'al');
      expect(shows(tr.modOffAlarmBody), isTrue);
      await end(t, tmp);
      (app, _, tmp) = await boot(t, start: 'modyer', setup: offAlSt, init: (s) => s.curMode = 'st');
      expect(shows(tr.modOffCountdownBody), isTrue);
      await end(t, tmp);
      (app, _, tmp) = await boot(t, start: 'modyer', dev17: true, setup: offAlSt, init: (s) => s.curMode = 'al');
      expect(shows(tr.modOffAlarmOldBody), isTrue);
      expect(shows(tr.modOffAlarmBody), isFalse);
      await end(t, tmp);
      (app, _, tmp) = await boot(t, start: 'modyer', dev17: true, setup: offAlSt, init: (s) => s.curMode = 'st');
      expect(shows(tr.modOffCountdownOldBody), isTrue);
      await end(t, tmp);
    });

    testWidgets('Kapalı PL: geride kaldı uyarısının çalışmadığı yazar', (t) async {
      final (_, _, tmp) = await boot(t, start: 'modyer', setup: (s) => s.watch.add('PL', Where.off), init: (s) => s.curMode = 'PL');
      expect(shows(tr.modOffFindBody), isTrue);
      await end(t, tmp);
    });
  });

  group('installSlotOpen (açık modül yuvası)', () {
    const uid = 0x1234abcd;
    late OpenModule m; // etiket: yazar anahtarından, tercih yuvası 6
    late Uint8List tag;

    setUpAll(() async {
      m = (await checkOpenModule(fakeOpenFile(slot: 6, uid: uid))).module!;
      tag = m.tag;
    });

    WatchModule mod(int id, {int u = 1, bool ours = true}) => WatchModule(id, ModuleState.running, 10, uid: u, ours: ours);
    ModuleInfo foreign(int slot, Uint8List t) => ModuleInfo(slot, 'AB12', t, 48, 0, false);

    test('aynı uid, aynı etiket: o yuva, güncelleme', () {
      final r = installSlotOpen({9: mod(9, u: uid, ours: false)}, m, lowSlots: true, info: {9: foreign(9, tag)});
      expect(r, isA<OpenSlotAt>().having((a) => a.slot, 'slot', 9).having((a) => a.update, 'update', true));
    });

    test('aynı uid, başka etiket: başka yazar', () {
      final other = Uint8List.fromList(List.filled(8, 0xee));
      final r = installSlotOpen({9: mod(9, u: uid, ours: false)}, m, lowSlots: true, info: {9: foreign(9, other)});
      expect(r, isA<OpenSlotOtherAuthor>().having((a) => a.slot, 'slot', 9));
    });

    test('aynı uid, etiket bilinmiyor (dev19): o yuvaya dener', () {
      final r = installSlotOpen({8: mod(8, u: uid, ours: false)}, m, lowSlots: false);
      expect(r, isA<OpenSlotAt>().having((a) => a.slot, 'slot', 8).having((a) => a.update, 'update', true));
    });

    test('aynı uid bizim yuvada: liste bozuk sayılır, kurulmaz', () {
      expect(installSlotOpen({5: mod(5, u: uid)}, m, lowSlots: true), isA<OpenSlotOtherAuthor>());
    });

    test('tercih boş: o', () {
      final r = installSlotOpen({7: mod(7)}, m, lowSlots: false);
      expect(r, isA<OpenSlotAt>().having((a) => a.slot, 'slot', 6).having((a) => a.update, 'update', false));
    });

    test('tercih dolu: izinli ilk boş yuva', () {
      final have = {for (var i = 5; i < 8; i++) i: mod(i)};
      expect((installSlotOpen(have, m, lowSlots: false) as OpenSlotAt).slot, 8);
      expect((installSlotOpen({6: mod(6)}, m, lowSlots: true) as OpenSlotAt).slot, 0);
    });

    test('dev19: 0–4 atlanır; dev20: 0–4 kullanılır', () async {
      final low = (await checkOpenModule(fakeOpenFile(slot: 2, uid: uid))).module!;
      expect((installSlotOpen({}, low, lowSlots: false) as OpenSlotAt).slot, 5); // tercih 2 izinsiz
      expect((installSlotOpen({}, low, lowSlots: true) as OpenSlotAt).slot, 2);
      final have = {for (var i = 5; i < 16; i++) i: mod(i)};
      expect(installSlotOpen(have, low, lowSlots: false), isA<OpenSlotFull>());
      expect((installSlotOpen(have, low, lowSlots: true) as OpenSlotAt).slot, 2);
    });

    test('16 yuva dolu: Full', () {
      final have = {for (var i = 0; i < 16; i++) i: mod(i)};
      expect(installSlotOpen(have, m, lowSlots: true), isA<OpenSlotFull>());
    });
  });
}
