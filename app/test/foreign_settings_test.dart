// Yabancı modun ayarları (Faz 8, Görev 8.5): AppState okur ('Y' 'G'), değişiklikleri biriktirir ve tek 'Y' 'S' ile yazar.
// Güvenlik kuralları: 'Y' 'S' yükü yalnız mod_settings.dart'ın şemadan ürettiği baytlardır; yalnız yuva + uid + yazar etiketi
// (+ bilet zamanı) saatteki modla tutunca gönderilir; 2F, HA, sahip kartı, telefon numarası bu yola girmez; 'J' yabancıya
// gitmez; dev21'den eski saate hiçbir 'Y' 'S' / 'Y' 'G' / 'Y' 'M' gitmez.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ble91/app/app_state.dart';
import 'package:ble91/app/demo.dart';
import 'package:ble91/app/model.dart';
import 'package:ble91/kernel/firmware_store.dart';
import 'package:ble91/kernel/kernel_link.dart';
import 'package:ble91/kernel/mod_settings.dart';
import 'package:ble91/kernel/module_import.dart';
import 'package:ble91/kernel/module_manifest.dart';
import 'package:ble91/kernel/protocol.dart';

import 'package:shared_preferences/shared_preferences.dart';

import 'mod_flow_test.dart' show OpenLink, openApp;
import 'support/open_file.dart' show vectorOpenFile;

const slot = 9;

/// Kurulu Garaj (ortak vektörlerdeki imzalı "good" dosyası, yazar "Ayse K."): saatte [slot] yuvasında, manifesti cihazın
/// önbelleğinde (dosyadan kurulmuş gibi). Ayar şeması: 1 bool (varsayılan açık), 2 int 0..60 adım 5 (10), 3 choice 2 seçenek (0).
class Rig {
  Rig(this.app, this.link, this.tmp, this.mod);
  final AppState app;
  final OpenLink link;
  final Directory tmp;
  final OpenModule mod;
  String get id => foreignId(mod.uid);
  ModManifest get manifest => mod.manifest.$1!;
  List<ModSetting> get schema => manifest.settings!;

  /// Kaydedilen 'Y' alt komutları ("YG", "YS", ...).
  List<String> get y => link.yCommands;
  int count(String k) => y.where((c) => c == k).length;

  /// Gönderilen 'Y' 'S' çerçevelerinin yükü (yuva baytından sonrası) ve yuvası.
  List<(int, List<int>)> get ysFrames => [
    for (final c in link.sent)
      if (c.length >= 3 && c[0] == 0x59 && c[1] == 0x53) (c[2], c.sublist(3).toList()),
  ];

  Future<void> done() async {
    link.dispose();
    tmp.deleteSync(recursive: true);
  }
}

Future<Rig> rig({String version = '0.2.0-dev21', bool cached = true}) async {
  final (app, link, tmp) = await openApp(version);
  app.foreignSettleDelay = const Duration(milliseconds: 60);
  app.foreignRetryDelay = const Duration(milliseconds: 150);
  final m = (await checkOpenModule(vectorOpenFile('good'))).module!;
  final mf = m.manifest.$1!;
  link.putForeign(slot, m.uid, time: m.time, tag: m.tag, name: 'GA');
  link.fw.manifests[slot] = Uint8List.fromList(utf8.encode(mf.json));
  if (cached) {
    await app.manifests.put(m.uid, Uint8List.fromList(m.tag), m.time, mf.json, ForeignSource.file, label: 'GA', slot: mf.slot, flags: mf.flags);
  }
  expect(await app.readInstalled(), isTrue);
  link.fw.log.clear();
  link.sent.clear();
  return Rig(app, link, tmp, m);
}

Future<void> wait(int ms) => Future<void>.delayed(Duration(milliseconds: ms));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('ön koşul: Garaj saatte, manifesti ve ayar şeması uygulamada', () async {
    final r = await rig();
    final f = r.app.watch.foreign[r.id]!;
    expect(f.slot, slot);
    expect(f.manifest!.settings!.map((s) => s.type), ['bool', 'int', 'choice']);
    expect(r.app.caps.modSettings, isTrue);
    expect(r.app.foreignSettleDelay, const Duration(milliseconds: 60));
    final (fresh, _, tmp) = await openApp('0.2.0-dev21');
    expect(fresh.foreignSettleDelay, const Duration(seconds: 2), reason: 'varsayılan: 2 sn durunca yazılır');
    expect(fresh.foreignRetryDelay, const Duration(minutes: 10), reason: 'çekirdekte ayar kovası 10 dakikada bir hak verir');
    tmp.deleteSync(recursive: true);
    await r.done();
  });

  test("sayfa açılınca tek 'Y' 'G'; değerler şemadan çözülür; anahtar yoksa varsayılanlar", () async {
    final r = await rig();
    expect(await r.app.readForeignSettings(r.id), {1: true, 2: 10, 3: 0});
    r.link.fw.settings[slot] = [1, 0x11, 0, 0x22, 0x2d, 0, 0x33, 1];
    expect(await r.app.readForeignSettings(r.id), {1: false, 2: 45, 3: 1});
    expect(r.y, ['YG', 'YG'], reason: "her açılışta yalnız bir 'Y' 'G', başka hiçbir 'Y' komutu yok");
    expect(r.app.foreignSettingValues(r.id), {1: false, 2: 45, 3: 1});
    // bozuk değer: bütün alanlar varsayılan
    r.link.fw.settings[slot] = [2, 0x11, 0];
    expect(await r.app.readForeignSettings(r.id), {1: true, 2: 10, 3: 0});
    // şeması olmayan ya da saatte olmayan mod: hiçbir şey gönderilmez
    r.y.clear();
    expect(await r.app.readForeignSettings(foreignId(0x51000001)), isNull);
    expect(await r.app.readForeignSettings('PL'), isNull);
    expect(r.y, isEmpty);
    await r.done();
  });

  test("2 sn içinde üç değişiklik tek 'Y' 'S'; yük şemadan üretilenle bayt bayt aynı", () async {
    final r = await rig();
    await r.app.readForeignSettings(r.id);
    r.app.setForeignSetting(r.id, 1, false);
    await wait(20);
    r.app.setForeignSetting(r.id, 2, 30);
    await wait(20);
    r.app.setForeignSetting(r.id, 3, 1);
    expect(r.count('YS'), 0, reason: 'durulmadan yazılmaz');
    expect(r.app.foreignSettingValues(r.id), {1: false, 2: 30, 3: 1}, reason: 'sayfa bekleyen değerleri gösterir');
    await wait(200);
    expect(r.count('YS'), 1);
    final want = encodeSettings(r.schema, {1: false, 2: 30, 3: 1});
    expect(r.ysFrames.single.$1, slot);
    expect(r.ysFrames.single.$2, want.toList());
    expect(r.link.fw.settings[slot], want);
    await wait(150);
    expect(r.count('YS'), 1, reason: 'yazıldıktan sonra yeniden gönderilmez');
    await r.done();
  });

  test('sayfadan çıkınca hemen yazılır (zamanlayıcı beklenmez, sonra yeniden gönderilmez); değişiklik yoksa hiçbir şey gitmez', () async {
    final r = await rig();
    r.app.foreignSettleDelay = const Duration(seconds: 5);
    await r.app.readForeignSettings(r.id);
    expect(await r.app.flushForeignSettings(r.id), SettingsWrite.same);
    expect(r.count('YS'), 0, reason: 'değişiklik yok');
    r.app.setForeignSetting(r.id, 2, 45);
    expect(await r.app.flushForeignSettings(r.id), SettingsWrite.ok);
    expect(r.count('YS'), 1);
    expect(r.ysFrames.single.$2, encodeSettings(r.schema, {2: 45}).toList(), reason: 'öbür alanlar saatteki (varsayılan) değerle');
    // aynı değerler yeniden: saat "OK YS =" der
    r.app.setForeignSetting(r.id, 2, 45);
    expect(await r.app.flushForeignSettings(r.id), SettingsWrite.same);
    await r.done();
  });

  test('yanlış türdeki, şemada olmayan değer ya da okunmamış mod yok sayılır; aralık dışı değer sınıra çekilir', () async {
    final r = await rig();
    r.app.setForeignSetting(r.id, 2, 30); // sayfa okunmadı: taslak yok
    expect(await r.app.flushForeignSettings(r.id), SettingsWrite.same);
    expect(r.count('YS'), 0);
    await r.app.readForeignSettings(r.id);
    r.app.setForeignSetting(r.id, 1, 1); // bool alana sayı
    r.app.setForeignSetting(r.id, 2, true); // int alana bool
    r.app.setForeignSetting(r.id, 9, 5); // şemada yok
    expect(await r.app.flushForeignSettings(r.id), SettingsWrite.same);
    expect(r.count('YS'), 0);
    r.app.setForeignSetting(r.id, 2, 9000);
    r.app.setForeignSetting(r.id, 3, 7);
    expect(r.app.foreignSettingValues(r.id), {1: true, 2: 60, 3: 1});
    expect(await r.app.flushForeignSettings(r.id), SettingsWrite.ok);
    expect(r.ysFrames.single.$2, encodeSettings(r.schema, {2: 60, 3: 1}).toList());
    await r.done();
  });

  test('BUSY: değişiklik kalır, süre dolunca bir kez daha denenir; yine BUSY ise kendiliğinden bir daha denenmez', () async {
    final r = await rig();
    await r.app.readForeignSettings(r.id);
    r.link.fw.replies[0x53] = 'ERR YS BUSY';
    r.app.setForeignSetting(r.id, 2, 60);
    expect(await r.app.flushForeignSettings(r.id), SettingsWrite.busy);
    expect(r.app.foreignSettingValues(r.id)![2], 60, reason: 'bekleyen değer durur');
    r.link.fw.replies.remove(0x53);
    await wait(400);
    expect(r.count('YS'), 2, reason: 'bir kez daha');
    expect(r.link.fw.settings[slot], encodeSettings(r.schema, {2: 60}));
    // ikinci kez: yeniden deneme de BUSY alırsa üçüncü kendiliğinden gitmez
    r.link.fw.replies[0x53] = 'ERR YS BUSY';
    r.app.setForeignSetting(r.id, 2, 50);
    expect(await r.app.flushForeignSettings(r.id), SettingsWrite.busy);
    await wait(400);
    expect(r.count('YS'), 4);
    await wait(400);
    expect(r.count('YS'), 4, reason: 'yalnız bir kez daha');
    await r.done();
  });

  test('BUSY sonra bağlantı koptu: süre değil, sonraki bağlantıda bir kez daha', () async {
    final r = await rig();
    r.app.foreignRetryDelay = const Duration(hours: 1);
    await r.app.readForeignSettings(r.id);
    r.link.fw.replies[0x53] = 'ERR YS BUSY';
    r.app.setForeignSetting(r.id, 3, 1);
    expect(await r.app.flushForeignSettings(r.id), SettingsWrite.busy);
    r.link.fw.replies.remove(0x53);
    r.link.state = KernelState.idle;
    r.link.notifyListeners();
    r.link.state = KernelState.ready;
    r.link.notifyListeners(); // bağlandı
    await wait(400);
    expect(r.count('YS'), 2);
    expect(r.link.fw.settings[slot], encodeSettings(r.schema, {3: 1}));
    await r.done();
  });

  test('bağlantı yokken yazılmaz (lost), değişiklik kalır ve sonraki bağlantıda gider', () async {
    final r = await rig();
    await r.app.readForeignSettings(r.id);
    r.link.state = KernelState.idle;
    r.link.notifyListeners();
    r.app.setForeignSetting(r.id, 1, false);
    expect(await r.app.flushForeignSettings(r.id), SettingsWrite.lost);
    expect(r.count('YS'), 0);
    r.link.state = KernelState.ready;
    r.link.notifyListeners();
    await wait(400);
    expect(r.count('YS'), 1);
    expect(r.link.fw.settings[slot], encodeSettings(r.schema, {1: false}));
    await r.done();
  });

  test('FULL ve ret: değişiklik düşer, sayfa saatteki değere döner', () async {
    final r = await rig();
    await r.app.readForeignSettings(r.id);
    r.link.fw.quotaFull = true;
    r.app.setForeignSetting(r.id, 2, 30);
    expect(await r.app.flushForeignSettings(r.id), SettingsWrite.full);
    expect(r.app.foreignSettingValues(r.id), {1: true, 2: 10, 3: 0});
    r.link.fw.quotaFull = false;
    r.link.fw.replies[0x53] = 'ERR Y STORE';
    r.app.setForeignSetting(r.id, 2, 30);
    expect(await r.app.flushForeignSettings(r.id), SettingsWrite.refused);
    await wait(400);
    expect(r.count('YS'), 2, reason: 'kendiliğinden yeniden denenmez');
    await r.done();
  });

  group("inceleme 1: yazmadan önce saattekini okur, geçici hata bekleyeni düşürmez, yeniden deneme hakkı boşa yanmaz", () {
    void drop(Rig r) {
      r.link.state = KernelState.idle;
      r.link.notifyListeners();
    }

    void reconnect(Rig r) {
      r.link.state = KernelState.idle;
      r.link.notifyListeners();
      r.link.state = KernelState.ready;
      r.link.notifyListeners();
    }

    test("I1: kopma sonrası yeniden deneme saattekini yeniden okur; başka cihazın arada yazdığı alan ezilmez", () async {
      final r = await rig();
      expect(await r.app.readForeignSettings(r.id), {1: true, 2: 10, 3: 0});
      drop(r);
      r.app.setForeignSetting(r.id, 3, 1);
      expect(await r.app.flushForeignSettings(r.id), SettingsWrite.lost);
      // ertesi gün Mac aynı modun alan 2'sini 45 yaptı
      r.link.fw.settings[slot] = encodeSettings(r.schema, {2: 45}).toList();
      reconnect(r);
      await wait(400);
      expect(r.count('YS'), 1);
      expect(r.ysFrames.single.$2, encodeSettings(r.schema, {2: 45, 3: 1}).toList(), reason: "Mac'in 45'i kalır, yalnız bekleyen alan değişir");
      expect(r.link.fw.settings[slot], encodeSettings(r.schema, {2: 45, 3: 1}));
      expect(r.app.foreignSettingValues(r.id), {1: true, 2: 45, 3: 1});
      await r.done();
    });

    test("I1: sayfa açıkken başka cihaz yazdı: her 'Y' 'S'ten hemen önce 'Y' 'G', yük saattekinin üstüne yalnız bekleyen alanlar", () async {
      final r = await rig();
      await r.app.readForeignSettings(r.id);
      r.y.clear();
      r.app.setForeignSetting(r.id, 1, false);
      r.link.fw.settings[slot] = encodeSettings(r.schema, {3: 1}).toList(); // telefon sayfadayken Mac yazdı
      expect(await r.app.flushForeignSettings(r.id), SettingsWrite.ok);
      expect(r.y.where((c) => c == 'YG' || c == 'YS'), ['YG', 'YS']);
      expect(r.ysFrames.single.$2, encodeSettings(r.schema, {1: false, 3: 1}).toList());
      expect(r.app.foreignSettingValues(r.id), {1: false, 2: 10, 3: 1});
      await r.done();
    });

    test("I1: saattekini okuyamazsa ('Y' 'G' cevapsız) yazmaz, bekleyen kalır; bağlantı sürerken sonra gider", () async {
      final r = await rig();
      await r.app.readForeignSettings(r.id);
      r.link.fw.silent.add(0x47);
      r.app.setForeignSetting(r.id, 2, 30);
      expect(await r.app.flushForeignSettings(r.id), SettingsWrite.lost);
      expect(r.count('YS'), 0);
      expect(r.app.foreignSettingValues(r.id), {1: true, 2: 30, 3: 0}, reason: 'bekleyen durur');
      r.link.fw.silent.remove(0x47);
      await wait(400);
      expect(r.count('YS'), 1);
      expect(r.link.fw.settings[slot], encodeSettings(r.schema, {2: 30}));
      await r.done();
    });

    test("m1: bağlıyken 'Y' 'I' cevapsız kimlik tutmadı sayılmaz: taslak ve bekleyen kalır, sonra gider", () async {
      final r = await rig();
      await r.app.readForeignSettings(r.id);
      r.link.fw.silent.add(0x49);
      r.app.setForeignSetting(r.id, 2, 30);
      expect(await r.app.flushForeignSettings(r.id), SettingsWrite.lost);
      expect(r.count('YS'), 0);
      expect(r.app.foreignSettingValues(r.id), {1: true, 2: 30, 3: 0});
      r.link.fw.silent.remove(0x49);
      await wait(400);
      expect(r.count('YS'), 1);
      expect(r.link.fw.settings[slot], encodeSettings(r.schema, {2: 30}));
      await r.done();
    });

    test("m2: bağlıyken 'Y' 'L' okunamazsa lost: bekleyen düşmez, sonra gider", () async {
      final r = await rig();
      await r.app.readForeignSettings(r.id);
      r.link.fw.silent.add(0x4C);
      r.app.setForeignSetting(r.id, 2, 30);
      expect(await r.app.flushForeignSettings(r.id), SettingsWrite.lost);
      expect(r.count('YS'), 0);
      expect(r.app.foreignSettingValues(r.id), {1: true, 2: 30, 3: 0});
      r.link.fw.silent.remove(0x4C);
      await wait(400);
      expect(r.count('YS'), 1);
      expect(r.link.fw.settings[slot], encodeSettings(r.schema, {2: 30}));
      await r.done();
    });

    test("m3: bağlıyken 'Y' 'S' cevapsız (lost): bağlantı sürerken bir kez daha; o da cevapsızsa durur", () async {
      final r = await rig();
      await r.app.readForeignSettings(r.id);
      r.link.fw.silent.add(0x53);
      r.app.setForeignSetting(r.id, 2, 30);
      expect(await r.app.flushForeignSettings(r.id), SettingsWrite.lost);
      expect(r.count('YS'), 1);
      r.link.fw.silent.remove(0x53);
      await wait(400);
      expect(r.count('YS'), 2, reason: 'bir kez daha');
      expect(r.link.fw.settings[slot], encodeSettings(r.schema, {2: 30}));
      // ikinci kez: yeniden deneme de cevapsızsa üçüncü gitmez
      r.link.fw.silent.add(0x53);
      r.app.setForeignSetting(r.id, 2, 40);
      expect(await r.app.flushForeignSettings(r.id), SettingsWrite.lost);
      await wait(400);
      expect(r.count('YS'), 4);
      await wait(400);
      expect(r.count('YS'), 4, reason: 'tek ek deneme, döngü yok');
      expect(r.app.foreignSettingValues(r.id)![2], 40, reason: 'bekleyen durur');
      await r.done();
    });

    test('I2: BUSY, kopma, süre bağlantı yokken doldu: hak boşa yanmaz, bağlanınca bir kez daha', () async {
      final r = await rig();
      await r.app.readForeignSettings(r.id);
      r.link.fw.replies[0x53] = 'ERR YS BUSY';
      r.app.setForeignSetting(r.id, 2, 60);
      expect(await r.app.flushForeignSettings(r.id), SettingsWrite.busy);
      drop(r);
      await wait(400); // süre doldu, bağlantı yok
      expect(r.count('YS'), 1);
      r.link.fw.replies.remove(0x53);
      reconnect(r);
      await wait(400);
      expect(r.count('YS'), 2);
      expect(r.link.fw.settings[slot], encodeSettings(r.schema, {2: 60}));
      await wait(400);
      expect(r.count('YS'), 2);
      await r.done();
    });

    test('I2: yeniden deneme sırasında bağlantı koparsa deneme sayılmaz, sonraki bağlantıda gider', () async {
      final r = await rig();
      await r.app.readForeignSettings(r.id);
      r.link.fw.replies[0x53] = 'ERR YS BUSY';
      r.app.setForeignSetting(r.id, 2, 60);
      expect(await r.app.flushForeignSettings(r.id), SettingsWrite.busy);
      r.link.fw.replies.remove(0x53);
      r.link.fw.silent.add(0x53);
      r.link.beforeY = (c) {
        if (c.length >= 2 && c[1] == 0x53) {
          r.link.state = KernelState.idle; // 'Y' 'S' giderken koptu
          r.link.beforeY = null;
        }
      };
      await wait(400); // süreli deneme: bağlıyken başladı, yarıda koptu
      expect(r.count('YS'), 2);
      expect(r.link.fw.settings[slot], isNull);
      r.link.fw.silent.remove(0x53);
      reconnect(r);
      await wait(400);
      expect(r.count('YS'), 3);
      expect(r.link.fw.settings[slot], encodeSettings(r.schema, {2: 60}));
      await r.done();
    });
  });

  group('kimlik: yuva + uid + yazar etiketi + bilet zamanı tutmazsa hiçbir şey gitmez', () {
    Future<void> swapped(String why, void Function(Rig r) change) async {
      final r = await rig();
      await r.app.readForeignSettings(r.id);
      r.app.setForeignSetting(r.id, 2, 30);
      change(r);
      expect(await r.app.flushForeignSettings(r.id), SettingsWrite.refused, reason: why);
      expect(r.count('YS'), 0, reason: why);
      expect(r.ysFrames, isEmpty);
      await wait(300);
      expect(r.count('YS'), 0, reason: '$why: sonra da gitmez');
      expect(r.app.foreignSettingValues(r.id), isNull, reason: '$why: taslak düşer');
      await r.done();
    }

    test('başka yazar aynı uid ile aynı yuvada (mod silinip yerine başkası kuruldu)', () async {
      await swapped('etiket', (r) => r.link.putForeign(slot, r.mod.uid, time: r.mod.time, tag: List.filled(8, 0xEE), name: 'GA'));
    });
    test('yuvada başka uid', () async {
      await swapped('uid', (r) => r.link.putForeign(slot, 0x51000042, time: r.mod.time, tag: r.mod.tag, name: 'GA'));
    });
    test('mod başka yuvaya taşındı / yuva boş', () async {
      await swapped('yuva', (r) {
        r.link.fw.slots.remove(slot);
        r.link.putForeign(11, r.mod.uid, time: r.mod.time, tag: r.mod.tag, name: 'GA');
      });
    });
    test('aynı yazarın başka sürümü (bilet zamanı değişti: şema eski olabilir)', () async {
      await swapped('zaman', (r) => r.link.putForeign(slot, r.mod.uid, time: r.mod.time + 1, tag: r.mod.tag, name: 'GA'));
    });
    test('başlıktaki etiket manifestinkiyle tutmuyor', () async {
      await swapped('başlık', (r) => r.link.putForeign(slot, r.mod.uid, time: r.mod.time, tag: r.mod.tag, name: 'GB'));
    });
    test('yuvada bizim modülümüz', () async {
      await swapped('bizim', (r) => r.link.putOurs(slot, 'PL'));
    });
  });

  test("dev20 saatte hiçbir 'Y' 'S' / 'Y' 'G' / 'Y' 'M' gitmez", () async {
    final r = await rig(version: '0.2.0-dev20', cached: false);
    expect(r.app.caps.modSettings, isFalse);
    // manifestsiz yabancı yuva dev21'de 'Y' 'M' ile okunurdu; dev20'de okunmaz
    expect(r.app.watch.foreign[r.id]!.manifest, isNull);
    await r.app.readInstalled();
    expect(await r.app.readForeignSettings(r.id), isNull);
    r.app.setForeignSetting(r.id, 2, 30);
    expect(await r.app.flushForeignSettings(r.id), isNot(SettingsWrite.ok));
    r.link.state = KernelState.idle;
    r.link.notifyListeners();
    r.link.state = KernelState.ready;
    r.link.notifyListeners();
    await wait(400);
    expect(r.y.where((c) => c == 'YS' || c == 'YG' || c == 'YM'), isEmpty);
    await r.done();
  });

  test("dev20: şeması bilinen (önbellekte) modda da 'Y' 'G' / 'Y' 'S' gitmez; caps.modSettings kapısı tek başına da tutar", () async {
    // gerçek dev20 saat: manifest ve şema önbellekte, sayfa açılabilir görünür ama komut gitmez
    final r = await rig(version: '0.2.0-dev20');
    expect(r.app.caps.modSettings, isFalse);
    expect(r.app.watch.foreign[r.id]!.manifest?.settings, isNotNull, reason: 'şema biliniyor');
    expect(await r.app.readForeignSettings(r.id), isNull);
    r.app.setForeignSetting(r.id, 2, 30);
    expect(await r.app.flushForeignSettings(r.id), isNot(SettingsWrite.ok));
    r.link.state = KernelState.idle;
    r.link.notifyListeners();
    r.link.state = KernelState.ready;
    r.link.notifyListeners();
    await wait(400);
    expect(r.y.where((c) => c == 'YS' || c == 'YG' || c == 'YM'), isEmpty);
    await r.done();

    // AppState kapısı tek başına: bağlantının sürüm kapısı (KernelLink.modSettingsOk) açık, uygulamanın bildiği saat dev20
    final q = await rig();
    expect(await q.app.readForeignSettings(q.id), isNotNull);
    q.app.setForeignSetting(q.id, 2, 30);
    q.app.watchVersion = '0.2.0-dev20';
    expect(q.link.modSettingsOk, isTrue);
    expect(q.app.caps.modSettings, isFalse);
    q.y.clear();
    expect(await q.app.readForeignSettings(q.id), isNull);
    expect(await q.app.flushForeignSettings(q.id), SettingsWrite.refused);
    await wait(300);
    expect(q.y.where((c) => c == 'YS' || c == 'YG' || c == 'YM'), isEmpty);
    expect(q.app.foreignSettingValues(q.id), isNull, reason: 'taslak düşer');
    await q.done();
  });

  test("güvenlik: 2F, HA, sahip kartı ve telefon numarası 'Y' 'S' yükünde yok; 'J' yabancıya gitmez; yük yalnız şemadan", () async {
    final r = await rig();
    final app = r.app;
    // uygulamadaki gizli ve kişisel veriler
    const haKey = '00112233445566778899aabbccddeeff';
    await app.prefs.setString('haKey', haKey);
    app.lostNumber = '+00 79 123 45 67';
    app.owner = const OwnerCard(name: 'Ayse Kaya', mail: 'ayse@example.com', phone: '+00791234567');
    final totp = Uint8List.fromList(List.generate(20, (i) => 0xA0 + i));
    await app.addTotp('BANK', 'Banka', totp); // 2F yolu (saatte 2F yok: gitmez), ama aynı oturumda denenir
    // bütün senaryolar: okuma, toplu yazma, sayfadan çıkış, BUSY + yeniden, aynı değer, sınıra çekme, yeniden bağlanma
    await app.readForeignSettings(r.id);
    final sent = <Map<int, Object>>[];
    for (final v in <Map<int, Object>>[
      {1: false},
      {2: 600, 3: 1},
      {2: 9000},
      {1: true, 2: 0, 3: 0},
    ]) {
      for (final e in v.entries) {
        app.setForeignSetting(r.id, e.key, e.value);
      }
      await app.flushForeignSettings(r.id);
      sent.add(Map.of(app.foreignSettingValues(r.id)!));
    }
    r.link.fw.replies[0x53] = 'ERR YS BUSY';
    app.setForeignSetting(r.id, 3, 1);
    await app.flushForeignSettings(r.id);
    r.link.fw.replies.remove(0x53);
    await wait(400);
    r.link.state = KernelState.idle;
    r.link.notifyListeners();
    r.link.state = KernelState.ready;
    r.link.notifyListeners();
    await wait(400);
    app.setForeignSetting(r.id, 2, 25);
    await wait(300);

    final frames = r.ysFrames;
    expect(frames.length, greaterThanOrEqualTo(6));
    // 1) her yük şemanın kodlayıcısından: çözülüp yeniden kodlanınca bayt bayt aynı, boyu şemanın boyu, yuva Garaj'ın
    for (final (s, p) in frames) {
      expect(s, slot);
      final bytes = Uint8List.fromList(p);
      expect(encodeSettings(r.schema, decodeSettings(r.schema, bytes)), bytes);
      expect(p.length, 8);
    }
    expect(frames.first.$2, encodeSettings(r.schema, {1: false}).toList());
    // 2) gizli ve kişisel veriler hiçbir 'Y' 'S' yükünde (ve hiçbir 'Y' komutunda) yok
    final secrets = <List<int>>[
      [for (var i = 0; i < 32; i += 2) int.parse(haKey.substring(i, i + 2), radix: 16)],
      utf8.encode(haKey),
      totp,
      utf8.encode('Ayse Kaya'),
      utf8.encode('ayse@example.com'),
      utf8.encode('+00791234567'),
      utf8.encode('+00 79 123 45 67'),
      utf8.encode('00791234567'),
    ];
    bool contains(List<int> hay, List<int> needle) {
      for (var i = 0; i + needle.length <= hay.length; i++) {
        var ok = true;
        for (var k = 0; k < needle.length && ok; k++) {
          ok = hay[i + k] == needle[k];
        }
        if (ok) return true;
      }
      return false;
    }

    for (final c in r.link.sent.where((c) => c.isNotEmpty && c[0] == 0x59)) {
      for (final s in secrets) {
        expect(contains(c, s), isFalse, reason: 'gizli veri bir Y komutunda');
      }
      // sahip kartı ve telefonun 4 baytlık her parçası da yok
      for (final s in [utf8.encode('Ayse Kaya'), utf8.encode('+00791234567')]) {
        for (var i = 0; i + 4 <= s.length; i++) {
          expect(contains(c, s.sublist(i, i + 4)), isFalse);
        }
      }
    }
    // 3) 'J' yabancıya gitmez: ne RecLink'in modül iletilerinde ne çerçevelerde
    expect(r.link.toModule.where((e) => e.$1 == slot), isEmpty);
    expect(r.link.sent.where((c) => c.isNotEmpty && c[0] == 0x4A && c.length > 1 && c[1] == slot), isEmpty);
    // 4) yalnız Garaj'ın yuvasına 'Y' 'S'; 'Y' 'S' dışındaki bir komutla değer gitmedi
    expect(r.link.sent.where((c) => c.length >= 2 && c[0] == 0x59 && c[1] == 0x53).every((c) => c[2] == slot), isTrue);
    await r.done();
  });

  test('gösterim: içe aktarılan Hb modunun ayarları okunur ve yazılır (saatsiz, bellekte)', () async {
    SharedPreferences.setMockInitialValues({'locale': 'tr'});
    final prefs = await SharedPreferences.getInstance();
    final tmp = Directory.systemTemp.createTempSync('reollee');
    final link = DemoLink()..demoWait = Duration.zero;
    final app = DemoState(link: link, prefs: prefs, store: FirmwareStore(tmp));
    app.foreignSettleDelay = const Duration(milliseconds: 30);
    expect(app.caps.modSettings, isTrue);
    await app.importModule(Uint8List(0));
    final r = await app.installForeign(Where.off);
    final id = r.id!;
    final schema = app.watch.foreign[id]!.manifest!.settings!;
    expect(schema.map((e) => e.type), ['bool', 'int', 'choice']);
    expect(await app.readForeignSettings(id), {1: true, 2: 60, 3: 0});
    app.setForeignSetting(id, 2, 90);
    expect(await app.flushForeignSettings(id), SettingsWrite.ok);
    expect(link.demoSettings[app.watch.foreign[id]!.slot], encodeSettings(schema, {2: 90}));
    expect(await app.readForeignSettings(id), {1: true, 2: 90, 3: 0});
    // saatteki "dE" (manifestsiz): ayar yok
    expect(await app.readForeignSettings(foreignId(kDemoForeignUid)), isNull);
    app.dispose();
    link.dispose();
    tmp.deleteSync(recursive: true);
  });
}
