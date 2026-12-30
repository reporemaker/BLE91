// Menü listesinde yerinde düzenleme: satır başındaki çizgilerle sürükle, sondaki çarpıyla menüden kaldır,
// modun kendi sayfasından "Menüden kaldır", ekran okuyucu eylemleri (gösterim modu, saat yok).
import 'dart:io';

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart' hide Tab;
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ble91/app/demo.dart';
import 'package:ble91/app/model.dart';
import 'package:ble91/kernel/firmware_store.dart';
import 'package:ble91/main.dart';
import 'package:ble91/ui/lcd.dart';
import 'package:ble91/ui/parts.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Saate yazmaları sayar; [fail] doğruysa saat onaylamaz.
class CountingState extends DemoState {
  CountingState({required super.link, required super.prefs, required super.store});
  int writes = 0;
  bool fail = false;

  @override
  Future<bool> writeSettings() async {
    writes++;
    await Future<void>.delayed(const Duration(milliseconds: 300));
    notifyListeners();
    return !fail;
  }
}

Future<(CountingState, Directory)> boot(WidgetTester t, {bool connected = true, String start = 'yuzler', void Function(CountingState)? setup}) async {
  t.view.physicalSize = const Size(390 * 3, 844 * 3);
  t.view.devicePixelRatio = 3;
  t.view.padding = const FakeViewPadding(top: 54 * 3, bottom: 34 * 3);
  addTearDown(t.view.reset);
  SharedPreferences.setMockInitialValues({'locale': 'tr'});
  final prefs = await SharedPreferences.getInstance();
  final tmp = Directory.systemTemp.createTempSync('reollee');
  final link = DemoLink(ready: connected);
  final app = CountingState(link: link, prefs: prefs, store: FirmwareStore(tmp));
  if (!connected) app.pairedId = 'demo';
  setup?.call(app);
  if (connected) await t.runAsync(app.refreshWatch);
  await t.pumpWidget(Ble91App(app: app, start: start));
  await t.pump(const Duration(milliseconds: 300));
  return (app, tmp);
}

Future<void> end(WidgetTester t, Directory tmp) async {
  await t.pumpWidget(const SizedBox());
  await t.pump(const Duration(seconds: 2));
  tmp.deleteSync(recursive: true);
}

Future<void> settle(WidgetTester t, [int ms = 1200]) async {
  for (var i = 0; i < ms ~/ 100; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

List<String> ids(CountingState app, Where x) => app.watch.inMenu(x).map((m) => m.id).toList();

/// Satırın ekran okuyucu düğümü (etiketi "ad, değer") ve eylemlerinin adları.
SemanticsNode rowNode(WidgetTester t, String name) => t.getSemantics(find.bySemanticsLabel(RegExp('^${RegExp.escape(name)}, ')));

List<String> actionLabels(SemanticsNode n) => [
  for (final i in n.getSemanticsData().customSemanticsActionIds ?? const <int>[]) CustomSemanticsAction.getAction(i)!.label ?? '',
];

void perform(SemanticsNode n, String label) {
  final id = n.getSemanticsData().customSemanticsActionIds!.firstWhere((i) => CustomSemanticsAction.getAction(i)!.label == label);
  n.owner!.performAction(n.id, SemanticsAction.customAction, id);
}

/// Satırın tutamacına basılı tut, [rows] satır aşağı (eksi: yukarı) sürükle, bırak.
Future<void> dragHandle(WidgetTester t, String name, double rows) async {
  expect(find.bySemanticsLabel('Sürükleyerek taşı: $name'), findsOneWidget, reason: 'tutamaç yok: $name');
  final at = Offset(t.getCenter(find.byType(Grip).first).dx, t.getCenter(find.text(name)).dy);
  final g = await t.startGesture(at);
  await t.pump(const Duration(milliseconds: 700)); // basılı tutma
  final dy = rows * 54 + rows.sign * 12; // satırın yarısını geçsin
  for (var i = 0; i < 10; i++) {
    await g.moveBy(Offset(0, dy / 10));
    await t.pump(const Duration(milliseconds: 16));
  }
  await g.up();
  await t.pump();
  await t.pump(const Duration(milliseconds: 400)); // bırakma canlandırması
  await t.pump(const Duration(milliseconds: 50));
}

void main() {
  setUpAll(() async {
    final loader = FontLoader('Overpass');
    for (final w in [400, 600, 700, 800, 900]) {
      loader.addFont(rootBundle.load('assets/fonts/Overpass-$w.ttf'));
    }
    await loader.load();
  });

  testWidgets('tutamaçla sürükle: yeni sıra hemen saate yazılır, ayrı sıralama düğmesi yok', (t) async {
    final (app, tmp) = await boot(t);
    expect(find.text('Sırayı değiştir'), findsNothing);
    expect(find.byType(Grip), findsNWidgets(3), reason: 'saat yüzünün tutamacı yok');
    await dragHandle(t, 'Alarm', 1);
    expect(ids(app, Where.main), ['saat', 'st', 'al', '00']);
    await settle(t, 1200);
    expect(app.writes, 1);
    expect(ids(app, Where.main), ['saat', 'st', 'al', '00']);
    await end(t, tmp);
  });

  testWidgets('telefonda tutamaç basılı tutunca sürüklenir (gecikmeli), hemen sürüklenmez', (t) async {
    final (app, tmp) = await boot(t);
    expect(find.byType(ReorderableDelayedDragStartListener), findsNWidgets(3));
    expect(find.byWidgetPredicate((w) => w is ReorderableDragStartListener && w is! ReorderableDelayedDragStartListener), findsNothing);
    final before = ids(app, Where.main);
    // basılı tutmadan çekince sıra değişmez (telefonda kaydırma ile karışmasın)
    final at = Offset(t.getCenter(find.byType(Grip).first).dx, t.getCenter(find.text('Alarm')).dy);
    final g = await t.startGesture(at);
    for (var i = 0; i < 10; i++) {
      await g.moveBy(const Offset(0, 6.6));
      await t.pump(const Duration(milliseconds: 16));
    }
    await g.up();
    await settle(t, 600);
    expect(ids(app, Where.main), before);
    expect(app.writes, 0);
    await end(t, tmp);
  });

  testWidgets('Mac: fareyle tutamaç basılı tutmadan hemen sürüklenir, imleç el', (t) async {
    final (app, tmp) = await boot(t);
    t.view.physicalSize = const Size(312 * 2, 640 * 2); // Mac penceresi, arayüz 0,8 ölçekte
    t.view.devicePixelRatio = 2;
    t.view.padding = FakeViewPadding.zero;
    await t.pump(const Duration(milliseconds: 300));
    expect(find.byType(ReorderableDelayedDragStartListener), findsNothing);
    expect(find.byType(ReorderableDragStartListener), findsNWidgets(3));
    final grab = find.byWidgetPredicate((w) => w is MouseRegion && w.cursor == SystemMouseCursors.grab);
    expect(grab, findsNWidgets(3));
    final at = Offset(t.getCenter(find.byType(Grip).first).dx, t.getCenter(find.text('Alarm')).dy);
    final g = await t.startGesture(at, kind: PointerDeviceKind.mouse);
    const dy = (54 + 12) * 0.8; // ekranda bir satırın yarısını geçsin (0,8 ölçek)
    for (var i = 0; i < 10; i++) {
      await g.moveBy(const Offset(0, dy / 10));
      await t.pump(const Duration(milliseconds: 16));
    }
    expect(find.byWidgetPredicate((w) => w is MouseRegion && w.cursor == SystemMouseCursors.grabbing), findsOneWidget, reason: 'sürüklerken imleç kapalı el');
    await g.up();
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    expect(ids(app, Where.main), ['saat', 'st', 'al', '00']);
    await settle(t, 1200);
    expect(app.writes, 1);
    await end(t, tmp);
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  // Mac'te arayüz 0,8 ölçekte (DeskScale): sürüklenen satırın görüntüsü eskiden imlecin yaklaşık 5 satır üstünde
  // çiziliyordu (Flutter proxy'yi ölçeksiz global koordinatla konumlar). Tutulan nokta imlecin altında kalmalı.
  for (final mac in [true, false]) {
    testWidgets(
      '${mac ? 'Mac (0,8 ölçek)' : 'telefon (ölçeksiz)'}: sürüklenen satır imlecin altında kalır',
      (t) async {
        final (app, tmp) = await boot(t);
        if (mac) {
          t.view.physicalSize = const Size(312 * 2, 900 * 2); // uzun Mac penceresi: hata aşağıda büyür
          t.view.devicePixelRatio = 2;
          t.view.padding = FakeViewPadding.zero;
          await t.pump(const Duration(milliseconds: 300));
        }
        final s = mac ? 0.8 : 1.0;
        final drag = find.byWidgetPredicate((w) => w is Grip && w.color == LcdColors.light.lcd); // sürüklenen satırın tutamacı
        final start = t.getCenter(find.byType(Grip).first);
        final g = await t.startGesture(start, kind: mac ? PointerDeviceKind.mouse : PointerDeviceKind.touch);
        if (!mac) await t.pump(const Duration(milliseconds: 700)); // telefonda basılı tutma
        var at = start;
        for (final dy in [20.0, 26.0, 20.0]) {
          await g.moveBy(Offset(0, dy * s));
          at += Offset(0, dy * s);
          await t.pump(const Duration(milliseconds: 16));
          await t.pump(const Duration(milliseconds: 300)); // kalkma canlandırması biter
          expect(drag, findsOneWidget);
          final c = t.getCenter(drag);
          expect((c.dy - at.dy).abs(), lessThan(1.5), reason: 'dikey: tutamaç imlecin altında (fark ${c.dy - at.dy})');
          expect((c.dx - at.dx).abs(), lessThan(1.5), reason: 'yatay (fark ${c.dx - at.dx})');
        }
        await g.up();
        await t.pump();
        // bırakınca satır yeni yerine süzülür (250 ms): sonunda bıraktığı yere oturur, sıçramaz
        await t.pump(const Duration(milliseconds: 235));
        expect(drag, findsOneWidget);
        final landing = t.getCenter(drag);
        await t.pump(const Duration(milliseconds: 400));
        expect(ids(app, Where.main), ['saat', 'st', 'al', '00'], reason: 'sıra imlece göre değişir');
        final placed = t.getCenter(find.descendant(of: find.byKey(const ValueKey('al')).first, matching: find.byType(Grip)));
        expect((landing - placed).distance, lessThan(3), reason: 'bırakma canlandırması yeni yerde biter (fark ${landing - placed})');
        await settle(t, 1200);
        await end(t, tmp);
      },
      variant: mac ? TargetPlatformVariant.only(TargetPlatform.macOS) : const DefaultTestVariant(),
    );
  }

  testWidgets('saat yüzü ilk sırada kalır: önüne sürüklenen satır ikinci olur', (t) async {
    final (app, tmp) = await boot(t);
    await dragHandle(t, 'Geri sayım', -3);
    expect(ids(app, Where.main), ['saat', 'st', 'al', '00']);
    await settle(t, 1200);
    expect(ids(app, Where.main).first, 'saat');
    await end(t, tmp);
  });

  testWidgets('çarpı: mod menüden çıkar (kapalı), Modlar listesinde durur', (t) async {
    final (app, tmp) = await boot(t);
    expect(find.bySemanticsLabel('Menüden kaldır: Saat'), findsNothing, reason: 'saat yüzü sabit');
    expect(find.bySemanticsLabel('Menüden kaldır: Info'), findsNothing, reason: '00 kapatılamaz');
    await t.tap(find.bySemanticsLabel('Menüden kaldır: Geri sayım'));
    await t.pump();
    expect(app.watch.byId('st')!.where, Where.off);
    expect(find.textContaining('Geri sayım'), findsNothing);
    await settle(t, 1200);
    expect(app.writes, 1);
    expect(app.watch.byId('st')!.where, Where.off);
    await t.tap(find.text('Modlar'));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('Geri sayım'), findsOneWidget);
    await end(t, tmp);
  });

  testWidgets('ekran okuyucu: yukarı, aşağı, menüden kaldır eylemleri; sabit ve kapatılamayan satır kısıtlı', (t) async {
    final handle = t.ensureSemantics();
    final (app, tmp) = await boot(t);
    expect(actionLabels(rowNode(t, 'Saat')), isEmpty);
    expect(actionLabels(rowNode(t, 'Alarm')), ['Aşağı taşı: Alarm', 'Menüden kaldır: Alarm'], reason: 'saat yüzünün önüne geçilmez');
    expect(actionLabels(rowNode(t, 'Info')), ['Yukarı taşı: Info'], reason: 'son satır, kapatılamaz');
    perform(rowNode(t, 'Info'), 'Yukarı taşı: Info');
    await t.pump();
    expect(ids(app, Where.main), ['saat', 'al', '00', 'st']);
    await settle(t, 1200);
    perform(rowNode(t, 'Alarm'), 'Menüden kaldır: Alarm');
    await t.pump();
    await settle(t, 1200);
    expect(app.watch.byId('al')!.where, Where.off);
    expect(app.writes, 2);
    handle.dispose();
    await end(t, tmp);
  });

  testWidgets('yazılamazsa eski sıra geri gelir, altta tek cümle', (t) async {
    final (app, tmp) = await boot(t, setup: (a) => a.fail = true);
    await dragHandle(t, 'Alarm', 1);
    await settle(t, 600);
    expect(ids(app, Where.main), ['saat', 'al', 'st', '00']);
    expect(find.text('Yazılamadı. Saat cevap vermedi.'), findsOneWidget);
    await t.tap(find.bySemanticsLabel('Menüden kaldır: Alarm'));
    await t.pump();
    await settle(t, 600);
    expect(app.watch.byId('al')!.where, Where.main);
    expect(ids(app, Where.main), ['saat', 'al', 'st', '00'], reason: 'kaldırılan satır eski yerine döner');
    await end(t, tmp);
  });

  testWidgets('yeni sıra yalnız saat onaylayınca duyurulur', (t) async {
    final said = <String>[];
    t.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<dynamic>(SystemChannels.accessibility, (m) async {
      final data = (m as Map)['data'];
      if (m['type'] == 'announce' && data is Map) said.add(data['message'] as String);
      return null;
    });
    addTearDown(() => t.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<dynamic>(SystemChannels.accessibility, null));
    final (app, tmp) = await boot(t, setup: (a) => a.fail = true);
    await dragHandle(t, 'Alarm', 1);
    await settle(t, 600);
    expect(find.text('Yazılamadı. Saat cevap vermedi.'), findsOneWidget);
    expect(said.where((s) => s.contains('sıra')), isEmpty, reason: 'yazılamadı: yeni yer duyurulmaz');
    app.fail = false;
    await dragHandle(t, 'Alarm', 1);
    expect(said.where((s) => s.contains('sıra')), isEmpty, reason: 'saat onaylamadan duyurulmaz');
    await settle(t, 1200);
    expect(said, contains('Alarm, 3. sıra'));
    await end(t, tmp);
  });

  testWidgets('saat bağlı değilken: aynı liste, tutamaç ve çarpı sönük ve basılmaz, cümle durumu söyler', (t) async {
    final (app, tmp) = await boot(t, connected: false);
    expect(find.byType(Grip), findsNWidgets(3), reason: 'son bilinen sıra aynı biçimde görünür');
    expect(find.byType(ReorderableDelayedDragStartListener), findsNothing, reason: 'bağlı değilken sürüklenmez');
    // tek cümle: durum ve ne zaman düzenlenebileceği; ana menüde ekleme yok, "eklemek" yazmaz
    expect(find.textContaining('sıralamak ve kaldırmak için yakına getir.'), findsOneWidget);
    expect(find.textContaining('eklemek'), findsNothing);
    final before = ids(app, Where.main);
    await dragHandle(t, 'Alarm', 1);
    await t.tap(find.byType(Cross).first, warnIfMissed: false);
    await settle(t, 600);
    expect(ids(app, Where.main), before, reason: 'sıra ve menü değişmez');
    expect(app.writes, 0);
    await end(t, tmp);
  });

  testWidgets('ikinci menü: modun kendi sayfasından menüden kaldır, listeye döner', (t) async {
    final (app, tmp) = await boot(t, start: 'yuzler2', setup: (a) => a.watch.add('8'));
    expect(find.byType(Grip), findsNothing, reason: 'tek satır sıralanmaz');
    await t.tap(find.text('Karar topu'));
    await t.pump(const Duration(milliseconds: 300));
    final remove = find.text('Menüden kaldır');
    await t.ensureVisible(remove);
    await t.pump();
    await t.tap(remove);
    await t.pump();
    await settle(t, 1200);
    expect(app.watch.byId('8')!.where, Where.off);
    expect(find.text('Karar topu'), findsNothing);
    expect(find.textContaining('İkinci menü boş.'), findsOneWidget);
    await end(t, tmp);
  });

  testWidgets('sabit ve kapatılamayan modun sayfasında "Menüden kaldır" yok', (t) async {
    final (_, tmp) = await boot(t);
    await t.tap(find.text('Info'));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('Menüden kaldır'), findsNothing);
    await t.tap(find.text('Geri'));
    await t.pump(const Duration(milliseconds: 300));
    await t.tap(find.text('Saat').first);
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('Menüden kaldır'), findsNothing);
    await end(t, tmp);
  });
}
