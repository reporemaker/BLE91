// Yabancı mod uygulamanın modelinde (Görev 4.7). Bilinen hata: uygulama yabancı modu tanımıyordu; menüdeki yabancı öğe
// ('G'de 0x10 + yuva) okunurken atılıyor, uygulamanın sonraki menü yazımı onu saatin menüsünden siliyordu. Burada kimlik
// 'y:' + uid; modun yuvası 'Y' 'L'den, adı ve yazar etiketi dev20'de 'Y' 'I'den.
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' show sha256;
import 'package:flutter_test/flutter_test.dart';
import 'package:ble91/app/app_state.dart';
import 'package:ble91/app/author_book.dart';
import 'package:ble91/app/demo.dart';
import 'package:ble91/app/model.dart';
import 'package:ble91/kernel/firmware_store.dart';
import 'package:ble91/kernel/kernel_link.dart';
import 'package:ble91/kernel/module_import.dart';
import 'package:ble91/kernel/module_manifest.dart';
import 'package:ble91/kernel/protocol.dart';
import 'package:ble91/l10n/app_localizations_en.dart';
import 'package:ble91/l10n/app_localizations_tr.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'mod_flow_test.dart' show OpenLink, openApp, kset;
import 'support/fake_watch.dart' show fakeOpenFile;
import 'support/open_file.dart' show signedOpenFile, vectorOpenFile;

final tr = AppLocalizationsTr();
const builtins = [kItemClock, kItemAlarm, kItemCountdown, kItemSleep];
const uid = 0x44454E31;
final id = foreignId(uid);

Future<void> done(OpenLink link, Directory tmp) async {
  link.dispose();
  tmp.deleteSync(recursive: true);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('kimlik: y: + uid (8 küçük onaltılık)', () {
    expect(id, 'y:44454e31');
    expect(foreignId(0x1), 'y:00000001');
    expect(isForeign(id), isTrue);
    for (final o in ['PL', '2F', 'saat', 'wa', 'y', '']) {
      expect(isForeign(o), isFalse, reason: o);
    }
  });

  group('menü (bilinen hatanın kapanışı)', () {
    test("'G' menüsünde 0x19 (yuva 9 yabancı): mod ikinci menüde; menü yazımı onu silmez", () async {
      final (app, link, tmp) = await openApp('0.2.0-dev19');
      link.putForeign(9, uid);
      link.settings = kset(builtins, [0x19]);
      await app.readInstalled();
      await app.readSettings();
      expect(app.watch.inMenu(Where.second).map((m) => m.id), [id]);
      final m = app.watch.byId(id)!;
      expect(m.chip(app.watch), '?', reason: 'dev19: ad saatten bilinmez');
      expect(m.name(tr), '*Mod 9', reason: 'ad bilinmezse yuvasıyla (onaylı taslak)');
      expect(m.added, isTrue);
      expect(app.watch.toKernel().second, [0x19]);
      expect(await app.changeWatch(() => app.watch.alarm = false), isTrue);
      expect(link.written.last.second, [0x19], reason: 'eskiden bu yazma öğeyi saatin menüsünden siliyordu');
      expect(link.yCommands, isNot(contains('YI')), reason: 'dev19 Y I bilmez');
      expect(link.deleted, isEmpty);
      await done(link, tmp);
    });

    test('bağlanınca (gerçek sıra: liste, sonra G): yabancı öğe menüde kalır, sonraki yazma onu korur', () async {
      final (app, link, tmp) = await openApp('0.2.0-dev19');
      link.putOurs(0, 'PL');
      link.putForeign(9, uid);
      link.settings = kset([...builtins, 0x19], [0x10]);
      link.state = KernelState.idle;
      link.notifyListeners();
      link.state = KernelState.ready;
      link.notifyListeners();
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(app.watch.inMenu(Where.main).map((m) => m.id), ['saat', 'al', 'st', '00', id]);
      expect(app.watch.free(Where.main), 0, reason: 'yabancı mod yer tutar');
      expect(await app.changeWatch(() => app.watch.place(app.watch.byId('st')!, Where.off)), isTrue);
      expect(link.written.last.main, [kItemClock, kItemAlarm, kItemSleep, 0x19]);
      expect(link.written.last.second, [0x10]);
      await done(link, tmp);
    });

    test('dev20: ad Y I ile okunur (her yeni ya da değişen yabancı yuva için bir kez)', () async {
      final (app, link, tmp) = await openApp('0.2.0-dev20');
      link.putForeign(9, uid, name: 'dE');
      link.settings = kset(builtins, [0x19]);
      await app.readInstalled();
      await app.readSettings();
      final m = app.watch.byId(id)!;
      expect(m.chip(app.watch), 'dE');
      expect(m.name(tr), '*dE');
      expect(m.spoken!(tr), 'Dosyadan eklenen mod: dE');
      expect(app.watch.foreign[id]!.tag, [1, 2, 3, 4, 5, 6, 7, 8]);
      await app.readInstalled();
      expect(link.yCommands.where((c) => c == 'YI'), hasLength(1), reason: 'değişmeyen yuva yeniden sorulmaz');
      link.putForeign(9, uid, time: 6000, name: 'dF'); // aynı mod, yeni sürüm (başka cihazdan)
      await app.readInstalled();
      expect(link.yCommands.where((c) => c == 'YI'), hasLength(2));
      expect(app.watch.byId(id)!.chip(app.watch), 'dF');
      await done(link, tmp);
    });

    test('Faz 10: saatteki yabancı modun yazarı hafızaya girer (etiket, Y I)', () async {
      final (app, link, tmp) = await openApp('0.2.0-dev20');
      final pk = Uint8List.fromList(List.generate(32, (i) => i + 40));
      final tag = sha256.convert(pk).bytes.sublist(0, 8);
      link.putForeign(9, uid, tag: tag);
      link.settings = kset(builtins, [0x19]);
      await app.readInstalled();
      expect(app.authors.status(pk, uid), AuthorStatus.known);
      expect(app.authors.status(pk, uid + 1), AuthorStatus.known, reason: 'aynı yazarın başka modu');
      expect(app.authors.keyForTag(Uint8List.fromList(tag)), isNull);
      await done(link, tmp);
    });

    test('yabancının yuvası değişirse (silinip başka yuvaya kuruldu) öğe yeni yuvaya göre', () async {
      final (app, link, tmp) = await openApp('0.2.0-dev19');
      link.putForeign(9, uid);
      link.settings = kset(builtins, [0x19]);
      await app.readInstalled();
      await app.readSettings();
      link.fw.slots.remove(9);
      link.putForeign(11, uid, time: 6000);
      link.settings = kset(builtins, [0x1B]);
      await app.readInstalled();
      await app.readSettings();
      expect(app.watch.byId(id)!.where, Where.second);
      expect(app.watch.itemOf(id), 0x1B);
      expect(app.watch.idOfItem(0x19), isNull);
      expect(await app.changeWatch(() => app.watch.alarm = false), isTrue);
      expect(link.written.last.second, [0x1B]);
      await done(link, tmp);
    });

    test('menüde olmayan yabancı mod Kapalı, Modlar listesinde katalogdan sonra (paket, sonra dosya grubu; ada, sonra uid sırasıyla); saatten silinince düşer', () async {
      final (app, link, tmp) = await openApp('0.2.0-dev19');
      link.putForeign(12, 0x51000012);
      link.putForeign(9, uid, state: 2);
      await app.readInstalled();
      await app.readSettings();
      final other = foreignId(0x51000012);
      expect(app.watch.status(other), ModeStatus.off);
      expect(app.watch.status(id), ModeStatus.stopped, reason: 'çökmüş yabancı mod durdu görünür');
      expect(app.watch.allIds, ['saat', 'al', 'st', '00', 'wa', ...kCatalog, id, other]);
      expect(app.watch.catalog, kCatalog, reason: 'yabancı mod kataloğa girmez');
      link.fw.slots.remove(12);
      await app.readInstalled();
      expect(app.watch.byId(other), isNull);
      expect(app.watch.allIds, ['saat', 'al', 'st', '00', 'wa', ...kCatalog, id]);
      expect(app.watch.catalog, kCatalog, reason: 'silinen yabancı mod katalogda geri gelmez');
      await done(link, tmp);
    });

    test('liste bağlanırken okunamadıysa: menü yazmadan önce okunur, yabancı öğe korunur; okunamazsa yazılmaz', () async {
      final (app, link, tmp) = await openApp('0.2.0-dev19');
      link.putForeign(9, uid);
      link.settings = kset(builtins, [0x19]);
      await app.readSettings(); // liste henüz bilinmiyor
      expect(app.watch.inMenu(Where.second), isEmpty, reason: 'uygulama öğeyi henüz tanımıyor');
      link.fw.silent.add(0x4C);
      expect(await app.changeWatch(() => app.watch.alarm = false), isFalse, reason: 'tanınmayan öğeyi silecek yazma yapılmaz');
      expect(link.written, isEmpty);
      expect(app.watch.alarm, isTrue, reason: 'kopya geri alındı');
      link.fw.silent.clear();
      expect(await app.changeWatch(() => app.watch.alarm = false), isTrue);
      expect(link.written.last.second, [0x19]);
      expect(app.watch.byId(id)!.where, Where.second);
      await done(link, tmp);
    });

    Future<void> reconnect(OpenLink link) async {
      link.state = KernelState.idle;
      link.notifyListeners();
      link.state = KernelState.ready;
      link.notifyListeners();
      await Future<void>.delayed(const Duration(milliseconds: 300));
    }

    test('I1: dev20 yabancı yuva 1 (2F tercih yuvası), bağlanırken liste okunamadı: öğe tahmin edilmez, yazma yabancıyı silmez, 2F kurulmaz', () async {
      final (app, link, tmp) = await openApp('0.2.0-dev20');
      link.putOurs(0, 'PL');
      link.putForeign(1, 0x51000001);
      link.settings = kset(builtins, [0x10, 0x11]);
      link.fw.silent.add(0x4C); // liste okunamaz
      await reconnect(link);
      expect(app.watch.byId('2F'), isNull, reason: 'yuva 1 tercih tahminiyle 2F sanılmaz');
      expect(app.watch.unmapped.keys, [0x10, 0x11]);
      link.fw.silent.clear();
      expect(await app.changeWatch(() => app.watch.alarm = false), isTrue);
      expect(link.written.last.second, [0x10, 0x11], reason: 'yazmadan önce liste okundu, iki öğe de yerinde');
      expect(link.installed, isEmpty, reason: 'kullanıcının eklemediği 2F kurulmadı');
      expect(app.watch.inMenu(Where.second).map((m) => m.id), ['PL', foreignId(0x51000001)]);
      await done(link, tmp);
    });

    test('M1: modelde Kapalı duran bizim mod (tercih dışı yuva) başka cihazdan menüye konduysa, liste okunamasa da yazma onu silmez', () async {
      final (app, link, tmp) = await openApp('0.2.0-dev20');
      link.putForeign(0, uid);
      link.putOurs(7, 'PL');
      await app.readInstalled();
      await app.readSettings();
      expect(app.watch.status('PL'), ModeStatus.off);
      link.settings = kset(builtins, [0x17]);
      link.fw.silent.add(0x4C);
      await reconnect(link);
      link.fw.silent.clear();
      expect(await app.changeWatch(() => app.watch.alarm = false), isTrue);
      expect(link.written.last.second, [0x17]);
      expect(app.watch.status('PL'), ModeStatus.second);
      await done(link, tmp);
    });

    test('G önce, liste sonra okunursa (readInstalled) yabancı mod saatteki menüsüne konur, Kapalı sanılmaz', () async {
      final (app, link, tmp) = await openApp('0.2.0-dev19');
      link.putForeign(9, uid);
      link.settings = kset([...builtins, 0x19], []);
      await app.readSettings();
      await app.readInstalled();
      expect(app.watch.byId(id)!.where, Where.main);
      await done(link, tmp);
    });

    test('saatte olmayan öğe (boş yuva) yazmadan önceki okumada düşer, yazma engellenmez', () async {
      final (app, link, tmp) = await openApp('0.2.0-dev19');
      link.settings = kset(builtins, [0x1C]);
      await app.readSettings();
      expect(await app.changeWatch(() => app.watch.alarm = false), isTrue);
      expect(link.written.last.second, isEmpty);
      await done(link, tmp);
    });
  });

  group('bizim modların yolu yabancıya dokunmaz', () {
    test("liste y uid'i bizim ad alanında gösterse bile gizli veri, 'J' ve silme ona gitmez", () async {
      final (app, link, tmp) = await openApp('0.2.0-dev19');
      link.putForeign(1, kModuleUid['2F']!);
      link.putForeign(3, kModuleUid['HA']!);
      await app.readInstalled();
      await app.readSettings();
      expect(app.slotOf('2F'), isNull);
      expect(app.slotOf('2F', secret: true), isNull);
      expect(app.slotOf('HA', secret: true), isNull);
      expect(app.moduleRunning('2F'), isFalse);
      expect(app.watch.byId(foreignId(kModuleUid['2F']!)), isNotNull, reason: 'yabancı mod olarak görünür');
      expect(app.watch.status('2F'), ModeStatus.notInstalled);
      app.totpWait = Duration.zero;
      expect(await app.addTotp('GH', 'GitHub', Uint8List.fromList(List.filled(10, 7))), isFalse);
      await app.prefs.setString('haKey', '00112233445566778899aabbccddeeff');
      // 2F menüye girince saatte kurulur: başka (boş) yuvaya; yabancı yuvaya ne kurulum ne ileti
      expect(await app.changeWatch(() => app.watch.add('2F', Where.second)), isTrue);
      expect(link.installSlots, [0]);
      expect(link.toModule.map((e) => e.$1).toSet(), {0});
      link.fire('J|01|${[0x4E, 1, ...'XX    '.codeUnits].map((v) => v.toRadixString(16).padLeft(2, '0')).join()}');
      await Future<void>.delayed(Duration.zero);
      expect(app.watch.totp.map((a) => a.label), isNot(contains('XX')), reason: 'yabancı yuvanın olayı 2F listesi sayılmaz');
      expect(await app.deleteModule('2F'), isTrue);
      expect(link.deleted, [0]);
      await done(link, tmp);
    });

    test('bizim modun kurulumu ve güncellemesi yabancı yuvayı hedeflemez', () async {
      final (app, link, tmp) = await openApp('0.2.0-dev19');
      link.putForeign(4, uid); // 8'in tercih yuvası yabancıda
      link.settings = kset(builtins, [0x14]);
      await app.readInstalled();
      await app.readSettings();
      expect(app.watch.byId(id)!.where, Where.second);
      expect(app.watch.byId('8'), isNull, reason: '0x14 8 sanılmaz');
      expect(await app.installMode('8'), isTrue);
      expect(link.installSlots, [0]);
      expect(link.deleted, isEmpty);
      expect(link.fw.slots[4]!.ours, isFalse);
      await done(link, tmp);
    });
  });

  group('silme', () {
    test("deleteForeign: önce menüden çıkar, sonra 'Y' 'X'; mod listeden düşer, katalog değişmez", () async {
      final (app, link, tmp) = await openApp('0.2.0-dev19');
      link.putForeign(9, uid);
      link.settings = kset(builtins, [0x19]);
      await app.readInstalled();
      await app.readSettings();
      expect(await app.deleteForeign(id), isTrue);
      expect(link.written.last.second, isEmpty, reason: 'önce menüden çıktı');
      expect(link.deleted, [9]);
      expect(app.watch.byId(id), isNull);
      expect(app.watch.allIds, isNot(contains(id)));
      expect(app.watch.catalog, kCatalog);
      expect(await app.deleteForeign('PL'), isFalse, reason: 'bizim mod bu yoldan silinmez');
      await done(link, tmp);
    });

    test('yuvada artık başka mod varsa silinmez', () async {
      final (app, link, tmp) = await openApp('0.2.0-dev19');
      link.putForeign(9, uid);
      await app.readInstalled();
      link.putForeign(9, 0x51000009); // başka cihaz silip başka mod kurdu
      expect(await app.deleteForeign(id), isTrue, reason: 'mod saatte yok: silinecek bir şey kalmadı');
      expect(link.deleted, isEmpty, reason: 'başkasının modu silinmedi');
      expect(app.watch.byId(id), isNull);
      await done(link, tmp);
    });

    test('ekranın bugünkü silme yolu (changeWatch + deleteModule) yabancıda da doğru yuvayı siler', () async {
      final (app, link, tmp) = await openApp('0.2.0-dev19');
      link.putForeign(9, uid);
      await app.readInstalled();
      await app.readSettings();
      expect(app.canDelete(id), isTrue);
      expect(await app.changeWatch(() => app.watch.remove(app.watch.byId(id)!)), isTrue);
      expect(app.watch.catalog, kCatalog);
      expect(await app.deleteModule(id), isTrue);
      expect(link.deleted, [9]);
      await done(link, tmp);
    });
  });

  test('M6: aynı uid bizim yuvada: liste bozuk (OpenSlotConflict), başka yazar denmez', () async {
    final m = (await checkOpenModule(fakeOpenFile(uid: 0x51000009))).module!;
    final r = installSlotOpen({5: const WatchModule(5, ModuleState.running, 1, uid: 0x51000009)}, m, lowSlots: true);
    expect(r, isA<OpenSlotConflict>().having((c) => c.slot, 'slot', 5));
    expect(r, isA<OpenSlotOtherAuthor>(), reason: 'kurulmaz (eski sınıflandırmayla uyumlu)');
    final f = installSlotOpen({5: const WatchModule(5, ModuleState.running, 1, uid: 0x51000009, ours: false)}, m, lowSlots: true);
    expect(f, isNot(isA<OpenSlotConflict>()));
  });

  group('gösterim', () {
    Future<(DemoState, DemoLink, Directory)> demo() async {
      SharedPreferences.setMockInitialValues({'locale': 'tr'});
      final prefs = await SharedPreferences.getInstance();
      final tmp = Directory.systemTemp.createTempSync('reollee');
      final link = DemoLink()..demoWait = Duration.zero;
      return (DemoState(link: link, prefs: prefs, store: FirmwareStore(tmp)), link, tmp);
    }

    test('DemoLink: bizim modlar + yuva 9 yabancı (dE), Y I, açık kurulum kurulur', () async {
      final (app, link, tmp) = await demo();
      app.watch.add('PL', Where.main);
      final have = (await link.readModules())!;
      expect(have[9]!.ours, isFalse);
      expect(have[9]!.uid, uid);
      expect(have[AppState.kFind]!.uid, kModuleUid['PL']);
      final i = (await link.readModuleInfo(9))!;
      expect(i.label, 'dE');
      expect(i.tag, hasLength(8));
      expect(await link.readModuleInfo(3), isNull);
      final m = (await checkOpenModule(fakeOpenFile(slot: 11, uid: 0x51000011))).module!;
      var waited = false;
      expect((await link.installOpenModule(m, slot: 11, onWaiting: () => waited = true)).$1, OpenInstall.installed);
      expect(waited, isTrue);
      expect((await link.readModules())![11]!.uid, 0x51000011);
      link.dispose();
      tmp.deleteSync(recursive: true);
    });

    test('DemoState: içe aktarma sabit gösterim değerleri, kurulum menüye ekler', () async {
      final (app, link, tmp) = await demo();
      final p = await app.importModule(Uint8List(0));
      expect(p.check, OpenCheck.ok);
      expect(p.blocked, isNull);
      expect(p.author, AuthorStatus.newAuthor);
      expect(p.watchFp, matches(RegExp(r'^[012345689CEGHhnr]{6} [012345689CEGHhnr]{6}$')));
      expect(p.fullFp.split(' '), hasLength(16));
      var waited = false;
      final r = await app.installForeign(Where.second, onWaiting: () => waited = true);
      expect(r.status, ForeignStatus.installed);
      expect(waited, isTrue);
      expect(app.watch.byId(r.id!)!.where, Where.second);
      expect(await app.deleteForeign(r.id!), isTrue);
      expect(app.watch.byId(r.id!), isNull);
      link.dispose();
      tmp.deleteSync(recursive: true);
    });
  });

  faz7();
}

// Görev 7.5: manifestten gelen ad, yazar adı ve cihazdaki manifest önbelleği (SharedPreferences 'foreignManifests').
void faz7() {
  group('manifest: ad ve önbellek (Faz 7)', () {
    const gUid = 0x47415241; // "good" vektörü: Garaj, etiket GA
    final gid = foreignId(gUid);

    Future<(AppState, OpenLink, Directory)> installed() async {
      final (app, link, tmp) = await openApp('0.2.0-dev20');
      await app.readInstalled();
      await app.readSettings();
      await app.importModule(vectorOpenFile('good'));
      final r = await app.installForeign(Where.second);
      expect(r.status, ForeignStatus.installed);
      expect(r.id, gid);
      return (app, link, tmp);
    }

    test('içe aktarma ön izlemesi: ad (uygulama dili), yazar adı, GitHub adı, sürüm; saate bir şey gitmez', () async {
      final (app, link, tmp) = await openApp('0.2.0-dev20');
      await app.readInstalled();
      final before = link.yCommands.length;
      final p = await app.importModule(vectorOpenFile('good'));
      expect(p.check, OpenCheck.ok);
      expect(p.manifest, ManifestIssue.ok);
      expect(p.name, 'Garaj');
      expect(p.authorName, 'Ayse K.');
      expect(p.github, 'ayse-k');
      expect(p.version, '1.0.2');
      expect(p.reservedName, isFalse);
      expect(p.previousName, isNull);
      expect(p.author, AuthorStatus.newAuthor);
      expect(p.canInstall, isTrue);
      expect(link.yCommands.length, before, reason: 'içe aktarma saate bir şey göndermez');
      final q = await app.importModule(await signedOpenFile(uid: 0x51000009, label: 'Hb'));
      expect(q.manifest, ManifestIssue.none, reason: 'manifestsiz Faz 4 dosyası');
      expect([q.name, q.authorName, q.github, q.version, q.previousName], everyElement(isNull));
      expect(q.reservedName, isFalse);
      expect(q.canInstall, isTrue);
      await done(link, tmp);
    });

    test('kurulunca yazar adı ve önbellek yazılır; yeniden açılışta "*Garaj", başka zamanla "*GA"', () async {
      final (app, link, tmp) = await installed();
      final m = (await checkOpenModule(vectorOpenFile('good'))).module!;
      expect(app.watch.byId(gid)!.name(tr), '*Garaj');
      expect(app.authors.previousName(m.authorKey), 'Ayse K.');
      expect(app.authors.previousGithub(m.authorKey), 'ayse-k');
      final slot = app.watch.foreign[gid]!.slot;
      // yeniden açılış: oturum bilgisi yok; ad önbellekten (aynı uid + yazar etiketi + bilet zamanı)
      final again = AppState(link: link, prefs: app.prefs, store: FirmwareStore(tmp))..watchVersion = '0.2.0-dev20';
      await again.readInstalled();
      await again.readSettings();
      final mode = again.watch.byId(gid)!;
      expect(mode.name(tr), '*Garaj');
      expect(mode.name(AppLocalizationsEn()), '*Garage', reason: 'uygulamanın dili');
      expect(mode.spoken!(tr), 'Dosyadan eklenen mod: Garaj');
      expect(mode.chip(again.watch), 'GA', reason: 'saatin çipi değişmez');
      expect(mode.where, Where.second);
      expect(again.watch.foreign[gid]!.manifest!.author, 'Ayse K.');
      expect(again.watch.foreign[gid]!.source, ForeignSource.file);
      // aynı mod başka bilet zamanıyla (başka cihazdan güncellendi): önbellek kullanılmaz, etikete dönülür
      final s = link.fw.slots[slot]!;
      link.putForeign(slot, gUid, time: s.time + 1, tag: s.tag, name: 'GA');
      await again.readInstalled();
      expect(again.watch.byId(gid)!.name(tr), '*GA');
      expect(again.watch.foreign[gid]!.manifest, isNull);
      await app.readInstalled();
      expect(app.watch.byId(gid)!.name(tr), '*GA', reason: 'oturumdaki manifest de yalnız aynı bilet zamanında');
      // aynı zaman, başka yazar etiketi: yine etiket
      link.putForeign(slot, gUid, time: s.time, tag: const [9, 9, 9, 9, 9, 9, 9, 9], name: 'GA');
      await again.readInstalled();
      expect(again.watch.byId(gid)!.name(tr), '*GA');
      await done(link, tmp);
    });

    test('saatten kaldırınca önbellek girdisi silinir', () async {
      final (app, link, tmp) = await installed();
      expect(app.prefs.getString('foreignManifests'), contains('Garaj'));
      expect(await app.deleteForeign(gid), isTrue);
      expect(app.prefs.getString('foreignManifests'), isNot(contains('Garaj')));
      await done(link, tmp);
    });

    test('Modlar sırası: bizim modlar, paket modları, dosyadan eklenenler; grup içinde görünen ada göre, adsızlar uid ile en sonda', () {
      final w = WatchSettings();
      ModManifest mf(int uid, String name) => ModManifest.fromJson(
        '{"author":"Bob","flags":0,"label":"XX","manifest":1,"name":{"en":"$name"},"slot":9,"uid":$uid}',
        uid: uid,
        label: 'XX',
        slot: 9,
        flags: 0,
      ).$1!;
      w.foreign[foreignId(0x51000001)] = ForeignInfo(
        slot: 9,
        uid: 0x51000001,
        time: 1,
        label: 'XX',
        manifest: mf(0x51000001, 'Zeta'),
        source: ForeignSource.bundled,
      );
      w.foreign[foreignId(0x51000002)] = ForeignInfo(
        slot: 5,
        uid: 0x51000002,
        time: 1,
        label: 'XX',
        manifest: mf(0x51000002, 'beta'),
        source: ForeignSource.file,
      );
      w.foreign[foreignId(0x51000003)] = ForeignInfo(slot: 6, uid: 0x51000003, time: 1, label: 'Al');
      w.foreign[foreignId(0x51000004)] = ForeignInfo(slot: 7, uid: 0x51000004, time: 1);
      w.foreign[foreignId(0x51000000)] = ForeignInfo(slot: 8, uid: 0x51000000, time: 1);
      w.foreign[foreignId(0x51000005)] = ForeignInfo(
        slot: 10,
        uid: 0x51000005,
        time: 1,
        label: 'XX',
        manifest: mf(0x51000005, 'Beta'),
        source: ForeignSource.file,
      );
      expect(w.allIds, [
        'saat', 'al', 'st', '00', 'wa', ...kCatalog, //
        foreignId(0x51000001), // paket
        foreignId(0x51000003), foreignId(0x51000002), foreignId(0x51000005), // Al, beta, Beta (eşit: uid)
        foreignId(0x51000000), foreignId(0x51000004), // adsız: uid
      ]);
    });
  });
}
