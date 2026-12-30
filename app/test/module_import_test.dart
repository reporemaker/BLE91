import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ble91/app/bundled_foreign.dart';
import 'package:ble91/kernel/module_import.dart';
import 'package:ble91/kernel/protocol.dart';
import 'package:ble91/kernel/pubkey.dart';

Uint8List hx(String s) => Uint8List.fromList([for (var i = 0; i < s.length; i += 2) int.parse(s.substring(i, i + 2), radix: 16)]);

const _textExt = {'json', 'txt', 'arb', 'md', 'yaml', 'yml', 'csv', 'xml', 'html', 'js'};

/// pubspec.yaml'daki varlık girdileri (dizin ya da dosya yolu).
List<String> pubspecAssets(String pubspec) {
  final out = <String>[];
  var inAssets = false;
  for (final raw in pubspec.split('\n')) {
    final l = raw.trimRight();
    if (l.trimLeft().startsWith('#') || l.trim().isEmpty) continue;
    final m = RegExp(r'^(\s*)assets:\s*$').firstMatch(l);
    if (m != null) {
      inAssets = true;
      continue;
    }
    if (inAssets) {
      final e = RegExp(r'^\s+-\s+(?:asset:\s*)?(\S+)\s*$').firstMatch(l);
      if (e != null && !l.contains('family:')) {
        out.add(e.group(1)!);
        continue;
      }
      if (RegExp(r'^\s+\S').hasMatch(l) && !l.trimLeft().startsWith('weight') && !l.trimLeft().startsWith('style')) inAssets = false;
    }
    final a = RegExp(r'^\s*-\s+asset:\s*(\S+)').firstMatch(l);
    if (a != null) out.add(a.group(1)!);
  }
  return out.toSet().toList();
}

/// Varlık denetimi: ihlal metinleri döner, boş liste temiz demektir.
/// Metin dosyalarında "ROM2" her yerde aranır. İkili dosyalarda (rofw, bin, ticket, romod, yazı tipi) yalnız başta aranır:
/// resmi Ollee görüntüsü gibi dosyalarda dört baytlık rastgele eşleşme yanlış alarm verir. Yazar anahtarı ise her dosyada
/// ham bayt olarak aranır (32 bayt, rastgele eşleşme olmaz).
///
/// Paket modları (Görev 7.6, Faz 7 karar 2): `assets/modules/*.romod` yalnız ROM1 (bizim anahtarı ayrı test denetler);
/// `assets/modules/ext/` içinde yalnız doğrudan duran, ROM2 ile başlayan ve [bundled] izin listesinde olan `.romod`; her
/// dosya `checkBundled`'dan geçer (checkOpenModule ok, yazar parmak izi ve görüntü özeti kayıttakiyle aynı, uid, manifest
/// geçerli, about dolu, sürüm, lisans izinli; bizim anahtar checkOpenModule'de reddedilir). Listede olup klasörde olmayan
/// ve tersi hata; liste doluysa pubspec `assets/modules/ext/` içermeli. Yalnız ext/'teki listeli dosyanın kendi biletindeki
/// yazar anahtarı aranmaz (parmak izi listede sabit); başka her yerde ROM2 ve yazar anahtarı kuralları aynen. [ourKey]
/// yalnız kendini sınamada (bizim anahtarın yerine).
Future<List<String>> assetViolations(
  String pubspec,
  Directory root,
  List<Uint8List> authorKeys, {
  List<BundledForeign> bundled = kBundledForeign,
  Uint8List? ourKey,
}) async {
  final bad = <String>[];
  final files = <String, File>{};
  String norm(String p) => p.replaceAll(RegExp(r'/+'), '/');
  final entries = pubspecAssets(pubspec);
  for (final e in entries) {
    if (!e.startsWith('assets/')) bad.add('pubspec girdisi assets/ dışında: $e');
    final path = '${root.path}/$e';
    if (FileSystemEntity.isDirectorySync(path)) {
      for (final f in Directory(path).listSync(recursive: true).whereType<File>()) {
        files[norm(f.path)] = f;
      }
    } else if (File(path).existsSync()) {
      files[norm(path)] = File(path);
    } else {
      bad.add('pubspec girdisi yok: $e');
    }
  }
  final a = Directory('${root.path}/assets');
  if (a.existsSync()) {
    for (final f in a.listSync(recursive: true).whereType<File>()) {
      files[norm(f.path)] = f;
    }
  }

  // izin listesinin kendisi
  final extDir = norm('${root.path}/$kBundledDir/');
  final modDir = norm('${root.path}/assets/modules/');
  final byFile = <String, BundledForeign>{};
  final uids = <int>{};
  for (final b in bundled) {
    if (!kBundledFileName.hasMatch(b.file)) bad.add('izin listesi: dosya adı geçersiz: ${b.file}');
    if (!kBundledLicenses.contains(b.license)) bad.add('izin listesi ${b.file}: lisans izinli değil: ${b.license}');
    if (b.source.trim().isEmpty) bad.add('izin listesi ${b.file}: kaynak (depo ve işlem) boş');
    if (entryIssue(b) == BundledIssue.entry && kBundledFileName.hasMatch(b.file) && b.source.trim().isNotEmpty) {
      bad.add('izin listesi ${b.file}: girdi bozuk (özet biçimi, uid ya da sürüm)');
    }
    if (byFile.containsKey(b.file)) bad.add('izin listesi: yinelenen dosya ${b.file}');
    if (!uids.add(b.uid)) bad.add('izin listesi: yinelenen uid ${b.uid.toRadixString(16)} (${b.file})');
    byFile[b.file] = b;
    if (kBundledFileName.hasMatch(b.file) && !File('$extDir${b.file}').existsSync()) bad.add('izin listesi ${b.file}: klasörde yok');
  }
  if (bundled.isNotEmpty && !entries.any((e) => norm('$e/') == '$kBundledDir/')) bad.add('izin listesi dolu ama pubspec $kBundledDir/ içermiyor');

  final needles = [for (final k in authorKeys) latin1.decode(k)];
  for (final f in files.entries) {
    final path = f.key;
    final b = f.value.readAsBytesSync();
    final raw = latin1.decode(b);
    final ext = path.split('.').last.toLowerCase();
    final isText = _textExt.contains(ext);
    final inExt = path.startsWith(extDir);
    // ext/'te doğrudan duran ROM2 dosyası: izin listesiyle denetlenir; kendi biletindeki yazar anahtarı aranmaz
    var own = '';
    if (inExt) {
      final name = path.substring(extDir.length);
      if (!name.contains('/') && name.startsWith('.')) {
        // gizli dosya (.DS_Store gibi; Görev 7.6 M3): Flutter klasör varlığında paketlemez, ext/ kuralı aranmaz
      } else if (name.contains('/')) {
        bad.add('$path: $kBundledDir/ içinde alt klasör');
      } else if (!raw.startsWith('ROM2') || !name.endsWith('.romod')) {
        bad.add('$path: $kBundledDir/ içinde ROM2 değil (ya da .romod değil)');
      } else {
        final entry = byFile[name];
        if (entry == null) {
          bad.add('$path: izin listesinde yok (listede yok)');
        } else {
          own = b.length >= 80 ? latin1.decode(b.sublist(48, 80)) : '';
          final c = await checkBundled(entry, b, ourKey: ourKey);
          final why = switch (c.issue) {
            null => null,
            BundledIssue.open => 'checkOpenModule ${c.open?.name} (ok değil)',
            BundledIssue.fingerprint => 'yazar parmak izi listedekiyle aynı değil',
            BundledIssue.image => 'görüntü özeti kayıttakiyle aynı değil',
            BundledIssue.uid => 'uid kayıttakiyle aynı değil',
            BundledIssue.manifest => 'manifest geçerli değil (yok, geçersiz ya da ayrılmış ad)',
            BundledIssue.about => 'manifestte about yok (paket modunda zorunlu)',
            BundledIssue.version => 'manifestteki sürüm kayıttakiyle aynı değil',
            BundledIssue.license => 'lisans izinli değil',
            BundledIssue.entry || BundledIssue.notListed || BundledIssue.missing => 'liste girdisi bozuk',
          };
          if (why != null) bad.add('$path: $why');
        }
      }
    } else if (path.startsWith(modDir) && ext == 'romod' && !raw.startsWith('ROM1')) {
      bad.add('$path: assets/modules/ içinde ROM1 değil');
    }
    if (raw.startsWith('ROM2') && !(inExt && own.isNotEmpty)) bad.add('$path: ROM2 ile başlıyor');
    if (isText) {
      if (raw.contains('ROM2')) bad.add('$path: ROM2 geçiyor');
      if (RegExp(r'[0-9a-fA-F]{64}').hasMatch(raw)) bad.add('$path: 64+ onaltılık dizi');
      if (RegExp(r'[A-Za-z0-9+/]{44,}={0,2}').hasMatch(raw)) bad.add('$path: 32 bayttan uzun base64 benzeri dizi');
    }
    for (final n in needles) {
      if (n == own) continue;
      if (raw.contains(n)) bad.add('$path: yazar anahtarı geçiyor');
    }
    if (isText) {
      final low = raw.toLowerCase();
      for (final k in authorKeys) {
        if (low.contains(k.map((b) => b.toRadixString(16).padLeft(2, '0')).join())) bad.add('$path: yazar anahtarı (onaltılık) geçiyor');
      }
    }
  }
  return bad;
}

void main() {
  final v = jsonDecode(File('test/data/module_open_vectors.json').readAsStringSync()) as Map<String, dynamic>;
  final cases = (v['cases'] as List).cast<Map<String, dynamic>>();
  final fpLen = v['fp_len'] as int;
  final ours = hx(v['our_key'] as String);

  group('vektörler', () {
    for (final c in cases) {
      test(c['name'] as String, () async {
        final r = await checkOpenModule(hx(c['file'] as String), ourKey: ours);
        expect(r.result.name, c['result'], reason: '${c['note']}');
        if (c['result'] == 'ok') {
          final m = r.module!;
          expect(m.tag.map((b) => b.toRadixString(16).padLeft(2, '0')).join(), c['tag']);
          expect(watchFingerprint(m.authorHash, fpLen).replaceAll(' ', ''), c['fp']);
          expect(fullFingerprint(m.authorKey), c['full']);
        }
      });
    }
  });

  test('bizim anahtar varsayılanı pubkey.dart', () async {
    expect(Uint8List.fromList(signPublicKey), ours);
  });

  test('pk_edge', () {
    final edge = (v['pk_edge'] as List).cast<Map<String, dynamic>>();
    expect(edge.length, 72);
    for (final e in edge) {
      expect(edPublicKeyOk(hx(e['pk'] as String)), e['ok'], reason: e['pk'] as String);
    }
  });

  test('parmak izi uzunluğu', () {
    expect(watchFingerprintLength('0.2.0-dev20'), fpLen);
    expect(watchFingerprintLength('0.2.0-dev19'), 12);
    expect(watchFingerprintLength(null), 12);
  });

  test('etiket', () async {
    final f = hx(cases.firstWhere((c) => c['name'] == 'valid_a')['file'] as String);
    f.setRange(144 + 36, 144 + 40, [0x41, 0x7c, 0x01, 0x20]);
    expect((await checkOpenModule(f, ourKey: ours)).module!.label, 'A??');
    f.setRange(144 + 36, 144 + 40, [0x62, 0x31, 0x00, 0x00]);
    expect((await checkOpenModule(f, ourKey: ours)).module!.label, 'b1');
  });

  group('uygulama yazar görüntüsü ya da anahtarı gömmez', () {
    final keys = <Uint8List>[
      for (final c in cases)
        if (c['result'] == 'ok') hx(c['file'] as String).sublist(48, 80),
    ];

    List<File> files(String dir) => Directory(dir).existsSync() ? Directory(dir).listSync(recursive: true).whereType<File>().toList() : [];

    test('pubspec girdileri ve assets/ taraması temiz', () async {
      expect(keys, isNotEmpty);
      final spec = File('pubspec.yaml').readAsStringSync();
      expect(pubspecAssets(spec), contains('assets/modules/'));
      expect(await assetViolations(spec, Directory('.'), keys), isEmpty);
    });

    test('denetim kendini sınar: yabancı dizin, güvenilir yazar listesi ve listesiz paket dosyası yakalanır', () async {
      final tmp = Directory.systemTemp.createTempSync('varlik_');
      addTearDown(() => tmp.deleteSync(recursive: true));
      Directory('${tmp.path}/assets/modules').createSync(recursive: true);
      Directory('${tmp.path}/yabanci').createSync();
      File('${tmp.path}/yabanci/x.romod').writeAsBytesSync(utf8.encode('ROM2....'));
      final hex = keys.first.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
      File('${tmp.path}/assets/guvenilir.json').writeAsStringSync('{"yazarlar": ["$hex"]}');
      File('${tmp.path}/assets/modules/a.romod').writeAsBytesSync([...utf8.encode('ROM1'), ...keys[1]]);
      // paket klasöründe listesiz (gerçek liste boş) ROM2 dosyası; bileti yazar anahtarını taşır
      Directory('${tmp.path}/assets/modules/ext').createSync();
      File('${tmp.path}/assets/modules/ext/p.romod').writeAsBytesSync([...utf8.encode('ROM2'), ...List.filled(44, 0), ...keys[0], ...List.filled(64, 0)]);
      File('${tmp.path}/assets/modules/b.romod').writeAsBytesSync(utf8.encode('ROM2....'));
      const spec = 'flutter:\n  assets:\n    - assets/modules/\n    - yabanci/\n';
      final bad = await assetViolations(spec, tmp, keys);
      expect(bad.any((e) => e.contains('assets/ dışında')), true, reason: '$bad');
      expect(bad.any((e) => e.contains('yabanci/x.romod') && e.contains('ROM2')), true, reason: '$bad');
      expect(bad.any((e) => e.contains('guvenilir.json') && e.contains('64+')), true, reason: '$bad');
      expect(bad.any((e) => e.contains('guvenilir.json') && e.contains('anahtar')), true, reason: '$bad');
      expect(bad.any((e) => e.contains('a.romod') && e.contains('anahtar')), true, reason: '$bad');
      expect(bad.any((e) => e.contains('ext/p.romod') && e.contains('listede yok')), true, reason: '$bad');
      expect(bad.any((e) => e.contains('ext/p.romod') && e.contains('ROM2 ile başlıyor')), true, reason: 'listesiz dosya eski kurallardan muaf değil: $bad');
      expect(bad.any((e) => e.contains('ext/p.romod') && e.contains('yazar anahtarı')), true, reason: '$bad');
      expect(bad.any((e) => e.contains('modules/b.romod') && e.contains('ROM1 değil')), true, reason: '$bad');
      expect(bad.any((e) => e.contains('modules/b.romod') && e.contains('ROM2 ile başlıyor')), true, reason: '$bad');
      expect(await assetViolations('flutter:\n  assets:\n    - assets/modules/\n', Directory('${tmp.path}/yok'), keys), isNotEmpty);
    });

    test('assets/modules/*.romod ROM1 ve bizim anahtarla', () {
      final mods = files('assets/modules').where((f) => f.path.endsWith('.romod')).toList();
      expect(mods, isNotEmpty);
      for (final f in mods) {
        final b = f.readAsBytesSync();
        expect(String.fromCharCodes(b.sublist(0, 4)), 'ROM1', reason: f.path);
        expect(ModuleBundle.parse(b), isNotNull, reason: f.path);
      }
    });

    test('pubspec varlık listesi', () {
      final lines = File('pubspec.yaml').readAsLinesSync().where((l) => !l.trimLeft().startsWith('#'));
      for (final l in lines.where((l) => l.contains('.romod'))) {
        expect(l.contains('assets/modules/') || l.contains('test/'), true, reason: l);
      }
    });

    test('lib/ taraması', () {
      for (final f in files('lib').where((f) => f.path.endsWith('.dart'))) {
        final s = f.readAsStringSync();
        final name = f.path.split('/').last;
        if (name != 'module_import.dart') expect(s.contains('ROM2'), false, reason: f.path);
        final low = s.toLowerCase();
        final keysHex = [for (final k in keys) k.map((b) => b.toRadixString(16).padLeft(2, '0')).join()];
        for (final k in keysHex) {
          expect(low.contains(k), false, reason: f.path);
        }
        if (name == 'pubkey.dart') continue;
        expect(RegExp(r'[0-9a-fA-F]{64}').hasMatch(s), false, reason: '${f.path}: 64+ onaltılık');
        // 32 ya da daha uzun bayt listesi: art arda 32 sayı sabiti
        expect(
          RegExp(r'(?:\b(?:0x[0-9a-fA-F]{1,2}|\d{1,3})\s*,\s*){31}\b(?:0x[0-9a-fA-F]{1,2}|\d{1,3})\b').hasMatch(s),
          false,
          reason: '${f.path}: 32+ baytlık liste',
        );
      }
    });

    test('pubkey.dart pubkey.h ile aynı', () {
      final h = File('../watch/firmware/src/core/pubkey.h').readAsStringSync();
      final nums = RegExp(r'0x([0-9A-Fa-f]{2})').allMatches(h.split('{').last).map((m) => int.parse(m[1]!, radix: 16)).toList();
      expect(nums, signPublicKey);
    });
  });
}
