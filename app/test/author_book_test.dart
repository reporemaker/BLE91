// Güvenilen yazar hafızası (kullanıcı kararı 6, 23 Aralık 2026): tam anahtar, üç durum, ad yok, liste ekranı yok, cihaza
// özel (SharedPreferences 'authors'). Yalnız saat kurulumu doğruladıktan sonra yazılır.
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as hash;
import 'package:flutter_test/flutter_test.dart';
import 'package:ble91/app/author_book.dart';
import 'package:ble91/app/manifest_cache.dart';
import 'package:shared_preferences/shared_preferences.dart';

Uint8List key(int seed) => Uint8List.fromList([for (var i = 0; i < 32; i++) (seed * 7 + i) & 0xff]);
Uint8List tagOf(Uint8List pk) => Uint8List.fromList(hash.sha256.convert(pk).bytes.sublist(0, 8));

Future<SharedPreferences> prefs([Map<String, Object> v = const {}]) async {
  SharedPreferences.setMockInitialValues(v);
  return SharedPreferences.getInstance();
}

void main() {
  test('yeni yazar, hatırlanınca tanıdık', () async {
    final b = AuthorBook(await prefs());
    expect(b.status(key(1), 0x11), AuthorStatus.newAuthor);
    await b.remember(key(1), 0x11);
    expect(b.status(key(1), 0x11), AuthorStatus.known);
    expect(b.status(key(1), 0x22), AuthorStatus.known, reason: 'aynı yazarın başka modu');
    expect(b.status(key(2), 0x33), AuthorStatus.newAuthor);
  });

  test('yazar değişmiş: hafızadaki uid başka anahtarla geçiyor', () async {
    final b = AuthorBook(await prefs());
    await b.remember(key(1), 0x11);
    expect(b.status(key(2), 0x11), AuthorStatus.changed);
  });

  test('yazar değişmiş: saatteki aynı uid başka yazar etiketiyle kurulu (Y I)', () async {
    final b = AuthorBook(await prefs());
    expect(b.status(key(1), 0x11, watchTagForUid: tagOf(key(2))), AuthorStatus.changed);
    expect(b.status(key(1), 0x11, watchTagForUid: tagOf(key(1))), AuthorStatus.newAuthor, reason: 'etiket aynı, hafıza boş');
    await b.remember(key(1), 0x11);
    expect(b.status(key(1), 0x11, watchTagForUid: tagOf(key(2))), AuthorStatus.changed, reason: 'tanıdık anahtar ama saatteki başka');
    expect(b.status(key(1), 0x11, watchTagForUid: tagOf(key(1))), AuthorStatus.known);
  });

  test('uid yeni yazara geçince eski yazar o uid için "değişmiş" olur', () async {
    final b = AuthorBook(await prefs());
    await b.remember(key(1), 0x11);
    await b.remember(key(2), 0x11); // kullanıcı eskisini kaldırıp yenisini saatte onayladı
    expect(b.status(key(2), 0x11), AuthorStatus.known);
    expect(b.status(key(1), 0x11), AuthorStatus.changed);
    expect(b.status(key(1), 0x22), AuthorStatus.known, reason: 'eski yazar yine tanıdık');
  });

  test('kalıcılık: aynı tercihlerle yeni hafıza aynısını bilir; JSON biçimi', () async {
    final p = await prefs();
    await AuthorBook(p).remember(key(3), 0x44454E31);
    final again = AuthorBook(p);
    expect(again.status(key(3), 0x44454E31), AuthorStatus.known);
    final j = jsonDecode(p.getString('authors')!) as List;
    expect(j, hasLength(1));
    final e = j.single as Map<String, dynamic>;
    expect(e['pk'], key(3).map((v) => v.toRadixString(16).padLeft(2, '0')).join());
    expect(e['uids'], [0x44454E31]);
    expect(e['first'], isA<int>());
  });

  test('keyForTag: kurulu modun tam parmak izi için anahtar', () async {
    final b = AuthorBook(await prefs());
    expect(b.keyForTag(tagOf(key(1))), isNull);
    await b.remember(key(1), 0x11);
    expect(b.keyForTag(tagOf(key(1))), key(1));
    expect(b.keyForTag(tagOf(key(2))), isNull);
    expect(b.keyForTag(Uint8List(3)), isNull, reason: 'yanlış boy');
  });

  test('bozuk JSON boş sayılır; sonraki hatırlama üzerine yazar', () async {
    for (final bad in ['{', '"x"', '[1,2]', '[{"pk":"zz","uids":[1],"first":0}]', '{"pk":1}', '[{"pk":"${'ab' * 32}","uids":"x","first":0}]']) {
      final p = await prefs({'authors': bad});
      final b = AuthorBook(p);
      expect(b.status(key(1), 1), AuthorStatus.newAuthor, reason: bad);
      await b.remember(key(1), 1);
      expect(AuthorBook(p).status(key(1), 1), AuthorStatus.known, reason: bad);
    }
    // bozuk girdi atlanır, sağlam olan kalır
    final good = key(5).map((v) => v.toRadixString(16).padLeft(2, '0')).join();
    final b = AuthorBook(await prefs({'authors': '[{"pk":"$good","uids":[7],"first":1},{"pk":"kısa"}]'}));
    expect(b.status(key(5), 7), AuthorStatus.known);
  });

  test('en çok 64 yazar: en eskisi düşer', () async {
    final p = await prefs();
    final b = AuthorBook(p);
    for (var i = 0; i < 65; i++) {
      await b.remember(key(i), 0x1000 + i);
    }
    expect((jsonDecode(p.getString('authors')!) as List), hasLength(64));
    expect(b.status(key(0), 0x5000), AuthorStatus.newAuthor, reason: 'ilk yazar düştü');
    expect(b.status(key(1), 0x5000), AuthorStatus.known);
    expect(b.status(key(64), 0x1000 + 64), AuthorStatus.known);
    // var olan yazarı yeniden hatırlamak sayıyı artırmaz, onu sona (son kullanılan) taşır
    await b.remember(key(1), 0x9999);
    expect((jsonDecode(p.getString('authors')!) as List), hasLength(64));
    await b.remember(key(100), 0x7777);
    expect(b.status(key(1), 0x5000), AuthorStatus.known, reason: 'az önce kurulan yazar düşmez');
    expect(b.status(key(2), 0x5000), AuthorStatus.newAuthor, reason: 'en uzun süredir kurulmayan düştü');
  });

  faz7();
}

// Görev 7.5: hafıza adı ve GitHub adını da tutar; beş durum; ad benzerliği iskeletle (module_manifest.dart authorSkeleton).
void faz7() {
  group('ad bağlama (Faz 7)', () {
    test('beş durum: tanıdık, adı değişmiş, ad başka anahtarda, yazar değişmiş, yeni', () async {
      final b = AuthorBook(await prefs());
      await b.remember(key(1), 0x11, name: 'Ayse K.', github: 'ayse-k');
      expect(b.status(key(1), 0x11, name: 'Ayse K.'), AuthorStatus.known);
      expect(b.status(key(1), 0x22, name: 'Ayse Kaya'), AuthorStatus.nameChanged);
      expect(b.previousName(key(1)), 'Ayse K.');
      expect(b.status(key(2), 0x33, name: 'Ayse K.'), AuthorStatus.nameTaken);
      expect(b.nameOwner('Ayse K.'), 'Ayse K.');
      expect(b.status(key(2), 0x11, name: 'Bob'), AuthorStatus.changed, reason: 'aynı uid başka anahtar: en güçlü uyarı');
      expect(b.status(key(2), 0x11, name: 'Ayse K.'), AuthorStatus.changed, reason: 'yazar değişmiş, ad taklidinden önce gelir');
      expect(b.status(key(2), 0x33, name: 'Bob'), AuthorStatus.newAuthor);
      expect(b.status(key(2), 0x33), AuthorStatus.newAuthor, reason: 'manifestsiz dosya: ad yok');
      expect(b.status(key(1), 0x11), AuthorStatus.known, reason: 'manifestsiz dosya tanıdık anahtarla: ad karşılaştırılmaz');
      expect(b.status(key(1), 0x11, name: 'Ayse K.', watchTagForUid: tagOf(key(2))), AuthorStatus.changed);
    });

    test('iskelet benzerliği: "Ayse" ile "Ays3" ve "AYSE" ad başka anahtarda sayılır', () async {
      final b = AuthorBook(await prefs());
      await b.remember(key(1), 0x11, name: 'Ayse');
      for (final n in ['Ays3', 'AYSE', 'a.y.s.e', 'Ay5e']) {
        expect(b.status(key(2), 0x22, name: n), AuthorStatus.nameTaken, reason: n);
        expect(b.nameOwner(n), 'Ayse', reason: n);
      }
      expect(b.status(key(2), 0x22, name: 'Ayla'), AuthorStatus.newAuthor);
      expect(b.nameOwner('Ayla'), isNull);
      expect(b.nameOwner('Ays3', except: key(1)), isNull, reason: 'kendi anahtarı sayılmaz');
      expect(b.status(key(1), 0x11, name: 'Ays3'), AuthorStatus.nameChanged, reason: 'aynı anahtar: yazım farkı ad değişimi');
    });

    // Görev 7.7 kararı B (kullanıcı, 24 Aralık 2026): tanıdık anahtar, hafızada başka anahtara ait bir adı alırsa uyarı.
    test('B: tanıdık anahtar başka anahtarın adını (ya da iskeletini) alırsa nameChangedTaken; yalnız farklıysa nameChanged', () async {
      final b = AuthorBook(await prefs());
      await b.remember(key(1), 0x11, name: 'Mert Demir');
      await b.remember(key(2), 0x22, name: 'Ayse Kaya');
      expect(b.status(key(1), 0x11, name: 'Ayse Kaya'), AuthorStatus.nameChangedTaken);
      expect(b.status(key(1), 0x11, name: 'Ays3 Kaya'), AuthorStatus.nameChangedTaken, reason: 'iskelet benzerliği');
      expect(b.status(key(1), 0x11, name: 'AYSE KAYA'), AuthorStatus.nameChangedTaken);
      expect(b.previousName(key(1)), 'Mert Demir', reason: 'cümledeki eski ad: bu anahtarın hafızadaki adı');
      expect(b.status(key(1), 0x11, name: 'Mert Yilmaz'), AuthorStatus.nameChanged, reason: 'yeni ad kimsede yok: bilgi');
      expect(b.status(key(1), 0x11, name: 'Mert Demir'), AuthorStatus.known);
      expect(b.status(key(1), 0x11, name: 'Mert Dem1r'), AuthorStatus.nameChanged, reason: 'kendi eski adına benzer: başka anahtarın değil');
      expect(b.status(key(1), 0x33, name: 'Ayse Kaya'), AuthorStatus.nameChangedTaken, reason: 'yeni modu da olsa anahtar tanıdık');
      expect(b.status(key(1), 0x22, name: 'Ayse Kaya'), AuthorStatus.changed, reason: 'aynı uid başka anahtarda: yazar değişmiş önce gelir');
    });

    test('adı hafızada olmayan tanıdık anahtar başka anahtarın adını alırsa nameTaken (eski ad bilinmiyor)', () async {
      final b = AuthorBook(await prefs());
      await b.remember(key(1), 0x11); // manifestsiz kurulum: ad yok
      await b.remember(key(2), 0x22, name: 'Ayse Kaya');
      expect(b.status(key(1), 0x11, name: 'Ayse Kaya'), AuthorStatus.nameTaken);
      expect(b.nameOwner('Ayse Kaya', except: key(1)), 'Ayse Kaya');
      expect(b.status(key(1), 0x11, name: 'Bob'), AuthorStatus.known, reason: 'ad kimsede yok: eskisi gibi tanıdık');
    });

    test('ad yalnız verilince yazılır; manifestsiz kurulum eski adı silmez; GitHub adı adla birlikte güncellenir', () async {
      final p = await prefs();
      final b = AuthorBook(p);
      expect(b.previousName(key(1)), isNull);
      await b.remember(key(1), 0x11);
      expect(b.previousName(key(1)), isNull);
      expect(b.status(key(1), 0x11, name: 'Ayse'), AuthorStatus.known, reason: 'hafızada ad yok: değişmiş denmez');
      await b.remember(key(1), 0x11, name: 'Ayse', github: 'ayse-k');
      await b.remember(key(1), 0x22);
      expect(b.previousName(key(1)), 'Ayse');
      expect(b.previousGithub(key(1)), 'ayse-k');
      await b.remember(key(1), 0x22, name: 'Ayse');
      expect(b.previousGithub(key(1)), isNull, reason: 'yeni manifestte GitHub adı yok');
      final e = (jsonDecode(p.getString('authors')!) as List).single as Map<String, dynamic>;
      expect(e['name'], 'Ayse');
      expect(e.containsKey('github'), isFalse);
      expect(e['uids'], [0x11, 0x22]);
    });

    test('ad alanı olmayan eski JSON okunur; bozuk ad alanı kaydı düşürmez', () async {
      final h1 = key(1).map((v) => v.toRadixString(16).padLeft(2, '0')).join();
      final h2 = key(2).map((v) => v.toRadixString(16).padLeft(2, '0')).join();
      final b = AuthorBook(await prefs({'authors': '[{"pk":"$h1","uids":[7],"first":1},{"pk":"$h2","uids":[8],"first":2,"name":5,"github":[]}]'}));
      expect(b.status(key(1), 7, name: 'Ayse'), AuthorStatus.known);
      expect(b.previousName(key(1)), isNull);
      expect(b.status(key(2), 8), AuthorStatus.known);
      expect(b.previousName(key(2)), isNull);
      expect(b.nameOwner('5'), isNull);
    });

    test('64 sınırı adlarla: düşen yazarın adı artık başka anahtarda sayılmaz', () async {
      final p = await prefs();
      final b = AuthorBook(p);
      for (var i = 0; i < 65; i++) {
        await b.remember(key(i), 0x1000 + i, name: 'Yazar$i');
      }
      expect((jsonDecode(p.getString('authors')!) as List), hasLength(64));
      expect(b.nameOwner('Yazar0'), isNull, reason: 'ilk yazar düştü');
      expect(b.status(key(200), 0x5000, name: 'Yazar0'), AuthorStatus.newAuthor);
      expect(b.status(key(200), 0x5000, name: 'Yazar64'), AuthorStatus.nameTaken);
    });
  });

  group('ManifestCache (Faz 7)', () {
    const garaj = '{"author":"Ayse K.","flags":0,"label":"GA","manifest":1,"name":{"en":"Garage","tr":"Garaj"},"slot":15,"uid":1195463233}';
    const uidG = 1195463233;
    final tg = tagOf(key(1));
    Future<void> putG(ManifestCache c, {int uid = uidG, int time = 2000, Uint8List? tag, String json = garaj, ForeignSource src = ForeignSource.file}) =>
        c.put(uid, tag ?? tg, time, json, src, label: 'GA', slot: 15, flags: 0);

    test('aynı uid + yazar etiketi + bilet zamanı: manifest; başka zaman ya da başka etiket: yok', () async {
      final p = await prefs();
      final c = ManifestCache(p);
      expect(c.lookup(uidG, tg, 2000), isNull);
      await putG(c);
      expect(c.lookup(uidG, tg, 2000)!.nameFor('tr'), 'Garaj');
      expect(c.source(uidG, tg, 2000), ForeignSource.file);
      expect(ManifestCache(p).lookup(uidG, tg, 2000)!.author, 'Ayse K.', reason: 'kalıcı');
      expect(c.lookup(uidG, tg, 2001), isNull, reason: 'bilet zamanı değişti: eski ad kullanılmaz');
      expect(c.source(uidG, tg, 2001), isNull);
      expect(c.lookup(uidG, tagOf(key(2)), 2000), isNull, reason: 'başka yazar');
      expect(c.lookup(uidG + 1, tg, 2000), isNull);
      await putG(c, time: 3000, src: ForeignSource.bundled); // yeni sürüm aynı girdinin yerine
      expect(c.lookup(uidG, tg, 2000), isNull);
      expect(c.lookup(uidG, tg, 3000)!.nameFor('en'), 'Garage');
      expect(c.source(uidG, tg, 3000), ForeignSource.bundled);
      expect(jsonDecode(p.getString('foreignManifests')!) as List, hasLength(1));
    });

    test('yalnız manifest metni ve kimlik saklanır; kimlik tutmazsa yok', () async {
      final p = await prefs();
      final c = ManifestCache(p);
      await putG(c);
      final e = (jsonDecode(p.getString('foreignManifests')!) as List).single as Map<String, dynamic>;
      expect(e.keys.toSet(), {'uid', 'tag', 'time', 'json', 'source', 'label', 'slot', 'flags'});
      expect(e['json'], garaj);
      await c.put(uidG, tg, 2000, garaj, ForeignSource.file, label: 'GB', slot: 15, flags: 0);
      expect(c.lookup(uidG, tg, 2000), isNull, reason: 'başlık etiketi manifestle tutmuyor');
      await c.put(uidG, tg, 2000, '{"author":"BLE91"}', ForeignSource.file, label: 'GA', slot: 15, flags: 0);
      expect(c.lookup(uidG, tg, 2000), isNull, reason: 'geçersiz metin');
    });

    test('drop: kaldırınca silinir; etiketsiz drop o uid\'in hepsini siler', () async {
      final p = await prefs();
      final c = ManifestCache(p);
      await putG(c);
      await putG(c, tag: tagOf(key(2)));
      await putG(c, uid: 0x51000001);
      await c.drop(uidG, tg);
      expect(c.lookup(uidG, tg, 2000), isNull);
      expect(c.lookup(uidG, tagOf(key(2)), 2000), isNotNull);
      await c.drop(uidG, null);
      expect(c.lookup(uidG, tagOf(key(2)), 2000), isNull);
      expect(jsonDecode(p.getString('foreignManifests')!) as List, hasLength(1));
    });

    test('en çok 32 girdi: en eskisi düşer', () async {
      final p = await prefs();
      final c = ManifestCache(p);
      for (var i = 0; i < 33; i++) {
        await putG(c, uid: 0x51000000 + i);
      }
      expect(jsonDecode(p.getString('foreignManifests')!) as List, hasLength(32));
      expect(c.source(0x51000000, tg, 2000), isNull, reason: 'ilk girdi düştü');
      expect(c.source(0x51000001, tg, 2000), ForeignSource.file);
      expect(c.source(0x51000020, tg, 2000), ForeignSource.file);
    });

    test('bozuk JSON boş sayılır; sonraki yazma üzerine yazar', () async {
      for (final bad in [
        '{',
        '"x"',
        '[1]',
        '{"a":1}',
        '[{"uid":"x"}]',
        '[{"uid":1,"tag":"zz","time":1,"json":"{}","source":"file","label":"GA","slot":1,"flags":0}]',
      ]) {
        final p = await prefs({'foreignManifests': bad});
        final c = ManifestCache(p);
        expect(c.lookup(uidG, tg, 2000), isNull, reason: bad);
        await putG(c);
        expect(ManifestCache(p).lookup(uidG, tg, 2000), isNotNull, reason: bad);
      }
      // bozuk girdi atlanır, sağlam olan kalır
      final p = await prefs();
      await putG(ManifestCache(p));
      final list = jsonDecode(p.getString('foreignManifests')!) as List;
      await p.setString(
        'foreignManifests',
        jsonEncode([
          {'uid': 'kötü'},
          ...list,
          {'source': 'x'},
        ]),
      );
      expect(ManifestCache(p).lookup(uidG, tg, 2000), isNotNull);
    });
  });

  test('Faz 10: saatten öğrenilen yazar tanıdık; tam anahtar ilk kurulumda eklenir', () async {
    final p = await prefs();
    final b = AuthorBook(p);
    await b.learn(tagOf(key(3)), 0x31, name: 'Anna Weber');
    expect(b.status(key(3), 0x31), AuthorStatus.known);
    expect(b.status(key(3), 0x32, name: 'Anna Weber'), AuthorStatus.known, reason: 'aynı yazarın başka modu');
    expect(b.status(key(4), 0x31), AuthorStatus.changed, reason: 'uid saatte başka yazarın');
    expect(b.status(key(4), 0x40, name: 'Anna Weber'), AuthorStatus.nameTaken);
    expect(b.previousName(key(3)), 'Anna Weber');
    expect(b.nameOwner('Anna Weber', except: key(3)), isNull);
    expect(b.keyForTag(tagOf(key(3))), isNull, reason: 'tam anahtar saatte yok');
    await b.remember(key(3), 0x31);
    expect(b.keyForTag(tagOf(key(3))), key(3));
    final list = jsonDecode(p.getString('authors')!) as List;
    expect(list, hasLength(1), reason: 'etiket kaydı tam kayda dönüştü');
    expect((list.single as Map)['pk'], isA<String>());
    expect((list.single as Map)['name'], 'Anna Weber', reason: 'manifestsiz kurulum adı silmez');
  });

  test('Faz 10: learn değişiklik yoksa yazmaz; tam kayıtlı yazarda ikinci kayıt açmaz; sıra değişmez', () async {
    final p = await prefs();
    final b = AuthorBook(p);
    await b.remember(key(5), 0x51);
    await b.remember(key(6), 0x61);
    final before = p.getString('authors');
    await b.learn(tagOf(key(5)), 0x51);
    expect(p.getString('authors'), before);
    await b.learn(tagOf(key(5)), 0x52);
    final list = jsonDecode(p.getString('authors')!) as List;
    expect(list, hasLength(2));
    expect((list.first as Map)['uids'], [0x51, 0x52], reason: 'yerinde güncellenir, sona gitmez');
    expect(b.status(key(5), 0x52), AuthorStatus.known);
  });

  test('Faz 10: learn uid\'i başka kayıttan çıkarır; öğrenilen kayıt pk taşımaz; bozuk etiket atlanır', () async {
    final p = await prefs({
      'authors': jsonEncode([
        {'tag': 'zz', 'uids': [1], 'first': 1},
        {'tag': '00112233445566778', 'uids': [2], 'first': 2},
      ]),
    });
    final b = AuthorBook(p);
    await b.remember(key(7), 0x71);
    await b.learn(tagOf(key(8)), 0x71);
    expect(b.status(key(7), 0x71), AuthorStatus.changed, reason: 'saatte bu uid artık başka yazarın');
    final list = jsonDecode(p.getString('authors')!) as List;
    expect(list, hasLength(2), reason: 'iki bozuk kayıt düştü');
    final learned = list.last as Map;
    expect(learned.containsKey('pk'), isFalse);
    expect(learned['tag'], tagOf(key(8)).map((v) => v.toRadixString(16).padLeft(2, '0')).join());
    expect(learned['uids'], [0x71]);
  });
  test('Faz 10: öğrenilen ad başka kayıtta tutuluyorsa yazılmaz; uyarı korunur', () async {
    final p = await prefs();
    final b = AuthorBook(p);
    await b.remember(key(1), 0x11, name: 'Anna Weber', github: 'anna');
    await b.learn(tagOf(key(2)), 0x22, name: 'Anna Weber');
    await b.learn(tagOf(key(3)), 0x33, name: 'Baska Ad', github: 'ANNA');
    expect(b.status(key(2), 0x22), AuthorStatus.known);
    expect(b.status(key(2), 0x23, name: 'Anna Weber'), AuthorStatus.nameTaken);
    expect(b.previousName(key(2)), isNull);
    expect(b.nameOwner('Anna Weber', except: key(2)), 'Anna Weber');
    expect(b.previousName(key(3)), isNull, reason: 'GitHub adı başkasında');
    expect(b.status(key(3), 0x33), AuthorStatus.known);
  });

  test('Faz 10: learn yalnız bozuk kayıtlı kitapta yazmayı bozuk kaydı düşürerek yeniler', () async {
    final p = await prefs({
      'authors': jsonEncode([
        {'tag': 'zz', 'uids': [1], 'first': 1},
        {'tag': '00112233445566ff', 'uids': [2], 'first': 2},
      ]),
    });
    final b = AuthorBook(p);
    await b.learn(tagOf(key(1)), 0x31);
    await b.learn(tagOf(key(1)), 0x31);
    final list = jsonDecode(p.getString('authors')!) as List;
    expect(list, hasLength(2));
    expect(jsonEncode(list), isNot(contains('zz')));
    final q = await prefs({
      'authors': jsonEncode([
        {'tag': 'zz', 'uids': [1], 'first': 1},
        {'tag': '00112233445566ff', 'uids': [2], 'first': 2},
      ]),
    });
    await AuthorBook(q).learn(Uint8List.fromList([0, 0x11, 0x22, 0x33, 0x44, 0x55, 0x66, 0xff]), 2);
    expect(jsonDecode(q.getString('authors')!) as List, hasLength(1), reason: 'değişiklik yok ama bozuk kayıt yazımla düşer');
  });

  test('Faz 10: dolu kitapta öğrenme tam kaydı düşürmez; en eski etiket kaydı gider, yoksa öğrenilmez', () async {
    final p = await prefs();
    final b = AuthorBook(p);
    for (var i = 0; i < AuthorBook.kMax - 1; i++) {
      await b.remember(key(100 + i), 0x1000 + i);
    }
    await b.learn(tagOf(key(1)), 0x21);
    expect((jsonDecode(p.getString('authors')!) as List), hasLength(AuthorBook.kMax));
    await b.learn(tagOf(key(2)), 0x22);
    var list = jsonDecode(p.getString('authors')!) as List;
    expect(list, hasLength(AuthorBook.kMax));
    expect(list.where((e) => (e as Map).containsKey('pk')), hasLength(AuthorBook.kMax - 1), reason: 'tam kayıtlar duruyor');
    expect(b.status(key(2), 0x22), AuthorStatus.known);
    expect(b.status(key(1), 0x21), AuthorStatus.newAuthor, reason: 'en eski etiket kaydı gitti');
    final q = AuthorBook(await prefs());
    for (var i = 0; i < AuthorBook.kMax; i++) {
      await q.remember(key(100 + i), 0x1000 + i);
    }
    await q.learn(tagOf(key(3)), 0x23);
    expect(q.status(key(3), 0x23), AuthorStatus.newAuthor, reason: 'etiket kaydı yok, tam kayıt düşmez: öğrenilmez');
    expect(q.status(key(100), 0x1000), AuthorStatus.known);
  });
}
