// Paket modları altyapısı (Görev 7.6, Faz 7 karar 2 ve 3): başka yazarların kendi imzalı dosyaları, baytına dokunulmadan,
// izin listesiyle (dosya, uid, yazar parmak izi, görüntü özeti, lisans, kaynak, sürüm) uygulamaya girebilir. Gerçek liste
// boş; burada geçici klasörde ortak vektörün A anahtarıyla imzalanmış "good" (Garaj) dosyası ve sahte bir liste kullanılır.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ble91/app/app_state.dart';
import 'package:ble91/app/bundled_foreign.dart';
import 'package:ble91/app/model.dart';
import 'package:ble91/kernel/firmware_store.dart';
import 'package:ble91/kernel/module_import.dart';
import 'package:ble91/kernel/protocol.dart';
import 'package:ble91/l10n/app_localizations_tr.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'mod_flow_test.dart' show OpenLink, openApp, kset;
import 'module_import_test.dart' show assetViolations;
import 'support/open_file.dart' show signedOpenFile, vectorOpenFile;

const gUid = 0x47415241; // "good" vektörü: Garaj, etiket GA, yuva 15, bilet zamanı 2000
final gid = foreignId(gUid);
final tr = AppLocalizationsTr();
const builtins = [kItemClock, kItemAlarm, kItemCountdown, kItemSleep];
const spec = 'flutter:\n  assets:\n    - assets/modules/\n    - assets/modules/ext/\n';

Future<OpenModule> opened(Uint8List f, {Uint8List? ourKey}) async => (await checkOpenModule(f, ourKey: ourKey)).module!;

/// Dosyanın doğru izin listesi girdisi; [change] tek alanı bozar.
Future<BundledForeign> entryFor(
  Uint8List f, {
  String file = 'garaj.romod',
  String? license,
  String? authorFp,
  String? imageSha256,
  int? uid,
  String version = '1.0.2',
  String source = 'https://example.invalid/ayse-k/garaj (işlem 1a2b3c4)',
}) async {
  final m = await opened(f);
  return BundledForeign(
    file: file,
    uid: uid ?? m.uid,
    authorFp: authorFp ?? fullFingerprint(m.authorKey),
    imageSha256: imageSha256 ?? imageDigest(m.image),
    license: license ?? 'MIT',
    source: source,
    version: version,
  );
}

/// Geçici uygulama klasörü: assets/modules/ (bizim ROM1 dosyası) ve verilen dosyalar.
Directory tree(Map<String, List<int>> files) {
  final tmp = Directory.systemTemp.createTempSync('paket_');
  addTearDown(() => tmp.deleteSync(recursive: true));
  Directory('${tmp.path}/assets/modules/ext').createSync(recursive: true);
  File('${tmp.path}/assets/modules/ball.romod').writeAsBytesSync([...ascii.encode('ROM1'), ...List.filled(60, 0)]);
  files.forEach((p, b) => (File('${tmp.path}/$p')..createSync(recursive: true)).writeAsBytesSync(b));
  return tmp;
}

List<Uint8List> authorKeys() {
  final v = jsonDecode(File('test/data/module_open_vectors.json').readAsStringSync()) as Map<String, dynamic>;
  Uint8List hx(String s) => Uint8List.fromList([for (var i = 0; i < s.length; i += 2) int.parse(s.substring(i, i + 2), radix: 16)]);
  return [
    for (final c in (v['cases'] as List).cast<Map<String, dynamic>>())
      if (c['result'] == 'ok') hx(c['file'] as String).sublist(48, 80),
  ];
}

Future<void> done(OpenLink link, Directory tmp) async {
  link.dispose();
  tmp.deleteSync(recursive: true);
}

/// THIRD_PARTY.md "Register" tablosunun satırları (başlık adıyla); başlık ve ayraç satırı sayılmaz.
List<Map<String, String>> thirdPartyRows(String md) {
  final at = md.indexOf('## Register');
  if (at < 0) return const [];
  // yalnız Register bölümü: sonraki "## " başlığında durur (sonra gelen tablolu bölüm kayıt sayılmaz)
  final next = md.indexOf('\n## ', at + 1);
  final part = next < 0 ? md.substring(at) : md.substring(at, next);
  final lines = part.split('\n').where((l) => l.trim().startsWith('|')).toList();
  if (lines.length < 2) return const [];
  List<String> cells(String l) => l.trim().substring(1, l.trim().length - 1).split('|').map((c) => c.trim()).toList();
  final head = cells(lines.first);
  return [
    for (final l in lines.skip(2))
      {for (final (i, c) in cells(l).indexed) if (i < head.length) head[i]: c},
  ];
}

/// İzin listesi ile THIRD_PARTY.md tutarsızlıkları: listedeki her girdinin kaydı (aynı uid, parmak izi, özet, lisans, kaynak,
/// sürüm) ve kayıttaki her satırın girdisi olmalı. Boş liste temiz demektir.
List<String> thirdPartyMismatch(String md, List<BundledForeign> list) {
  final bad = <String>[];
  final rows = {for (final r in thirdPartyRows(md)) r['File'] ?? '': r};
  for (final b in list) {
    final r = rows[b.file];
    if (r == null) {
      bad.add('${b.file}: izin listesinde var, THIRD_PARTY.md kaydında yok');
      continue;
    }
    if (int.tryParse((r['uid'] ?? '').replaceFirst('0x', ''), radix: 16) != b.uid) bad.add('${b.file}: uid kayıtla aynı değil');
    if (digestKey(r['Author fingerprint (SHA-256)'] ?? '') != digestKey(b.authorFp)) bad.add('${b.file}: yazar parmak izi kayıtla aynı değil');
    if (digestKey(r['Image SHA-256'] ?? '') != digestKey(b.imageSha256)) bad.add('${b.file}: görüntü özeti kayıtla aynı değil');
    if (r['License'] != b.license) bad.add('${b.file}: lisans kayıtla aynı değil');
    if (r['Source (repository, commit)'] != b.source) bad.add('${b.file}: kaynak kayıtla aynı değil');
    if (r['Version'] != b.version) bad.add('${b.file}: sürüm kayıtla aynı değil');
  }
  for (final f in rows.keys) {
    if (!list.any((b) => b.file == f)) bad.add('$f: THIRD_PARTY.md kaydında var, izin listesinde yok');
  }
  return bad;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final good = vectorOpenFile('good');
  final keys = authorKeys();

  group('izin listesi (assetViolations)', () {
    test('A anahtarıyla imzalı manifestli dosya + listesi geçer; dosyanın kendi anahtarı ext/ içinde sayılmaz', () async {
      expect(keys.any((k) => latin1.decode(good).contains(latin1.decode(k))), isTrue, reason: 'vektör A anahtarıyla imzalı');
      final root = tree({'assets/modules/ext/garaj.romod': good});
      expect(await assetViolations(spec, root, keys, bundled: [await entryFor(good)]), isEmpty);
      // aynı dosya ext/ dışında (başka bir asset klasöründe): eski kurallar aynen yakalar
      final other = tree({'assets/modules/ext/garaj.romod': good, 'assets/yabanci/garaj.romod': good});
      final bad = await assetViolations(spec, other, keys, bundled: [await entryFor(good)]);
      expect(bad.any((e) => e.contains('yabanci/garaj.romod') && e.contains('ROM2')), isTrue, reason: '$bad');
      expect(bad.any((e) => e.contains('yabanci/garaj.romod') && e.contains('yazar anahtarı')), isTrue, reason: '$bad');
      expect(bad.where((e) => e.contains('ext/garaj.romod')), isEmpty, reason: '$bad');
    });

    test('bir bayt değişmiş: checkOpenModule ok değil (incelenen = dağıtılan)', () async {
      final b = Uint8List.fromList(good)..[good.length - 1] ^= 1;
      final bad = await assetViolations(spec, tree({'assets/modules/ext/garaj.romod': b}), keys, bundled: [await entryFor(good)]);
      expect(bad.any((e) => e.contains('garaj.romod') && e.contains('checkOpenModule')), isTrue, reason: '$bad');
      // imzalı bölgede (bilet) değişiklik de
      final t = Uint8List.fromList(good)..[100] ^= 1;
      final bad2 = await assetViolations(spec, tree({'assets/modules/ext/garaj.romod': t}), keys, bundled: [await entryFor(good)]);
      expect(bad2.any((e) => e.contains('garaj.romod') && e.contains('checkOpenModule')), isTrue, reason: '$bad2');
    });

    test('parmak izi farklı', () async {
      final other = await opened(await signedOpenFile(seed: 3));
      final e = await entryFor(good, authorFp: fullFingerprint(other.authorKey));
      final bad = await assetViolations(spec, tree({'assets/modules/ext/garaj.romod': good}), keys, bundled: [e]);
      expect(bad.any((x) => x.contains('garaj.romod') && x.contains('parmak izi')), isTrue, reason: '$bad');
    });

    test('görüntü özeti kayıttakinden farklı (dosya geçerli imzalı olsa da)', () async {
      final e = await entryFor(good, imageSha256: imageDigest(utf8.encode('baska')));
      final bad = await assetViolations(spec, tree({'assets/modules/ext/garaj.romod': good}), keys, bundled: [e]);
      expect(bad.any((x) => x.contains('garaj.romod') && x.contains('görüntü özeti')), isTrue, reason: '$bad');
    });

    test('listede yok', () async {
      final bad = await assetViolations(spec, tree({'assets/modules/ext/garaj.romod': good}), keys, bundled: const []);
      expect(bad.any((x) => x.contains('garaj.romod') && x.contains('listede yok')), isTrue, reason: '$bad');
    });

    test('klasörde yok', () async {
      final bad = await assetViolations(spec, tree({}), keys, bundled: [await entryFor(good)]);
      expect(bad.any((x) => x.contains('garaj.romod') && x.contains('klasörde yok')), isTrue, reason: '$bad');
    });

    test('lisans izinsiz', () async {
      for (final lic in ['GPL-3.0-only', 'MPL-2.0', 'mit', '', 'Proprietary']) {
        final e = await entryFor(good, license: lic);
        final bad = await assetViolations(spec, tree({'assets/modules/ext/garaj.romod': good}), keys, bundled: [e]);
        expect(bad.any((x) => x.contains('garaj.romod') && x.contains('lisans')), isTrue, reason: '$lic: $bad');
      }
      expect(kBundledLicenses, {'MIT', 'BSD-2-Clause', 'BSD-3-Clause', 'Apache-2.0', 'ISC'});
    });

    test("ext/'te ROM1 ya da başka dosya", () async {
      final rom1 = [...ascii.encode('ROM1'), ...List.filled(60, 0)];
      final bad = await assetViolations(
        spec,
        tree({'assets/modules/ext/ball.romod': rom1, 'assets/modules/ext/not.txt': utf8.encode('x')}),
        keys,
        bundled: const [],
      );
      expect(bad.any((x) => x.contains('ext/ball.romod') && x.contains('ROM2 değil')), isTrue, reason: '$bad');
      expect(bad.any((x) => x.contains('ext/not.txt')), isTrue, reason: '$bad');
      // listede olsa da (adı tutsa da) ROM1 ext/'e giremez
      final e = await entryFor(good, file: 'ball.romod');
      final bad2 = await assetViolations(spec, tree({'assets/modules/ext/ball.romod': rom1}), keys, bundled: [e]);
      expect(bad2.any((x) => x.contains('ext/ball.romod') && x.contains('ROM2 değil')), isTrue, reason: '$bad2');
      // alt klasör
      final bad3 = await assetViolations(spec, tree({'assets/modules/ext/x/garaj.romod': good}), keys, bundled: [await entryFor(good)]);
      expect(bad3.any((x) => x.contains('ext/x/garaj.romod')), isTrue, reason: '$bad3');
    });

    test("assets/modules/'te ROM2 (listede olsa da)", () async {
      final bad = await assetViolations(spec, tree({'assets/modules/garaj.romod': good}), keys, bundled: [await entryFor(good)]);
      expect(bad.any((x) => x.contains('modules/garaj.romod') && x.contains('ROM2')), isTrue, reason: '$bad');
      expect(bad.any((x) => x.contains('modules/garaj.romod') && x.contains('ROM1 değil')), isTrue, reason: '$bad');
    });

    test('manifest geçersiz ya da yok, about yok, uid ya da sürüm kayıttan farklı, bizim anahtar', () async {
      Future<List<String>> run(Uint8List f, BundledForeign e, {Uint8List? ourKey}) =>
          assetViolations(spec, tree({'assets/modules/ext/${e.file}': f}), keys, bundled: [e], ourKey: ourKey);
      final plain = await signedOpenFile(uid: 0x51000009, label: 'Hb', seed: 3);
      expect((await run(plain, await entryFor(plain, version: '1'))).any((x) => x.contains('manifest')), isTrue, reason: 'manifestsiz');
      final reserved = vectorOpenFile('reserved_author');
      expect((await run(reserved, await entryFor(reserved, version: '1'))).any((x) => x.contains('manifest')), isTrue, reason: 'ayrılmış ad');
      final minimal = vectorOpenFile('minimal');
      expect((await run(minimal, await entryFor(minimal, version: '1'))).any((x) => x.contains('about')), isTrue, reason: 'about zorunlu');
      expect((await run(good, await entryFor(good, uid: gUid + 1))).any((x) => x.contains('uid')), isTrue);
      expect((await run(good, await entryFor(good, version: '9.9'))).any((x) => x.contains('sürüm')), isTrue);
      final a = (await opened(good)).authorKey;
      expect(
        (await run(good, await entryFor(good), ourKey: a)).any((x) => x.contains('checkOpenModule') && x.contains('key')),
        isTrue,
        reason: 'bizim anahtar',
      );
    });

    test('liste girdisi: ad biçimi, yinelenen dosya ya da uid, boş kaynak; liste doluysa pubspec ext/ ister', () async {
      final root = tree({'assets/modules/ext/garaj.romod': good});
      final e = await entryFor(good);
      Future<bool> has(List<BundledForeign> l, String what, {String s = spec}) async =>
          (await assetViolations(s, root, keys, bundled: l)).any((x) => x.contains(what));
      expect(await has([await entryFor(good, file: '../garaj.romod')], 'dosya adı'), isTrue);
      expect(await has([await entryFor(good, file: 'Garaj.bin')], 'dosya adı'), isTrue);
      expect(await has([e, e], 'yinelenen'), isTrue);
      expect(await has([e, await entryFor(good, file: 'garaj2.romod')], 'yinelenen'), isTrue, reason: 'aynı uid');
      expect(await has([await entryFor(good, source: '')], 'kaynak'), isTrue);
      expect(await has([e], 'pubspec', s: 'flutter:\n  assets:\n    - assets/modules/\n'), isTrue);
    });
  });

  test("gizli dosya (.DS_Store) ext/'te alarm vermez; alt klasördeki yine alarm (Görev 7.6 M3)", () async {
    final e = await entryFor(good);
    final tmp = tree({'assets/modules/ext/garaj.romod': good, 'assets/modules/ext/.DS_Store': [0, 0, 0, 1, 66, 117, 100, 49]});
    expect(await assetViolations(spec, tmp, keys, bundled: [e]), isEmpty);
    File('${tmp.path}/assets/modules/ext/x/.DS_Store')
      ..createSync(recursive: true)
      ..writeAsBytesSync([1]);
    final bad = await assetViolations(spec, tmp, keys, bundled: [e]);
    expect(bad.any((v) => v.contains('ext/x/.DS_Store') && v.contains('alt klasör')), isTrue, reason: '$bad');
  });

  group('THIRD_PARTY.md ile izin listesi (Görev 7.6 M2)', () {
    test('gerçek depo: listedeki her girdinin kaydı var, kayıttaki her satırın girdisi var (liste boşken de)', () {
      expect(thirdPartyMismatch(File('THIRD_PARTY.md').readAsStringSync(), kBundledForeign), isEmpty);
      expect(thirdPartyRows(File('THIRD_PARTY.md').readAsStringSync()), isEmpty, reason: 'tablo boş');
    });

    test('kendini sınama: eksik kayıt, fazla kayıt ve tutmayan alan yakalanır', () async {
      final e = await entryFor(good);
      String md(List<String> rows) => '# x\n\n## Register\n\n| File | Mode | Author | uid | Author fingerprint (SHA-256) | Image SHA-256 | License | Source (repository, commit) | Version |\n'
          '|---|---|---|---|---|---|---|---|---|\n${rows.join('\n')}\n';
      String row(BundledForeign b, {String? license, String? uid}) =>
          '| ${b.file} | Garaj | Ayse K. | ${uid ?? '0x${b.uid.toRadixString(16)}'} | ${b.authorFp} | ${b.imageSha256} | ${license ?? b.license} | ${b.source} | ${b.version} |';
      expect(thirdPartyMismatch(md([row(e)]), [e]), isEmpty);
      expect(thirdPartyMismatch(md([]), [e]).single, contains('garaj.romod'), reason: 'listede var, kayıtta yok');
      expect(thirdPartyMismatch(md([row(e)]), const []).single, contains('garaj.romod'), reason: 'kayıtta var, listede yok');
      expect(thirdPartyMismatch(md([row(e, license: 'GPL-3.0-only')]), [e]).single, contains('lisans'));
      expect(thirdPartyMismatch(md([row(e, uid: '0x1')]), [e]).single, contains('uid'));
      // Register'dan sonra gelen tablolu bölüm kayıt sayılmaz (K6)
      final later = '${md([row(e)])}\n## Geçmiş\n\n| Tarih | Not |\n|---|---|\n| 2026-12-24 | ilk kayıt |\n';
      expect(thirdPartyRows(later).length, 1);
      expect(thirdPartyMismatch(later, [e]), isEmpty);
    });
  });

  group('gerçek depo', () {
    test('liste boş, ext/ yok ya da boş, pubspec ext/ içermiyor', () {
      expect(kBundledForeign, isEmpty);
      final ext = Directory('assets/modules/ext');
      bool hidden(File f) => f.uri.pathSegments.last.startsWith('.');
      expect(!ext.existsSync() || ext.listSync(recursive: true).whereType<File>().every(hidden), isTrue);
      expect(File('pubspec.yaml').readAsStringSync().contains('assets/modules/ext'), isFalse, reason: 'ext/ ilk modla girer');
      expect(File('THIRD_PARTY.md').existsSync(), isTrue);
    });
  });

  group('uygulama (installBundled, kaynak, ensureModules)', () {
    Future<(AppState, OpenLink, Directory, BundledForeign)> app0({Uint8List? file, BundledForeign? entry}) async {
      final (app, link, tmp) = await openApp('0.2.0-dev20');
      final e = entry ?? await entryFor(good);
      app.bundledForeign = [e];
      final bytes = file ?? good;
      app.bundledLoader = (asset) async => asset == 'assets/modules/ext/garaj.romod' ? Uint8List.fromList(bytes) : null;
      await app.loadBundled();
      await app.readInstalled();
      await app.readSettings();
      return (app, link, tmp, e);
    }

    test('kurulmamış paket modu listede (paket grubu, manifestteki ad); denetim sayfası yok ama saatte onay beklenir', () async {
      final (app, link, tmp, e) = await app0();
      expect(app.watch.allIds.last, gid, reason: 'kurulmamış paket modu listede');
      expect(app.watch.status(gid), ModeStatus.notInstalled);
      expect(app.watch.foreignMode(gid).name(tr), '*Garaj');
      var waited = 0;
      final r = await app.installBundled(e, Where.second, onWaiting: () => waited++);
      expect(r.status, ForeignStatus.installed);
      expect(r.id, gid);
      expect(waited, 1, reason: 'saatte parmak izi + kısa A');
      expect(link.openSlots, [15]);
      expect(link.yCommands, containsAll(['YT', 'YD', 'YF']));
      final f = app.watch.foreign[gid]!;
      expect(f.source, ForeignSource.bundled);
      expect(app.watch.byId(gid)!.name(tr), '*Garaj');
      expect(app.watch.byId(gid)!.where, Where.second);
      expect(app.watch.bundledNewer(gid), isFalse);
      expect(app.prefs.getString('foreignManifests'), contains('"source":"bundled"'));
      // saatte L: kurulmaz
      final (app2, link2, tmp2, e2) = await app0();
      link2.press = 'L';
      final r2 = await app2.installBundled(e2, Where.second);
      expect(r2.status, ForeignStatus.cancelled);
      expect(app2.watch.foreign, isEmpty);
      await done(link, tmp);
      await done(link2, tmp2);
    });

    test('içe aktarılmış bekleyen dosyaya dokunmaz', () async {
      final (app, link, tmp, e) = await app0();
      final p = await app.importModule(await signedOpenFile(uid: 0x51000009, label: 'Hb', seed: 3));
      expect(p.canInstall, isTrue);
      expect((await app.installBundled(e, Where.off)).status, ForeignStatus.installed);
      final r = await app.installForeign(Where.off);
      expect(r.status, ForeignStatus.installed, reason: 'bekleyen dosya paket kurulumundan sonra da kurulabilir');
      expect(r.id, foreignId(0x51000009));
      await done(link, tmp);
    });

    test('kurmaz: bir bayt değişmiş, parmak izi ya da görüntü özeti listedekinden farklı, listede yok, varlık yok', () async {
      final other = await opened(await signedOpenFile(seed: 3));
      final cases = <String, (Uint8List?, BundledForeign?, BundledIssue)>{
        'bayt': (Uint8List.fromList(good)..[good.length - 1] ^= 1, null, BundledIssue.open),
        'parmak izi': (null, await entryFor(good, authorFp: fullFingerprint(other.authorKey)), BundledIssue.fingerprint),
        'özet': (null, await entryFor(good, imageSha256: imageDigest([1, 2, 3])), BundledIssue.image),
        'lisans': (null, await entryFor(good, license: 'GPL-3.0-only'), BundledIssue.license),
      };
      for (final c in cases.entries) {
        final (app, link, tmp, e) = await app0(file: c.value.$1, entry: c.value.$2);
        expect(app.watch.allIds, isNot(contains(gid)), reason: '${c.key}: denetimden geçmeyen paket listede görünmez');
        final before = link.yCommands.length;
        final r = await app.installBundled(e, Where.second);
        expect(r.status, ForeignStatus.blocked, reason: c.key);
        expect(r.bundled, c.value.$3, reason: c.key);
        expect(link.yCommands.length, before, reason: '${c.key}: saate hiçbir komut gitmez');
        expect(link.openSlots, isEmpty);
        await done(link, tmp);
      }
      final (app, link, tmp, e) = await app0();
      final stranger = await entryFor(good, file: 'baska.romod');
      expect((await app.installBundled(stranger, Where.second)).bundled, BundledIssue.notListed);
      app.bundledForeign = [e, stranger];
      expect((await app.installBundled(stranger, Where.second)).bundled, BundledIssue.missing);
      expect(link.openSlots, isEmpty);
      await done(link, tmp);
    });

    test('kaynak tespiti: zaman aynı -> bundled, farklı -> file; "Yeni sürümü var" yalnız aynı uid + etiket ve daha eski saatte', () async {
      final (app, link, tmp, e) = await app0();
      final tag = (await opened(good)).tag.toList();
      link.putForeign(15, gUid, time: 2000, tag: tag, name: 'GA');
      await app.readInstalled();
      expect(app.watch.foreign[gid]!.source, ForeignSource.bundled, reason: 'önbellek boş: paket girdisiyle aynı (uid, etiket, zaman)');
      expect(app.watch.foreign[gid]!.manifest!.nameFor('tr'), 'Garaj');
      expect(app.watch.bundledNewer(gid), isFalse);
      link.putForeign(15, gUid, time: 2001, tag: tag, name: 'GA');
      await app.readInstalled();
      expect(app.watch.foreign[gid]!.source, ForeignSource.file, reason: 'yazarın kendi yayımladığı daha yeni dosya');
      expect(app.watch.bundledNewer(gid), isFalse);
      link.putForeign(15, gUid, time: 1999, tag: tag, name: 'GA');
      await app.readInstalled();
      expect(app.watch.foreign[gid]!.source, ForeignSource.file);
      expect(app.watch.bundledNewer(gid), isTrue, reason: 'paket dosyası saattekinden yeni');
      // 'Y' 'I' yalnız yuva + zaman + uid değişince yeniden okunur: başka yazar etiketi başka zamanla gelir
      link.putForeign(15, gUid, time: 1998, tag: const [9, 9, 9, 9, 9, 9, 9, 9], name: 'GA');
      await app.readInstalled();
      expect(app.watch.foreign[gid]!.tag, [9, 9, 9, 9, 9, 9, 9, 9]);
      expect(app.watch.foreign[gid]!.source, isNot(ForeignSource.bundled));
      expect(app.watch.bundledNewer(gid), isFalse, reason: 'başka yazar etiketi');
      link.putForeign(15, gUid, time: 2000, tag: const [9, 9, 9, 9, 9, 9, 9, 9], name: 'GA');
      await app.readInstalled();
      expect(app.watch.foreign[gid]!.source, isNot(ForeignSource.bundled), reason: 'zaman aynı ama yazar başka');
      await done(link, tmp);
    });

    test('ensureModules paket moduna hiç dokunmaz (paketteki daha yeni olsa da)', () async {
      final (app, link, tmp, _) = await app0();
      final tag = (await opened(good)).tag.toList();
      link.putForeign(15, gUid, time: 1999, tag: tag, name: 'GA');
      link.settings = kset(builtins, [0x1F, 0x10]);
      await app.readInstalled();
      await app.readSettings();
      expect(app.watch.bundledNewer(gid), isTrue);
      expect(app.watch.inMenu(Where.second).map((m) => m.id), [gid, 'PL']);
      final before = link.yCommands.length;
      expect(await app.ensureModules([0x1F, 0x10]), isTrue);
      expect(await app.changeWatch(() => app.watch.alarm = false), isTrue);
      expect(link.installed, [0], reason: 'yalnız bizim PL kurulur');
      expect(link.openSlots, isEmpty);
      expect(link.deleted, isEmpty);
      expect(link.enabled, isEmpty);
      expect(link.yCommands.skip(before).where((c) => c != 'YL' && c != 'YI'), isEmpty, reason: 'yalnız liste okunur');
      expect(link.fw.slots[15]!.time, 1999);
      expect(link.written.last.second, [0x1F, 0x10]);
      await done(link, tmp);
    });

    test('loadBundled korumalı ve tek (Görev 7.6 M4): okuyucu hata atsa uygulama düşmez, öbür dosya yine girer; çift çağrı tek okuma', () async {
      final (app, link, tmp) = await openApp('0.2.0-dev20');
      final e = await entryFor(good);
      final broken = await entryFor(good, file: 'bozuk.romod', uid: 0x51000001);
      final reads = <String>[];
      app.bundledForeign = [broken, e];
      app.bundledLoader = (asset) async {
        reads.add(asset);
        await Future<void>.delayed(const Duration(milliseconds: 5));
        if (asset.endsWith('bozuk.romod')) throw StateError('okunamadı');
        return Uint8List.fromList(good);
      };
      await Future.wait([app.loadBundled(), app.loadBundled()]);
      expect(reads, ['assets/modules/ext/bozuk.romod', 'assets/modules/ext/garaj.romod'], reason: 'ikinci çağrı aynı işi bekledi');
      expect(app.watch.bundled.keys, [gid], reason: 'hata atan dosya düştü, öbürü girdi');
      // her dosya hata atarsa çağıran hata görmez; liste bu okumada geçenlerle kurulur: hiçbiri geçmedi, boşalır
      app.bundledLoader = (_) async => throw StateError('hepsi');
      await app.loadBundled();
      expect(app.watch.bundled, isEmpty, reason: 'geçen dosya yok: liste boşalır (tutarlı)');
      app.bundledLoader = (_) async => Uint8List.fromList(good);
      await app.loadBundled();
      expect(app.watch.bundled.keys, [gid], reason: 'bitmiş işten sonra yeni çağrı yeniden okur');
      await done(link, tmp);
    });

    test('yeni AppState: kaynak önbellekten de bundled; boş listeyle loadBundled saate ve varlığa dokunmaz', () async {
      final (app, link, tmp, e) = await app0();
      expect((await app.installBundled(e, Where.second)).status, ForeignStatus.installed);
      final again = AppState(link: link, prefs: app.prefs, store: FirmwareStore(tmp))..watchVersion = '0.2.0-dev20';
      var loads = 0;
      again.bundledLoader = (_) async {
        loads++;
        return null;
      };
      await again.loadBundled();
      expect(loads, 0, reason: 'gerçek liste boş');
      await again.readInstalled();
      expect(again.watch.foreign[gid]!.source, ForeignSource.bundled, reason: 'önbellekteki girdi (aynı zaman)');
      expect(again.watch.byId(gid)!.name(tr), '*Garaj');
      SharedPreferences.setMockInitialValues({});
      await done(link, tmp);
    });
  });
}
