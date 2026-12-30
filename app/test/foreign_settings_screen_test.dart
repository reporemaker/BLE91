// Görev 8.7 ve 8.7b: ayarı olan, saatte kurulu başka yazar modunun ilk sayfası (Faz 8, çekirdek 0.2.0-dev21). Onaylı taslak:
// design/uygulama.html i8ilk, i8hakkinda, i8mesgul, i8dolu, i8eski. Modlar'da dokununca ilk sayfa: başlık modun adı, satırlar
// Yeri, ayar satırları (manifestteki şemadan: bool -> Kapalı / Açık, int -> − + (değer etikette), choice 2..4 -> seçim, 5..6 ->
// liste), sabit not, en altta "Mod hakkında" (modun sayfası, Yeri ve Ayarları satırı yok, Geri ilk sayfaya). Yazma busy/full
// olursa üstte tek paragraf, satırlar durur. Eski saatte tek cümle, ayar satırı yok. Okuma ve yazma AppState'te (8.4-8.5);
// burada ekran sınanır (gösterim saati üstünde).
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart' hide Tab;
import 'package:flutter_test/flutter_test.dart';
import 'package:ble91/app/app_state.dart';
import 'package:ble91/app/demo.dart';
import 'package:ble91/app/model.dart';
import 'package:ble91/kernel/firmware_store.dart';
import 'package:ble91/kernel/kernel_link.dart' show KernelState;
import 'package:ble91/kernel/mod_settings.dart';
import 'package:ble91/kernel/module_manifest.dart';
import 'package:ble91/kernel/protocol.dart';
import 'package:ble91/main.dart';
import 'package:ble91/screens/shell.dart';
import 'package:ble91/ui/page.dart';
import 'package:ble91/ui/parts.dart' show Seg;
import 'package:shared_preferences/shared_preferences.dart';

/// Gösterim saati; ayar yazmasının cevabı seçilebilir, okuma ve yazmalar sayılır.
class SetLink extends DemoLink {
  SetLink({super.ready});

  /// Verilirse her 'Y' 'S' bunu döndürür (saate bir şey yazılmaz); null: gösterimin saati yazar.
  SettingsWrite? answer;
  final List<Uint8List> writes = [];
  int reads = 0;

  @override
  Future<Uint8List?> readModSettings(int slot) async {
    reads++;
    return super.readModSettings(slot);
  }

  @override
  Future<SettingsWrite> writeModSettings(int slot, Uint8List v) async {
    writes.add(Uint8List.fromList(v));
    final a = answer;
    if (a == null) return super.writeModSettings(slot, v);
    await Future<void>.delayed(const Duration(milliseconds: 300));
    return a;
  }
}

/// Saat yazılımı dev21'den eski (dev20): ayar almaz.
class OldState extends DemoState {
  OldState({required super.link, required super.prefs, required super.store});
  @override
  Caps get caps =>
      const Caps(settings: true, texts: true, dayDe: true, alarms: true, lostSwitch: true, quietOff: true, owner: true, openImport: true, moduleInfo: true);
}

const slot = 11;
final hbId = foreignId(kDemoImportUid);

/// Gösterimin "Hb" manifesti; [settings] verilirse şema onunla değişir, [drop] ise şema hiç yok.
String hbJson({List<Object?>? settings, bool drop = false}) {
  final m = jsonDecode(demoImportJson(slot)) as Map<String, dynamic>;
  if (drop) {
    m.remove('settings');
  } else if (settings != null) {
    m['settings'] = settings;
  }
  return jsonEncode(m);
}

/// "Hb" saatte, yuva 11'de, ikinci menüde; manifesti bilinir (gösterimin saati 'Y' 'L' ve 'Y' 'I'de de aynı kimliği söyler).
void hobby(DemoState s, DemoLink l, {String? json, Where where = Where.second}) {
  l.demoForeign[slot] = (uid: kDemoImportUid, label: 'Hb');
  s.watch.foreign[hbId] = ForeignInfo(
    slot: slot,
    uid: kDemoImportUid,
    time: kDemoTime,
    label: 'Hb',
    tag: kDemoTag,
    manifest: ModManifest.fromJson(json ?? hbJson(), uid: kDemoImportUid, label: 'Hb', slot: slot, flags: 0).$1,
    source: ForeignSource.file,
  );
  s.watch.modes.add(s.watch.foreignMode(hbId, where));
}

Future<(DemoState, SetLink, Directory)> boot(
  WidgetTester t, {
  String start = 'iyabanci',
  String locale = 'tr',
  bool ready = true,
  bool old = false,
  String? json,
  Map<int, List<int>>? stored,
}) async {
  t.view.physicalSize = const Size(390 * 3, 844 * 3);
  t.view.devicePixelRatio = 3;
  t.view.padding = const FakeViewPadding(top: 54 * 3, bottom: 34 * 3);
  addTearDown(t.view.reset);
  SharedPreferences.setMockInitialValues({'locale': locale});
  final prefs = await SharedPreferences.getInstance();
  final tmp = Directory.systemTemp.createTempSync('reollee');
  final link = SetLink(ready: ready);
  final store = FirmwareStore(tmp);
  final app = old ? OldState(link: link, prefs: prefs, store: store) : DemoState(link: link, prefs: prefs, store: store);
  if (!ready) {
    app.pairedId = 'demo';
    app.lastSeen = DateTime.now().subtract(const Duration(days: 1)).copyWith(hour: 14, minute: 20);
  }
  hobby(app, link, json: json);
  stored?.forEach((k, v) => link.demoSettings[k] = Uint8List.fromList(v));
  if (ready) await t.runAsync(app.refreshWatch);
  await t.pumpWidget(Ble91App(app: app, start: start, debugInit: (s) => s.curMode = hbId));
  await t.pump(const Duration(milliseconds: 50));
  await t.pump(const Duration(milliseconds: 300));
  return (app, link, tmp);
}

Future<void> end(WidgetTester t, Directory tmp) async {
  await t.pumpWidget(const SizedBox());
  await t.pump(const Duration(seconds: 3));
  tmp.deleteSync(recursive: true);
}

Future<void> settle(WidgetTester t, [int ms = 1200]) async {
  for (var i = 0; i < ms ~/ 100; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> tap(WidgetTester t, Finder f) async {
  expect(f, findsWidgets);
  await t.ensureVisible(f.first);
  await t.pump();
  await t.tap(f.first);
  await t.pump(const Duration(milliseconds: 50));
  await t.pump(const Duration(milliseconds: 300));
}

ShellState shell(WidgetTester t) => t.state<ShellState>(find.byType(AppShell));
String page(WidgetTester t) => shell(t).id;
Spec specOf(WidgetTester t) => shell(t).spec(page(t));

Finder segs(String label) => find.byWidgetPredicate((w) => w is Seg && w.label == label);
Seg seg(String label) => segs(label).evaluate().single.widget as Seg;

/// Satırın sol yazısı (etiket) ve dil işareti.
Text textOf(String s) => find.text(s).evaluate().single.widget as Text;

/// Gösterimin şemasıyla saatteki kodlanmış değerler.
List<ModSetting> get hbSchema => ModManifest.fromJson(hbJson(), uid: kDemoImportUid, label: 'Hb', slot: slot, flags: 0).$1!.settings!;
Map<int, Object> decoded(Uint8List bytes) => decodeSettings(hbSchema, bytes);
List<int> enc(Map<int, Object> v) => encodeSettings(hbSchema, v);

const nb = '\u00A0';

/// İlk sayfanın ayar satırları ve notu: bağlıyken baştaki Yeri ile sondaki "Mod hakkında" arası.
List<RowSpec> settingsOf(Spec s) {
  final rows = s.rows;
  expect(rows.last, isA<NavRow>());
  expect((rows.last as NavRow).label, 'Mod hakkında');
  final from = rows.first is ChoiceRow && (rows.first as ChoiceRow).label == 'Yeri' ? 1 : 0;
  return rows.sublist(from, rows.length - 1);
}

/// Bir ayar satırının "Kapalı" parçası (Yeri satırında da "Kapalı" var; o hep ilk satırdır).
Finder get settingOff => segs('Kapalı').last;

void main() {
  group('ilk sayfa ve Mod hakkında', () {
    testWidgets('Modlar\'da ayarı olan kurulu moda dokununca ilk sayfa: başlık modun adı; Yeri, ayarlar, not, en altta Mod hakkında', (t) async {
      final (_, link, tmp) = await boot(t, start: 'modlar');
      await tap(t, find.text('*Hobi'));
      expect(page(t), 'iayar');
      expect(link.reads, 1, reason: 'sayfa açılınca bir kez okunur');
      final s = specOf(t);
      expect(s.head, ['*Hobi']);
      expect(s.face, 'Hb');
      expect(s.back!.target, 'Modlar');
      expect(s.paras, isEmpty);
      expect(s.rows, hasLength(6));
      final place = s.rows[0] as ChoiceRow;
      expect(place.label, 'Yeri');
      expect(place.options, ['Ana menü', 'İkinci menü', 'Kapalı']);
      expect(place.selected, Where.second.index);
      expect((s.rows[1] as ChoiceRow).label, 'Hedefte bip');
      expect((s.rows[2] as StepRow).label, 'Günlük hedef: 60${nb}dk');
      expect((s.rows[3] as ChoiceRow).label, 'L gösterir');
      expect((s.rows[4] as NoteRow).text, 'Bu ayarlar saatte açık durur ve yalnız bu moda gider.');
      final about = s.rows[5] as NavRow;
      expect(about.label, 'Mod hakkında');
      expect(about.value, '');
      expect(find.text('Ayarları'), findsNothing);
      expect(find.text('Uygulamada ayarı yok.'), findsNothing);
      expect(find.text('Hobiye ayırdığın süreyi sayar. A başlatır ya da durdurur, L bugünün toplamını gösterir.'), findsNothing, reason: 'açıklama Mod hakkında\'da');
      await end(t, tmp);
    });

    testWidgets('Mod hakkında: modun sayfası, Ayarları ve Yeri yok; Geri ilk sayfaya (etiketi modun adı), oradan Modlar\'a', (t) async {
      final (_, link, tmp) = await boot(t, start: 'modlar');
      await tap(t, find.text('*Hobi'));
      await tap(t, segs('Hafta'));
      await tap(t, find.text('Mod hakkında'));
      expect(page(t), 'iyabanci');
      expect(link.writes, hasLength(1), reason: 'ilk sayfadan çıkınca bekleyen hemen yazılır');
      var s = specOf(t);
      expect(s.head, ['*Hobi']);
      expect(s.back!.target, '*Hobi');
      expect(s.paras, ['Hobiye ayırdığın süreyi sayar. A başlatır ya da durdurur, L bugünün toplamını gösterir.']);
      expect(s.rows.whereType<ChoiceRow>(), isEmpty, reason: 'Yeri ilk sayfada');
      expect(s.rows.whereType<NavRow>().map((r) => r.label), ['Saatten kaldır'], reason: 'Ayarları satırı yok');
      expect(s.rows.whereType<InfoRow>().map((r) => r.label), containsAll(['Yazar adı', 'Parmak izi']));
      expect(find.text('Ayarları'), findsNothing);
      expect(find.text('Uygulamada ayarı yok.'), findsNothing);
      s.back!.onTap();
      await t.pump(const Duration(milliseconds: 300));
      expect(page(t), 'iayar');
      s = specOf(t);
      expect(s.back!.target, 'Modlar');
      expect((settingsOf(s)[2] as ChoiceRow).selected, 1, reason: 'dönünce saatteki değer');
      s.back!.onTap();
      await t.pump(const Duration(milliseconds: 300));
      expect(page(t), 'modlar');
      await end(t, tmp);
    });

    testWidgets('Yeri ilk sayfada bugünkü gibi: seçince yerinde yazılır, sayfa değişmez', (t) async {
      final (app, _, tmp) = await boot(t, start: 'modlar');
      await tap(t, find.text('*Hobi'));
      await tap(t, segs('Ana menü'));
      await settle(t);
      expect(page(t), 'iayar');
      expect(app.watch.byId(hbId)!.where, Where.main);
      expect((specOf(t).rows[0] as ChoiceRow).selected, Where.main.index);
      await end(t, tmp);
    });

    testWidgets('ayarsız mod bugünkü gibi: doğrudan modun sayfası, Yeri orada, Mod hakkında yok, Geri Modlar\'a', (t) async {
      final (_, _, tmp) = await boot(t, start: 'modlar', json: hbJson(drop: true));
      await tap(t, find.text('*Hobi'));
      expect(page(t), 'iyabanci');
      final s = specOf(t);
      expect(s.back!.target, 'Modlar');
      expect(s.rows.first, isA<ChoiceRow>());
      expect((s.rows.first as ChoiceRow).label, 'Yeri');
      expect(find.text('Mod hakkında'), findsNothing);
      expect(find.text('Ayarları'), findsNothing);
      expect(find.text('Uygulamada ayarı yok.'), findsOneWidget);
      await end(t, tmp);
    });

    testWidgets('boş şemada (alan yok) modun sayfası bugünkü gibi', (t) async {
      final (_, _, tmp) = await boot(t, start: 'modlar', json: hbJson(settings: const []));
      await tap(t, find.text('*Hobi'));
      expect(page(t), 'iyabanci');
      expect(find.text('Mod hakkında'), findsNothing);
      expect(find.text('Uygulamada ayarı yok.'), findsOneWidget);
      await end(t, tmp);
    });

    testWidgets('bilinmeyen tür ya da kural dışı alan: ayar bölümü yok sayılır, modun sayfası bugünkü gibi', (t) async {
      for (final bad in <List<Object?>>[
        [
          {
            'id': 1,
            'type': 'text',
            'label': {'en': 'Name'},
            'default': '',
          },
        ],
        [
          {
            'id': 1,
            'type': 'int',
            'label': {'en': 'Goal'},
            'min': 10,
            'max': 5,
            'step': 1,
            'default': 7,
          },
        ],
      ]) {
        final (_, _, tmp) = await boot(t, start: 'modlar', json: hbJson(settings: bad));
        await tap(t, find.text('*Hobi'));
        expect(page(t), 'iyabanci');
        expect(find.text('Mod hakkında'), findsNothing);
        expect(find.text('Uygulamada ayarı yok.'), findsOneWidget);
        await end(t, tmp);
      }
    });

    testWidgets('eski saatte de ilk sayfa: tek cümle, Yeri ve Mod hakkında (ayar satırı ve not yok)', (t) async {
      final (_, link, tmp) = await boot(t, start: 'modlar', old: true);
      await tap(t, find.text('*Hobi'));
      expect(page(t), 'iayar');
      final s = specOf(t);
      expect(s.head, ['*Hobi']);
      expect(s.paras, ['Ayarlar için önce saat yazılımını güncelle.']);
      expect(s.rows.map((r) => (r as dynamic).label), ['Yeri', 'Mod hakkında']);
      expect(link.reads, 0);
      expect(find.text('Uygulamada ayarı yok.'), findsNothing);
      await end(t, tmp);
    });
  });

  group('ilk sayfanın ayarları', () {
    testWidgets('şemanın sırasıyla: bool seçim, int − + (değer etikette, bölünmez boşluk), choice 2 seçim; en altta not', (t) async {
      final (_, link, tmp) = await boot(t, start: 'iayar');
      expect(page(t), 'iayar');
      expect(link.reads, 1, reason: 'sayfa açılınca bir kez okunur');
      final s = specOf(t);
      expect(s.head, ['*Hobi']);
      expect(s.paras, isEmpty);
      expect(s.face, 'Hb');
      expect(s.back!.target, 'Modlar');
      final rows = settingsOf(s);
      expect(rows, hasLength(4));
      final bip = rows[0] as ChoiceRow;
      expect(bip.label, 'Hedefte bip');
      expect(bip.options, ['Kapalı', 'Açık']);
      expect(bip.selected, 1, reason: 'anahtar yok: varsayılan (true)');
      final goal = rows[1] as StepRow;
      expect(goal.label, 'Günlük hedef: 60${nb}dk');
      expect(goal.enabled, isTrue);
      final shows = rows[2] as ChoiceRow;
      expect(shows.label, 'L gösterir');
      expect(shows.options, ['Bugün', 'Hafta']);
      expect(shows.selected, 0);
      expect(shows.flip, isFalse, reason: 'taslakta seçim satırı yalnız parçadan değişir (noflip)');
      expect(bip.flip, isTrue);
      expect((rows[3] as NoteRow).text, 'Bu ayarlar saatte açık durur ve yalnız bu moda gider.');
      // geri: Modlar
      s.back!.onTap();
      await t.pump(const Duration(milliseconds: 300));
      expect(page(t), 'modlar');
      await end(t, tmp);
    });

    testWidgets('saatteki değerler gösterilir', (t) async {
      final (_, _, tmp) = await boot(t, start: 'iayar', stored: {slot: enc({1: false, 2: 122, 3: 1})});
      final s = settingsOf(specOf(t));
      expect((s[0] as ChoiceRow).selected, 0);
      expect((s[1] as StepRow).label, 'Günlük hedef: 122${nb}dk');
      expect((s[2] as ChoiceRow).selected, 1);
      await end(t, tmp);
    });

    testWidgets('etiket, birim ve seçenekler yazarın metni: ekranın dilinde, yoksa en; dil işaretiyle', (t) async {
      final (_, _, tmp) = await boot(t, start: 'iayar');
      expect(textOf('Hedefte bip').locale, const Locale('tr'));
      expect(textOf('Günlük hedef: 60${nb}dk').locale, const Locale('tr'));
      expect(textOf('Hafta').locale, const Locale('tr'));
      await end(t, tmp);

      final (_, _, tmp2) = await boot(t, start: 'iayar', locale: 'de');
      expect(textOf('Piepton am Ziel').locale, const Locale('de'));
      expect(find.text('Tagesziel: 60${nb}min'), findsOneWidget);
      expect(find.text('Über diesen Mod'), findsOneWidget);
      expect(find.text('Diese Einstellungen liegen unverschlüsselt auf der Uhr und gehen nur an diesen Mod.'), findsOneWidget);
      await end(t, tmp2);

      // yalnız İngilizce yazılmış alan Türkçe ekranda İngilizce, en işaretiyle
      final (_, _, tmp3) = await boot(
        t,
        start: 'iayar',
        json: hbJson(
          settings: [
            {
              'id': 1,
              'type': 'bool',
              'label': {'en': 'Sound'},
              'default': false,
            },
            {
              'id': 2,
              'type': 'choice',
              'label': {'en': 'Mode', 'tr': 'Kip'},
              'options': [
                {'en': 'One'},
                {'en': 'Two', 'tr': 'İki'},
              ],
              'default': 0,
            },
          ],
        ),
      );
      expect(textOf('Sound').locale, const Locale('en'));
      expect(textOf('Kip').locale, const Locale('tr'));
      expect(textOf('One').locale, const Locale('en'));
      expect(textOf('İki').locale, const Locale('tr'));
      expect((settingsOf(specOf(t))[0] as ChoiceRow).options, ['Kapalı', 'Açık'], reason: 'açık/kapalı uygulamanın metni');
      await end(t, tmp3);
    });

    testWidgets('değişiklik birikir, 2 sn durunca tek yazma; değer hemen görünür', (t) async {
      final (_, link, tmp) = await boot(t, start: 'iayar');
      await tap(t, segs('Hafta'));
      (settingsOf(specOf(t))[1] as StepRow).onStep(1);
      await t.pump(const Duration(milliseconds: 100));
      expect((settingsOf(specOf(t))[1] as StepRow).label, 'Günlük hedef: 75${nb}dk', reason: 'adım 15');
      expect(link.writes, isEmpty, reason: 'durulmadan yazılmaz');
      expect(seg('Hafta').on, isTrue);
      await settle(t, 3000);
      expect(link.writes, hasLength(1));
      final v = decoded(link.writes.single);
      expect(v[3], 1);
      expect(v[2], 75);
      expect(v[1], true);
      expect(specOf(t).paras, isEmpty);
      await end(t, tmp);
    });

    testWidgets('int: adım şemanın step\'i; sınırda düğme bir şey yapmaz', (t) async {
      // 240 (en çok) ile başlar
      final (app, link, tmp) = await boot(t, start: 'iayar', stored: {slot: enc({1: true, 2: 240, 3: 0})});
      expect((settingsOf(specOf(t))[1] as StepRow).label, 'Günlük hedef: 240${nb}dk');
      (settingsOf(specOf(t))[1] as StepRow).onStep(1);
      await t.pump(const Duration(milliseconds: 100));
      expect((settingsOf(specOf(t))[1] as StepRow).label, 'Günlük hedef: 240${nb}dk');
      await settle(t, 3000);
      expect(link.writes, isEmpty, reason: 'sınırda değişiklik yok, yazma yok');
      (settingsOf(specOf(t))[1] as StepRow).onStep(-1);
      await t.pump(const Duration(milliseconds: 100));
      expect((settingsOf(specOf(t))[1] as StepRow).label, 'Günlük hedef: 225${nb}dk');
      for (var i = 0; i < 20; i++) {
        (settingsOf(specOf(t))[1] as StepRow).onStep(-1);
        await t.pump(const Duration(milliseconds: 10));
      }
      expect((settingsOf(specOf(t))[1] as StepRow).label, 'Günlük hedef: 15${nb}dk', reason: 'en az 15');
      expect(app.foreignSettingValues(hbId)![2], 15);
      await settle(t, 3000);
      expect(link.writes, hasLength(1));
      expect(decoded(link.writes.single)[2], 15);
      await end(t, tmp);
    });

    testWidgets('birimsiz int: yalnız değer; choice 4 seçenek seçim, 5..6 liste (grup başlığı + seçilebilir satırlar)', (t) async {
      final (app, link, tmp) = await boot(
        t,
        start: 'iayar',
        json: hbJson(
          settings: [
            {
              'id': 1,
              'type': 'int',
              'label': {'en': 'Laps', 'tr': 'Tur'},
              'min': 1,
              'max': 9,
              'step': 1,
              'default': 3,
            },
            {
              'id': 2,
              'type': 'choice',
              'label': {'en': 'Side', 'tr': 'Yön'},
              'options': [
                {'en': 'N', 'tr': 'K'},
                {'en': 'E', 'tr': 'D'},
                {'en': 'S', 'tr': 'G'},
                {'en': 'W', 'tr': 'B'},
              ],
              'default': 2,
            },
            {
              'id': 3,
              'type': 'choice',
              'label': {'en': 'Color', 'tr': 'Renk'},
              'options': [
                {'en': 'Red', 'tr': 'Kırmızı'},
                {'en': 'Green', 'tr': 'Yeşil'},
                {'en': 'Blue', 'tr': 'Mavi'},
                {'en': 'Black', 'tr': 'Siyah'},
                {'en': 'White', 'tr': 'Beyaz'},
              ],
              'default': 1,
            },
          ],
        ),
      );
      final rows = settingsOf(specOf(t));
      expect((rows[0] as StepRow).label, 'Tur: 3');
      final side = rows[1] as ChoiceRow;
      expect(side.options, ['K', 'D', 'G', 'B']);
      expect(side.selected, 2);
      expect((rows[2] as GroupRow).label, 'Renk');
      final picks = rows.sublist(3, 8).cast<PickRow>();
      expect(picks.map((p) => p.label), ['Kırmızı', 'Yeşil', 'Mavi', 'Siyah', 'Beyaz']);
      expect(picks.map((p) => p.picked), [false, true, false, false, false]);
      expect(picks.every((p) => p.locale == const Locale('tr')), isTrue);
      expect(rows[8], isA<NoteRow>());
      expect(rows, hasLength(9));
      await tap(t, find.text('Siyah'));
      expect(app.foreignSettingValues(hbId)![3], 3);
      expect((settingsOf(specOf(t))[6] as PickRow).picked, isTrue);
      await settle(t, 3000);
      expect(link.writes, hasLength(1));
      await end(t, tmp);
    });

    testWidgets('sayfadan çıkınca bekleyen hemen yazılır', (t) async {
      final (_, link, tmp) = await boot(t, start: 'iayar');
      await tap(t, settingOff);
      specOf(t).back!.onTap();
      await t.pump(const Duration(milliseconds: 50));
      await t.pump(const Duration(milliseconds: 500));
      expect(page(t), 'modlar');
      expect(link.writes, hasLength(1), reason: '2 sn beklemeden');
      expect(decoded(link.writes.single)[1], false);
      await end(t, tmp);
    });
  });

  group('haller', () {
    testWidgets('busy: üstte paragraf, satırlar durur, değer kalır; başarılı yazmada paragraf kalkar', (t) async {
      final (_, link, tmp) = await boot(t, start: 'iayar');
      link.answer = SettingsWrite.busy;
      await tap(t, segs('Hafta'));
      await settle(t, 3000);
      expect(link.writes, hasLength(1));
      var s = specOf(t);
      expect(s.paras, ['Saat şu an yazmıyor; birazdan yeniden denenecek.']);
      expect(s.rows, hasLength(6), reason: 'Yeri, üç ayar, not, Mod hakkında');
      expect((settingsOf(s)[2] as ChoiceRow).selected, 1, reason: 'değişiklik uygulamada bekler');
      link.answer = null;
      await tap(t, settingOff);
      await settle(t, 3000);
      s = specOf(t);
      expect(s.paras, isEmpty);
      expect((settingsOf(s)[2] as ChoiceRow).selected, 1);
      expect((settingsOf(s)[0] as ChoiceRow).selected, 0);
      expect((s.rows[0] as ChoiceRow).selected, Where.second.index, reason: 'Yeri değişmedi');
      await end(t, tmp);
    });

    testWidgets('full: üstte paragraf, değer saatteki değere döner', (t) async {
      final (_, link, tmp) = await boot(t, start: 'iayar');
      link.answer = SettingsWrite.full;
      await tap(t, segs('Hafta'));
      await settle(t, 3000);
      final s = specOf(t);
      expect(s.paras, ['Saatte bu modun yeri dolu; ayar yazılamadı.']);
      expect(s.rows, hasLength(6));
      expect((settingsOf(s)[2] as ChoiceRow).selected, 0);
      expect(settingsOf(s).last, isA<NoteRow>());
      await end(t, tmp);
    });

    testWidgets('lost (cevap yok): ayrı metin yok, paragraf gösterilmez', (t) async {
      final (_, link, tmp) = await boot(t, start: 'iayar');
      link.answer = SettingsWrite.lost;
      await tap(t, segs('Hafta'));
      await settle(t, 3000);
      expect(link.writes, isNotEmpty);
      expect(specOf(t).paras, isEmpty);
      expect((settingsOf(specOf(t))[2] as ChoiceRow).selected, 1, reason: 'değişiklik uygulamada bekler');
      await end(t, tmp);
    });

    testWidgets('kimlik tutmadı (refused, taslak düştü): modun sayfasına döner, yeni metin yok', (t) async {
      final (_, link, tmp) = await boot(t, start: 'iayar');
      link.demoForeign[slot] = (uid: kDemoImportUid, label: 'Hx'); // yuvada başka etiketli mod
      await tap(t, segs('Hafta'));
      await settle(t, 3000);
      expect(link.writes, isEmpty, reason: 'kimlik tutmayınca hiçbir şey gönderilmez');
      expect(page(t), 'iyabanci');
      await end(t, tmp);
    });

    testWidgets('eski saat (dev21 öncesi): yalnız cümle, ayar satırı ve not yok (Yeri ve Mod hakkında kalır); saate bir şey sorulmaz', (t) async {
      final (_, link, tmp) = await boot(t, start: 'iayar', old: true);
      final s = specOf(t);
      expect(s.head, ['*Hobi']);
      expect(s.paras, ['Ayarlar için önce saat yazılımını güncelle.']);
      expect(settingsOf(s), isEmpty);
      expect(link.reads, 0);
      expect(find.text('Bu ayarlar saatte açık durur ve yalnız bu moda gider.'), findsNothing);
      await end(t, tmp);
    });

    testWidgets('sayfa açıkken bağlantı koptu: son okunan değerler düz yazı (yazarın dil işaretiyle), denetim yok', (t) async {
      final (app, link, tmp) = await boot(t, start: 'iayar');
      link.state = KernelState.idle;
      await t.runAsync(app.refreshWatch); // dinleyiciler: sayfa yeniden çizilir
      await t.pump(const Duration(milliseconds: 300));
      final s = specOf(t);
      expect(s.off, isTrue);
      expect(s.paras.single, startsWith('Saat bağlı değil'));
      final info = s.rows.whereType<InfoRow>().toList();
      expect(info.map((r) => (r.label, r.value)), [('Hedefte bip', 'açık'), ('Günlük hedef', '60${nb}dk'), ('L gösterir', 'Bugün')]);
      expect(info.every((r) => r.labelLocale == const Locale('tr')), isTrue);
      expect(info[0].valueLocale, isNull, reason: 'açık uygulamanın metni (valueOn, öbür sayfalardaki gibi)');
      expect(info[2].valueLocale, const Locale('tr'));
      expect(s.rows.whereType<ChoiceRow>(), isEmpty, reason: 'bağlı değilken Yeri yok (modun sayfasındaki gibi)');
      expect(settingsOf(s).last, isA<NoteRow>());
      await end(t, tmp);
    });

    testWidgets('bağlı değilken: durum cümlesi, denetim yok, saate bir şey sorulmaz', (t) async {
      final (_, link, tmp) = await boot(t, start: 'iayar', ready: false);
      final s = specOf(t);
      expect(s.off, isTrue);
      expect(s.paras.single, startsWith('Saat bağlı değil'));
      expect(s.rows.whereType<ChoiceRow>(), isEmpty);
      expect(s.rows.whereType<StepRow>(), isEmpty);
      expect(settingsOf(s).single, isA<NoteRow>(), reason: 'değer bilinmiyor: yalnız not; en altta Mod hakkında');
      expect(link.reads, 0);
      await end(t, tmp);
    });
  });
}
