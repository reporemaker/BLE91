// İlk kurulum: saat silinmeden önce dönüş kopyası alınır; alınamazsa kurulum kendiliğinden sürmez.
import 'dart:io';

import 'package:ble91/app/app_state.dart';
import 'package:ble91/app/demo.dart';
import 'package:ble91/kernel/firmware_store.dart';
import 'package:ble91/kernel/kernel_link.dart';
import 'package:ble91/kernel/stock_ollee.dart';
import 'package:ble91/kernel/updater.dart';
import 'package:ble91/main.dart';
import 'package:ble91/screens/pair.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Yakında yalnız resmi yazılımlı bir saat var.
class StockLink extends DemoLink {
  StockLink() : super(ready: false);
  @override
  Future<List<FoundWatch>> scanWatches({Duration window = const Duration(seconds: 20), Duration settle = const Duration(milliseconds: 1500)}) async {
    lastStock = [FoundWatch('stock', -50)];
    return const [];
  }
}

class StockState extends DemoState {
  StockState({required super.link, required super.prefs, required super.store});
  List<OlleeTake> takes = [];
  bool copy = false;
  int store_ = 0, installs = 0;

  @override
  Future<String?> stockBoard(String id) async => kSupportedBoard;
  @override
  Future<void> checkRestore() async => hasRestore = copy;
  @override
  Future<OlleeTake> takeFromOllee() async {
    final r = takes.removeAt(0);
    if (r == OlleeTake.ok) hasRestore = copy = true;
    return r;
  }

  @override
  Future<bool> openOlleeStore() async => ++store_ > 0;
  @override
  Future<UpdateResult> firstInstall(String id, void Function(UpdateStep, double) onStep) async {
    installs++;
    return UpdateResult.fail(UpdateFailure.refused, 'deneme');
  }
}

void main() {
  late Directory tmp;
  setUp(() => tmp = Directory.systemTemp.createTempSync('ble91copy'));
  tearDown(() => tmp.deleteSync(recursive: true));

  Future<StockState> boot(WidgetTester t, List<OlleeTake> takes, {bool android = true}) async {
    t.view.physicalSize = const Size(390 * 3, 844 * 3);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    SharedPreferences.setMockInitialValues({'locale': 'tr'});
    final app = StockState(link: StockLink(), prefs: await SharedPreferences.getInstance(), store: FirmwareStore(tmp))
      ..takes = takes
      ..olleeSource = android;
    await t.pumpWidget(Ble91App(app: app, pairStart: PairStep.lost));
    await t.pump(const Duration(milliseconds: 300));
    return app;
  }

  Future<void> tap(WidgetTester t, String s) async {
    await t.tap(find.text(s).first);
    for (var i = 0; i < 8; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> toBoard(WidgetTester t) async {
    await tap(t, 'Yeniden ara');
    await tap(t, 'Kartı denetle');
  }

  Future<void> end(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 2));
  }

  testWidgets('Ollee uygulaması varsa kopya onaydan önce alınır', (t) async {
    final app = await boot(t, [OlleeTake.ok]);
    await toBoard(t);
    expect(find.textContaining('kopyası hazır'), findsOneWidget);
    expect(app.installs, 0);
    await tap(t, 'Sil ve kur');
    expect(app.installs, 1);
    await end(t);
  });

  testWidgets('yoksa Play Store açılır, dönünce yeniden bakılır', (t) async {
    final app = await boot(t, [OlleeTake.noApp, OlleeTake.noApp, OlleeTake.ok]);
    await toBoard(t);
    expect(find.text('Sil ve kur'), findsNothing);
    await tap(t, "Play Store'da aç");
    expect(app.store_, 1);
    await tap(t, 'Yeniden dene');
    expect(find.text("Play Store'da aç"), findsOneWidget, reason: 'hâlâ kurulu değil');
    await tap(t, "Play Store'da aç");
    await tap(t, 'Yeniden dene');
    expect(find.textContaining('kopyası hazır'), findsOneWidget);
    expect(app.installs, 0);
    await end(t);
  });

  testWidgets('kopyasız kurulum ayrıca seçilir ve onayda söylenir', (t) async {
    final app = await boot(t, [OlleeTake.noMatch]);
    await toBoard(t);
    expect(find.textContaining('farklı bir sürüm'), findsOneWidget);
    await tap(t, 'Kopyasız devam et');
    expect(find.textContaining('Geri dönüş kopyası yok'), findsOneWidget);
    expect(app.installs, 0);
    await tap(t, 'Sil ve kur');
    expect(app.installs, 1);
    await end(t);
  });

  testWidgets("Mac'te kopya aranmaz, geri dönülemeyeceği onayda yazar", (t) async {
    await boot(t, const [], android: false);
    await toBoard(t);
    expect(find.textContaining('Bu cihazdan Ollee\'ye geri dönülemez'), findsOneWidget);
    await end(t);
  });

  testWidgets("bOOt'ta Ollee yazılımı yalnız dönüş yarıda kaldıysa sunulur", (t) async {
    t.view.physicalSize = const Size(390 * 3, 844 * 3);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    SharedPreferences.setMockInitialValues({'locale': 'tr', 'paired': 'saat'});
    final app = StockState(link: StockLink(), prefs: await SharedPreferences.getInstance(), store: FirmwareStore(tmp))..bootSeen = true;
    await t.pumpWidget(Ble91App(app: app, start: 'home'));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('Yazılımı yükle'), findsOneWidget);
    expect(find.text('Ollee yazılımını yükle'), findsNothing);
    app.returnHalfway = true;
    app.markBoot();
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('Ollee yazılımını yükle'), findsOneWidget);
    expect(find.text("BLE91'i yükle"), findsOneWidget);
    await end(t);
  });
}
