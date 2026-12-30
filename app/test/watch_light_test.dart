// Saatin ışığı (Görev 9.6, çekirdek 0.2.0-dev22): Ayarlar > Saatin ışığı. Satır değeri, süre ve renk seçimi, saate giden
// 'E' 'L', saatin reddi, eski saat (dev21) ve bağlı değilken son bilinen değer. Gerçek AppState, sahte bağlantı.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart' hide Tab;
import 'package:flutter_test/flutter_test.dart';
import 'package:ble91/app/app_state.dart';
import 'package:ble91/app/demo.dart';
import 'package:ble91/kernel/firmware_store.dart';
import 'package:ble91/kernel/kernel_link.dart';
import 'package:ble91/kernel/protocol.dart';
import 'package:ble91/l10n/app_localizations_de.dart';
import 'package:ble91/l10n/app_localizations_en.dart';
import 'package:ble91/l10n/app_localizations_tr.dart';
import 'package:ble91/main.dart';
import 'package:ble91/screens/shell.dart';
import 'package:ble91/ui/lcd.dart' show nb;
import 'package:ble91/ui/page.dart' show ChoiceRow, GroupRow, InfoRow, NavRow, PickRow, Spec;
import 'package:shared_preferences/shared_preferences.dart';

/// Bluetooth'suz bağlantı: saatin ışığını main.c gibi tutar ('G' 'L' -> "GL|süre|renk", 'E' 'L' -> "OK EL" / "ERR EL");
/// dev22'den eskisi 'G'ye ayar satırı, 'E'ye "ERR E" der (uygulama ona hiç göndermemeli). Başka komutlara cevap yok.
class LightLink extends KernelLink {
  LightLink(String version, {bool ready = true}) {
    state = ready ? KernelState.ready : KernelState.idle;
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

  final List<Uint8List> sent = [];
  int dur = 1, color = 6;

  /// 'E' 'L'ye "ERR EL" (depo yazılamadı gibi).
  bool fails = false;

  List<List<int>> get lightCommands => [
    for (final c in sent)
      if (c.length >= 2 && (c[0] == 0x47 || c[0] == 0x45) && c[1] == 0x4C) c.toList(),
  ];

  @override
  Future<String?> command(Uint8List cmd, {Duration timeout = const Duration(seconds: 5)}) async {
    sent.add(cmd);
    final dev22 = versionAtLeast(status?.version, kLightMin);
    if (cmd.length == 2 && cmd[0] == 0x47 && cmd[1] == 0x4C) return dev22 ? 'GL|$dur|$color' : 'G|7|30|1|0|1|1|0|0|0|5|0||';
    if (cmd.length == 4 && cmd[0] == 0x45 && cmd[1] == 0x4C) {
      if (!dev22) return 'ERR E';
      if (fails || cmd[2] > 3 || cmd[3] > 6) return 'ERR EL';
      dur = cmd[2];
      color = cmd[3];
      return 'OK EL';
    }
    return null;
  }
}

void main() {
  final tr = AppLocalizationsTr();
  late AppState app;
  late LightLink link;
  late Directory tmp;

  ShellState shell(WidgetTester t) => t.state<ShellState>(find.byType(AppShell));
  Spec spec(WidgetTester t) => shell(t).spec(shell(t).id);
  String rowValue(WidgetTester t) => (shell(t).spec('ayarlar').rows.whereType<NavRow>().firstWhere((r) => r.label == tr.rowWatchLight)).value;
  List<PickRow> picks(WidgetTester t) => spec(t).rows.whereType<PickRow>().toList();

  Future<void> boot(WidgetTester t, String version, {bool ready = true, Map<String, Object> prefs = const {}}) async {
    t.view.physicalSize = const Size(390 * 3, 844 * 3);
    t.view.devicePixelRatio = 3;
    t.view.padding = const FakeViewPadding(top: 54 * 3, bottom: 34 * 3);
    addTearDown(t.view.reset);
    SharedPreferences.setMockInitialValues({'locale': 'tr', 'paired': 'fake', 'pairedWid': '0102030405060708', ...prefs});
    final p = await SharedPreferences.getInstance();
    tmp = Directory.systemTemp.createTempSync('ble91_light_');
    link = LightLink(version, ready: ready);
    app = AppState(link: link, prefs: p, store: FirmwareStore(tmp))..watchVersion = version;
    if (ready) await t.runAsync(app.readLight);
    await t.pumpWidget(Ble91App(app: app, start: 'ayarlar'));
    await t.pump(const Duration(milliseconds: 300));
  }

  Future<void> end(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 2));
    link.dispose();
    tmp.deleteSync(recursive: true);
  }

  /// Dokunur, sonra kareler çizilir (sahte bağlantının cevabı hemen gelir; yazma onayının 700 ms'lik yanıp sönmesi de biter).
  Future<void> tapText(WidgetTester t, String text) async {
    final f = find.text(text).evaluate().isNotEmpty ? find.text(text) : find.text(nb(text)); // "5 sn": bölünmez boşluk
    expect(f, findsWidgets, reason: 'ekranda yok: $text');
    await t.ensureVisible(f.first);
    await t.pump();
    await t.tap(f.first);
    for (var i = 0; i < 12; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> openLight(WidgetTester t) async {
    await tapText(t, tr.rowWatchLight);
    expect(shell(t).id, 'aisik');
  }

  testWidgets('dev22: satır "2 sn, Beyaz"; sayfada süre 1/2/3/5 ve 7 renk; Mor -> E L 1 5, satır "2 sn, Mor"', (t) async {
    await boot(t, '0.2.0-dev22');
    expect(link.lightCommands, [
      [0x47, 0x4C],
    ]);
    expect(app.light, (dur: 1, color: 6));
    expect(rowValue(t), '2 sn, Beyaz');
    expect(find.text(nb('2 sn, Beyaz')), findsOneWidget);
    await openLight(t);
    final s = spec(t);
    expect(s.head, ['Işık.']);
    expect(s.paras, [tr.lightBody]);
    final dur = s.rows.whereType<ChoiceRow>().single;
    expect(dur.label, tr.rowLightDuration);
    expect(dur.options, ['1 sn', '2 sn', '3 sn', '5 sn']);
    expect(dur.selected, 1);
    expect(s.rows.whereType<GroupRow>().single.label, tr.rowLightColor);
    expect([for (final p in picks(t)) p.label], ['Yeşil', 'Mavi', 'Kırmızı', 'Sarı', 'Turkuaz', 'Mor', 'Beyaz']);
    expect([for (final p in picks(t)) p.picked], [false, false, false, false, false, false, true]);
    // sıra: süre, grup başlığı, yedi renk
    expect(s.rows.indexOf(dur), 0);
    expect(s.rows[1], isA<GroupRow>());

    await tapText(t, 'Mor');
    expect(link.lightCommands.last, [0x45, 0x4C, 1, 5]);
    expect(app.light, (dur: 1, color: 5));
    expect(spec(t).err, isNull);
    expect([for (final p in picks(t)) p.picked], [false, false, false, false, false, true, false]);
    expect(rowValue(t), '2 sn, Mor');
    expect(app.prefs.getInt('lightCol'), 5);

    // süre: 5 sn -> E L 3 5 (renk korunur)
    await tapText(t, '5 sn');
    expect(link.lightCommands.last, [0x45, 0x4C, 3, 5]);
    expect(rowValue(t), '5 sn, Mor');
    // seçili satıra yeniden dokunmak bir şey göndermez
    final n = link.sent.length;
    await tapText(t, 'Mor');
    expect(link.sent.length, n);

    // Geri: Ayarlar listesinde yeni değer
    await tapText(t, tr.tabSettings);
    expect(shell(t).id, 'ayarlar');
    expect(find.text(nb('5 sn, Mor')), findsOneWidget);
    await end(t);
  });

  testWidgets('dev22: saat "ERR EL" derse değer eski kalır ve altta yazma hatası görünür', (t) async {
    await boot(t, '0.2.0-dev22');
    await openLight(t);
    link.fails = true;
    await tapText(t, 'Mor');
    expect(link.lightCommands.last, [0x45, 0x4C, 1, 5]);
    expect(app.light, (dur: 1, color: 6));
    expect(spec(t).err, tr.writeFailedInline);
    expect(find.text(tr.writeFailedInline), findsOneWidget);
    expect([for (final p in picks(t)) p.picked], [false, false, false, false, false, false, true]);
    expect(rowValue(t), '2 sn, Beyaz');
    // süre de aynı: 1 sn reddedilir, seçim 2 sn'de kalır
    await tapText(t, '1 sn');
    expect(link.lightCommands.last, [0x45, 0x4C, 0, 6]);
    expect(spec(t).rows.whereType<ChoiceRow>().single.selected, 1);
    await end(t);
  });

  testWidgets('dev21: sayfa lightOld der, ışık komutu hiç gitmez; satırın değeri boş', (t) async {
    await boot(t, '0.2.0-dev21');
    expect(app.caps.light, isFalse);
    expect(rowValue(t), '');
    await openLight(t);
    final s = spec(t);
    expect(s.head, ['Işık.']);
    expect(s.paras, [tr.lightOld]);
    expect(s.rows, isEmpty);
    expect(link.lightCommands, isEmpty, reason: 'eski saate G L / E L gitmez');
    await end(t);
  });

  testWidgets('bağlı değilken son bilinen değer düz yazı; seçim yok, komut gitmez', (t) async {
    await boot(t, '0.2.0-dev22', ready: false, prefs: {'lightDur': 2, 'lightCol': 3, 'watchVersion': '0.2.0-dev22'});
    expect(app.connected, isFalse);
    expect(app.light, (dur: 2, color: 3));
    expect(rowValue(t), '3 sn, Sarı');
    await openLight(t);
    final s = spec(t);
    expect(s.off, isTrue);
    expect(s.paras, [tr.offBody(shell(t).when(app.lastSeen))]);
    expect(s.rows.whereType<ChoiceRow>(), isEmpty);
    expect(s.rows.whereType<PickRow>(), isEmpty);
    final info = s.rows.whereType<InfoRow>().toList();
    expect([for (final r in info) (r.label, r.value)], [(tr.rowLightDuration, '3 sn'), (tr.rowLightColor, 'Sarı')]);
    expect(link.lightCommands, isEmpty);
    await end(t);
  });

  testWidgets('bağlanınca ve sayfa açılınca saatten okunur; Saati unut değeri siler', (t) async {
    await boot(t, '0.2.0-dev22', ready: false);
    expect(app.light, isNull);
    expect(rowValue(t), '');
    link.color = 2;
    await t.runAsync(() async {
      link.state = KernelState.ready;
      link.notifyListeners(); // AppState bağlantıyı görür, saat ayarlarını okur
      for (var i = 0; i < 40 && app.light == null; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 25));
      }
    });
    await t.pump(const Duration(milliseconds: 100));
    expect(app.light, (dur: 1, color: 2));
    expect(rowValue(t), '2 sn, Kırmızı');
    // saatte tuşlarla değişmez ama başka bir cihaz yazmış olabilir: sayfa açılınca yeniden okunur
    link.color = 4;
    final before = link.lightCommands.length;
    await openLight(t);
    expect(link.lightCommands.length, before + 1);
    expect(app.light, (dur: 1, color: 4));
    await t.runAsync(app.forget);
    expect(app.light, isNull);
    expect(app.prefs.getInt('lightDur'), isNull);
    await end(t);
  });

  test('metinler: valueLight üç dilde, renk sırası çekirdekle aynı; İngilizce UK yazımı', () {
    final en = AppLocalizationsEn(), de = AppLocalizationsDe();
    expect(tr.valueLight(2, tr.colorWhite), '2 sn, Beyaz');
    expect(en.valueLight(2, en.colorWhite), '2 s, White');
    expect(de.valueLight(2, de.colorWhite), '2 s, Weiß');
    expect(en.rowLightColor, 'Colour');
    expect(en.lightBody, contains('colour'));
    expect([tr.colorGreen, tr.colorBlue, tr.colorRed, tr.colorYellow, tr.colorCyan, tr.colorPurple, tr.colorWhite], [
      'Yeşil',
      'Mavi',
      'Kırmızı',
      'Sarı',
      'Turkuaz',
      'Mor',
      'Beyaz',
    ]);
  });

  test('gösterim: varsayılan 2 sn beyaz, yazma onaylanır', () async {
    SharedPreferences.setMockInitialValues({'locale': 'tr'});
    final p = await SharedPreferences.getInstance();
    final dir = Directory.systemTemp.createTempSync('ble91_light_demo_');
    final d = DemoState(link: DemoLink(), prefs: p, store: FirmwareStore(dir));
    expect(d.caps.light, isTrue);
    expect(d.light, kLightDefault);
    expect(await d.setLight(3, 1), isTrue);
    expect(d.light, (dur: 3, color: 1));
    d.link.dispose();
    dir.deleteSync(recursive: true);
  });
}
