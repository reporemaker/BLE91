// Uygulama güncellemesinin ekranları ve zamanlaması: ne zaman ağa çıkılır, Sürümler sayfası, indirme, kurulum sonucu.
import 'dart:io';

import 'package:ble91/app/app_state.dart';
import 'package:ble91/app/app_update.dart';
import 'package:ble91/app/demo.dart';
import 'package:ble91/kernel/firmware_store.dart';
import 'package:ble91/main.dart';
import 'package:ble91/screens/shell.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Ağ yerine hazır sonuçlar.
class FakeUpdater extends AppUpdater {
  FakeUpdater(this.dir) : super(base: 'http://127.0.0.1:1', dir: (() async => dir));
  final Directory dir;
  AppRelease release = const AppRelease(version: '9.0.0', file: 'BLE91-9.0.0.apk', size: 58200000, sha256: '');
  UpdateFault? fetchFault, downloadFault;
  UpdateFault installResult = UpdateFault.cancelled;
  Duration delay = const Duration(milliseconds: 400);
  int fetches = 0, downloads = 0, installs = 0;

  @override
  Future<AppRelease> fetch() async {
    fetches++;
    if (fetchFault != null) throw fetchFault!;
    lastRaw = '{}';
    return release;
  }

  @override
  Future<File> download(AppRelease r, void Function(double) onProgress) async {
    downloads++;
    onProgress(0.5);
    await Future<void>.delayed(delay);
    if (downloadFault != null) throw downloadFault!;
    onProgress(1);
    return File('${dir.path}/${r.file}')..writeAsBytesSync([1]);
  }

  @override
  Future<UpdateFault> install(File f) async {
    installs++;
    return installResult;
  }
}

/// Gösterim saati, gerçek denetim kodu.
class RealCheck extends DemoState {
  RealCheck({required super.link, required super.prefs, required super.store});
  @override
  Future<bool> checkApp() => checkAppReal();
}

void main() {
  late Directory tmp;
  late FakeUpdater up;
  setUp(() {
    tmp = Directory.systemTemp.createTempSync('ble91flow');
    up = FakeUpdater(tmp);
  });
  tearDown(() => tmp.deleteSync(recursive: true));

  Future<RealCheck> make([Map<String, Object> prefs = const {}, bool ready = true]) async {
    SharedPreferences.setMockInitialValues({'locale': 'tr', ...prefs});
    return RealCheck(link: DemoLink(ready: ready), prefs: await SharedPreferences.getInstance(), store: FirmwareStore(tmp))
      ..updates = up
      ..installWay = AppInstallWay.install;
  }

  Future<RealCheck> boot(WidgetTester t, {bool ready = true}) async {
    t.view.physicalSize = const Size(390 * 3, 844 * 3);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    final app = await make(const {}, ready);
    await t.pumpWidget(Ble91App(app: app, start: 'upnone'));
    await t.pump();
    return app;
  }

  String page(WidgetTester t) => t.state<ShellState>(find.byType(AppShell)).id;
  Future<void> tap(WidgetTester t, String s) async {
    await t.tap(find.text(s).first);
    for (var i = 0; i < 5; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> end(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 2));
  }

  testWidgets('Sürümler: yeni sürümün numarası yayın bilgisinden gelir ve kurulu sürümün altında yazar', (t) async {
    final app = await boot(t);
    expect(find.text('Yeni sürüm'), findsNothing);
    await app.checkApp();
    await t.pump();
    expect(find.text('Yeni sürüm'), findsOneWidget);
    expect(find.text('9.0.0'), findsOneWidget);
    expect(t.getTopLeft(find.text('9.0.0')).dy, greaterThan(t.getTopLeft(find.text(kAppVersion).first).dy));
    await end(t);
  });

  group('ne zaman denetlenir', () {
    final now = DateTime(2026, 12, 30, 12);
    int at(Duration ago) => now.subtract(ago).millisecondsSinceEpoch;

    test('anahtar kapalıyken ağa çıkılmaz', () async {
      final app = await make({'chk': false});
      await app.autoCheckApp(now: now);
      expect(up.fetches, 0);
    });

    test('günde bir; alınamadıysa saatte bir; ileri tarihli kayıt engellemez', () async {
      for (final (prefs, want) in [
        (<String, Object>{}, 1),
        ({'appCheck': at(const Duration(hours: 23))}, 0),
        ({'appCheck': at(const Duration(hours: 25))}, 1),
        ({'appCheck': at(const Duration(hours: 25)), 'appTry': at(const Duration(minutes: 30))}, 0),
        ({'appTry': at(const Duration(minutes: 61))}, 1),
        ({'appCheck': at(const Duration(days: -400))}, 1),
      ]) {
        up.fetches = 0;
        await (await make(prefs)).autoCheckApp(now: now);
        expect(up.fetches, want, reason: '$prefs');
      }
    });

    test('hata eski bilgiyi silmez ve son kontrolü değiştirmez; aynı sürüm haber olmaz', () async {
      final app = await make();
      expect(await app.checkApp(), isTrue);
      final first = app.lastCheck;
      expect(app.appRelease?.version, '9.0.0');
      up.fetchFault = UpdateFault.network;
      expect(await app.checkApp(), isFalse);
      expect((app.appRelease?.version, app.lastCheck), ('9.0.0', first));
      up
        ..fetchFault = null
        ..release = const AppRelease(version: kAppVersion, file: '', size: 1, sha256: '');
      expect(await app.checkApp(), isTrue);
      expect(app.appRelease, isNull);
    });

    test("Mac'e yalnız yayında Mac sürümü varsa haber verilir", () async {
      final app = await make();
      app.installWay = AppInstallWay.page;
      await app.checkApp();
      expect(app.appRelease, isNull);
      up.release = const AppRelease(version: '9.0.0', file: '', size: 1, sha256: '', mac: true);
      await app.checkApp();
      expect(app.appRelease, isNotNull);
    });

    test('saklanan bilgi imzasız ya da bozuksa açılışta silinir', () async {
      final app = await make({'appRelease': '{"payload":"{}","signature":"00"}'});
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(app.appRelease, isNull);
      expect(app.prefs.getString('appRelease'), isNull);
    });
  });

  testWidgets('kontrol, indirme, vazgeçme: dosya yerinde kalır ve yeniden inmez (saat bağlı değilken de)', (t) async {
    await boot(t, ready: false);
    await tap(t, 'Yeniden kontrol et');
    expect(find.text('Uygulamayı güncelle'), findsOneWidget);
    expect(up.downloads, 0, reason: 'dokunmadan indirme yok');
    await tap(t, 'Uygulamayı güncelle');
    expect(page(t), 'uanew');
    expect(find.textContaining('59\u00a0MB'), findsOneWidget);
    await t.tap(find.text('İndir'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 150));
    expect(page(t), 'uadown');
    await t.pump(const Duration(milliseconds: 400));
    await t.pump(const Duration(milliseconds: 400));
    expect((page(t), up.downloads, up.installs), ('uainst', 1, 1));
    await tap(t, 'Uygulamayı kur');
    expect((page(t), up.downloads, up.installs), ('uainst', 1, 2));
    await end(t);
  });

  testWidgets('olmayan işler: bilgi alınamadı, indirme bozuk, Android kurmadı', (t) async {
    await boot(t);
    up.fetchFault = UpdateFault.network;
    await tap(t, 'Yeniden kontrol et');
    expect(find.text('Yeni sürüm bilgisi alınamadı. İnternet bağlantına bak.'), findsOneWidget);
    expect(find.text('Yeniden kontrol et'), findsOneWidget);
    up.fetchFault = null;
    await tap(t, 'Yeniden kontrol et');
    await tap(t, 'Uygulamayı güncelle');
    up.downloadFault = UpdateFault.badFile;
    await tap(t, 'İndir');
    await t.pump(const Duration(milliseconds: 400));
    expect(page(t), 'uafail');
    expect(find.textContaining('doğrulanamadı ve silindi'), findsOneWidget);
    up
      ..downloadFault = null
      ..installResult = UpdateFault.refused;
    await tap(t, 'Yeniden dene');
    await t.pump(const Duration(milliseconds: 600));
    await t.pump(const Duration(milliseconds: 400));
    expect(page(t), 'uafail');
    expect(find.text('Android bu dosyayı kurmadı. Uygulaman değişmedi.'), findsOneWidget);
    await tap(t, 'Yeniden dene');
    expect(up.downloads, 3, reason: 'kurulmayan dosya baştan iner');
    await t.pump(const Duration(seconds: 1));
    await end(t);
  });

  testWidgets('hemen gelen hata da sayfaya çıkar', (t) async {
    await boot(t);
    await tap(t, 'Yeniden kontrol et');
    await tap(t, 'Uygulamayı güncelle');
    up
      ..delay = Duration.zero
      ..downloadFault = UpdateFault.space;
    await tap(t, 'İndir');
    expect(page(t), 'uafail');
    expect(find.textContaining('yeterli yer yok'), findsOneWidget);
    await end(t);
  });

  test('Android cevapları', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final m = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    for (final (a, want) in [('aborted', UpdateFault.cancelled), ('storage', UpdateFault.space), ('refused', UpdateFault.refused), (null, UpdateFault.refused)]) {
      m.setMockMethodCallHandler(const MethodChannel('ble91/update'), (_) async => a);
      expect(await AppUpdater().install(File('x')), want);
    }
  });
}
