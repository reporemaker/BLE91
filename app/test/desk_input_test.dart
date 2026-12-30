// Masaüstünde fare ve klavye (lib/ui/parts.dart DeskFocus, lib/ui/page.dart _DeskKeys): el imleci, Tab ile odak,
// Enter ile basma, yalnız klavyede görünen odak halkası, Esc ve ⌘[ geri, ⌘1–3 sekmeler, pencereyle uzayan liste.
// Telefonda bunların hiçbiri yok.
import 'dart:io';

import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart' hide Tab;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ble91/app/demo.dart';
import 'package:ble91/kernel/firmware_store.dart';
import 'package:ble91/main.dart';
import 'package:ble91/screens/shell.dart';
import 'package:ble91/ui/lcd.dart';
import 'package:ble91/ui/parts.dart';
import 'package:shared_preferences/shared_preferences.dart';

final mac = TargetPlatformVariant.only(TargetPlatform.macOS);

/// Mac penceresi (nokta); telefonda 390 × 844.
Future<(DemoState, Directory)> boot(
  WidgetTester t, {
  String start = 'yuzler',
  Size window = const Size(312, 640),
  bool phone = false,
  bool ready = true,
}) async {
  if (phone) {
    t.view.physicalSize = const Size(390 * 3, 844 * 3);
    t.view.devicePixelRatio = 3;
    t.view.padding = const FakeViewPadding(top: 54 * 3, bottom: 34 * 3);
  } else {
    t.view.physicalSize = window * 2;
    t.view.devicePixelRatio = 2;
    t.view.padding = FakeViewPadding.zero;
  }
  addTearDown(t.view.reset);
  SharedPreferences.setMockInitialValues({'locale': 'tr'});
  final prefs = await SharedPreferences.getInstance();
  final tmp = Directory.systemTemp.createTempSync('reollee');
  final link = DemoLink(ready: ready);
  final app = DemoState(link: link, prefs: prefs, store: FirmwareStore(tmp));
  if (!ready) app.pairedId = 'demo';
  if (ready) await t.runAsync(app.refreshWatch);
  await t.pumpWidget(Ble91App(app: app, start: start));
  await t.pump(const Duration(milliseconds: 300));
  return (app, tmp);
}

Future<void> end(WidgetTester t, Directory tmp) async {
  await t.pumpWidget(const SizedBox());
  await t.pump(const Duration(seconds: 2));
  tmp.deleteSync(recursive: true);
}

Future<void> settle(WidgetTester t) async {
  for (var i = 0; i < 6; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

String page(WidgetTester t) => t.state<ShellState>(find.byType(AppShell)).id;

/// Etiketi [label] olan Pressable'ın odak düğümü.
FocusNode focusOf(WidgetTester t, String label) {
  final p = find.byWidgetPredicate((w) => w is Pressable && w.label == label);
  return Focus.of(t.element(find.descendant(of: p, matching: find.byType(GestureDetector)).first));
}

final ring = find.byWidgetPredicate((w) => w is CustomPaint && w.foregroundPainter?.runtimeType.toString() == '_RingPainter');

void main() {
  setUpAll(() async {
    final loader = FontLoader('Overpass');
    for (final w in [400, 600, 700, 800, 900]) {
      loader.addFont(rootBundle.load('assets/fonts/Overpass-$w.ttf'));
    }
    await loader.load();
  });

  testWidgets('telefonda odak, imleç ve kısayol yok', (t) async {
    final (_, tmp) = await boot(t, phone: true);
    expect(find.byType(FocusableActionDetector), findsNothing);
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
    await t.sendKeyEvent(LogicalKeyboardKey.digit3);
    await t.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
    await settle(t);
    expect(page(t), 'yuzler');
    await end(t, tmp);
  });

  testWidgets('Mac: denetimlerde el imleci; basılamayan düğmede yok', (t) async {
    final (_, tmp) = await boot(t, start: 'modlar', ready: false);
    final click = find.byWidgetPredicate((w) => w is FocusableActionDetector && w.mouseCursor == SystemMouseCursors.click);
    expect(click, findsWidgets);
    final cta = find.byType(Cta);
    expect(
      find.descendant(of: cta, matching: click),
      findsNothing,
      reason: 'bağlı değilken "Mod ekle" basılamaz',
    );
    await end(t, tmp);
  }, variant: mac);

  testWidgets('Mac: klavyeyle odaklanan parça halka gösterir, Enter basar', (t) async {
    final (_, tmp) = await boot(t);
    expect(ring, findsNothing);
    FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTraditional;
    addTearDown(() => FocusManager.instance.highlightStrategy = FocusHighlightStrategy.automatic);
    focusOf(t, 'İkinci menü').requestFocus();
    await t.pump();
    expect(ring, findsOneWidget, reason: 'klavye odağında 2 px mürekkep halka');
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await settle(t);
    expect(page(t), 'yuzler2');
    await end(t, tmp);
  }, variant: mac);

  testWidgets('Mac: fareyle basınca halka çıkmaz', (t) async {
    final (_, tmp) = await boot(t);
    await t.tap(find.text('Modlar'), kind: PointerDeviceKind.mouse);
    await settle(t);
    expect(page(t), 'modlar');
    expect(ring, findsNothing);
    await end(t, tmp);
  }, variant: mac);

  testWidgets('Mac: Esc ve ⌘[ geri tuşuyla aynı yere, ⌘1–3 sekmeler', (t) async {
    final (app, tmp) = await boot(t, start: 'modlar');
    await t.tap(find.text('Alarm').first, kind: PointerDeviceKind.mouse);
    await settle(t);
    expect(page(t), 'modyer');
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(t);
    expect(page(t), 'modlar');
    await t.tap(find.text('Alarm').first, kind: PointerDeviceKind.mouse);
    await settle(t);
    await t.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
    await t.sendKeyEvent(LogicalKeyboardKey.bracketLeft);
    await t.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
    await settle(t);
    expect(page(t), 'modlar');
    for (final (k, id) in [(LogicalKeyboardKey.digit3, 'ayarlar'), (LogicalKeyboardKey.digit1, 'home'), (LogicalKeyboardKey.digit2, 'yuzler')]) {
      await t.sendKeyDownEvent(LogicalKeyboardKey.metaLeft);
      await t.sendKeyEvent(k);
      await t.sendKeyUpEvent(LogicalKeyboardKey.metaLeft);
      await settle(t);
      expect(page(t), id);
    }
    // sekme kökünde geri tuşu yok: Esc bir şey yapmaz
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await settle(t);
    expect(page(t), 'yuzler');
    expect(app.paired, isTrue);
    await end(t, tmp);
  }, variant: mac);

  testWidgets('Mac: liste pencereyle uzar, telefonda 428', (t) async {
    double listH(WidgetTester t) => t.getSize(find.byType(RawScrollbar)).height;
    var (_, tmp) = await boot(t);
    final base = listH(t);
    await end(t, tmp);
    (_, tmp) = await boot(t, window: const Size(312, 800));
    expect(listH(t) - base, closeTo(800 / 0.8 - 844, 0.01), reason: 'pencerenin 844 mantıksal noktayı aşan boyu listeye gider');
    final sb = t.widget<RawScrollbar>(find.byType(RawScrollbar));
    expect(sb.thumbVisibility, isTrue, reason: 'masaüstünde sığmayan liste çubuğu hep gösterir');
    await end(t, tmp);
  }, variant: mac);

  testWidgets('telefonda liste 428 ve çubuk yalnız kayarken', (t) async {
    final (_, tmp) = await boot(t, phone: true);
    expect(t.widget<RawScrollbar>(find.byType(RawScrollbar)).thumbVisibility, isFalse);
    final low = find.ancestor(of: find.byType(RawScrollbar), matching: find.byType(SizedBox)).first;
    expect(t.getSize(low).height, 428);
    await end(t, tmp);
  });

  testWidgets('basılamayan ana düğmenin yazısı zemin renginde (sönük parça)', (t) async {
    // Modlar'da artık ana düğme yok ("Mod ekle" kalktı): boş numara alanının "Saate yaz"ı basılamaz
    final (_, tmp) = await boot(t, start: 'fwanew', ready: false, phone: true);
    final text = t.widget<Text>(find.descendant(of: find.byType(Cta), matching: find.byType(Text)));
    expect(text.style!.color, LcdColors.light.lcd);
    await end(t, tmp);
  });
}
