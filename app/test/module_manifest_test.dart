// Görev 7.4: Dart manifest okuyucusu ortak vektörlere bağlı (test/data/module_manifest_vectors.json, Görev 7.3).
// Beklenen her sonuç Python okuyucu yolundan (modmanifest.read / read_json) gelir. "tool" ve "check" sütunları ile
// names/authors "ok" sütunu katı yolun (araç) kararıdır; Dart onları sınamaz.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ble91/kernel/module_import.dart';
import 'package:ble91/kernel/module_manifest.dart';

Uint8List hx(String s) => Uint8List.fromList([for (var i = 0; i < s.length; i += 2) int.parse(s.substring(i, i + 2), radix: 16)]);

/// Python'daki mm_js(m, ascii_=True) gibi: anahtarlar sıralı, boşluksuz, ASCII dışı \uXXXX.
Uint8List mmJs(Map<String, Object?> m) {
  final keys = m.keys.toList()..sort();
  final s = jsonEncode({for (final k in keys) k: m[k]});
  final out = StringBuffer();
  for (final c in s.codeUnits) {
    out.write(c > 0x7e ? '\\u${c.toRadixString(16).padLeft(4, '0')}' : String.fromCharCode(c));
  }
  return Uint8List.fromList(ascii.encode(out.toString()));
}

const Map<String, Object?> mmMin = {
  'manifest': 1,
  'uid': 0x12345678,
  'label': 'TT',
  'slot': 5,
  'flags': 0,
  'name': {'en': 'Test'},
  'author': 'Bob',
};

/// Okuyucu sonucu Python'daki status adıyla: valid / reserved / invalid / none.
String status((ModManifest?, ManifestIssue) r) => switch (r.$2) {
  ManifestIssue.ok => 'valid',
  ManifestIssue.reserved => 'reserved',
  ManifestIssue.none => 'none',
  _ => 'invalid',
};

void expectSame((ModManifest?, ManifestIssue) r, Map<String, dynamic> c, {Uint8List? block}) {
  final why = '${c['name']}: ${c['note'] ?? c['reason']}';
  expect(status(r), c['result'], reason: why);
  final m = r.$1;
  if (c['result'] != 'valid') {
    expect(m, isNull, reason: why);
    expect(c['settings_ok'], isNull, reason: why);
    return;
  }
  expect(m, isNotNull, reason: why);
  expect(!m!.settingsDropped, c['settings_ok'], reason: why);
  // Alanlar ve sıraları (dil nesneleri en, tr, de; ayar alanları Python'daki sırayla) birebir.
  expect(jsonEncode(m.toMap()), jsonEncode(c['manifest']), reason: why);
  if (block != null) {
    // Önbellek için ham metin: bloktaki baytlar yeniden yazılmadan.
    expect(utf8.encode(m.json), block, reason: why);
  }
}

void main() {
  final v = jsonDecode(File('test/data/module_manifest_vectors.json').readAsStringSync()) as Map<String, dynamic>;
  List<Map<String, dynamic>> sec(String k) => (v[k] as List).cast<Map<String, dynamic>>();

  test('vektör dosyasının bölümleri dolu', () {
    expect(sec('names').length, 35);
    expect(sec('authors').length, 42);
    expect(sec('github').length, 15);
    expect(sec('skeleton').length, 21);
    expect(sec('manifests').length, 94);
    expect(sec('images').length, 43);
  });

  group('manifests (read_json)', () {
    for (final c in sec('manifests')) {
      test(c['name'] as String, () {
        final js = hx(c['json'] as String);
        expectSame(ModManifest.fromBytes(js), c, block: js);
      });
    }
  });

  group('images (read)', () {
    for (final c in sec('images')) {
      test(c['name'] as String, () async {
        final file = hx(c['file'] as String);
        final img = Uint8List.sublistView(file, 144);
        final why = '${c['name']}: ${c['reason']}';
        // locate: ham sonuç, yerleşim denetimi yok.
        final loc = locateManifest(img);
        final want = c['locate'] as List?;
        expect(loc == null ? null : [loc.$1, loc.$2], want, reason: why);
        // Doğrudan görüntüden.
        expectSame(ModManifest.fromImage(img), c);
        if (c['result'] == 'valid') {
          final m = ModManifest.fromImage(img).$1!;
          expect(utf8.encode(m.json), img.sublist(want![0] as int, (want[0] as int) + (want[1] as int)), reason: why);
        }
        // Faz 4 denetimi ve OpenModule.manifest: yalnız ok sonrası okunur.
        final p = await checkOpenModule(file);
        expect(p.result.name, c['open'], reason: why);
        final mod = p.module;
        if (c['open'] == 'ok') {
          expectSame(mod!.manifest, c);
          expect(mod.reservedName, c['result'] == 'reserved', reason: why);
        } else if (mod != null) {
          expect(mod.manifest, (null, ManifestIssue.none), reason: why);
          expect(mod.reservedName, false, reason: why);
        }
      });
    }
  });

  group('names (okuyucu: read, clean)', () {
    for (final c in sec('names')) {
      test(jsonEncode(c['s']), () {
        final r = ModManifest.fromBytes(
          mmJs({
            ...mmMin,
            'name': {'en': c['s']},
          }),
        );
        expect(status(r), c['read']);
        expect(r.$1?.name?['en'], c['clean']);
        if (r.$1 != null && c['clean'] == null) {
          // Ad yok: uygulama başlıktaki 2 harfe döner.
          expect(r.$1!.name, isNull);
          expect(r.$1!.nameFor('tr'), isNull);
        }
      });
    }
  });

  group('authors (okuyucu: reserved, read)', () {
    for (final c in sec('authors')) {
      test(jsonEncode(c['s']), () {
        expect(reservedAuthor(c['s'] as String), c['reserved']);
        final r = ModManifest.fromBytes(mmJs({...mmMin, 'author': c['s']}));
        expect(status(r), c['read']);
        if (c['read'] == 'valid') expect(r.$1!.author, c['s']);
      });
    }
  });

  group('github (kural iki yolda aynı; okuyucudan)', () {
    for (final c in sec('github')) {
      test(jsonEncode(c['s']), () {
        final r = ModManifest.fromBytes(mmJs({...mmMin, 'github': c['s']}));
        expect(status(r), c['ok'] == true ? 'valid' : 'invalid');
        if (c['ok'] == true) expect(r.$1!.github, c['s']);
      });
    }
  });

  group('skeleton', () {
    for (final c in sec('skeleton')) {
      test('${jsonEncode(c['a'])} ${jsonEncode(c['b'])}', () {
        expect(authorSkeleton(c['a'] as String), c['ska']);
        expect(authorSkeleton(c['b'] as String), c['skb']);
        expect(authorSkeleton(c['a'] as String) == authorSkeleton(c['b'] as String), c['same']);
      });
    }
  });

  group('manifest yalnız checkOpenModule ok sonrası okunur', () {
    Uint8List file(String name) => hx(sec('images').firstWhere((c) => c['name'] == name)['file'] as String);

    test('imza bozuk: geçerli manifest okunmaz', () async {
      final f = file('good');
      expect(ModManifest.fromImage(Uint8List.sublistView(f, 144)).$2, ManifestIssue.ok);
      f[100] ^= 1; // imza baytı
      final p = await checkOpenModule(f);
      expect(p.result, OpenCheck.sig);
      expect(p.module!.manifest, (null, ManifestIssue.none));
    });

    test('özet tutmuyor: ayrılmış ad engeli de çıkmaz', () async {
      final f = file('reserved_author');
      expect(ModManifest.fromImage(Uint8List.sublistView(f, 144)).$2, ManifestIssue.reserved);
      f[144 + 30] ^= 1; // görüntü baytı, özet tutmaz
      final p = await checkOpenModule(f);
      expect(p.result, OpenCheck.hash);
      expect(p.module!.manifest, (null, ManifestIssue.none));
      expect(p.module!.reservedName, false);
    });

    // Düzeltme 1 (K1): manifest ok kararı anında denetlenen baytlardan okunur; çağıranın tamponu sonra değişse de
    // sonuç değişmez.
    test('ok sonrası tampon değişir: manifest etkilenmez', () async {
      final c = sec('images').firstWhere((c) => c['name'] == 'good');
      final f = file('good');
      final p = await checkOpenModule(f);
      expect(p.result, OpenCheck.ok);
      final m = p.module!;
      final (start, n) = locateManifest(Uint8List.sublistView(f, 144))!;
      for (var i = 144; i < f.length; i++) {
        f[i] = 0; // bütün görüntü sıfırlanır (manifest bloğu dahil)
      }
      expect(m.image[start + 1], 0, reason: 'görüntü çağıranın tamponunun görünümü');
      expect(ModManifest.fromImage(m.image), (null, ManifestIssue.none), reason: 'tampondan yeniden okunsa blok yok');
      final r = m.manifest;
      expect(r.$2, ManifestIssue.ok);
      expect(jsonEncode(r.$1!.toMap()), jsonEncode(c['manifest']));
      expect(utf8.encode(r.$1!.json).length, n);
    });

    test('ok sonrası ayrılmış adlı blok silinir: ayrılmış ad engeli kalır', () async {
      final f = file('reserved_author');
      final p = await checkOpenModule(f);
      expect(p.result, OpenCheck.ok); // manifest burada okunmaz; ilk bakış tampon değiştikten sonra
      final img = Uint8List.sublistView(f, 144);
      final (start, n) = locateManifest(img)!;
      for (var i = start; i < start + n; i++) {
        img[i] = 0x20;
      }
      expect(p.module!.manifest, (null, ManifestIssue.reserved));
      expect(p.module!.reservedName, true);
    });
  });

  group('fromJson (önbellek yolu: başlık değerleriyle)', () {
    final good = sec('images').firstWhere((c) => c['name'] == 'good');
    final img = Uint8List.sublistView(hx(good['file'] as String), 144);
    final js = ModManifest.fromImage(img).$1!.json;

    test('aynı kimlik: geçerli, ad ve dil seçimi', () {
      final r = ModManifest.fromJson(js, uid: 1195463233, label: 'GA', slot: 15, flags: 0);
      expect(r.$2, ManifestIssue.ok);
      final m = r.$1!;
      expect(jsonEncode(m.toMap()), jsonEncode(good['manifest']));
      expect(m.nameFor('tr'), 'Garaj');
      expect(m.nameFor('de'), 'Garage');
      expect(m.nameFor('en'), 'Garage');
      expect(m.nameFor('fr'), 'Garage');
      expect(m.nameFor('tr_TR'), 'Garaj');
      expect(langPick(m.about, 'de'), 'Opens the garage door.');
      expect(langPick(m.keys[0].text, 'tr'), 'Aç');
      expect(m.json, js);
    });

    test('kimlik başlıkla tutmuyor: geçersiz', () {
      expect(ModManifest.fromJson(js, uid: 1195463234, label: 'GA', slot: 15, flags: 0), (null, ManifestIssue.identity));
      expect(ModManifest.fromJson(js, uid: 1195463233, label: 'GB', slot: 15, flags: 0), (null, ManifestIssue.identity));
      expect(ModManifest.fromJson(js, uid: 1195463233, label: 'GA', slot: 14, flags: 0), (null, ManifestIssue.identity));
      expect(ModManifest.fromJson(js, uid: 1195463233, label: 'GA', slot: 15, flags: 1), (null, ManifestIssue.identity));
    });

    test('ayrılmış ad kimlikten önce', () {
      final r = ModManifest.fromJson('{"author":"BLE91"}', uid: 1, label: 'XX', slot: 5, flags: 0);
      expect(r, (null, ManifestIssue.reserved));
    });
  });

  test('ayar modeli', () {
    final good = sec('images').firstWhere((c) => c['name'] == 'good');
    final m = ModManifest.fromImage(Uint8List.sublistView(hx(good['file'] as String), 144)).$1!;
    final s = m.settings!;
    expect(s.map((e) => e.type), ['bool', 'int', 'choice']);
    expect(s[0].defaultValue, true);
    expect((s[1].min, s[1].max, s[1].step, s[1].defaultValue), (0, 60, 5, 10));
    expect(s[1].unit, {'en': 's'});
    expect(s[2].options, [
      {'en': 'Left'},
      {'en': 'Right', 'tr': 'Sağ'},
    ]);
    expect(m.keys.map((k) => k.key), ['A', 'L_LONG']);
    expect(m.minKernel, '0.2.0-dev20');
    expect(m.version, '1.0.2');
  });

  // Vektör dışı ek durumlar: Dart jsonDecode "-0"ı tam sayı 0 okur, okuyucu dizgi dışındaki "-0"ı double'a çevirir.
  // Beklenenler 23 Aralık 2026'da modmanifest.read_json ile hesaplandı (status, settings_dropped).
  group('"-0" çevirisi (Python read_json sonucu)', () {
    const base = r'{"author":"Bob","flags":0,"label":"TT","manifest":1,"name":{"en":"Test"},"slot":5,"uid":305419896';
    const rest = r'"author":"Bob","label":"TT","manifest":1,"name":{"en":"Test"},"slot":5,"uid":305419896}';
    const cases = <(String, String, String, bool)>[
      ('dizgide -0', '$base,"x":"-0"}', 'valid', false),
      ('kaçışlı tırnaktan sonra dizgide -0', '$base,"x":"a\\"-0"}', 'valid', false),
      ('kesirli ve üslü -0', '$base,"x":[-0.5,-0e1,-0E+1,-0.0]}', 'valid', false),
      (
        'ayar varsayılanı -0: ayarlar düşer',
        '$base,"settings":[{"default":-0,"id":1,"label":{"en":"D"},"max":5,"min":-5,"step":1,"type":"int"}]}',
        'valid',
        true,
      ),
      ('ayar min -0: ayarlar düşer', '$base,"settings":[{"default":0,"id":1,"label":{"en":"D"},"max":5,"min":-0,"step":1,"type":"int"}]}', 'valid', true),
      ('boşluklu -0 yuvada', r'{"author":"Bob","flags":0,"label":"TT","manifest":1,"name":{"en":"Test"},"slot": -0 ,"uid":305419896}', 'invalid', false),
      ('-00 JSON değil', '$base,"x":-00}', 'invalid', false),
      ('iç içe -0', '$base,"x":{"a":[-0,{"b":"-0"}]}}', 'valid', false),
      ('ters bölüyle biten dizgiden sonra bayrak -0', '{"a":"x\\\\","flags":-0,$rest', 'invalid', false),
      ('kaçışlı tırnakla biten dizgiden sonra bayrak -0', '{"a":"q\\"","flags":-0,$rest', 'invalid', false),
      ('ters bölüyle biten dizgiden sonra bayrak 0', '{"a":"x\\\\","flags":0,$rest', 'valid', false),
      // Düzeltme 1: üs işaretindeki "-0" sayı değil; karar bütün sayı belirteci üzerinden.
      ('üs 1e-0', '$base,"x":1e-0}', 'valid', false),
      ('üs 1E-0', '$base,"x":1E-0}', 'valid', false),
      ('üs 2.5e-0', '$base,"x":2.5e-0}', 'valid', false),
      ('üs 2e-05', '$base,"x":2e-05}', 'valid', false),
      ('üs -0E-0 ve -0e-0', '$base,"x":[-0E-0,-0e-0]}', 'valid', false),
      ('dizide üs ve -0 karışık', '$base,"x":[1e-0,-0,2E-0,-0]}', 'valid', false),
      ('anahtar "-0" ve değer -0', '$base,"-0":-0}', 'valid', false),
      ('kaçışlı tırnaktan sonra dizgide -0 ve 1e-0', '$base,"x":"a\\"-0 1e-0"}', 'valid', false),
      ('ayar alt alanında 1e-0: ayarlar kalır', '$base,"settings":[{"default":true,"id":1,"label":{"en":"B"},"type":"bool","x":1e-0}]}', 'valid', false),
      ('ayar alt alanında -0: ayarlar kalır', '$base,"settings":[{"default":true,"id":1,"label":{"en":"B"},"type":"bool","x":-0}]}', 'valid', false),
      ('bayrak 1e-0: double', r'{"author":"Bob","flags":1e-0,"label":"TT","manifest":1,"name":{"en":"Test"},"slot":5,"uid":305419896}', 'invalid', false),
      ('-0-0 JSON değil', '$base,"x":-0-0}', 'invalid', false),
      ('1e- JSON değil', '$base,"x":1e-}', 'invalid', false),
      ('-0e JSON değil', '$base,"x":-0e}', 'invalid', false),
    ];
    for (final (name, js, want, dropped) in cases) {
      test(name, () {
        final r = ModManifest.fromBytes(Uint8List.fromList(utf8.encode(js)));
        expect(status(r), want, reason: js);
        if (want == 'valid') {
          expect(r.$1!.settingsDropped, dropped, reason: js);
          expect(r.$1!.json, js);
        }
      });
    }
  });

  group('ayrılmış ad ve üs işaretindeki -0 (Python read_json: reserved)', () {
    for (final x in ['1e-0', '1E-0']) {
      test(x, () {
        final js = '{"author":"BLE91","flags":0,"label":"TT","manifest":1,"name":{"en":"Test"},"slot":5,"uid":305419896,"x":$x}';
        expect(ModManifest.fromBytes(Uint8List.fromList(utf8.encode(js))), (null, ManifestIssue.reserved));
      });
    }
  });

  test('yeni paket yok: module_manifest.dart yalnız dart: kitaplıkları kullanır', () {
    final src = File('lib/kernel/module_manifest.dart').readAsStringSync();
    final imports = RegExp(r'''^import\s+'([^']+)';''', multiLine: true).allMatches(src).map((m) => m[1]!).toList();
    expect(imports, isNotEmpty);
    expect(imports.every((i) => i.startsWith('dart:')), true, reason: '$imports');
  });
}
