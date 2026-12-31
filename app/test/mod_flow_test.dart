// Yüzler sekmesinin akışı (kullanıcı kararları 23 Aralık 2026): menüler yalnız saatteki yüzleri ve doluluğu gösterir (boş
// yer satırı yok), ekleme yalnız Modlar'dan; modun sayfasındaki Yer seçimi (Ana / İkinci) saatte olmayan modu yükleyip
// menünün sonuna koyar (tek işlem), ardından ayar sayfası onay satırıyla açılır; Saat ve 00 ana menüde sabit; SET ve kayıp
// ekranı (+1) ana menünün yerlerine sayılmaz; kayıp ekranı açılıp kapatılır ('W', çekirdek dev18).
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart' hide Tab;
import 'package:flutter/semantics.dart' show LocaleStringAttribute;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ble91/app/app_state.dart';
import 'package:ble91/app/author_book.dart';
import 'package:ble91/app/bundled_foreign.dart';
import 'package:ble91/app/demo.dart';
import 'package:ble91/app/mac_lock.dart';
import 'package:ble91/app/model.dart';
import 'package:ble91/kernel/firmware_store.dart';
import 'package:ble91/kernel/kernel_link.dart';
import 'package:ble91/kernel/module_import.dart';
import 'package:ble91/kernel/module_manifest.dart';
import 'package:ble91/kernel/protocol.dart';
import 'package:ble91/l10n/app_localizations.dart';
import 'package:ble91/l10n/app_localizations_de.dart';
import 'package:ble91/l10n/app_localizations_en.dart';
import 'package:ble91/l10n/app_localizations_tr.dart';
import 'package:ble91/main.dart';
import 'package:ble91/screens/shell.dart';
import 'package:ble91/ui/lcd.dart' show nb;
import 'package:ble91/ui/page.dart' show InfoRow, GapRow, NavRow, Spec, Tab;
import 'package:ble91/ui/parts.dart' show BackKey, Seg;
import 'package:ble91/ui/pick_file.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_watch.dart' show FakeOpenWatch;
import 'support/open_file.dart';

// ------------------------------------------------------------------ çekirdek düzeyi: gönderilen komutlar
/// Bluetooth'suz bağlantı: komutları kaydeder, hazır cevap verir. Modül yüklemesi ve ayar okuma taklit edilir.
class RecLink extends KernelLink {
  RecLink(String version) {
    state = KernelState.ready;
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

  /// Komutun cevabı (ilk bayta göre); yoksa null (saat cevap vermedi).
  final Map<int, String> replies = {};

  List<Uint8List> get wCommands => sent.where((c) => c.isNotEmpty && c[0] == 0x57).toList();

  @override
  Future<String?> command(Uint8List cmd, {Duration timeout = const Duration(seconds: 5)}) async {
    sent.add(cmd);
    return replies[cmd[0]];
  }

  KernelSettings? settings;
  final List<KernelSettings> written = [];
  Map<int, WatchModule> modules = {};
  final List<int> installed = [];

  @override
  Future<KernelSettings?> readSettings() async => settings;

  @override
  Future<bool> writeSettings(KernelSettings k) async {
    written.add(k);
    settings = k;
    return true;
  }

  @override
  Future<Map<int, WatchModule>?> readModules() async => {...modules};

  /// Yükleme cevabı: null başarı, yoksa saatin hata cevabı.
  String? installFails;
  final List<int> enabled = [];

  /// Bu modüllere giden ileti olmaz ("ERR J" gibi).
  final Set<int> moduleFails = {};
  final List<(int, List<int>)> toModule = [];

  @override
  Future<bool> enableModule(int id) async {
    enabled.add(id);
    final m = modules[id];
    if (m != null) modules[id] = WatchModule(id, ModuleState.running, m.time, uid: m.uid, ours: m.ours);
    return true;
  }

  /// Her yüklemenin hedef yuvası (null: biletteki kimlik, eski çekirdek).
  final List<int?> installSlots = [];

  @override
  Future<String?> installModule(ModuleBundle b, {void Function(int done, int total)? progress, int? slot}) async {
    if (installFails != null) return installFails;
    installed.add(b.id);
    installSlots.add(slot);
    final at = slot ?? b.id;
    // dev18 listesi uid taşır (çekirdek kayda yazar); eskisi taşımaz
    modules[at] = WatchModule(at, ModuleState.running, b.time & 0x7FFFFFFF, uid: modulesPaged ? b.uid : null);
    return null;
  }

  @override
  Future<bool> sendToModule(int id, List<int> data) async {
    toModule.add((id, List.of(data)));
    return !moduleFails.contains(id);
  }

  List<List<int>> sentTo(int id) => [
    for (final (i, d) in toModule)
      if (i == id) d,
  ];

  @override
  Future<List<WatchAlarm?>?> readAlarms() async => null;

  /// Saatten gelen olay ("J|yuva|onaltılık").
  void fire(String line) => emitEvent(line);
}

/// RecLink + saatin açık yükleme tarafı ([FakeOpenWatch]): modül listesi ('Y' 'L'), 'Y' 'T'/'D'/'F' ve 'Y' 'I' sahte
/// saatten; tek kaynak [fw.slots] ([modules] kullanılmaz). Bizim modlar [putOurs], yabancılar [putForeign] ile konur.
/// [press]: saat onay beklerken basılan tuş ('A' kurar, 'L' iptal, 'T' süre dolar); null: test kendisi basar.
class OpenLink extends RecLink {
  OpenLink(super.version);
  final fw = FakeOpenWatch();
  String? press = 'A';

  /// Onay beklenirken (onWaiting) çalışır; tuştan önce.
  Future<void> Function()? whileWaiting;
  final List<int> openSlots = [];
  final List<int> deleted = [];

  /// Bizim modül yüklemesi denemeleri (saat reddetse de sayılır).
  int installTries = 0;

  /// Verilirse bizim modül yüklemesi bu tamamlanana kadar sürer.
  Completer<void>? hangInstall;

  List<String> get yCommands => fw.log;

  /// Her 'Y' çerçevesi saate gitmeden hemen önce çağrılır (ör. komut sırasında bağlantının kopması).
  void Function(Uint8List cmd)? beforeY;

  /// Verilirse ilk 'Y' 'D' bu tamamlanana kadar saate gitmez ([dataHeld] true olur): gönderim sayfası bu arada görülür.
  Completer<void>? holdData;
  bool dataHeld = false;

  /// Verilirse açık yükleme saate gitmez: onay bekleniyor, onaylandı, veri bitti bildirilir ve bu sonuç döner (dev22'de
  /// onaydan sonra gelen sonucun ekrandaki karşılığı için).
  OpenInstall? endAfterSending;

  void putOurs(int slot, String id, {int time = 0x7FFFFFFF, int state = 1}) =>
      fw.slots[slot] = (state: state, time: time, uid: kModuleUid[id]!, ours: true, name: [0, 0, 0, 0], tag: const <int>[]);

  void putForeign(int slot, int uid, {int time = 5000, List<int> tag = const [1, 2, 3, 4, 5, 6, 7, 8], String name = 'dE', int state = 1}) => fw.slots[slot] = (
    state: state,
    time: time,
    uid: uid,
    ours: false,
    name: [...name.codeUnits.take(4), ...List.filled(4 - name.length.clamp(0, 4), 0)],
    tag: tag,
  );

  @override
  Future<String?> command(Uint8List cmd, {Duration timeout = const Duration(seconds: 5)}) async {
    if (cmd.isNotEmpty && cmd[0] == 0x59) {
      sent.add(cmd);
      beforeY?.call(cmd);
      final hold = holdData;
      if (hold != null && cmd.length > 1 && cmd[1] == 0x44 && !hold.isCompleted) {
        dataHeld = true;
        await hold.future;
      }
      return fw.handle(cmd);
    }
    return super.command(cmd, timeout: timeout);
  }

  @override
  Future<Map<int, WatchModule>?> readModules() async => (await readModulePages(command, paged: modulesPaged))?.modules;

  @override
  Future<String?> installModule(ModuleBundle b, {void Function(int done, int total)? progress, int? slot}) async {
    installTries++;
    await hangInstall?.future;
    if (installFails != null) return installFails;
    if (fw.waiting || fw.busy) return 'ERR Y BUSY'; // çekirdek onay beklerken ya da L'den sonra her 'Y' 'T'yi reddeder
    installed.add(b.id);
    installSlots.add(slot);
    final at = slot ?? b.id;
    fw.slots[at] = (state: 1, time: b.time & 0x7FFFFFFF, uid: b.uid ?? 0, ours: true, name: [0, 0, 0, 0], tag: const <int>[]);
    return null;
  }

  @override
  Future<bool> enableModule(int id) async {
    enabled.add(id);
    final s = fw.slots[id];
    if (s != null) fw.slots[id] = (state: 1, time: s.time, uid: s.uid, ours: s.ours, name: s.name, tag: s.tag);
    return true;
  }

  @override
  Future<bool> deleteModule(int id) async {
    deleted.add(id);
    return fw.slots.remove(id) != null;
  }

  @override
  Future<(OpenInstall, String?)> installOpenModule(
    OpenModule m, {
    required int slot,
    void Function(int done, int total)? progress,
    void Function()? onWaiting,
    void Function()? onSending,
  }) {
    openSlots.add(slot);
    final end = endAfterSending;
    if (end != null) {
      onWaiting?.call();
      onSending?.call();
      progress?.call(1, 1);
      return Future.value((end, null));
    }
    return uploadOpenModule(
      m,
      command,
      slot: slot,
      paged: modulesPaged,
      approveFirst: approveFirstOk, // dev22: önce saatte onay, A'dan sonra veri (KernelLink gibi)
      progress: progress,
      onSending: onSending,
      poll: Duration.zero,
      onWaiting: () {
        onWaiting?.call();
        Future<void>(() async {
          await whileWaiting?.call();
          switch (press) {
            case 'A':
              fw.pressA();
            case 'L':
              fw.pressL();
            case 'T':
              fw.expire();
          }
        });
      },
    );
  }
}

Future<(AppState, OpenLink, Directory)> openApp(String version) async {
  SharedPreferences.setMockInitialValues({'locale': 'tr'});
  final prefs = await SharedPreferences.getInstance();
  final tmp = Directory.systemTemp.createTempSync('reollee');
  final link = OpenLink(version);
  final app = AppState(link: link, prefs: prefs, store: FirmwareStore(tmp))..watchVersion = version;
  link.settings = kset([kItemClock, kItemAlarm, kItemCountdown, kItemSleep], []);
  return (app, link, tmp);
}

KernelSettings kset(List<int> main, List<int> second) => KernelSettings(
  alarmH: 7,
  alarmM: 30,
  alarmOn: true,
  chimeOn: false,
  sleepMode: 1,
  sleepDur: 1,
  dayLang: 0,
  h12: false,
  cdH: 0,
  cdM: 5,
  cdS: 0,
  main: main,
  second: second,
);

Future<(AppState, RecLink, Directory)> realApp(String version) async {
  SharedPreferences.setMockInitialValues({'locale': 'tr'});
  final prefs = await SharedPreferences.getInstance();
  final tmp = Directory.systemTemp.createTempSync('reollee');
  final link = RecLink(version);
  final app = AppState(link: link, prefs: prefs, store: FirmwareStore(tmp));
  app.watchVersion = version;
  return (app, link, tmp);
}

// ------------------------------------------------------------------ ekran düzeyi (gösterim modu)
/// Kayıp ekranı anahtarı saatte olmayabilir (yazma başarısız).
class LostLink extends DemoLink {
  LostLink({super.ready});
  bool fail = false;
  bool forgetThrows = false;
  final List<bool> switched = [];
  final List<(int, List<int>)> toModule = [];

  void fire(String line) => emitEvent(line);

  @override
  Future<bool> sendToModule(int id, List<int> data) {
    toModule.add((id, List.of(data)));
    return super.sendToModule(id, data);
  }

  @override
  Future<bool> forgetOnWatch() async {
    if (forgetThrows) throw StateError('saat unutulamadı');
    return super.forgetOnWatch();
  }

  /// Saatin 'W' '?' cevabı; null: cevap yok (gösterimdeki gibi telefondaki değer kalır).
  LostSwitch? reading;
  int reads = 0;
  Duration readDelay = const Duration(milliseconds: 100);

  @override
  Future<bool> setLostNumber(String number) async {
    final ok = await super.setLostNumber(number);
    if (ok && reading != null) reading = LostSwitch(reading!.on, true); // saat artık numarayı biliyor
    return ok;
  }

  @override
  Future<bool> setLostSwitch(bool on) async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    if (fail) return false;
    switched.add(on);
    reading = reading == null ? null : LostSwitch(on, reading!.hasNumber);
    return true;
  }

  @override
  Future<LostSwitch?> readLostSwitch() async {
    reads++;
    await Future<void>.delayed(readDelay);
    return reading;
  }
}

/// Kayıp ekranı süresini saatin sürümünden bilen gösterim (gösterim kendisi hep en yeni çekirdek gibidir).
class VersionState extends CountState {
  VersionState({required super.link, required super.prefs, required super.store});
  bool short = true;
  @override
  bool get lostAfter36h => short;
}

/// Yazma, gerçek uygulama gibi eski yerleşimdeki 00'ı ana menüye taşır, ama saat onaylamaz.
class FailKeepState extends DemoState {
  FailKeepState({required super.link, required super.prefs, required super.store});
  @override
  Future<bool> writeSettings() async {
    watch.keepInMain();
    await Future<void>.delayed(const Duration(milliseconds: 300));
    return false;
  }
}

/// Yüklemeleri sayan gösterim; istenirse yerleşim yazmasını reddeder ve yükleme ilerlemesi bildirir.
class CountState extends DemoState {
  CountState({required super.link, required super.prefs, required super.store});
  final List<String> installs = [];

  /// Bu kadar yazma saatçe reddedilir.
  int failWrites = 0;

  /// Yazma denenirken bağlantı kopar (ve yazma olmaz).
  bool dropOnWrite = false;
  double? progressAt;

  /// Verilirse yükleme bu tamamlanana kadar bekler (süre dolması denemesi).
  Completer<void>? hang;

  /// Bu modun yüklemesi ilerlemeyi bildirdikten sonra bunu bekler (iki eklemenin üst üste binmesi).
  final Map<String, Completer<void>> holdAfterProgress = {};

  @override
  Future<bool> installMode(String id, {void Function(double)? progress}) async {
    installs.add(id);
    await hang?.future;
    final p = progressAt;
    if (p != null) progress?.call(p);
    await holdAfterProgress[id]?.future;
    return super.installMode(id, progress: progress);
  }

  @override
  Future<bool> writeSettings() async {
    if (dropOnWrite) {
      link.state = KernelState.idle;
      return false;
    }
    if (failWrites > 0) {
      failWrites--;
      await Future<void>.delayed(const Duration(milliseconds: 300));
      return false;
    }
    return super.writeSettings();
  }
}

/// Kayıp ekranı anahtarını bilmeyen çekirdek (dev17): ayar alır, 'W' + bayt almaz.
class Dev17State extends DemoState {
  Dev17State({required super.link, required super.prefs, required super.store});
  @override
  Caps get caps => const Caps(settings: true, texts: true, dayDe: true, alarms: true);
}

Future<(DemoState, LostLink, Directory)> boot(
  WidgetTester t, {
  String start = 'yuzler',
  bool dev17 = false,
  bool ready = true,
  bool failKeep = false,
  DemoState Function(LostLink link, SharedPreferences prefs, FirmwareStore store)? make,
  void Function(DemoState)? setup,
  void Function(ShellState)? init,
}) async {
  t.view.physicalSize = const Size(390 * 3, 844 * 3);
  t.view.devicePixelRatio = 3;
  t.view.padding = const FakeViewPadding(top: 54 * 3, bottom: 34 * 3);
  addTearDown(t.view.reset);
  SharedPreferences.setMockInitialValues({'locale': 'tr'});
  final prefs = await SharedPreferences.getInstance();
  final tmp = Directory.systemTemp.createTempSync('reollee');
  final link = LostLink(ready: ready);
  final store = FirmwareStore(tmp);
  final app = make != null
      ? make(link, prefs, store)
      : dev17
      ? Dev17State(link: link, prefs: prefs, store: store)
      : failKeep
      ? FailKeepState(link: link, prefs: prefs, store: store)
      : VersionState(link: link, prefs: prefs, store: store);
  if (dev17) app.watchVersion = '0.2.0-dev17';
  if (!ready) app.pairedId = 'demo';
  setup?.call(app);
  if (ready) await t.runAsync(app.refreshWatch);
  await t.pumpWidget(Ble91App(app: app, start: start, debugInit: init));
  await t.pump(const Duration(milliseconds: 300));
  return (app, link, tmp);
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

Future<void> tap(WidgetTester t, String text) async {
  final f = find.text(text);
  expect(f, findsWidgets, reason: 'ekranda yok: $text');
  await t.ensureVisible(f.first);
  await t.pump();
  await t.tap(f.first);
  await t.pump(const Duration(milliseconds: 50));
  await t.pump(const Duration(milliseconds: 300));
}

bool shows(String s) => find.text(s).evaluate().isNotEmpty || find.textContaining(s).evaluate().isNotEmpty;

String page(WidgetTester t) => t.state<ShellState>(find.byType(AppShell)).id;

/// Yer seçiminin parçası (dokunmadan durumu: seçili mi, basılmaz mı).
Finder segs(String label) => find.byWidgetPredicate((w) => w is Seg && w.label == label);
Seg seg(String label) => segs(label).evaluate().single.widget as Seg;

/// Testte menüyü doldurmak için uydurma mod (bugünkü 5 modülle iki menü birden dolmaz).
Mode fake(String id, Where w) => Mode(id: id, chip: (_) => id, name: (_) => id, where: w, added: true);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('model', () {
    test('boş yer: ana menü 5, ikinci 6; Saat ve 00 sayılır, WA sayılmaz', () {
      final w = WatchSettings();
      expect(w.inMenu(Where.main).map((m) => m.id), ['saat', 'al', 'st', '00']);
      expect(w.free(Where.main), 1, reason: 'Saat ve 00 dahil dört mod: bir boş yer');
      expect(w.free(Where.second), 6);
      expect(w.byId('wa')!.where, Where.lost, reason: 'kayıp ekranı menüde durmaz, yerlere sayılmaz');
      w.add('PL', Where.main);
      expect(w.free(Where.main), 0);
      expect(w.hasRoom(Where.main), isFalse);
      w.add('2F');
      expect(w.free(Where.second), 5);
    });

    test('Modlar listesi: yerleşikler ve bütün modüller, dört durum; sıra durumla değişmez', () {
      final w = WatchSettings();
      final before = w.allIds;
      expect(before, ['saat', 'al', 'st', '00', 'wa', ...kCatalog]);
      w.place(w.byId('st')!, Where.off);
      w.add('PL');
      w.add('2F', Where.off);
      expect(w.status('al'), ModeStatus.main);
      expect(w.status('PL'), ModeStatus.second);
      expect(w.status('st'), ModeStatus.off);
      expect(w.status('2F'), ModeStatus.off);
      expect(w.status('Ht'), ModeStatus.notInstalled);
      expect(w.status('wa'), ModeStatus.lost);
      expect(w.allIds, before, reason: 'yüklenen ya da yeri değişen mod listede yerinden oynamaz');
    });

    test('Y L: menüde olmayan yüklü modül kapalı, saatte olmayan yüklü değil; menüdekine dokunulmaz', () {
      final w = WatchSettings();
      w.add('PL');
      w.installedFrom({0x11});
      expect(w.status('2F'), ModeStatus.off);
      expect(w.catalog.contains('2F'), isFalse);
      w.installedFrom({});
      expect(w.status('2F'), ModeStatus.notInstalled, reason: 'saatten silinmiş');
      expect(w.catalog, kCatalog.where((c) => c != 'PL').toList(), reason: 'katalog sırası korunur');
      expect(w.status('PL'), ModeStatus.second, reason: 'menüdeki mod G ile bilinir, Y L ona dokunmaz');
    });

    test('eski yerleşim: ikinci menüdeki 00 ana menüde yer varsa oraya geçer, yoksa kalır', () {
      final w = WatchSettings();
      w.fromKernel(kset([kItemClock, kItemAlarm, kItemCountdown], [kItemSleep]));
      expect(w.byId('00')!.where, Where.second, reason: 'saatin söylediği olduğu gibi gösterilir');
      expect(w.keepInMain(), isFalse);
      expect(w.byId('00')!.where, Where.main);

      final full = WatchSettings();
      full.fromKernel(kset([kItemClock, kItemAlarm, kItemCountdown, 0x10, 0x11], [kItemSleep]));
      expect(full.keepInMain(), isTrue, reason: 'ana menü dolu: 00 ikinci menüde kalır, ekran uyarır');
      expect(full.byId('00')!.where, Where.second);
    });
  });

  group('çekirdek', () {
    test("kayıp ekranı komutları: 'W' + ham bayt 0/1 ve 'W' '?'; cevap çözücü", () {
      expect(KernelCommands.lostSwitch(true), [0x57, 0x01]);
      expect(KernelCommands.lostSwitch(false), [0x57, 0x00]);
      expect(KernelCommands.lostQuery(), [0x57, 0x3F]);
      final r = LostSwitch.parse('W|0|1')!;
      expect((r.on, r.hasNumber), (false, true));
      expect(LostSwitch.parse('W|1|0')!.on, isTrue);
      for (final bad in ['OK W', 'ERR W', 'W|2|0', 'W|1', 'W|a|b', '', null]) {
        expect(LostSwitch.parse(bad), isNull, reason: '$bad');
      }
    });

    test("dev17 saate hiçbir 'W' komutu gitmez: ne bağlanınca, ne okumada, ne yazmada", () async {
      final (app, link, tmp) = await realApp('0.2.0-dev17');
      link.replies[0x57] = 'OK W'; // dev17 'W'den sonraki baytı yok sayar ve kayıp denemesini kurar
      expect(app.caps.lostSwitch, isFalse);
      link.state = KernelState.idle;
      link.notifyListeners();
      link.state = KernelState.ready;
      link.notifyListeners(); // bağlandı: AppState saatten okur
      await Future<void>.delayed(const Duration(milliseconds: 300));
      await app.readLost();
      expect(await app.setLostSwitch(false), isFalse);
      expect(await link.setLostSwitch(true), isFalse, reason: 'bağlantı da sürümü denetler');
      expect(await link.readLostSwitch(), isNull);
      expect(link.wCommands, isEmpty);
      expect(app.lostOn, isNull);
      link.dispose();
      tmp.deleteSync(recursive: true);
    });

    test("dev18: 'W' '?' okunur; aç/kapa saat onaylayınca saklanır, olmazsa eski değer kalır", () async {
      final (app, link, tmp) = await realApp('0.2.0-dev18');
      expect(app.caps.lostSwitch, isTrue);
      link.replies[0x57] = 'W|0|1';
      await app.readLost();
      expect(link.wCommands.single, [0x57, 0x3F]);
      expect(app.lostOn, isFalse);
      expect(app.hasLostNumber, isTrue, reason: 'numara saatte var');
      link.replies[0x57] = 'OK W';
      expect(await app.setLostSwitch(true), isTrue);
      expect(link.wCommands.last, [0x57, 0x01]);
      expect(app.lostOn, isTrue);
      expect(app.prefs.getBool('lostOn'), isTrue);
      link.replies[0x57] = 'ERR W';
      expect(await app.setLostSwitch(false), isFalse);
      expect(link.wCommands.last, [0x57, 0x00]);
      expect(app.lostOn, isTrue, reason: 'saat onaylamadı: değişmez');
      link.dispose();
      tmp.deleteSync(recursive: true);
    });

    test('Saate yükle: modül yüklenir, hiçbir menüye girmez (kapalı), menü yazılmaz', () async {
      final (app, link, tmp) = await realApp('0.2.0-dev18');
      link.settings = kset([kItemClock, kItemAlarm, kItemCountdown, kItemSleep], []);
      await app.readSettings();
      expect(app.caps.settings, isTrue);
      expect(await app.installMode('2F'), isTrue);
      expect(link.installed, [AppState.kTotp]);
      expect(app.watch.status('2F'), ModeStatus.off);
      expect(app.watch.free(Where.second), 6, reason: 'yer kaplamaz');
      expect(link.written, isEmpty, reason: 'menü yazılmadı');
      // yeniden bağlanınca da kapalı bilinir: 'G' menüyü, 'Y' 'L' yüklüleri söyler
      final fresh = WatchSettings();
      app.watch.modes
        ..clear()
        ..addAll(fresh.modes);
      app.watch.catalog
        ..clear()
        ..addAll(kCatalog);
      await app.readSettings();
      expect(app.watch.status('2F'), ModeStatus.notInstalled, reason: 'G tek başına bilmez');
      await app.readInstalled();
      expect(app.watch.status('2F'), ModeStatus.off);
      link.dispose();
      tmp.deleteSync(recursive: true);
    });

    test('Saate yükle olmazsa false, model değişmez; yeniden denemede yüklenir', () async {
      final (app, link, tmp) = await realApp('0.2.0-dev18');
      link.settings = kset([kItemClock, kItemAlarm, kItemCountdown, kItemSleep], []);
      await app.readSettings();
      link.installFails = 'ERR YF';
      expect(await app.installMode('8'), isFalse);
      expect(app.watch.status('8'), ModeStatus.notInstalled);
      expect(app.watch.catalog.contains('8'), isTrue);
      link.installFails = null;
      expect(await app.installMode('8'), isTrue);
      expect(app.watch.status('8'), ModeStatus.off);
      link.dispose();
      tmp.deleteSync(recursive: true);
    });

    test('yarıda kalan HA kurulumu: anahtar yazılamadıysa HA hazır görünmez, yeniden deneme anahtarı yazar', () async {
      final (app, link, tmp) = await realApp('0.2.0-dev18');
      link.settings = kset([kItemClock, kItemAlarm, kItemCountdown, kItemSleep], []);
      await app.readSettings();
      await app.prefs.setString('haKey', '00112233445566778899aabbccddeeff');
      link.moduleFails.add(AppState.kHa); // yükleme bitti, anahtar iletisi olmadı (bağlantı koptu)
      expect(await app.installMode('HA'), isFalse);
      expect(link.installed, [AppState.kHa]);
      expect(app.haReady, isFalse, reason: 'saatteki HA anahtarsız: sayfa "hazır" demez');
      expect(app.watch.status('HA'), ModeStatus.notInstalled, reason: 'iş bitmedi');
      link.moduleFails.clear();
      expect(await app.installMode('HA'), isTrue);
      expect(link.installed, [AppState.kHa], reason: 'yüklü modül yeniden yüklenmez');
      expect(link.sentTo(AppState.kHa).last.first, 0x4B, reason: 'eksik adım (anahtar) yeniden denendi');
      expect(app.haReady, isTrue);
      expect(app.watch.status('HA'), ModeStatus.off);
      link.dispose();
      tmp.deleteSync(recursive: true);
    });

    test('yarıda kalan HA kurulumu uygulama yeniden açılınca da unutulmaz; işaret kaybolsa da Saate yükle anahtarı yazar', () async {
      final (app, link, tmp) = await realApp('0.2.0-dev18');
      link.settings = kset([kItemClock, kItemAlarm, kItemCountdown, kItemSleep], []);
      await app.readSettings();
      await app.prefs.setString('haKey', '00112233445566778899aabbccddeeff');
      link.moduleFails.add(AppState.kHa); // yükleme bitti, anahtar iletisi olmadı; sonra uygulama kapandı
      expect(await app.installMode('HA'), isFalse);
      expect(app.prefs.getBool('haKeyPending'), isTrue, reason: 'işaret tercihlerde');
      link.moduleFails.clear();
      // uygulama yeniden açıldı: aynı tercihler, yeni AppState
      final again = AppState(link: link, prefs: app.prefs, store: FirmwareStore(tmp))..watchVersion = '0.2.0-dev18';
      expect(again.haReady, isFalse, reason: 'saatteki HA hâlâ anahtarsız');
      // işaret hiç yoksa (ör. eski sürümden kalan yarım kurulum) bile yeniden deneme anahtarı yazar
      await app.prefs.remove('haKeyPending');
      final fresh = AppState(link: link, prefs: app.prefs, store: FirmwareStore(tmp))..watchVersion = '0.2.0-dev18';
      await fresh.readSettings();
      expect(fresh.haReady, isTrue, reason: 'işaretsiz: uygulama bunu bilemez');
      final before = link.sentTo(AppState.kHa).length;
      expect(await fresh.installMode('HA'), isTrue);
      expect(link.installed, [AppState.kHa], reason: 'çalışan HA yeniden yüklenmez');
      expect(link.sentTo(AppState.kHa).length, before + 1);
      expect(link.sentTo(AppState.kHa).last.first, 0x4B, reason: 'anahtar yine yazıldı');
      expect(fresh.haReady, isTrue);
      expect(app.prefs.getBool('haKeyPending'), isNull);
      link.dispose();
      tmp.deleteSync(recursive: true);
    });

    test('çökmüş modül Saate yükle ile yeniden açılır (yeniden yüklenmez)', () async {
      final (app, link, tmp) = await realApp('0.2.0-dev18');
      link.settings = kset([kItemClock, kItemAlarm, kItemCountdown, kItemSleep], []);
      link.modules[AppState.kBall] = WatchModule(AppState.kBall, ModuleState.crashed, 0x7FFFFFFF);
      await app.readSettings();
      await app.readInstalled();
      expect(app.watch.status('8'), ModeStatus.stopped, reason: 'çökmüş modül yüklüdür: "durdu", "kapalı" değil');
      expect(app.moduleRunning('8'), isFalse);
      expect(await app.installMode('8'), isTrue);
      expect(link.enabled, [AppState.kBall]);
      expect(link.installed, isEmpty);
      expect(app.moduleRunning('8'), isTrue);
      expect(app.watch.status('8'), ModeStatus.off, reason: 'yeniden açıldı: menüde değil, kapalı');
      link.dispose();
      tmp.deleteSync(recursive: true);
    });

    test('çökmüş kapalı PL ayar yazmasını bozmaz: PL iletisi gitmez, yazma başarılı; PL ayarı ayrıca başarısız', () async {
      final (app, link, tmp) = await realApp('0.2.0-dev18');
      link.settings = kset([kItemClock, kItemAlarm, kItemCountdown, kItemSleep], []);
      link.modules[AppState.kFind] = WatchModule(AppState.kFind, ModuleState.crashed, 1);
      await app.readSettings();
      await app.readInstalled();
      expect(app.watch.status('PL'), ModeStatus.stopped);
      expect(await app.changeWatch(() => app.watch.alarm = false), isTrue);
      expect(app.watch.alarm, isFalse, reason: 'telefondaki kopya geri alınmadı');
      expect(link.sentTo(AppState.kFind), isEmpty, reason: 'çalışmayan modüle ileti gitmez');
      expect(await app.writeFind(), isFalse, reason: 'PL sayfasındaki ayar yazılamadı der');
      link.dispose();
      tmp.deleteSync(recursive: true);
    });

    test('çalışan PL iletisi olmasa da (ERR J) saatin aldığı yerleşim geri alınmaz', () async {
      final (app, link, tmp) = await realApp('0.2.0-dev18');
      link.settings = kset([kItemClock, kItemAlarm, kItemCountdown, kItemSleep], []);
      link.modules[AppState.kFind] = WatchModule(AppState.kFind, ModuleState.running, 1);
      await app.readSettings();
      await app.readInstalled();
      link.moduleFails.add(AppState.kFind);
      expect(await app.changeWatch(() => app.watch.place(app.watch.byId('st')!, Where.off)), isTrue);
      expect(app.watch.status('st'), ModeStatus.off);
      expect(link.written.last.main, [kItemClock, kItemAlarm, kItemSleep]);
      expect(link.sentTo(AppState.kFind).first.first, 0x43, reason: "'C' denendi");
      link.dispose();
      tmp.deleteSync(recursive: true);
    });

    test('2F: kapalıyken de dilim gider (bağlanınca), menüye girince yeniden gider', () async {
      final (app, link, tmp) = await realApp('0.2.0-dev18');
      link.settings = kset([kItemClock, kItemAlarm, kItemCountdown, kItemSleep], []);
      link.modules[AppState.kTotp] = WatchModule(AppState.kTotp, ModuleState.running, 0x7FFFFFFF);
      link.state = KernelState.idle;
      link.notifyListeners();
      link.state = KernelState.ready;
      link.notifyListeners(); // bağlandı
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(app.watch.status('2F'), ModeStatus.off);
      expect(link.sentTo(AppState.kTotp).where((d) => d.first == 0x5A), hasLength(1), reason: 'kapalı 2F de dilimi alır');
      expect(await app.changeWatch(() => app.watch.place(app.watch.byId('2F')!, Where.second)), isTrue);
      expect(link.sentTo(AppState.kTotp).where((d) => d.first == 0x5A), hasLength(2), reason: 'menüye girince dilim yine gider');
      link.dispose();
      tmp.deleteSync(recursive: true);
    });

    test("ekleme yolu (yükle, sonra changeWatch ile menüye) PL'ye cihaz türünü ('D') gönderir", () async {
      final (app, link, tmp) = await realApp('0.2.0-dev18');
      link.settings = kset([kItemClock, kItemAlarm, kItemCountdown, kItemSleep], []);
      await app.readSettings();
      expect(await app.installMode('PL'), isTrue);
      expect(link.sentTo(AppState.kFind).where((d) => d.first == 0x44), isEmpty, reason: 'kapalı PL menüde değil');
      expect(await app.changeWatch(() => app.watch.place(app.watch.byId('PL')!, Where.main)), isTrue);
      expect(link.written.last.main.last, app.watch.itemOf('PL'), reason: 'menünün sonuna');
      expect(link.sentTo(AppState.kFind).where((d) => d.first == 0x44), hasLength(1), reason: "'D' gitti");
      link.dispose();
      tmp.deleteSync(recursive: true);
    });

    test('yerleşim yazılırken eski yerdeki 00 ana menüye taşınır', () async {
      final (app, link, tmp) = await realApp('0.2.0-dev18');
      link.settings = kset([kItemClock, kItemAlarm, kItemCountdown], [kItemSleep]);
      await app.readSettings();
      expect(app.watch.byId('00')!.where, Where.second);
      expect(await app.writeSettings(), isTrue);
      expect(link.written.last.main, [kItemClock, kItemAlarm, kItemCountdown, kItemSleep]);
      expect(link.written.last.second, isEmpty);
      link.dispose();
      tmp.deleteSync(recursive: true);
    });
  });

  group('ekran', () {
    setUpAll(() async {
      final loader = FontLoader('Overpass');
      for (final w in [400, 600, 700, 800, 900]) {
        loader.addFont(rootBundle.load('assets/fonts/Overpass-$w.ttf'));
      }
      await loader.load();
    });

    testWidgets('ana menü: boş satır yok; doluluk "Ana menü 4/5" ve Modlar cümlesi; altında sabit SET ve +1; ikinci menü 0/6', (t) async {
      final (app, _, tmp) = await boot(t);
      expect(find.text('Boş yer'), findsNothing);
      expect(find.bySemanticsLabel(RegExp('boş yer')), findsNothing);
      expect(find.text('Ana menü 4/5'), findsOneWidget);
      expect(find.bySemanticsLabel('Ana menü, 5 yerden 4 tanesi dolu'), findsOneWidget);
      expect(find.text('Mod eklemek için Modlar’a git.'), findsOneWidget);
      expect(find.text('Saati elle ayarla'), findsOneWidget);
      expect(find.text('sabit'), findsOneWidget);
      expect(find.text('+1'), findsOneWidget);
      expect(find.text('Kayıp ekranı'), findsOneWidget);
      expect(find.bySemanticsLabel('Kayıp ekranı, açık, menü yerlerinden sayılmaz'), findsOneWidget);
      app.watch.add('PL', Where.main);
      app.notifyListeners();
      await t.pump();
      expect(find.text('Ana menü 5/5'), findsOneWidget);
      expect(find.text('Mod eklemek için Modlar’a git.'), findsNothing, reason: 'menü dolu: yönlendirme yok');
      expect(find.text('+1'), findsOneWidget, reason: 'kayıp ekranı beşe sayılmaz, yine görünür');
      await tap(t, 'İkinci menü');
      expect(find.text('İkinci menü 0/6'), findsOneWidget);
      expect(find.text('İkinci menü boş.'), findsOneWidget);
      expect(find.text('Mod eklemek için Modlar’a git.'), findsOneWidget);
      expect(find.text('Boş yer'), findsNothing);
      await end(t, tmp);
    });

    testWidgets('Modlar: bütün modlar ve durumları, "Mod ekle" yok; saatte olmayan mod da modun sayfasını açar', (t) async {
      final (_, _, tmp) = await boot(
        t,
        start: 'modlar',
        setup: (a) {
          a.watch.add('PL');
          a.watch.add('2F', Where.off);
        },
      );
      expect(shows('Mod ekle'), isFalse);
      expect(find.bySemanticsLabel('Alarm, ana menü'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp(r', ikinci menü$')), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp(r', kapalı$')), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp(r', yüklü değil$')), findsNWidgets(3), reason: 'Ht, HA, 8');
      expect(find.bySemanticsLabel('Kayıp ekranı, kayıpken'), findsOneWidget);
      await tap(t, 'Ht');
      expect(page(t), 'modyer');
      expect(shows('Saatte\nyok.'), isTrue);
      expect(find.text('Yeri'), findsOneWidget);
      expect(seg('Ana menü').on, isFalse, reason: 'saatte değil: hiçbir yer seçili gelmez');
      expect(seg('İkinci menü').on, isFalse);
      expect(segs('Kapalı'), findsNothing, reason: 'saatte olmayan mod için Kapalı seçimi yok');
      await tap(t, 'Geri');
      expect(page(t), 'modlar');
      await end(t, tmp);
    });

    testWidgets('Modlar → saatte olmayan mod → Ana menü: tek işlem (yükle + menünün sonuna); ayar sayfası onay satırıyla, Geri modun sayfası', (t) async {
      final (app, _, tmp) = await boot(t, start: 'modlar');
      final s = app as CountState;
      await tap(t, 'PL');
      await tap(t, 'Ana menü');
      expect(find.text('Ekleniyor'), findsOneWidget, reason: 'tek bekleme durumu');
      await settle(t, 2600);
      expect(s.installs, ['PL']);
      expect(app.watch.status('PL'), ModeStatus.main);
      expect(app.watch.inMenu(Where.main).last.id, 'PL', reason: 'yeni mod menünün sonuna girer');
      expect(page(t), 'fbu', reason: 'ayarı olan mod: ayar sayfası kendiliğinden açılır');
      expect(find.text('Ana menüye eklendi.'), findsOneWidget);
      expect(shows('Menüye ekle'), isFalse, reason: 'ayar sayfasında ekleme satırı yok');
      expect(shows('Menüden kaldır'), isTrue);
      await tap(t, 'Geri');
      expect(page(t), 'modyer');
      expect(shows('Ana\nmenüde.'), isTrue);
      expect(seg('Ana menü').on, isTrue);
      expect(find.text('Ana menüye eklendi.'), findsNothing, reason: 'onay satırı bir kez görünür');
      await tap(t, 'Geri');
      expect(page(t), 'modlar');
      await end(t, tmp);
    });

    testWidgets('yükleme sürerken ilerleme görünür', (t) async {
      final (app, _, tmp) = await boot(t, start: 'modyer', init: (s) => s.curMode = 'Ht');
      (app as CountState).progressAt = 0.5;
      await tap(t, 'İkinci menü');
      expect(find.text('%50'), findsOneWidget);
      await settle(t, 2600);
      expect(app.watch.status('Ht'), ModeStatus.second);
      expect(page(t), 'fht');
      expect(find.text('İkinci menüye eklendi.'), findsOneWidget);
      await end(t, tmp);
    });

    testWidgets('kapalı mod Modlar\'dan eklenir: yükleme yok, yalnız menü yazılır', (t) async {
      final (app, _, tmp) = await boot(t, start: 'modlar', setup: (a) => a.watch.add('2F', Where.off));
      await tap(t, '2F');
      expect(page(t), 'modyer');
      await tap(t, 'İkinci menü');
      await settle(t, 1600);
      expect((app as CountState).installs, isEmpty);
      expect(app.watch.status('2F'), ModeStatus.second);
      expect(page(t), 'f2f');
      expect(find.text('İkinci menüye eklendi.'), findsOneWidget);
      await end(t, tmp);
      // kapalı AL de aynı yoldan: ayar sayfası (alarm) onay satırıyla
      final (app2, _, tmp2) = await boot(t, start: 'modyer', setup: (a) => a.watch.place(a.watch.byId('al')!, Where.off), init: (s) => s.curMode = 'al');
      await tap(t, 'Ana menü');
      await settle(t, 1600);
      expect(app2.watch.status('al'), ModeStatus.main);
      expect(app2.watch.inMenu(Where.main).last.id, 'al', reason: 'menünün sonuna');
      expect(page(t), 'fal');
      expect(find.text('Ana menüye eklendi.'), findsOneWidget);
      await end(t, tmp2);
    });

    testWidgets('ayarsız mod (8): eklenince modun sayfası onay satırıyla kalır; Geri Modlar', (t) async {
      final (app, _, tmp) = await boot(t, start: 'modlar');
      await tap(t, '8');
      await tap(t, 'İkinci menü');
      await settle(t, 2600);
      expect(app.watch.status('8'), ModeStatus.second);
      expect(page(t), 'modyer');
      expect(find.text('İkinci menüye eklendi.'), findsOneWidget);
      expect(seg('İkinci menü').on, isTrue);
      await tap(t, 'Geri');
      expect(page(t), 'modlar');
      await tap(t, 'İkinci menü');
      expect(find.text('İkinci menü 1/6'), findsOneWidget);
      await end(t, tmp);
    });

    testWidgets('dolu menünün parçası baştan basılmaz, altında dolu uyarısı; öbür menüye eklenir', (t) async {
      final (app, _, tmp) = await boot(t, start: 'modlar', setup: (a) => a.watch.add('PL', Where.main));
      await tap(t, '2F');
      expect(seg('Ana menü').disabled, isTrue);
      expect(seg('İkinci menü').disabled, isFalse);
      expect(find.text('Ana menü dolu (5/5). Önce bir modu menüden çıkar.'), findsOneWidget, reason: 'dokunmadan önce görünür');
      await tap(t, 'Ana menü');
      await settle(t, 2600);
      expect((app as CountState).installs, isEmpty, reason: 'pasif parça hiçbir şey yapmaz');
      expect(page(t), 'modyer');
      expect(app.watch.status('2F'), ModeStatus.notInstalled);
      await tap(t, 'İkinci menü');
      await settle(t, 2600);
      expect(app.watch.status('2F'), ModeStatus.second);
      await end(t, tmp);
      // menüdeki modda öbür menü boşsa üç parça da basılır (öbür menü doluyken: aşağıdaki ayrı test)
      final (app2, _, tmp2) = await boot(
        t,
        start: 'modyer',
        setup: (a) {
          a.watch.add('PL', Where.main);
          a.watch.add('8', Where.off);
        },
        init: (s) => s.curMode = 'PL',
      );
      expect(seg('Ana menü').disabled, isFalse);
      expect(seg('İkinci menü').disabled, isFalse);
      expect(seg('Kapalı').disabled, isFalse);
      expect(app2.watch.hasRoom(Where.second), isTrue);
      await end(t, tmp2);
    });

    testWidgets('iki menü de doluysa saatte olmayan modun sayfasında uyarı baştan, iki parça da basılmaz', (t) async {
      final (app, _, tmp) = await boot(
        t,
        start: 'modlar',
        setup: (a) {
          a.watch.add('PL', Where.main);
          for (var i = 0; i < 6; i++) {
            a.watch.modes.add(fake('x$i', Where.second));
          }
        },
      );
      await tap(t, 'Ht');
      expect(page(t), 'modyer');
      expect(find.text('İki menü de dolu. Önce bir modu menüden çıkar.'), findsOneWidget);
      expect(seg('Ana menü').disabled, isTrue);
      expect(seg('İkinci menü').disabled, isTrue);
      await tap(t, 'İkinci menü');
      await settle(t, 2600);
      expect(page(t), 'modyer');
      expect(app.watch.status('Ht'), ModeStatus.notInstalled);
      expect((app as CountState).installs, isEmpty);
      await end(t, tmp);
    });

    testWidgets('yarıda kalan ekleme: yüklenip menüye giremezse mod kapalı kalır, Olmadı nedenini söyler; yeniden denemede yükleme atlanır', (t) async {
      final (app, _, tmp) = await boot(t, start: 'modyer', init: (s) => s.curMode = 'PL');
      final s = app as CountState;
      final before = [for (final m in app.watch.inMenu(Where.main)) m.id];
      s.failWrites = 1;
      await tap(t, 'Ana menü');
      await settle(t, 2600);
      expect(page(t), 'wrfail');
      expect(shows('Mod saatte ama menüye girmedi; şimdilik kapalı. Yeniden denersen yalnız menüye eklenir.'), isTrue);
      expect(s.installs, ['PL']);
      expect(app.watch.status('PL'), ModeStatus.off, reason: 'yerleştirme geri alındı: telefondaki kopya saatteki gibi');
      expect([for (final m in app.watch.inMenu(Where.main)) m.id], before);
      await tap(t, 'Yeniden dene');
      expect(page(t), 'modyer');
      expect(seg('Kapalı').on, isTrue);
      await tap(t, 'Ana menü');
      await settle(t, 2600);
      expect(s.installs, ['PL'], reason: 'yüklü mod yeniden yüklenmez, yalnız menüye eklenir');
      expect(app.watch.status('PL'), ModeStatus.main);
      expect(page(t), 'fbu');
      expect(find.text('Ana menüye eklendi.'), findsOneWidget);
      await end(t, tmp);
    });

    testWidgets('kapalı AL ya da ST eklenince ayar sayfasında Geri\'nin adı gittiği yer: "Yeri" (modun sayfası)', (t) async {
      for (final (id, settings) in [('al', 'fal'), ('st', 'fst')]) {
        final (app, _, tmp) = await boot(t, start: 'modyer', setup: (a) => a.watch.place(a.watch.byId(id)!, Where.off), init: (s) => s.curMode = id);
        await tap(t, 'Ana menü');
        await settle(t, 1600);
        expect(page(t), settings);
        expect(app.watch.status(id), ModeStatus.main);
        expect(find.bySemanticsLabel('Geri: Yeri'), findsOneWidget, reason: '$id: ekran okuyucu gidilecek yeri söyler');
        expect(find.bySemanticsLabel('Geri: Yüzler'), findsNothing, reason: id);
        await tap(t, 'Geri');
        expect(page(t), 'modyer', reason: '$id: etiketteki yere döner');
        await end(t, tmp);
      }
      // menüden açılınca eskisi gibi "Yüzler"
      final (_, _, tmp) = await boot(t);
      await tap(t, 'Alarm');
      expect(find.bySemanticsLabel('Geri: Yüzler'), findsOneWidget);
      await tap(t, 'Geri');
      expect(page(t), 'yuzler');
      await end(t, tmp);
    });

    testWidgets('saatte olmayan mod eklenirken yükleme bitse de başlık işlem bitene kadar "Saatte yok." kalır', (t) async {
      final (app, _, tmp) = await boot(t, start: 'modyer', init: (s) => s.curMode = 'PL');
      await tap(t, 'Ana menü');
      await settle(t, 900); // yükleme bitti (mod saatte), menü yazılıyor
      expect(app.watch.byId('PL'), isNotNull);
      expect(page(t), 'modyer');
      expect(find.text('Ekleniyor'), findsOneWidget);
      expect(shows('Saatte\nyok.'), isTrue);
      expect(find.text('Kapalı.'), findsNothing);
      expect(shows('Ana\nmenüde.'), isFalse);
      await settle(t, 1600);
      expect(page(t), 'fbu');
      await end(t, tmp);
    });

    testWidgets('süre dolunca ekran işi bırakır; arkada biten iş sonradan "… menüye eklendi" satırı bırakmaz', (t) async {
      final (app, _, tmp) = await boot(t, start: 'modyer', init: (s) => s.curMode = 'PL');
      final s = app as CountState;
      final hang = Completer<void>();
      s.hang = hang;
      await tap(t, 'Ana menü');
      await t.pump(const Duration(minutes: 3));
      await settle(t, 600);
      expect(page(t), 'wrfail', reason: 'üç dakikada bitmedi');
      hang.complete(); // iş arkada sürüp biter
      await settle(t, 2600);
      final sh = t.state<ShellState>(find.byType(AppShell));
      expect(sh.addedNote, isNull);
      expect(sh.addedAt, isNull);
      expect(page(t), 'wrfail');
      await tap(t, 'Yeniden dene');
      expect(page(t), 'modyer');
      expect(find.text('Ana menüye eklendi.'), findsNothing);
      await end(t, tmp);
    });

    testWidgets('kapalı modun yerleşimini saat reddederse kopya geri alınır, Olmadı genel nedeni söyler', (t) async {
      final (app, _, tmp) = await boot(t, start: 'modyer', setup: (a) => a.watch.add('2F', Where.off), init: (s) => s.curMode = '2F');
      (app as CountState).failWrites = 1;
      await tap(t, 'Ana menü');
      await settle(t, 1600);
      expect(page(t), 'wrfail');
      expect(shows('Saat cevap vermedi. Ayar değişmedi.'), isTrue);
      expect(shows('menüye girmedi'), isFalse, reason: 'yükleme olmadı: yarım kalan ekleme değil');
      expect(app.watch.status('2F'), ModeStatus.off);
      expect(app.watch.inMenu(Where.main).map((m) => m.id), ['saat', 'al', 'st', '00']);
      await end(t, tmp);
    });

    testWidgets('00 ana menüde sabit: yer seçimi yok; AL ikinci menüye gider', (t) async {
      final (app, _, tmp) = await boot(t, start: 'modyer', init: (s) => s.curMode = '00');
      expect(find.text('Yeri'), findsNothing);
      expect(shows('Ana menüde sabit'), isTrue);
      await end(t, tmp);
      final (app2, _, tmp2) = await boot(t, start: 'modyer', init: (s) => s.curMode = 'al');
      expect(find.text('Yeri'), findsOneWidget);
      await tap(t, 'İkinci menü');
      await settle(t, 1600);
      expect(app2.watch.status('al'), ModeStatus.second);
      expect(app2.watch.status('00'), ModeStatus.main);
      expect(app.watch.status('00'), ModeStatus.main);
      await end(t, tmp2);
    });

    testWidgets('kapalı modun sayfası açıklar: modülde yüklü ve ayarlı ama çalışmaz; AL\'de yükleme sözü yok', (t) async {
      final (_, _, tmp) = await boot(t, start: 'modyer', setup: (a) => a.watch.add('2F', Where.off), init: (s) => s.curMode = '2F');
      expect(find.text('Kapalı.'), findsOneWidget);
      expect(shows('Bir menüye eklediğinde kaldığı yerden çalışır.'), isTrue);
      await end(t, tmp);
      final (_, _, tmp2) = await boot(t, start: 'modyer', setup: (a) => a.watch.place(a.watch.byId('al')!, Where.off), init: (s) => s.curMode = 'al');
      expect(shows('Ayarları saatte kayıtlı, ama hiçbir menüde değil'), isTrue);
      expect(shows('yüklü'), isFalse);
      await end(t, tmp2);
    });

    testWidgets('saat bağlı değilken menüde boş satır ve yönlendirme yok; saatte olmayan modun sayfasında Yer seçimi yok', (t) async {
      final (_, _, tmp) = await boot(t, ready: false);
      expect(find.text('Boş yer'), findsNothing);
      expect(find.text('Ana menü 4/5'), findsOneWidget, reason: 'son bilinen doluluk');
      expect(find.text('Mod eklemek için Modlar’a git.'), findsNothing);
      await tap(t, 'Modlar');
      await tap(t, 'PL');
      expect(page(t), 'modyer');
      expect(find.text('Yeri'), findsNothing);
      await end(t, tmp);
    });

    test('kaldırılan sayfalara ve boş yer akışına hiçbir yol kalmadı', () {
      for (final f in ['lib/screens/shell.dart', 'lib/screens/yuzler.dart', 'lib/screens/ikinci.dart', 'lib/screens/saat.dart', 'lib/screens/ayarlar.dart']) {
        final src = File(f).readAsStringSync();
        for (final gone in ["'modkur'", "'modmenu'", r'\baddTo\b', 'menuPick', 'menuBack', 'onEmpty', 'slotEmpty', 'actionAddToMenu', 'modesPickFor']) {
          expect(RegExp(gone).hasMatch(src), isFalse, reason: '$f: $gone');
        }
      }
    });

    testWidgets('yer değişimi yazılamazsa eski yerleşimdeki 00 taşınması da geri alınır', (t) async {
      final (app, _, tmp) = await boot(
        t,
        start: 'modyer',
        failKeep: true,
        setup: (a) => a.watch.place(a.watch.byId('00')!, Where.second),
        init: (s) => s.curMode = 'al',
      );
      await tap(t, 'İkinci menü');
      await settle(t, 800);
      expect(find.text('Yazılamadı. Saat cevap vermedi.'), findsOneWidget);
      expect(app.watch.status('al'), ModeStatus.main);
      expect(app.watch.status('00'), ModeStatus.second, reason: 'telefondaki kopya saatteki gibi kalır');
      await end(t, tmp);
    });

    testWidgets('SET satırı elle saat ayarını açar, Geri ana menüye döner', (t) async {
      final (_, _, tmp) = await boot(t);
      await tap(t, 'Saati elle ayarla');
      expect(page(t), 'fsaatset');
      await tap(t, 'Geri');
      expect(page(t), 'yuzler');
      await end(t, tmp);
    });

    testWidgets('kayıp ekranı: kapatma saate yazılır; olmazsa eski seçim kalır, altta tek cümle', (t) async {
      final (app, link, tmp) = await boot(t);
      await tap(t, 'Kayıp ekranı');
      expect(page(t), 'fwa');
      expect(shows('Açıkken: saat'), isTrue);
      expect(shows('baştan sayılır.'), isTrue);
      link.fail = true;
      await tap(t, 'Kapalı');
      await settle(t, 800);
      expect(app.lostOn, isTrue);
      expect(find.text('Yazılamadı. Saat cevap vermedi.'), findsOneWidget);
      link.fail = false;
      await tap(t, 'Kapalı');
      await settle(t, 1200);
      expect(app.lostOn, isFalse);
      expect(link.switched, [false]);
      expect(shows('Kapalıyken saat kayıp ekranını hiç açmaz.'), isTrue);
      await tap(t, 'Geri');
      expect(find.bySemanticsLabel('Kayıp ekranı, kapalı, menü yerlerinden sayılmaz'), findsOneWidget);
      await end(t, tmp);
    });

    testWidgets('kayıp ekranı: numara yokken "Açık" numara girişine götürür; numara yazılınca açılır', (t) async {
      final (app, link, tmp) = await boot(
        t,
        setup: (a) {
          a.lostNumber = null;
          a.lostOn = false;
        },
      );
      await tap(t, 'Kayıp ekranı');
      expect(page(t), 'fwanone');
      expect(shows('Numara girilene kadar'), isTrue);
      await tap(t, 'Açık');
      expect(page(t), 'fwanew');
      expect(link.switched, isEmpty, reason: 'numarasız açılmaz');
      await t.enterText(find.byType(TextField), '+90 555 000 00 00');
      await t.pump();
      await tap(t, 'Saate yaz');
      await settle(t, 2000);
      expect(app.lostNumber, '+90 555 000 00 00');
      expect(link.switched, [true]);
      expect(app.lostOn, isTrue);
      expect(page(t), 'fwa');
      await end(t, tmp);
    });

    testWidgets('eski çekirdek (dev17): kayıp ekranında anahtar yok, hep açık yazar', (t) async {
      final (_, link, tmp) = await boot(t, dev17: true);
      await tap(t, 'Kayıp ekranı');
      expect(find.text('Kapalı'), findsNothing);
      expect(shows('kayıp ekranı hep açık'), isTrue);
      expect(link.switched, isEmpty);
      await end(t, tmp);
    });
  });

  // dev19: kayıp ekranı süresi saatin sürümüne göre; açık/kapalı tutarsızlığı; ekleme akışından kalan küçükler
  group('dev19', () {
    /// Metin, rakamdan sonraki bölünmez boşluk da sayılarak ekranda mı ("36 saat" ekranda "36\u00a0saat" yazılır).
    bool showsNb(String s) => find.textContaining(RegExp(RegExp.escape(s).replaceAll(' ', '[ \u00a0]'))).evaluate().isNotEmpty;

    test('kayıp ekranı süresi saatin sürümüne göre: dev19 ve üstü 36 saat, öncesi 5 gün, bilinmiyorsa 36 saat', () async {
      final (app, link, tmp) = await realApp('0.2.0-dev18');
      expect(app.lostAfter36h, isFalse);
      for (final (v, short) in [
        ('0.2.0-dev17', false),
        ('0.1.9', false),
        ('0.2.0-dev19', true),
        ('0.2.0-dev20', true),
        ('0.2.0', true),
        ('0.3.0-dev1', true),
      ]) {
        app.watchVersion = v;
        expect(app.lostAfter36h, short, reason: v);
      }
      app.watchVersion = null;
      expect(app.lostAfter36h, isTrue, reason: 'sürüm bilinmiyor: yeni değer');
      link.dispose();
      tmp.deleteSync(recursive: true);
    });

    test('kayıp ekranı metni kullanıcının onayladığı cümle; üç dilde süre aynı yerde', () async {
      final tr = await AppLocalizations.delegate.load(const Locale('tr'));
      expect(
        tr.lostBody(tr.lostAfter36h),
        "Açıkken: saat 36 saat boyunca telefonuna ya da bilgisayarına bağlanamazsa kayıp ekranı kendiliğinden açılır ve bu numarayı gösterir. "
        "Yeniden bağlanınca kapanır. Saatin Bluetooth'unu kapattığın süre sayılmaz; saat yeniden başlarsa (pil değişimi, güncelleme) 36 saat "
        'baştan sayılır.',
      );
      expect(tr.lostBody(tr.lostAfter5d), contains('saat 5 gün boyunca'));
      final en = await AppLocalizations.delegate.load(const Locale('en'));
      expect(en.lostBody(en.lostAfter36h), allOf(contains('for 36 hours'), contains('the 36 hours start over')));
      expect(en.modLostBody(en.lostAfter5d), contains('for 5 days'));
      final de = await AppLocalizations.delegate.load(const Locale('de'));
      expect(de.lostBody(de.lostAfter36h), allOf(contains('36 Stunden lang'), contains('beginnen die 36 Stunden von vorn')));
      expect(de.modLostBody(de.lostAfter5d), contains('5 Tage lang'));
    });

    testWidgets('kayıp ekranı sayfası ve modun sayfası süreyi saatin sürümüne göre söyler (36 saat / 5 gün)', (t) async {
      final (app, _, tmp) = await boot(t);
      await tap(t, 'Kayıp ekranı');
      expect(page(t), 'fwa');
      expect(showsNb('saat 36 saat boyunca'), isTrue);
      expect(showsNb('36 saat baştan sayılır.'), isTrue);
      expect(showsNb('5 gün'), isFalse);
      (app as VersionState).short = false; // dev18 ve öncesi
      app.notifyListeners();
      await t.pump();
      expect(showsNb('saat 5 gün boyunca'), isTrue);
      expect(showsNb('5 gün baştan sayılır.'), isTrue);
      expect(showsNb('36 saat'), isFalse);
      await end(t, tmp);
      final (_, _, tmp2) = await boot(t, start: 'modyer', init: (s) => s.curMode = 'wa');
      expect(showsNb('saat 36 saat boyunca telefonuna'), isTrue, reason: 'modun sayfası (Kayıpken.)');
      await end(t, tmp2);
    });

    // (a) 'W' 0x00 yalnız kullanıcının "Kapalı"sından
    test("'W' 0x00 gönderebilen tek çağrı kayıp ekranı sayfasındaki seçim; numara yolu yalnız açar", () {
      final calls = <String>[];
      for (final f in Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
        // belge ve satır yorumları sayılmaz: yorumdaki "[setLostSwitch]" tear-off denetimini yanlış nedenle kırmasın
        final code = f.readAsStringSync().replaceAll(RegExp(r'^\s*//.*$', multiLine: true), '');
        for (final m in RegExp(r'setLostSwitch\(((?:[^()]|\([^()]*\))*)\)').allMatches(code)) {
          if (!m[1]!.startsWith('bool ')) calls.add('${f.path}: ${m[1]}'); // tanımlar değil, çağrılar (bir iç parantez düzeyi)
        }
        expect(RegExp(r'setLostSwitch\b(?!\()').hasMatch(code), isFalse, reason: '${f.path}: işlev başvurusu (tear-off) çağrı sayılmaz, olmamalı');
      }
      expect(calls..sort(), [
        'lib/app/app_state.dart: on', // AppState → bağlantı (aynı değer)
        'lib/screens/yuzler.dart: i == 1', // kayıp ekranı sayfasındaki Açık / Kapalı seçimi
        'lib/screens/yuzler.dart: true', // numara ilk kez yazılınca açma
      ]);
      final raw = File('lib/kernel/kernel_link.dart').readAsStringSync();
      expect(RegExp(r'KernelCommands\.lostSwitch\(').allMatches(raw).length, 1, reason: "'W' + bayt yalnız setLostSwitch'ten");
    });

    test("dev19 saat: bağlanınca ve numara yazınca 'W' yalnız '?' gider, kapalı kayıp ekranı kapalı okunur", () async {
      final (app, link, tmp) = await realApp('0.2.0-dev19');
      link.replies[0x57] = 'W|0|1';
      link.replies[0x4E] = 'OK N';
      link.state = KernelState.idle;
      link.notifyListeners();
      link.state = KernelState.ready;
      link.notifyListeners(); // bağlandı: AppState saatten okur
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(app.lostOn, isFalse);
      expect(await app.setLostNumber('+90 555 000 00 00'), isTrue);
      expect(link.wCommands, isNotEmpty);
      expect(link.wCommands.map((c) => c.toList()), everyElement([0x57, 0x3F]), reason: "hiçbir yol kendiliğinden 'W' 0x00 göndermez");
      link.dispose();
      tmp.deleteSync(recursive: true);
    });

    // (b) numara ilk kez girilince kayıp ekranı açılır
    for (final viaToggle in [false, true]) {
      testWidgets('numara ilk kez girilince (${viaToggle ? '"Açık"tan' : '"Numara yaz"dan'}) saatte kapalı kayıp ekranı açılır', (t) async {
        final (app, link, tmp) = await boot(
          t,
          setup: (a) {
            a.lostNumber = null;
            a.lostOn = false;
            (a.link as LostLink).reading = const LostSwitch(false, false); // saatte: kapalı, numara yok
          },
        );
        await tap(t, 'Kayıp ekranı');
        expect(page(t), 'fwanone');
        await settle(t, 300);
        await tap(t, viaToggle ? 'Açık' : 'Numara yaz');
        expect(page(t), 'fwanew');
        await t.enterText(find.byType(TextField), '+90 555 000 00 00');
        await t.pump();
        await tap(t, 'Saate yaz');
        await settle(t, 2000);
        expect(app.lostNumber, '+90 555 000 00 00');
        expect(link.switched, [true], reason: 'açma gitti; kapatma hiç gitmedi');
        expect(app.lostOn, isTrue);
        expect(page(t), 'fwa');
        expect(seg('Açık').on, isTrue);
        expect(find.text('Kayıtlı.'), findsOneWidget);
        await end(t, tmp);
      });
    }

    testWidgets('numara ilk kez girilince saatte zaten açıksa açma komutu gitmez; numara değişince seçim değişmez', (t) async {
      final (app, link, tmp) = await boot(
        t,
        setup: (a) {
          a.lostNumber = null;
          a.lostOn = false; // telefondaki değer eski: saatte açık
          (a.link as LostLink).reading = const LostSwitch(true, false);
        },
      );
      await tap(t, 'Kayıp ekranı');
      await settle(t, 300);
      expect(app.lostOn, isTrue, reason: 'sayfa açılınca saatten okundu');
      await tap(t, 'Numara yaz');
      await t.enterText(find.byType(TextField), '+90 555 000 00 00');
      await t.pump();
      await tap(t, 'Saate yaz');
      await settle(t, 2000);
      expect(link.switched, isEmpty);
      expect(app.lostOn, isTrue);
      // kullanıcı kapattı, sonra numarayı değiştirdi: kapalı kalır
      await tap(t, 'Kapalı');
      await settle(t, 1200);
      expect(link.switched, [false]);
      await tap(t, 'Numarayı değiştir');
      expect(page(t), 'fwaedit');
      await t.enterText(find.byType(TextField), '+90 555 111 11 11');
      await t.pump();
      await tap(t, 'Saate yaz');
      await settle(t, 2000);
      expect(app.lostNumber, '+90 555 111 11 11');
      expect(link.switched, [false], reason: 'numara değişikliği açık/kapalıya dokunmaz');
      expect(app.lostOn, isFalse);
      await end(t, tmp);
    });

    testWidgets('numara yazıldı ama saat açmayı onaylamazsa "Olmadı" nedenini söyler, Yeniden dene kayıp ekranı sayfasına', (t) async {
      final (app, link, tmp) = await boot(
        t,
        setup: (a) {
          a.lostNumber = null;
          a.lostOn = false;
        },
      );
      link.fail = true;
      await tap(t, 'Kayıp ekranı');
      await tap(t, 'Numara yaz');
      await t.enterText(find.byType(TextField), '+90 555 000 00 00');
      await t.pump();
      await tap(t, 'Saate yaz');
      await settle(t, 2000);
      expect(page(t), 'wrfail');
      expect(shows('Numara saate yazıldı ama kayıp ekranı açılamadı'), isTrue);
      expect(app.lostNumber, '+90 555 000 00 00');
      expect(app.lostOn, isFalse);
      await tap(t, 'Yeniden dene');
      expect(page(t), 'fwa');
      link.fail = false;
      await tap(t, 'Açık');
      await settle(t, 1200);
      expect(link.switched, [true]);
      await end(t, tmp);
    });

    // (c) saat okunmadan "Açık" gösterilmez
    testWidgets('kayıp ekranı saatten okunmadıysa "Açık" görünmez: bağlıyken "okunuyor", okununca güncellenir', (t) async {
      final handle = t.ensureSemantics();
      final (app, link, tmp) = await boot(t, setup: (a) => a.lostOn = null);
      expect(find.bySemanticsLabel('Kayıp ekranı, okunuyor, menü yerlerinden sayılmaz'), findsOneWidget);
      link.reading = const LostSwitch(false, true);
      link.readDelay = const Duration(seconds: 1); // yavaş cevap: sayfa önce okunmamış haliyle görünür
      await tap(t, 'Kayıp ekranı');
      expect(page(t), 'fwa');
      expect(seg('Açık').on, isFalse, reason: 'okunmadan hiçbir parça seçili değil');
      expect(seg('Kapalı').on, isFalse);
      expect(find.text('Kayıtlı.'), findsOneWidget);
      expect(shows('Kapalıyken saat'), isFalse);
      expect(link.reads, 1, reason: 'sayfa açılınca saat okunuyor');
      await settle(t, 900);
      expect(app.lostOn, isFalse);
      expect(seg('Kapalı').on, isTrue);
      expect(find.text('Kapalı.'), findsOneWidget);
      expect(link.switched, isEmpty, reason: 'okuma bir şey yazmaz');
      handle.dispose();
      await end(t, tmp);
    });

    testWidgets('okuma cevap vermezse bağlıyken de "okunuyor" kalmaz, "bilinmiyor" yazar', (t) async {
      final handle = t.ensureSemantics();
      final (app, link, tmp) = await boot(t, setup: (a) => a.lostOn = null);
      link.reading = null;
      await tap(t, 'Kayıp ekranı');
      await settle(t, 600);
      expect(app.lostOn, isNull);
      expect(app.lostReadFailed, isTrue);
      expect(seg('Açık').on, isFalse, reason: 'okuma olmadı: sayfada hiçbir parça seçili değil');
      expect(seg('Kapalı').on, isFalse);
      await tap(t, 'Geri');
      expect(find.bySemanticsLabel('Kayıp ekranı, bilinmiyor, menü yerlerinden sayılmaz'), findsOneWidget);
      link.reading = const LostSwitch(true, true);
      link.readDelay = const Duration(seconds: 1);
      unawaited(app.readLost());
      await t.pump(const Duration(milliseconds: 100));
      expect(app.lostReadFailed, isFalse, reason: 'R1: yeni okuma sürerken eski hata kalmaz');
      expect(find.bySemanticsLabel('Kayıp ekranı, okunuyor, menü yerlerinden sayılmaz'), findsOneWidget, reason: '"bilinmiyor" değil "okunuyor"');
      await settle(t, 1200);
      expect(app.lostReadFailed, isFalse);
      expect(app.lostOn, isTrue);
      handle.dispose();
      await end(t, tmp);
    });

    testWidgets('numara başka cihazdan yazıldıysa Numara satırı "numara kayıtlı" der, boş kalmaz', (t) async {
      final (app, link, tmp) = await boot(t, setup: (a) => a.lostNumber = null);
      link.reading = const LostSwitch(true, true);
      await tap(t, 'Kayıp ekranı');
      await settle(t, 600);
      expect(app.lostNumber, isNull);
      expect(app.hasLostNumber, isTrue);
      expect(shows('numara kayıtlı'), isTrue);
      await end(t, tmp);
    });

    testWidgets('numara telefonda yokken (yeniden kurulum) ana sayfadan ilk kez yazılınca saatte kapalı kayıp ekranı açılır', (t) async {
      final (app, link, tmp) = await boot(
        t,
        start: 'fwanew',
        setup: (a) {
          a.lostNumber = null;
          a.lostOn = false;
          (a.link as LostLink).reading = const LostSwitch(false, true); // saatte: kapalı, numara var
        },
      );
      unawaited(app.readLost()); // saat numarası olduğunu söyler: hasLostNumber true
      await settle(t, 300);
      expect(app.hasLostNumber, isTrue);
      await t.enterText(find.byType(TextField), '+90 555 000 00 00');
      await t.pump();
      await tap(t, 'Saate yaz');
      await settle(t, 2000);
      expect(app.lostNumber, '+90 555 000 00 00');
      expect(link.switched, [true], reason: 'açma gitti; kapatma hiç gitmedi');
      expect(app.lostOn, isTrue);
      expect(page(t), 'fwa');
      expect(link.reads, 2, reason: 'C6: biri deneme başında, biri yazımdan sonra; WA sayfası açılınca üçüncü okuma yok');
      await end(t, tmp);
    });

    testWidgets('numara telefonda varken değiştirmek kayıp ekranının açık/kapalı durumuna dokunmaz', (t) async {
      final (app, link, tmp) = await boot(
        t,
        start: 'fwaedit',
        setup: (a) {
          a.lostNumber = '+90 555 111 11 11';
          a.lostOn = false;
          (a.link as LostLink).reading = const LostSwitch(false, true);
        },
      );
      await t.enterText(find.byType(TextField), '+90 555 000 00 00');
      await t.pump();
      await tap(t, 'Saate yaz');
      await settle(t, 2000);
      expect(app.lostNumber, '+90 555 000 00 00');
      expect(link.switched, isEmpty);
      expect(app.lostOn, isFalse);
      await end(t, tmp);
    });

    testWidgets('bağlı değilken bilinmeyen durum "bilinmiyor"; son bilinen değer varsa o; eski çekirdekte hep açık', (t) async {
      final handle = t.ensureSemantics();
      final (_, _, tmp) = await boot(t, ready: false, setup: (a) => a.lostNumber = '+90 555 000 00 00');
      expect(find.bySemanticsLabel('Kayıp ekranı, bilinmiyor, menü yerlerinden sayılmaz'), findsOneWidget);
      await end(t, tmp);
      final (_, _, tmp2) = await boot(
        t,
        ready: false,
        setup: (a) {
          a.lostNumber = '+90 555 000 00 00';
          a.lostOn = false; // telefonda saklanan son değer
        },
      );
      expect(find.bySemanticsLabel('Kayıp ekranı, kapalı, menü yerlerinden sayılmaz'), findsOneWidget);
      await end(t, tmp2);
      final (_, link3, tmp3) = await boot(t, dev17: true, setup: (a) => a.lostOn = null);
      expect(find.bySemanticsLabel('Kayıp ekranı, açık, menü yerlerinden sayılmaz'), findsOneWidget, reason: 'dev17: anahtar yok, hep açık');
      await tap(t, 'Kayıp ekranı');
      expect(link3.reads, 0, reason: "eski çekirdeğe 'W' '?' gitmez");
      handle.dispose();
      await end(t, tmp3);
    });

    // ekleme akışından kalan küçükler
    testWidgets('Saat ve 00\'ın ayar sayfası modun sayfasından açılınca Geri\'nin adı "Yeri"', (t) async {
      for (final (id, settings) in [('saat', 'fsaat'), ('00', 'f00')]) {
        final (_, _, tmp) = await boot(t, start: 'modyer', init: (s) => s.curMode = id);
        await tap(t, 'Mod ayarları');
        expect(page(t), settings);
        expect(find.bySemanticsLabel('Geri: Yeri'), findsOneWidget, reason: id);
        await tap(t, 'Geri');
        expect(page(t), 'modyer', reason: id);
        await end(t, tmp);
      }
      final (_, _, tmp) = await boot(t);
      await tap(t, 'Info');
      expect(page(t), 'f00');
      expect(find.bySemanticsLabel('Geri: Yüzler'), findsOneWidget, reason: 'menüden açılınca eskisi gibi');
      await end(t, tmp);
    });

    testWidgets('ekleme bitip sayfa solarak geçerken modun sayfası "Saatte yok." kalır, dolu uyarısı bir an görünmez', (t) async {
      final (app, _, tmp) = await boot(t, start: 'modyer', init: (s) => s.curMode = 'PL');
      final sh = t.state<ShellState>(find.byType(AppShell));
      await tap(t, 'Ana menü');
      for (var i = 0; i < 400 && !sh.fading; i++) {
        await t.pump(const Duration(milliseconds: 10));
      }
      expect(sh.fading, isTrue);
      expect(app.watch.status('PL'), ModeStatus.main, reason: 'ana menü doldu (5/5)');
      expect(page(t), 'modyer', reason: 'solma sürüyor');
      expect(shows('Saatte\nyok.'), isTrue);
      expect(shows('Ana\nmenüde.'), isFalse);
      expect(shows('dolu'), isFalse);
      await settle(t, 300);
      expect(page(t), 'fbu');
      expect(sh.addFresh, isNull, reason: 'sayfa geçince silinir');
      await tap(t, 'Geri');
      expect(page(t), 'modyer');
      expect(shows('Ana\nmenüde.'), isTrue);
      await end(t, tmp);
    });

    // ── son inceleme B ve küçükler ──
    testWidgets('B3: bir seçim yazılırken öbür seçim basılmaz; ilki olmazsa yalnız ilki geri alınır, sonra yeniden basılabilir', (t) async {
      final (_, _, tmp) = await boot(t, start: 'ayarlar');
      final sh = t.state<ShellState>(find.byType(AppShell));
      final c1 = Completer<bool>();
      var a1 = 0, u1 = 0, a2 = 0, j2 = 0;
      final first = sh.writeChoice('k1', 0, () => a1++, () => u1++, job: () => c1.future);
      await t.pump();
      expect(a1, 1);
      final second = await sh.writeChoice(
        'k2',
        0,
        () => a2++,
        () {},
        job: () async {
          j2++;
          return true;
        },
      );
      expect(second, isFalse, reason: 'ilki sürerken ikincisi kabul edilmez');
      expect(a2, 0, reason: 'ikincinin değişikliği hiç uygulanmaz (geri almada silinecek bir şey kalmaz)');
      expect(j2, 0, reason: 'saate hiçbir şey yazılmaz');
      c1.complete(false);
      expect(await first, isFalse);
      expect(u1, 1, reason: 'yalnız ilk seçim geri alındı');
      var a3 = 0;
      expect(await sh.writeChoice('k3', 0, () => a3++, () {}, job: () async => true), isTrue, reason: 'iş bitince yeniden basılabilir');
      expect(a3, 1);
      await t.pump(const Duration(seconds: 1));
      await end(t, tmp);
    });

    testWidgets('B2: "Saati unut" hata atarsa düğme meşgul kalmaz', (t) async {
      final (_, link, tmp) = await boot(t, start: 'aforget');
      final sh = t.state<ShellState>(find.byType(AppShell));
      link.forgetThrows = true;
      final f = expectLater(sh.forgetWatch(), throwsStateError);
      expect(sh.busy, isTrue);
      await f;
      expect(sh.busy, isFalse);
      await end(t, tmp);
    });

    testWidgets('B5: 2F menüde değilken hesap eklenemezse "Olmadı" nedeni ve çözümü söyler', (t) async {
      final (app, _, tmp) = await boot(
        t,
        start: 'f2fname',
        setup: (a) {
          a.watch.add('2F', Where.off);
          (a as CountState).failWrites = 1; // saat yazmayı reddeder
        },
        init: (s) => s.totpSecret = Uint8List(10),
      );
      await t.enterText(find.byType(TextField), 'GH');
      await t.pump();
      await tap(t, 'Saate yaz');
      await settle(t, 2500);
      expect(page(t), 'wrfail');
      expect(app.watch.totp, isEmpty);
      expect(shows('kapalı ya da durmuş'), isTrue, reason: 'neden');
      expect(shows('Yeri’nden bir menü seç'), isTrue, reason: 'çözüm');
      expect(shows('Saat cevap vermedi'), isFalse);
      await end(t, tmp);
    });

    for (final c in [('durmuş', 'durmuş modül'), ('bağlantı koptu', 'bağlantı')]) {
      testWidgets('B5: 2F ${c.$1}: ${c.$1 == 'durmuş' ? 'neden ve çözüm yazar' : 'yeni metin çıkmaz, genel "Olmadı" kalır'}', (t) async {
        final stopped = c.$1 == 'durmuş';
        final (app, _, tmp) = await boot(
          t,
          start: 'f2fname',
          setup: (a) {
            a.watch.add('2F', Where.second); // menüde (kapalı değil)
            if (stopped) a.watch.stopped.add('2F');
            final s = a as CountState;
            if (stopped) {
              s.failWrites = 1;
            } else {
              s.dropOnWrite = true;
            }
          },
          init: (s) => s.totpSecret = Uint8List(10),
        );
        await t.enterText(find.byType(TextField), 'GH');
        await t.pump();
        await tap(t, 'Saate yaz');
        await settle(t, 2500);
        expect(page(t), 'wrfail');
        expect(app.watch.totp, isEmpty);
        expect(shows('kapalı ya da durmuş'), stopped, reason: stopped ? 'neden' : 'bağlantı kopukken bu neden yazılmaz');
        expect(shows('Saat cevap vermedi'), !stopped, reason: stopped ? '' : 'genel metin');
        await end(t, tmp);
      });
    }

    testWidgets('B5: 2F kapalı ama bağlantı da koptuysa yeni metin çıkmaz', (t) async {
      final (_, _, tmp) = await boot(
        t,
        start: 'f2fname',
        setup: (a) {
          a.watch.add('2F', Where.off);
          (a as CountState).dropOnWrite = true;
        },
        init: (s) => s.totpSecret = Uint8List(10),
      );
      await t.enterText(find.byType(TextField), 'GH');
      await t.pump();
      await tap(t, 'Saate yaz');
      await settle(t, 2500);
      expect(page(t), 'wrfail');
      expect(shows('kapalı ya da durmuş'), isFalse);
      await end(t, tmp);
    });

    testWidgets('B6: kapalı mod eklenince sayfa solarken "Ana menüde." değil "Kapalı" başlığı kalır; düğme sayfa geçene dek meşgul', (t) async {
      final (app, _, tmp) = await boot(t, start: 'modyer', setup: (a) => a.watch.add('2F', Where.off), init: (s) => s.curMode = '2F');
      final sh = t.state<ShellState>(find.byType(AppShell));
      await tap(t, 'İkinci menü');
      for (var i = 0; i < 400 && !sh.fading; i++) {
        await t.pump(const Duration(milliseconds: 10));
      }
      expect(sh.fading, isTrue);
      expect(app.watch.status('2F'), ModeStatus.second);
      expect(page(t), 'modyer', reason: 'solma sürüyor');
      expect(sh.busy, isTrue, reason: 'sayfa geçene kadar meşgul');
      expect(shows('İkinci\nmenüde.'), isFalse, reason: 'yeni durum solan sayfada görünmez');
      expect(shows('Kapalı.'), isTrue);
      await settle(t, 300);
      expect(page(t), 'f2f');
      expect(sh.busy, isFalse);
      expect(sh.addOff, isNull);
      await tap(t, 'Geri');
      expect(page(t), 'modyer');
      expect(shows('İkinci\nmenüde.'), isTrue);
      await end(t, tmp);
    });

    test('B6: onay satırı sayfanın yerleşimini (liste ya da değil) değiştirmez', () {
      for (final list in [false, true]) {
        final sp = Spec(tab: Tab.yuzler, head: const ['a'], list: list);
        expect(sp.withNote('x').list, list);
        expect(sp.withNote('x').note, 'x');
      }
    });

    testWidgets('R7c: numara telefonda yok ama saatte var: ana sayfa "numara yok" demez, numara ekleme düğmesi çıkmaz', (t) async {
      final (app, link, tmp) = await boot(t, start: 'home', setup: (a) => a.lostNumber = null);
      link.reading = const LostSwitch(true, true);
      await t.runAsync(app.readLost);
      await t.pump(const Duration(milliseconds: 300));
      expect(app.hasLostNumber, isTrue);
      expect(shows('numara kayıtlı'), isTrue);
      expect(shows('numara yok'), isFalse);
      expect(shows('Kayıp ekranına numara yaz'), isFalse);
      await tap(t, 'Kayıp ekranı');
      expect(page(t), 'fwa', reason: 'numara varken Numara yok sayfası açılmaz');
      await end(t, tmp);
    });

    testWidgets('R1: saati unutunca kayıp ekranı okuma hatası sıfırlanır', (t) async {
      final (app, _, tmp) = await boot(t, setup: (a) => a.lostReadFailed = true);
      expect(app.lostReadFailed, isTrue);
      await t.runAsync(app.forget);
      expect(app.lostReadFailed, isFalse);
      await end(t, tmp);
    });

    testWidgets('süresi dolan eklemenin yüklemesi sonradan bitince yeni eklemenin ilerleme çubuğunu silmez', (t) async {
      final (app, _, tmp) = await boot(t, start: 'modyer', init: (s) => s.curMode = 'PL');
      final s = app as CountState;
      final sh = t.state<ShellState>(find.byType(AppShell));
      final hang = Completer<void>();
      s.hang = hang;
      await tap(t, 'Ana menü');
      await t.pump(const Duration(minutes: 3));
      await settle(t, 600);
      expect(page(t), 'wrfail');
      // başka bir mod eklenirken yükleme sürüyor (%40)
      s.hang = null;
      s.progressAt = 0.4;
      final hold = Completer<void>();
      s.holdAfterProgress['Ht'] = hold;
      sh.curMode = 'Ht';
      sh.go('modyer');
      await t.pump(const Duration(milliseconds: 50));
      await tap(t, 'İkinci menü');
      expect(s.installs, ['PL', 'Ht']);
      expect(sh.addProgress, 0.4);
      hang.complete(); // eski iş arkada sürüp yüklemesini bitirir (900 ms)
      await settle(t, 1200);
      expect(app.watch.byId('PL'), isNotNull, reason: 'eski işin yüklemesi bitti');
      expect(sh.busy, isTrue, reason: 'yeni ekleme sürüyor');
      expect(sh.addProgress, 0.4, reason: 'eski işin bitişi yeni işin çubuğunu silmedi');
      hold.complete();
      await settle(t, 2600);
      await end(t, tmp);
    });

    testWidgets('menüdeki modda öbür menü doluysa o parça baştan basılmaz, altında uyarı', (t) async {
      final (app, _, tmp) = await boot(
        t,
        start: 'modyer',
        setup: (a) {
          a.watch.add('PL', Where.main);
          for (var i = 0; i < 6; i++) {
            a.watch.modes.add(fake('x$i', Where.second));
          }
        },
        init: (s) => s.curMode = 'PL',
      );
      expect(app.watch.hasRoom(Where.second), isFalse);
      expect(seg('İkinci menü').disabled, isTrue, reason: 'öbür menü dolu');
      expect(seg('Ana menü').disabled, isFalse, reason: 'kendi menüsü dolu sayılmaz');
      expect(seg('Kapalı').disabled, isFalse);
      expect(shows('İkinci menü dolu (6/6)'), isTrue);
      await end(t, tmp);
    });
  });

  test('metinlerde kayıp ekranı için "24 saat" kalmadı (süre saatin sürümüne göre 36 saat ya da 5 gün)', () {
    for (final lang in ['tr', 'en', 'de']) {
      final text = File('lib/l10n/app_$lang.arb').readAsStringSync();
      for (final bad in ['24 saat', '24 hours', '24 Stunden']) {
        final hits = RegExp('"(\\w+)": "[^"]*$bad').allMatches(text).map((m) => m[1]).where((k) => k != 'format24').toList();
        expect(hits, isEmpty, reason: '$lang: $bad');
      }
      for (final gone in [
        '"Mod ekle"',
        '"Add mode"',
        '"Modus hinzufügen"',
        '"actionAddMode"',
        '"addModeTitle"',
        '"slotEmpty"',
        '"a11yEmptySlot"',
        '"a11yEmptySlotOff"',
        '"modesPickFor"',
        '"actionInstall"',
        '"actionAddToMenu"',
        '"addMenuTitle"',
        '"addMenuBody"',
      ]) {
        expect(text.contains(gone), isFalse, reason: '$lang: kalkan düğmenin metni $gone');
      }
    }
  });

  // ------------------------------------------------------------------ yabancı mod (Görev 4.7)
  group('yabancı mod: içe aktarma ve kurulum', () {
    const builtins = [kItemClock, kItemAlarm, kItemCountdown, kItemSleep];
    Future<OpenModule> parsed(Uint8List f) async => (await checkOpenModule(f)).module!;
    int yt(OpenLink l) => l.yCommands.where((c) => c == 'YT').length;
    Future<void> done(OpenLink link, Directory tmp) async {
      link.dispose();
      tmp.deleteSync(recursive: true);
    }

    test('R1: yabancı yükleme sürerken installMode önceki nedeni temizler; yükleme istemeyen iş (çökmüş modülü açmak) sürer', () async {
      final (app, link, tmp) = await openApp('0.2.0-dev20');
      link.putOurs(0, 'PL', state: 2); // çökmüş
      link.settings = kset(builtins, [0x10]);
      await app.readInstalled();
      await app.readSettings();
      await app.importModule(await signedOpenFile());
      bool? fresh, reopen;
      ModuleFault? faultAfter;
      link.whileWaiting = () async {
        app.moduleFault = ModuleFault.store; // önceki yazmadan kalan neden
        fresh = await app.installMode('8');
        faultAfter = app.moduleFault;
        reopen = await app.installMode('PL');
      };
      expect((await app.installForeign(Where.second)).status, ForeignStatus.installed);
      expect(fresh, isFalse, reason: 'saatte olmayan 8 yüklenmeli: yükleme bekler');
      expect(faultAfter, isNull, reason: 'eski neden ekranda kalmaz');
      expect(reopen, isTrue, reason: 'çökmüş modülü açmak yükleme istemez');
      expect(link.enabled, [0]);
      expect(link.installTries, 0);
      await done(link, tmp);
    });

    test('içe aktar → yer seç → onay bekleniyor → kuruldu → seçilen menünün sonunda; yazar hatırlanır', () async {
      final (app, link, tmp) = await openApp('0.2.0-dev20');
      link.putOurs(0, 'PL');
      link.settings = kset(builtins, [0x10]);
      await app.readInstalled();
      await app.readSettings();
      final f = await signedOpenFile(slot: 9, uid: 0x51000009, label: 'Hb');
      final m = await parsed(f);
      final p = await app.importModule(f);
      expect(p.check, OpenCheck.ok);
      expect(p.blocked, isNull);
      expect(p.canInstall, isTrue);
      expect(p.update, isFalse);
      expect(p.label, 'Hb');
      expect(p.size, 48);
      expect(p.author, AuthorStatus.newAuthor);
      expect(p.watchFp, watchFingerprint(m.authorHash, 12));
      expect(p.fullFp, fullFingerprint(m.authorKey));
      expect(yt(link), 0, reason: 'içe aktarma saate bir şey göndermez');
      var waited = 0;
      final prog = <double>[];
      final r = await app.installForeign(Where.second, progress: prog.add, onWaiting: () => waited++);
      expect(r.status, ForeignStatus.installed);
      expect(r.stopped, isFalse);
      expect(waited, 1, reason: 'onay bekleniyor bildirildi');
      expect(prog.last, 1.0);
      expect(link.openSlots, [9]);
      final id = foreignId(0x51000009);
      expect(r.id, id);
      expect(app.watch.byId(id)!.where, Where.second);
      expect(link.written.last.second, [0x10, 0x19], reason: 'seçilen menünün sonuna');
      expect(app.authors.status(m.authorKey, m.uid), AuthorStatus.known);
      expect(app.watch.byId(id)!.chip(app.watch), 'Hb');
      // aynı dosya yeniden: saatte bu sürüm zaten kurulu (M2), yükleme başlamaz
      final again = await app.importModule(f);
      expect(again.update, isTrue);
      expect(again.blocked, OpenFault.sameVersion);
      expect(again.author, AuthorStatus.known);
      final r2 = await app.installForeign(Where.main);
      expect(r2.status, ForeignStatus.blocked);
      expect(r2.fault, OpenFault.sameVersion);
      expect(yt(link), 1);
      await done(link, tmp);
    });

    test('L: kurulmadı, menü ve hafıza değişmez; L sonrası engel meşgul (tek durum)', () async {
      final (app, link, tmp) = await openApp('0.2.0-dev20');
      await app.readInstalled();
      await app.readSettings();
      link.press = 'L';
      final f = await signedOpenFile();
      await app.importModule(f);
      final r = await app.installForeign(Where.main);
      expect(r.status, ForeignStatus.cancelled);
      expect(link.written, isEmpty);
      expect(app.watch.inMenu(Where.main).map((m) => m.id), ['saat', 'al', 'st', '00']);
      expect(app.watch.foreign, isEmpty);
      final m = await parsed(f);
      expect(app.authors.status(m.authorKey, m.uid), AuthorStatus.newAuthor, reason: 'saat kurmadı: hatırlanmaz');
      final b = await app.installForeign(Where.main);
      expect(b.status, ForeignStatus.busy, reason: 'dosya bellekte: yeniden denenebilir; saat 60 sn engelli');
      expect(b.fault, OpenFault.busy);
      link.press = 'T';
      link.fw.busy = false;
      expect((await app.installForeign(Where.main)).status, ForeignStatus.cancelled, reason: 'süre doldu');
      await done(link, tmp);
    });

    test('Faz 10: saat kalan saniyeyi söylerse sonuç onu taşır; başka kurulum bekliyorsa ayrı durum', () async {
      final (app, link, tmp) = await openApp('0.2.0-dev22');
      await app.readInstalled();
      await app.readSettings();
      await app.importModule(await signedOpenFile());
      link.fw.replies[0x54] = 'ERR Y BUSY 42';
      var r = await app.installForeign(Where.main);
      expect((r.status, r.fault, r.busySeconds), (ForeignStatus.busy, OpenFault.busyCool, 42));
      link.fw.replies[0x54] = 'ERR Y BUSY W';
      r = await app.installForeign(Where.main);
      expect((r.status, r.fault, r.busySeconds), (ForeignStatus.busy, OpenFault.busyWaiting, null));
      await done(link, tmp);
    });

    test('saat başka bir kurulum için bekliyorsa da meşgul (M3)', () async {
      final (app, link, tmp) = await openApp('0.2.0-dev20');
      link.fw.waiting = true;
      await app.importModule(await signedOpenFile());
      final r = await app.installForeign(Where.second);
      expect(r.status, ForeignStatus.busy);
      expect(link.written, isEmpty);
      await done(link, tmp);
    });

    test('bağlantı onay sırasında koparsa kayıp; başka ret saatin nedeniyle', () async {
      final (app, link, tmp) = await openApp('0.2.0-dev20');
      await app.importModule(await signedOpenFile());
      link.fw.silent.add(0x46);
      expect((await app.installForeign(Where.second)).status, ForeignStatus.lost);
      link.fw.silent.clear();
      link.fw.replies[0x54] = 'ERR Y STORE';
      final r = await app.installForeign(Where.second);
      expect(r.status, ForeignStatus.refused);
      expect(r.fault, OpenFault.store);
      await done(link, tmp);
    });

    test('dev20: aynı uid başka yazarın: önizleme engelli, yazar değişmiş; kurulum başlamaz', () async {
      final (app, link, tmp) = await openApp('0.2.0-dev20');
      link.putForeign(9, 0x51000009, tag: [9, 9, 9, 9, 9, 9, 9, 9]);
      await app.readInstalled();
      await app.readSettings();
      final p = await app.importModule(await signedOpenFile(uid: 0x51000009));
      expect(p.blocked, OpenFault.slotBusy);
      expect(p.author, AuthorStatus.changed);
      expect(p.canInstall, isFalse);
      final r = await app.installForeign(Where.second);
      expect(r.status, ForeignStatus.blocked);
      expect(r.fault, OpenFault.slotBusy);
      expect(yt(link), 0);
      await done(link, tmp);
    });

    test('dev19: etiket bilinmez, aynı uid o yuvaya denenir; saat "yuva dolu" derse başka yazar', () async {
      final (app, link, tmp) = await openApp('0.2.0-dev19');
      link.putForeign(9, 0x51000009, tag: [9, 9, 9, 9, 9, 9, 9, 9]);
      await app.readInstalled();
      final p = await app.importModule(await signedOpenFile(uid: 0x51000009, time: 6000));
      expect(p.update, isTrue);
      expect(p.blocked, isNull);
      link.fw.replies[0x46] = 'ERR Y yuva dolu';
      final r = await app.installForeign(Where.second);
      expect(r.status, ForeignStatus.refused);
      expect(r.fault, OpenFault.slotBusy);
      expect(link.openSlots, [9]);
      await done(link, tmp);
    });

    test('dev19 yuva 0–4 kullanmaz, dev20 kullanır', () async {
      for (final (v, want) in [('0.2.0-dev19', 5), ('0.2.0-dev20', 2)]) {
        final (app, link, tmp) = await openApp(v);
        await app.readInstalled();
        await app.importModule(await signedOpenFile(slot: 2, uid: 0x51000002));
        expect((await app.installForeign(Where.off)).status, ForeignStatus.installed, reason: v);
        expect(link.openSlots, [want], reason: v);
        expect(app.watch.status(foreignId(0x51000002)), ModeStatus.off, reason: 'Kapalı seçildi: menüye girmez');
        await done(link, tmp);
      }
    });

    test('tek sürüm kapısı: Caps.openImport dev18 (dev13-17 saatte ekran "önce güncelle" der)', () async {
      for (final (v, want) in [('0.2.0-dev12', false), ('0.2.0-dev13', false), ('0.2.0-dev17', false), ('0.2.0-dev18', true), ('0.2.0-dev20', true)]) {
        final (app, link, tmp) = await openApp(v);
        expect(app.caps.openImport, want, reason: v);
        await done(link, tmp);
      }
    });

    test('saattekinden eski sürüm yüklenmez (older)', () async {
      final (app, link, tmp) = await openApp('0.2.0-dev20');
      final f = await signedOpenFile(uid: 0x51000009, time: 4000);
      link.putForeign(9, 0x51000009, time: 5000, tag: (await parsed(f)).tag);
      await app.readInstalled();
      expect((await app.importModule(f)).blocked, OpenFault.older);
      expect((await app.installForeign(Where.second)).fault, OpenFault.older);
      expect(yt(link), 0);
      await done(link, tmp);
    });

    test('yabancı yükleme sürerken ikinci kurulum ve bizim yeni modülün yüklemesi başlamaz (M3)', () async {
      final (app, link, tmp) = await openApp('0.2.0-dev20');
      await app.readInstalled();
      await app.readSettings();
      await app.importModule(await signedOpenFile());
      ForeignResult? second;
      bool? add8;
      int? tries;
      link.whileWaiting = () async {
        second = await app.installForeign(Where.main);
        add8 = await app.changeWatch(() => app.watch.add('8', Where.second));
        tries = link.installTries;
      };
      final first = app.installForeign(Where.second);
      final again = await app.installForeign(Where.main); // aynı anda: liste okunurken bile geçmez
      expect(again.status, ForeignStatus.busy);
      expect((await first).status, ForeignStatus.installed);
      expect(second!.status, ForeignStatus.busy);
      expect(add8, isFalse, reason: 'saatte olmayan 8 yüklenemez: menüye konmaz');
      expect(tries, 0, reason: 'yükleme hiç denenmedi');
      expect(await app.installMode('8'), isTrue, reason: 'iş bitince yüklenir');
      await done(link, tmp);
    });

    test('okunmayan (çok büyük) dosya seçilince önceki geçerli dosya bırakılır (M7)', () async {
      final (app, link, tmp) = await openApp('0.2.0-dev20');
      await app.importModule(await signedOpenFile());
      app.dropOpenPending();
      final r = await app.installForeign(Where.second);
      expect(r.status, ForeignStatus.blocked);
      expect(link.openSlots, isEmpty);
      await done(link, tmp);
    });

    test('bizim modül yüklemesi sürerken yabancı kurulum başlamaz (M2); bitince normal yol çalışır', () async {
      final (app, link, tmp) = await openApp('0.2.0-dev20');
      await app.readInstalled();
      await app.readSettings();
      await app.importModule(await signedOpenFile());
      link.hangInstall = Completer<void>();
      final own = app.installMode('8'); // saatte olmayan: yüklenir (ensureModules gibi ekran meşgul olmadan da olabilir)
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(link.installTries, 1, reason: 'bizim yükleme sürüyor');
      final r = await app.installForeign(Where.second);
      expect(r.status, ForeignStatus.busy);
      expect(r.fault, OpenFault.busyWaiting);
      expect(link.openSlots, isEmpty, reason: 'yabancı yükleme hiç başlamadı');
      link.hangInstall!.complete();
      expect(await own, isTrue);
      link.hangInstall = null;
      expect((await app.installForeign(Where.second)).status, ForeignStatus.installed, reason: 'dosya bellekte kaldı, bitince kurulur');
      await done(link, tmp);
    });

    test('güncelleme (dev20, aynı yazar): aynı yuvaya; mod menüdeki yerinde kalır', () async {
      final (app, link, tmp) = await openApp('0.2.0-dev20');
      final f = await signedOpenFile(uid: 0x51000009, time: 6000);
      final m = await parsed(f);
      link.putForeign(9, 0x51000009, time: 5000, tag: m.tag);
      link.settings = kset([...builtins, 0x19], []);
      await app.readInstalled();
      await app.readSettings();
      final p = await app.importModule(f);
      expect(p.update, isTrue);
      expect(p.blocked, isNull);
      expect(p.author, AuthorStatus.known, reason: 'Faz 10: saatten öğrenildi');
      final r = await app.installForeign(Where.second);
      expect(r.status, ForeignStatus.installed);
      expect(link.openSlots, [9]);
      expect(app.watch.byId(foreignId(0x51000009))!.where, Where.main, reason: 'yeri değişmez');
      expect(link.written, isEmpty);
      await done(link, tmp);
    });

    test('engeller: eski çekirdek, bozuk dosya, yer yok, liste bozuk (M6)', () async {
      final f = await signedOpenFile(uid: 0x51000009);
      for (final v in ['0.2.0-dev17', '0.2.0-dev12']) {
        final (app, link, tmp) = await openApp(v);
        final p = await app.importModule(f);
        expect(p.check, OpenCheck.ok, reason: v);
        expect(p.blocked, OpenFault.old, reason: v);
        expect((await app.installForeign(Where.second)).fault, OpenFault.old, reason: v);
        expect(yt(link), 0, reason: v);
        await done(link, tmp);
      }
      final (app, link, tmp) = await openApp('0.2.0-dev20');
      final good = await parsed(f);
      await app.authors.remember(good.authorKey, good.uid); // yazar tanıdık
      final bad = Uint8List.fromList(f)..[100] ^= 1;
      final pb = await app.importModule(bad);
      expect(pb.check, OpenCheck.sig);
      expect(pb.canInstall, isFalse);
      expect(pb.author, AuthorStatus.newAuthor, reason: 'imzası tutmayan dosya tanıdık yazarın sayılmaz (M4)');
      expect((await app.installForeign(Where.second)).status, ForeignStatus.blocked);
      final short = await app.importModule(Uint8List(10));
      expect(short.check, OpenCheck.len);
      expect(short.label, '');
      for (var s = 0; s < 16; s++) {
        link.putForeign(s, 0x52000000 + s);
      }
      await app.readInstalled();
      expect((await app.importModule(f)).blocked, OpenFault.full);
      link.fw.slots.clear();
      link.fw.slots[5] = (state: 1, time: 1, uid: 0x51000009, ours: true, name: const [0, 0, 0, 0], tag: const <int>[]);
      await app.readInstalled();
      expect((await app.importModule(f)).blocked, OpenFault.listBroken, reason: 'bizim yuvada aynı uid: "başka yazar" denmez');
      expect((await app.installForeign(Where.second)).fault, OpenFault.listBroken);
      expect(yt(link), 0);
      await done(link, tmp);
    });

    test('onay beklenirken ayar yazmaları sürer; bizim modun güncellemesi denenmez, sonra yapılır', () async {
      final (app, link, tmp) = await openApp('0.2.0-dev20');
      link.putOurs(0, 'PL', time: 1); // saatteki PL eski, uygulamadaki yeni
      link.settings = kset([...builtins, 0x10], []);
      await app.readInstalled();
      await app.readSettings();
      final writes = <bool>[];
      int? triesDuring;
      link.whileWaiting = () async {
        writes.add(await app.changeWatch(() => app.watch.alarm = false));
        triesDuring = link.installTries;
      };
      await app.importModule(await signedOpenFile());
      expect((await app.installForeign(Where.second)).status, ForeignStatus.installed);
      expect(writes, [true], reason: 'onay sırasında yazma oldu');
      expect(triesDuring, 0, reason: 'bizim güncelleme onay sırasında denenmedi (saat ERR Y BUSY derdi)');
      expect(link.installed, [AppState.kFind], reason: 'onaydan sonraki yazmada güncellendi');
      await done(link, tmp);
    });

    test('ERR Y BUSY ya da ERR YD bizim çalışan modun güncellemesini kalıcı hataya çevirmez', () async {
      final (app, link, tmp) = await openApp('0.2.0-dev20');
      link.putOurs(0, 'PL', time: 1);
      link.settings = kset([...builtins, 0x10], []);
      await app.readInstalled();
      await app.readSettings();
      link.fw.busy = true; // L'den sonraki 60 sn
      expect(await app.changeWatch(() => app.watch.alarm = false), isTrue);
      expect(app.moduleFault, isNull);
      link.fw.busy = false;
      link.installFails = 'ERR YD';
      expect(await app.changeWatch(() => app.watch.alarm = true), isTrue);
      link.installFails = null;
      expect(await app.changeWatch(() => app.watch.alarm = false), isTrue);
      expect(link.installed, [AppState.kFind], reason: 'engel kalkınca yeniden denendi');
      // saatte hiç olmayan modül meşgulken kurulamaz: yazma olmaz (menüye konamaz)
      link.fw.busy = true;
      expect(await app.changeWatch(() => app.watch.add('8', Where.second)), isFalse);
      await done(link, tmp);
    });
  });

  group('dosyadan mod ekle: ekran', () {
    setUpAll(() async {
      final loader = FontLoader('Overpass');
      for (final w in [400, 600, 700, 800, 900]) {
        loader.addFont(rootBundle.load('assets/fonts/Overpass-$w.ttf'));
      }
      await loader.load();
    });
    tearDown(() => debugPickFiles = null);

    /// Dosya seçici: her açılışta sayar; [file] yoksa vazgeçilmiş sayılır.
    var picks = 0;
    void picker(PickedFile? file) {
      picks = 0;
      debugPickFiles = ({bool many = true}) async {
        picks++;
        expect(many, isFalse, reason: 'yalnız bir dosya seçilir');
        return [?file];
      };
    }

    final romod = (name: 'Hb.romod', size: 16, bytes: Uint8List(16));
    final hb = foreignId(kDemoImportUid);
    bool tabsShown() => find.text('Ayarlar').evaluate().isNotEmpty;
    bool backOn(WidgetTester t) => t.widget<BackKey>(find.byType(BackKey)).onTap != null;

    Future<void> toImport(WidgetTester t) async {
      await t.drag(find.byType(Scrollable).first, const Offset(0, -800));
      await t.pump(const Duration(milliseconds: 300));
      await tap(t, 'Dosyadan mod ekle');
      await t.pump(const Duration(milliseconds: 300));
    }

    testWidgets('satır → dosya → denetim → yer → yükleme → saatte onay → kuruldu; beklerken Geri ve sekmeler kapalı', (t) async {
      picker(romod);
      final (app, link, tmp) = await boot(t, start: 'modlar');
      link.demoWait = const Duration(seconds: 3);
      await toImport(t);
      expect(picks, 1);
      expect(page(t), 'idenetim');
      expect(shows('*Hobi'), isTrue, reason: 'denetim sayfasında manifestteki ad (gösterim değeri)');
      // Ö4: gösterimde de mod kurulmadan ne yaptığı görünür (açıklama + Saatte ne yapar)
      expect(find.text('Hobiye ayırdığın süreyi sayar. A başlatır ya da durdurur, L bugünün toplamını gösterir.'), findsOneWidget);
      expect(find.text('Yazar bu mod için açıklama eklememiş.'), findsNothing);
      expect(find.text('Saatte ne yapar'), findsOneWidget);
      expect(find.text('Başlat ya da durdur'), findsOneWidget);
      expect(find.text('Yeni yazar. Parmak izini yazarın yayımladığıyla karşılaştır.'), findsOneWidget);
      expect(find.text('4hC90r E2n6GH'), findsOneWidget);
      expect(find.bySemanticsLabel('4 h C 9 0 r, E 2 n 6 G H'), findsOneWidget, reason: 'parmak izi karakter karakter okunur');
      await tap(t, 'Devam et');
      expect(page(t), 'iyer');
      expect(seg('Ana menü').on, isFalse);
      expect(seg('İkinci menü').on, isFalse);
      await tap(t, 'İkinci menü');
      await settle(t, 400);
      expect(page(t), 'iyukle');
      // Görev 8.7b: gönderim sürerken başlık "Saate gönderiliyor", altında henüz kurulmadığı (saat güncellemesinin başlığı değil)
      expect(shows('Saate\ngönderiliyor'), isTrue);
      expect(find.text('Henüz kurulmadı; saatte onaylayınca kurulur.'), findsOneWidget);
      expect(shows('Yükleniyor'), isFalse);
      expect(tabsShown(), isFalse, reason: 'yüklenirken sekmeler yok');
      expect(backOn(t), isFalse);
      await settle(t, 900); // yükleme bitti, saat onay bekliyor
      expect(shows('Saatte\nonayla.'), isTrue);
      expect(shows('Saate\ngönderiliyor'), isFalse, reason: 'onay beklerken başlık değişmez (importWaitTitle)');
      expect(find.text('Henüz kurulmadı; saatte onaylayınca kurulur.'), findsNothing);
      expect(find.text('30 sn'), findsOneWidget);
      expect(find.text('4hC90r E2n6GH'), findsOneWidget, reason: 'saatte görülecek parmak izi');
      expect(find.bySemanticsLabel('Kalan süre: 30 saniye'), findsOneWidget);
      expect(tabsShown(), isFalse);
      expect(backOn(t), isFalse, reason: 'onay beklerken Geri kapalı');
      await t.tap(find.text('Geri'));
      await t.pump(const Duration(milliseconds: 300));
      expect(page(t), 'iyukle', reason: 'Geri basılmaz');
      await t.pump(const Duration(seconds: 1));
      expect(find.text('29 sn'), findsOneWidget);
      await settle(t, 4000);
      // Görev 8.7b: modun ayarı var: kurulunca ilk sayfası (Yeri ve ayarlar) onay satırıyla
      expect(page(t), 'iayar');
      expect(find.text('İkinci menüye eklendi.'), findsOneWidget);
      // Ö4: manifest önbelleğe yazıldı; kurulunca da ad *Hobi, açıklama ve tuşlar kalır
      expect(shows('*Hobi'), isTrue, reason: 'kurulunca ad değişmez');
      expect(shows('*Hb'), isFalse);
      expect(app.watch.foreign[hb]!.manifest?.version, '1.0.2');
      expect(app.watch.byId(hb)!.where, Where.second);
      expect(tabsShown(), isTrue);
      await tap(t, 'Mod hakkında');
      expect(page(t), 'iyabanci');
      expect(find.text('Hobiye ayırdığın süreyi sayar. A başlatır ya da durdurur, L bugünün toplamını gösterir.'), findsOneWidget);
      await tap(t, 'Geri');
      expect(page(t), 'iayar');
      await tap(t, 'Geri');
      expect(page(t), 'modlar');
      expect(find.bySemanticsLabel('Dosyadan eklenen mod: Hobi, ikinci menü'), findsOneWidget);
      expect(picks, 1);
      await end(t, tmp);
    });

    testWidgets('onay beklerken bağlantı koparsa sayfa "Bağlantı koptu." der, Geri ve sekmeler açılır', (t) async {
      picker(romod);
      final (app, link, tmp) = await boot(t, start: 'modlar');
      await toImport(t);
      await tap(t, 'Devam et');
      await tap(t, 'Ana menü');
      await settle(t, 1400);
      expect(shows('Saatte\nonayla.'), isTrue);
      link.state = KernelState.idle;
      app.notifyListeners();
      await settle(t, 400);
      expect(page(t), 'isonuc');
      expect(shows('Bağlantı\nkoptu.'), isTrue);
      expect(find.text('Saatte A’ya basarsan mod yine kurulur. Basmazsan kurulmaz. Sonucu Modlar’da gör.'), findsOneWidget);
      expect(tabsShown(), isTrue);
      expect(backOn(t), isTrue);
      await settle(t, 4000); // arkadaki iş biter: sonucu bu sayfayı değiştirmez
      expect(page(t), 'isonuc');
      await tap(t, 'Devam et');
      expect(page(t), 'modlar');
      await end(t, tmp);
    });

    testWidgets('onaydan önce (dosya giderken) bağlantı koparsa başlık aynı, gövde "Mod kurulmadı."; Devam et Modlar\'a döner', (t) async {
      picker(romod);
      final (app, link, tmp) = await boot(t, start: 'modlar');
      await toImport(t);
      await tap(t, 'Devam et');
      await tap(t, 'Ana menü');
      await settle(t, 300);
      expect(page(t), 'iyukle');
      expect(shows('Saate\ngönderiliyor'), isTrue);
      expect(shows('Saatte\nonayla.'), isFalse, reason: 'saat henüz onay istemedi');
      link.state = KernelState.idle;
      app.notifyListeners();
      await settle(t, 400);
      expect(page(t), 'isonuc');
      expect(shows('Bağlantı\nkoptu.'), isTrue);
      expect(find.text('Mod kurulmadı. Yeniden bağlanınca tekrar dene.'), findsOneWidget);
      expect(find.text('Saatte A’ya basarsan mod yine kurulur. Basmazsan kurulmaz. Sonucu Modlar’da gör.'), findsNothing);
      expect(tabsShown(), isTrue);
      expect(backOn(t), isTrue);
      await settle(t, 4000);
      expect(page(t), 'isonuc');
      await tap(t, 'Devam et');
      expect(page(t), 'modlar');
      await end(t, tmp);
    });

    testWidgets('eski saat yazılımı: dosya seçici açılmadan "Önce saat yazılımını güncelle."', (t) async {
      picker(romod);
      final (_, _, tmp) = await boot(t, start: 'modlar', dev17: true);
      await toImport(t);
      expect(picks, 0, reason: 'dosya seçici açılmadı');
      expect(page(t), 'ieski');
      expect(shows('Yazılım\neski.'), isTrue);
      expect(find.text('Önce saat yazılımını güncelle.'), findsOneWidget);
      await tap(t, 'Yazılımı güncelle');
      expect(page(t), anyOf('upready', 'upnone'));
      await end(t, tmp);
    });

    testWidgets('kabul edilmez: bozuk dosya tek cümle neden; çok büyük dosya okunmadan reddedilir; Başka dosya seç', (t) async {
      picker(romod);
      final (app, _, tmp) = await boot(
        t,
        start: 'modlar',
        make: (l, p, s) => RejectState(link: l, prefs: p, store: s),
      );
      final r = app as RejectState;
      await toImport(t);
      expect(page(t), 'iret');
      expect(shows('Kabul\nedilmez.'), isTrue);
      expect(find.text('Dosya bozuk ya da değiştirilmiş.'), findsOneWidget);
      expect(find.textContaining('yazar'), findsNothing, reason: 'denetimden geçmeyen dosyada yazar cümlesi yok');
      expect(r.imports, 1);
      picker((name: 'video.mp4', size: 5000000, bytes: null));
      await tap(t, 'Başka dosya seç');
      await t.pump(const Duration(milliseconds: 300));
      expect(picks, 1);
      expect(r.imports, 1, reason: 'büyük dosya okunmaz, denetlenmez');
      expect(find.text('Dosya bozuk ya da saate sığmayacak kadar büyük.'), findsOneWidget);
      picker(null); // vazgeçildi: sayfa değişmez
      await tap(t, 'Başka dosya seç');
      expect(page(t), 'iret');
      await end(t, tmp);
    });

    testWidgets('saat meşgul: "Yeniden dene" aynı menüyle yeniden kurar', (t) async {
      picker(romod);
      final (app, _, tmp) = await boot(
        t,
        start: 'modlar',
        make: (l, p, s) => ScriptState(link: l, prefs: p, store: s)..script.add(const ForeignResult(ForeignStatus.busy, fault: OpenFault.busy)),
      );
      final a = app as ScriptState;
      (app.link as LostLink).demoWait = const Duration(seconds: 1);
      await toImport(t);
      await tap(t, 'Devam et');
      await tap(t, 'Ana menü');
      await settle(t, 800);
      expect(page(t), 'isonuc');
      expect(shows('Saat\nmeşgul.'), isTrue);
      expect(find.text(nb(AppLocalizationsTr().importBusy)), findsOneWidget); // Faz 10: neden ve 1 dakika söylenir
      expect(a.wheres, [Where.main]);
      await tap(t, 'Yeniden dene');
      await settle(t, 3000);
      expect(a.wheres, [Where.main, Where.main], reason: 'aynı menüyle ikinci deneme');
      expect(page(t), 'iayar', reason: 'ayarı olan mod: ilk sayfası');
      expect(find.text('Ana menüye eklendi.'), findsOneWidget);
      expect(app.watch.byId(hb)!.where, Where.main);
      await end(t, tmp);
    });

    testWidgets('güncelleme: denetimden yer sormadan kurulur, "Yeni sürüm kuruldu."', (t) async {
      picker(romod);
      final id = foreignId(kDemoImportUid);
      final (app, _, tmp) = await boot(
        t,
        start: 'modlar',
        make: (l, p, s) => ScriptState(link: l, prefs: p, store: s)
          ..update = true
          ..script.add(ForeignResult(ForeignStatus.installed, id: id)),
        setup: (a) {
          a.watch.foreign[id] = ForeignInfo(slot: 9, uid: kDemoImportUid, time: 1766000000, label: 'Hb');
          a.watch.modes.add(a.watch.foreignMode(id, Where.second));
        },
      );
      final a = app as ScriptState;
      (app.link as LostLink).demoWait = const Duration(seconds: 1);
      await toImport(t);
      expect(page(t), 'idenetim');
      await tap(t, 'Devam et');
      expect(page(t), isNot('iyer'), reason: 'güncellemede yer sorulmaz');
      await settle(t, 600);
      expect(a.wheres, [Where.off], reason: 'mod menüdeki yerinde kalır');
      expect(page(t), 'iyabanci');
      expect(find.text('Yeni sürüm kuruldu.'), findsOneWidget);
      await end(t, tmp);
    });

    testWidgets('kuruldu ama menüye girmedi: modun sayfası ve açıklama', (t) async {
      picker(romod);
      final id = foreignId(kDemoImportUid);
      final (app, _, tmp) = await boot(
        t,
        start: 'modlar',
        make: (l, p, s) => ScriptState(link: l, prefs: p, store: s)..script.add(ForeignResult(ForeignStatus.unplaced, id: id)),
        setup: (a) {
          a.watch.foreign[id] = ForeignInfo(slot: 9, uid: kDemoImportUid, time: 1766000000, label: 'Hb');
          a.watch.modes.add(a.watch.foreignMode(id, Where.off));
        },
      );
      await toImport(t);
      await tap(t, 'Devam et');
      await tap(t, 'İkinci menü');
      await settle(t, 800);
      expect(page(t), 'iyabanci');
      expect(find.text('Mod kuruldu ama menüye girmedi; şimdilik kapalı. Yeri’nden bir menü seç.'), findsOneWidget);
      expect((app as ScriptState).wheres, [Where.second]);
      await end(t, tmp);
    });

    testWidgets('onay beklerken "Telefonu bul": sayaç dönünce sürer, sonuç çalma sayfasından almaz', (t) async {
      picker(romod);
      final id = foreignId(kDemoImportUid);
      final hold = Completer<void>();
      final (app, _, tmp) = await boot(
        t,
        start: 'modlar',
        make: (l, p, s) => ScriptState(link: l, prefs: p, store: s)
          ..hold = hold
          ..script.add(ForeignResult(ForeignStatus.installed, id: id)),
        setup: (a) {
          a.watch.foreign[id] = ForeignInfo(slot: 9, uid: kDemoImportUid, time: 1766000000, label: 'Hb');
          a.watch.modes.add(a.watch.foreignMode(id, Where.second));
        },
      );
      await toImport(t);
      await tap(t, 'Devam et');
      await tap(t, 'İkinci menü');
      await settle(t, 400);
      expect(find.text('30 sn'), findsOneWidget);
      await t.pump(const Duration(seconds: 2));
      expect(find.text('28 sn'), findsOneWidget);
      app.startRing();
      await settle(t, 600);
      expect(page(t), 'fring');
      await t.pump(const Duration(seconds: 3));
      hold.complete(); // sonuç çalma sayfasındayken geldi
      await settle(t, 600);
      expect(page(t), 'fring', reason: 'çalma sayfasından alınmaz');
      await tap(t, 'Sustur');
      await settle(t, 600);
      expect(page(t), 'iyabanci', reason: 'dönünce sonuç gösterilir');
      expect(find.text('İkinci menüye eklendi.'), findsOneWidget);
      await end(t, tmp);
    });

    testWidgets('onay beklerken "Telefonu bul": sonuç gelmezse dönünce sayaç donmaz', (t) async {
      picker(romod);
      final hold = Completer<void>();
      final (app, _, tmp) = await boot(
        t,
        start: 'modlar',
        make: (l, p, s) => ScriptState(link: l, prefs: p, store: s)..hold = hold,
      );
      await toImport(t);
      await tap(t, 'Devam et');
      await tap(t, 'İkinci menü');
      await settle(t, 400);
      await t.pump(const Duration(seconds: 2));
      expect(find.text('28 sn'), findsOneWidget);
      app.startRing();
      await settle(t, 600);
      expect(page(t), 'fring');
      await tap(t, 'Sustur');
      await settle(t, 600);
      expect(page(t), 'iyukle');
      final before = find.textContaining(RegExp(r'^\d+ sn$')).evaluate().length;
      expect(before, 1);
      expect(find.text('28 sn'), findsOneWidget);
      await t.pump(const Duration(seconds: 2));
      expect(find.text('26 sn'), findsOneWidget, reason: 'sayaç sürüyor');
      hold.complete();
      await end(t, tmp);
    });

    testWidgets('dosyadan eklenen mod: Modlar sonunda "*dE" (parçasız), sayfası; kaldırma tek işte (deleteForeign)', (t) async {
      final id = foreignId(kDemoForeignUid);
      final (app, link, tmp) = await boot(
        t,
        start: 'modlar',
        make: (l, p, s) => RejectState(link: l, prefs: p, store: s),
        setup: (a) {
          a.watch.foreign[id] = ForeignInfo(
            slot: 9,
            uid: kDemoForeignUid,
            time: 1766000000,
            label: 'dE',
            tag: Uint8List.fromList(const [0x3C, 0x79, 0x2E, 0x8A, 0x0F, 0x6B, 0, 0]),
          );
          a.watch.modes.add(a.watch.foreignMode(id, Where.second));
        },
      );
      final r = app as RejectState;
      await t.drag(find.byType(Scrollable).first, const Offset(0, -800));
      await t.pump(const Duration(milliseconds: 300));
      expect(find.text('*dE'), findsOneWidget);
      expect(find.bySemanticsLabel('Dosyadan eklenen mod: dE, ikinci menü'), findsOneWidget);
      expect(find.text('* Başka yazarın modu.'), findsOneWidget, reason: 'tek dipnot');
      expect(find.bySemanticsLabel(RegExp('Başka yazarın modu')), findsNothing, reason: 'açıklamayı ekran okuyucu okumaz');
      await tap(t, '*dE');
      expect(page(t), 'iyabanci');
      expect(find.text('Yazar bu mod için açıklama eklememiş.'), findsOneWidget, reason: 'manifestsiz mod: modNoAbout (karar 11)');
      expect(find.text('Uygulamada ayarı yok.'), findsOneWidget);
      expect(find.text('Yazar adı'), findsOneWidget, reason: 'manifestsizde de satır adı "Yazar adı"');
      expect(find.text('--'), findsOneWidget);
      expect(find.text('Geldiği yer'), findsNothing, reason: 'manifestsiz modda taslaktaki gibi yok');
      expect(find.text('3H8C2n 9E0r6G'), findsOneWidget);
      expect(find.bySemanticsLabel('Parmak izi, 3 H 8 C 2 n, 9 E 0 r 6 G'), findsOneWidget);
      expect(seg('İkinci menü').on, isTrue);
      await tap(t, 'Saatten kaldır');
      expect(page(t), 'iyabancisil');
      expect(find.text('Mod saatten silinir. Yeniden kurmak için dosyası gerekir.'), findsOneWidget);
      await tap(t, 'Saatten kaldır');
      await settle(t, 2000);
      expect(page(t), 'modlar');
      expect(r.foreignDeletes, [id]);
      expect(app.watch.byId(id), isNull);
      expect(link.demoForeign.containsKey(9), isFalse);
      expect(find.text('* Başka yazarın modu.'), findsNothing);
      await end(t, tmp);
    });

    testWidgets('menüdeki dosyadan eklenen moda dokununca kendi sayfası; Kapalı seçilince menüden çıkar', (t) async {
      final id = foreignId(kDemoForeignUid);
      final (app, _, tmp) = await boot(
        t,
        start: 'yuzler2',
        setup: (a) {
          a.watch.foreign[id] = ForeignInfo(slot: 9, uid: kDemoForeignUid, time: 1766000000, label: 'dE');
          a.watch.modes.add(a.watch.foreignMode(id, Where.second));
        },
      );
      expect(find.bySemanticsLabel('Dosyadan eklenen mod: dE'), findsOneWidget);
      await tap(t, '*dE');
      expect(page(t), 'iyabanci');
      expect(find.text('Parmak izi'), findsNothing, reason: 'yazar etiketi bilinmiyor');
      await tap(t, 'Kapalı');
      await settle(t, 1400);
      expect(app.watch.byId(id)!.where, Where.off);
      await tap(t, 'Ana menü');
      await settle(t, 2000);
      expect(page(t), 'iyabanci', reason: 'eklenince yine kendi sayfası');
      expect(find.text('Ana menüye eklendi.'), findsOneWidget);
      expect(app.watch.byId(id)!.where, Where.main);
      await tap(t, 'Geri');
      expect(page(t), 'yuzler2');
      await end(t, tmp);
    });
  });
  faz7();
  faz78();
  faz8();
}

/// İçe aktarma ekranı için yönlendirilen gösterim: [script]teki sonuçlar sırayla döner (bitince gösterim kurar), [hold]
/// verilirse saat onay beklerken ([onWaiting]) o tamamlanana kadar bekler ve sonra [script]in ilkini döner.
class ScriptState extends CountState {
  ScriptState({required super.link, required super.prefs, required super.store});
  final List<ForeignResult> script = [];
  final List<Where> wheres = [];
  bool update = false;
  Completer<void>? hold;

  @override
  Future<ImportPreview> importModule(Uint8List file) async {
    final p = await super.importModule(file);
    return ImportPreview(label: p.label, size: p.size, watchFp: p.watchFp, fullFp: p.fullFp, author: p.author, update: update, check: p.check);
  }

  @override
  Future<ForeignResult> installForeign(Where where, {void Function(double)? progress, void Function()? onWaiting, void Function()? onSending}) async {
    wheres.add(where);
    final h = hold;
    if (h != null) {
      progress?.call(1);
      onWaiting?.call();
      await h.future;
      return script.isEmpty ? const ForeignResult(ForeignStatus.cancelled) : script.removeAt(0);
    }
    if (script.isNotEmpty) return script.removeAt(0);
    return super.installForeign(where, progress: progress, onWaiting: onWaiting);
  }
}

/// İçe aktarmada bozuk dosya gösterir (denetim sayısı) ve yabancı mod silmeyi sayar.
class RejectState extends CountState {
  RejectState({required super.link, required super.prefs, required super.store});
  int imports = 0;
  final List<String> foreignDeletes = [];

  @override
  Future<ImportPreview> importModule(Uint8List file) async {
    imports++;
    return ImportPreview(label: 'dE', size: file.length, watchFp: '', fullFp: '', author: AuthorStatus.newAuthor, update: false, check: OpenCheck.sig);
  }

  @override
  Future<bool> deleteForeign(String id) {
    foreignDeletes.add(id);
    return super.deleteForeign(id);
  }
}

// Görev 7.5: yazar adı "BLE91" (ya da benzeri) olan başka yazar dosyası kurulmaz: kurulum başlamaz, saate komut gitmez.
void faz7() {
  group('ayrılmış yazar adı (Faz 7)', () {
    const builtins = [kItemClock, kItemAlarm, kItemCountdown, kItemSleep];

    test('"BLE91" yazarlı dosya: kurulum başlamaz, saate hiçbir komut gitmez, hafızaya ve önbelleğe yazılmaz', () async {
      final (app, link, tmp) = await openApp('0.2.0-dev20');
      link.putOurs(0, 'PL');
      link.settings = kset(builtins, [0x10]);
      await app.readInstalled();
      await app.readSettings();
      final f = vectorOpenFile('reserved_author');
      final m = (await checkOpenModule(f)).module!;
      // önce geçerli bir dosya içe aktarılmıştı: ayrılmış adlı dosya seçilince o da kurulabilir kalmaz
      expect((await app.importModule(await signedOpenFile(uid: 0x51000009))).canInstall, isTrue);
      final sent = link.sent.length, written = link.written.length;
      final p = await app.importModule(f);
      expect(p.check, OpenCheck.ok, reason: 'imza ve özet geçerli; engel yalnız yazar adından');
      expect(p.reservedName, isTrue);
      expect(p.manifest, ManifestIssue.reserved);
      expect(p.canInstall, isFalse);
      expect([p.name, p.authorName, p.github, p.version], everyElement(isNull), reason: 'ayrılmış manifestin hiçbir alanı gösterilmez');
      final r = await app.installForeign(Where.second);
      expect(r.status, ForeignStatus.blocked);
      expect(link.sent.length, sent, reason: 'saate hiçbir komut gitmedi');
      expect(link.written.length, written);
      expect(link.openSlots, isEmpty);
      expect(link.fw.slots.keys, [0]);
      expect(app.authors.status(m.authorKey, m.uid), AuthorStatus.newAuthor, reason: 'hatırlanmadı');
      expect(app.prefs.getString('foreignManifests'), isNull);
      link.dispose();
      tmp.deleteSync(recursive: true);
    });

    testWidgets('ekran: ayrılmış adlı dosya "Kabul edilmez" sayfasında tek cümle; yazar cümlesi ve kurulum yok', (t) async {
      debugPickFiles = ({bool many = true}) async => [(name: 'x.romod', size: 16, bytes: Uint8List(16))];
      addTearDown(() => debugPickFiles = null);
      final (app, _, tmp) = await boot(
        t,
        start: 'modlar',
        make: (l, p, s) => ReservedState(link: l, prefs: p, store: s),
      );
      await t.drag(find.byType(Scrollable).first, const Offset(0, -800));
      await t.pump(const Duration(milliseconds: 300));
      await tap(t, 'Dosyadan mod ekle');
      await t.pump(const Duration(milliseconds: 300));
      expect(page(t), 'iret');
      expect(find.text('Bu dosya BLE91\u00a0adını kullanıyor; kurulmaz.'), findsOneWidget, reason: 'nb(): rakamdan sonraki boşluk bölünmez');
      expect(find.textContaining('yazar'), findsNothing, reason: 'ayrılmış adlı dosyada yazar cümlesi yok');
      expect(find.text('Devam et'), findsNothing);
      expect((app as ReservedState).installs, isEmpty);
      await end(t, tmp);
    });
  });
}

/// İçe aktarmada yazar adı ayrılmış (BLE91) dosya gösterir; kurulum denemesini sayar.
class ReservedState extends CountState {
  ReservedState({required super.link, required super.prefs, required super.store});

  @override
  Future<ImportPreview> importModule(Uint8List file) async => const ImportPreview(
    label: 'TT',
    size: 184,
    watchFp: '',
    fullFp: '',
    author: AuthorStatus.newAuthor,
    update: false,
    check: OpenCheck.ok,
    manifest: ManifestIssue.reserved,
    reservedName: true,
  );

  @override
  Future<ForeignResult> installForeign(Where where, {void Function(double)? progress, void Function()? onWaiting, void Function()? onSending}) async {
    installs.add('foreign');
    return const ForeignResult(ForeignStatus.blocked);
  }
}


// ------------------------------------------------------------------ Görev 7.8: ekranlar
/// Görev 7.8: paket modunu kurma (Yer seçimi = yükle + yerleştir, denetim sayfası yok, saatte parmak izi + kısa A), B uyarısı,
/// denetim sayfasının yeni sırası (önce modun ne yaptığı), her modun kısa özeti (karar 11).
void faz78() {
  const gUid = 0x47415241; // ortak vektörün "good" dosyası: Garaj (tr), Garage (en/de), yazar "Ayse K.", yuva 15
  final gid = foreignId(gUid);
  late OpenModule goodMod;
  late BundledForeign goodEntry;

  setUpAll(() async {
    // gerçek yazı tipi (testin Ahem yazısı her harfi kare çizer, satırlar yanlış taşar)
    final loader = FontLoader('Overpass');
    for (final w in [400, 600, 700, 800, 900]) {
      loader.addFont(rootBundle.load('assets/fonts/Overpass-$w.ttf'));
    }
    await loader.load();
    final f = vectorOpenFile('good');
    goodMod = (await checkOpenModule(f)).module!;
    goodEntry = BundledForeign(
      file: 'garaj.romod',
      uid: gUid,
      authorFp: fullFingerprint(goodMod.authorKey),
      imageSha256: imageDigest(goodMod.image),
      license: 'MIT',
      source: 'https://example.invalid/ayse-k/garaj (işlem 1a2b3c4)',
      version: '1.0.2',
    );
  });

  group('karar 11: her modun kısa özeti', () {
    test('listedeki her bizim mod için özet anahtarı var ve üç dilde dolu (en çok 140 karakter); yabancıda yok', () {
      final ids = [for (final m in WatchSettings().modes) m.id, ...kCatalog];
      expect(ids, containsAll(['saat', 'al', 'st', '00', 'wa', 'PL', '2F', 'Ht', 'HA', '8']));
      for (final l in <AppLocalizations>[AppLocalizationsTr(), AppLocalizationsEn(), AppLocalizationsDe()]) {
        final seen = <String>{};
        for (final id in ids) {
          final t = modSummary(id, l);
          expect(t, isNotNull, reason: '${l.localeName}: $id özetsiz (yeni bizim mod özetsiz eklenemez)');
          expect(t!.trim(), isNotEmpty, reason: '${l.localeName}: $id');
          expect(t.length, lessThanOrEqualTo(200), reason: '${l.localeName}: $id'); // 25 Aralık: 00 özeti onaylı uzun metin (de 193); referans HTML'de taşma yok
          expect(seen.add(t), isTrue, reason: '${l.localeName}: $id özeti başka modunkiyle aynı');
        }
        expect(modSummary(foreignId(0x12345678), l), isNull);
      }
    });

    testWidgets('modun sayfasında başlığın hemen altında özet: saatteki (AL), saatte olmayan (2F), kayıp ekranı (WA)', (t) async {
      final (_, _, tmp) = await boot(t, start: 'modyer', init: (s) => s.curMode = 'al');
      final tr = AppLocalizationsTr();
      expect(find.text(tr.modSummaryAlarm), findsOneWidget);
      final shell = t.state<ShellState>(find.byType(AppShell));
      expect(shell.spec(shell.id).paras.first, tr.modSummaryAlarm, reason: 'ilk paragraf özet');
      shell.curMode = '2F';
      shell.go('modyer');
      await settle(t, 400);
      expect(shell.spec(shell.id).paras, [tr.modSummary2fa, tr.modInstallBody]);
      shell.curMode = 'wa';
      shell.go('modyer');
      await settle(t, 400);
      expect(shell.spec(shell.id).paras.first, tr.modSummaryLost);
      await end(t, tmp);
    });

    testWidgets('PL sayfası (S8): Mac + kilit açık = kilit cümlesi, Mac + kilit kapalı = hiçbir şey yapmaz cümlesi, Mac olmayan = telefon zili', (t) async {
      addTearDown(() => MacLock.debugSupported = null);
      Future<String> body({required bool mac, required bool lock}) async {
        MacLock.debugSupported = mac;
        final (_, _, tmp) = await boot(t, start: 'fbu', setup: (a) => a.macLockFind = lock);
        final shell = t.state<ShellState>(find.byType(AppShell));
        final text = shell.spec(shell.id).paras.first;
        await end(t, tmp);
        return text;
      }

      // saat yüzü adı ters parça olarak yazılır: karşılaştırma cümlenin ayırt edici sözüyle
      expect(await body(mac: true, lock: true), contains('Mac hemen kilitlenir'));
      expect(await body(mac: true, lock: false), contains('Mac bir şey yapmaz'));
      expect(await body(mac: false, lock: false), contains('zil sesiyle'));
      expect(await body(mac: false, lock: true), contains('zil sesiyle'));
    });

    testWidgets("PL 'F' olayı (S8): Mac + Saatten kilitle kapalı = Mac hiçbir şey yapmaz (çalma yok), saate yalnız 'S'; Mac olmayan = çalar", (t) async {
      addTearDown(() => MacLock.debugSupported = null);
      Future<(bool, List<List<int>>)> press({required bool mac}) async {
        MacLock.debugSupported = mac;
        final (app, link, tmp) = await boot(t, start: 'fbu', setup: (a) => a.macLockFind = false);
        final slot = app.slotOf('PL')!;
        link.toModule.clear();
        link.fire('J|${slot.toRadixString(16).padLeft(2, '0')}|46');
        await t.pump(const Duration(milliseconds: 100));
        final r = (app.ringing, [for (final m in link.toModule) if (m.$1 == slot) m.$2]);
        app.stopRing(fromWatch: true);
        await end(t, tmp);
        return r;
      }

      final (macRinging, macSent) = await press(mac: true);
      expect(macRinging, isFalse);
      expect(macSent, [
        [0x53],
      ], reason: "saatteki rInG için yalnız 'S'");
      final (ringing, sent) = await press(mac: false);
      expect(ringing, isTrue);
      expect(sent, isEmpty);
    });

    testWidgets('Ayarlar (24 Aralık): Mac kilidi Bildirimler ile Sürümler arasında, Saati unut boşluktan sonra en altta; hakkında: BLE91, lisanslar', (t) async {
      final (_, _, tmp) = await boot(t, start: 'ayarlar');
      final tr = AppLocalizationsTr();
      final shell = t.state<ShellState>(find.byType(AppShell));
      final rows = shell.spec(shell.id).rows;
      final labels = [for (final r in rows) if (r is NavRow) r.label];
      expect(labels.last, tr.actionForgetWatch);
      expect(rows[rows.length - 2], isA<GapRow>(), reason: 'geri alınamayan satır boşlukla ayrı');
      expect(labels.indexOf(tr.rowNotifications) < labels.indexOf(tr.rowVersions), isTrue);
      expect(labels.indexOf(tr.rowVersions) < labels.indexOf(tr.rowAboutApp), isTrue);
      shell.go('aapp');
      await settle(t, 400);
      final about = shell.spec(shell.id);
      expect(about.head, [tr.aboutAppTitle]);
      expect(about.paras, [tr.aboutAppBody]);
      // 25 Aralık kararı: kart Ollee'nin, çekirdeğin temeli ollee-mip (Ollee'nin değil); ikisine de teşekkür
      expect(about.paras.join(), allOf(contains('Ollee Watch One'), contains('ollee-mip')), reason: 'hakkında: kart ve çekirdeğin temeli anılır');
      expect([for (final r in about.rows.whereType<InfoRow>()) if (r.label == tr.rowGithub) r.value], ['github.com/reporemaker/BLE91'], reason: 'hakkında: kaynak kodunun yeri (31 Aralık 2026)');
      expect([for (final r in about.rows) if (r is NavRow) r.label], [tr.rowLicences, tr.rowLinkLog]);
      await end(t, tmp);
    });
  });

  group('denetim sayfası (Görev 7.8 sırası) ve B uyarısı', () {
    test('B: tanıdık anahtar başka anahtarın adıyla gelince importModule nameChangedTaken, eski adı ve açıklamayı verir', () async {
      final (app, link, tmp) = await openApp('0.2.0-dev20');
      await app.readInstalled();
      final other = await checkOpenModule(await signedOpenFile(uid: 0x51000009, seed: 7));
      await app.authors.remember(goodMod.authorKey, 0x51000001, name: 'Mert Demir');
      await app.authors.remember(other.module!.authorKey, 0x51000009, name: 'Ayse K.');
      final p = await app.importModule(vectorOpenFile('good'));
      expect(p.author, AuthorStatus.nameChangedTaken);
      expect(p.previousName, 'Mert Demir');
      expect(p.authorName, 'Ayse K.');
      expect(p.about, {'en': 'Opens the garage door.', 'tr': 'Garaj kapısını açar.'});
      expect([for (final k in p.keys) k.key], ['A', 'L_LONG']);
      link.dispose();
      tmp.deleteSync(recursive: true);
    });

    testWidgets('sıra: başlık, uyarı satırı, açıklama, Saatte ne yapar, yazar cümlesi (B), parmak izi, satırlar, notlar', (t) async {
      final pv = ImportPreview(
        label: 'GA',
        size: 2458,
        watchFp: '3H8C2n 9E0r6G',
        fullFp: '5f3a 9c21 0b7e 44d8 a1c6 2e90 7f15 b3d4 8e07 c2d9 61fa 0b3e 9d44 27c1 e5a8 3f60',
        author: AuthorStatus.nameChangedTaken,
        update: false,
        check: OpenCheck.ok,
        name: 'Garaj',
        authorName: 'Ayse K.',
        github: 'ayse-k',
        version: '1.0.2',
        manifest: ManifestIssue.ok,
        previousName: 'Mert Demir',
        about: const {'en': 'Opens the garage door.', 'tr': 'Garaj kapısını açar.'},
        keys: const [
          ModKey('A', {'en': 'Open', 'tr': 'Aç'}),
          ModKey('L_LONG', {'en': 'Close'}),
        ],
      );
      final (_, _, tmp) = await boot(t, start: 'idenetim', init: (s) => s.impPreview = pv);
      final shell = t.state<ShellState>(find.byType(AppShell));
      expect(shell.spec(shell.id).head, ['*Garaj']);
      // karar C (24 Aralık 2026): uyarı cümlesinin kendisi başlığın hemen altında, aşağıda tekrar yok
      expect(shell.spec(shell.id).paras, ['Dikkat: bu yazar adını Mert Demir yerine Ayse K. yapmış. Bu adla daha önce başka bir parmak izi kurdun.', 'Garaj kapısını açar.']);
      expect(find.textContaining('Dikkat: bu yazar adını Mert Demir yerine Ayse K. yapmış.'), findsOneWidget);
      double y(Finder f) => t.getTopLeft(f.first).dy;
      final order = [
        find.textContaining('Dikkat: bu yazar adını Mert Demir yerine Ayse K. yapmış.'),
        find.text('Garaj kapısını açar.'),
        find.text('Saatte ne yapar'),
        find.text('Aç'),
        find.text('Close'),
        find.text('3H8C2n 9E0r6G'),
        find.text('Yazar adı'),
        find.text('GitHub adı'),
        find.text('Sürüm'),
        find.text('Boyutu'),
        find.text('Ad yazarın kendi yazdığıdır; doğrulanmaz. Güvenilir olan parmak izidir.'),
        find.text('Tam parmak izini yazarın GitHub sayfasındakiyle karşılaştır.'),
      ];
      for (final f in order) {
        expect(f, findsWidgets, reason: '$f');
      }
      for (var i = 1; i < order.length; i++) {
        expect(y(order[i]), greaterThan(y(order[i - 1])), reason: '${order[i - 1]} -> ${order[i]}');
      }
      // yazarın metni dil işaretli: Almanca yoksa "en" (burada tr ekranda L uzun yalnız İngilizce)
      final close = t.getSemantics(find.text('Close').first);
      expect(close.attributedLabel.attributes.whereType<LocaleStringAttribute>().single.locale, const Locale('en'));
      final about = t.getSemantics(find.text('Garaj kapısını açar.'));
      expect(about.attributedLabel.attributes.whereType<LocaleStringAttribute>().single.locale, const Locale('tr'));
      await end(t, tmp);
    });

    testWidgets('bozuk manifest: modNoAbout ve importManifestIgnored, tuş grubu yok, "Yazar adı --", notlar yok; uyarısız', (t) async {
      const pv = ImportPreview(
        label: 'GA',
        size: 2458,
        watchFp: '3H8C2n 9E0r6G',
        fullFp: '5f3a 9c21 0b7e 44d8 a1c6 2e90 7f15 b3d4 8e07 c2d9 61fa 0b3e 9d44 27c1 e5a8 3f60',
        author: AuthorStatus.newAuthor,
        update: false,
        check: OpenCheck.ok,
        manifest: ManifestIssue.json,
      );
      final (_, _, tmp) = await boot(t, start: 'idenetim', init: (s) => s.impPreview = pv);
      final shell = t.state<ShellState>(find.byType(AppShell));
      final tr = AppLocalizationsTr();
      expect(shell.spec(shell.id).head, ['*GA']);
      expect(shell.spec(shell.id).paras, [tr.modNoAbout, tr.importManifestIgnored]);
      expect(find.text('Saatte ne yapar'), findsNothing);
      expect(find.text('Yazar adı'), findsOneWidget);
      expect(find.text(tr.authorNameNote), findsNothing);
      expect(find.text(tr.authorNew), findsOneWidget);
      await end(t, tmp);
    });
    testWidgets('B uçtan uca (gerçek AppState): dosya seç → denetim (uyarı, açıklama, tuşlar, B cümlesi) → Devam et → İkinci menü → kuruldu', (t) async {
      t.view.physicalSize = const Size(390 * 3, 844 * 3);
      t.view.devicePixelRatio = 3;
      t.view.padding = const FakeViewPadding(top: 54 * 3, bottom: 34 * 3);
      addTearDown(t.view.reset);
      final (app, link, tmp) = await openApp('0.2.0-dev20');
      await t.runAsync(() async {
        await app.readInstalled();
        await app.readSettings(); // menüler saatten (ikinci menü boş)
        final other = await checkOpenModule(await signedOpenFile(uid: 0x51000009, seed: 7));
        await app.authors.remember(goodMod.authorKey, 0x51000001, name: 'Mert Demir');
        await app.authors.remember(other.module!.authorKey, 0x51000009, name: 'Ayse K.');
      });
      final bytes = vectorOpenFile('good');
      debugPickFiles = ({bool many = true}) async => [(name: 'garaj.romod', size: bytes.length, bytes: bytes)];
      addTearDown(() => debugPickFiles = null);
      await t.pumpWidget(Ble91App(app: app, start: 'modlar'));
      await t.pump(const Duration(milliseconds: 300));
      await t.drag(find.byType(Scrollable).first, const Offset(0, -800));
      await t.pump(const Duration(milliseconds: 300));
      await t.runAsync(() async {
        await t.tap(find.text('Dosyadan mod ekle'));
        for (var i = 0; i < 40 && page(t) != 'idenetim'; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 50));
          await t.pump(const Duration(milliseconds: 50));
        }
      });
      await t.pump(const Duration(milliseconds: 300));
      expect(page(t), 'idenetim');
      final shell = t.state<ShellState>(find.byType(AppShell));
      expect(shell.impPreview!.author, AuthorStatus.nameChangedTaken);
      expect(shell.spec(shell.id).head, ['*Garaj']);
      expect(shell.spec(shell.id).paras, ['Dikkat: bu yazar adını Mert Demir yerine Ayse K. yapmış. Bu adla daha önce başka bir parmak izi kurdun.', 'Garaj kapısını açar.']);
      expect(find.text('Saatte ne yapar'), findsOneWidget);
      expect(find.text('Garaj kapısını açar.'), findsOneWidget);
      final b = find.textContaining('Dikkat: bu yazar adını Mert Demir yerine Ayse K. yapmış.');
      expect(b, findsOneWidget);
      expect(find.textContaining('Ayse K..'), findsNothing, reason: 'cümle sonundaki adda çift nokta yok');
      await tap(t, 'Devam et');
      expect(page(t), 'iyer');
      expect(shell.spec(shell.id).paras.first, 'Garaj kapısını açar.', reason: 'yer sayfasında da önce modun açıklaması');
      await t.runAsync(() async {
        await t.tap(find.text('İkinci menü'));
        for (var i = 0; i < 80 && page(t) != 'iayar'; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 50));
          await t.pump(const Duration(milliseconds: 50));
        }
      });
      await t.pump(const Duration(milliseconds: 300));
      expect(page(t), 'iayar', reason: 'ayarı olan mod: kurulunca ilk sayfası');
      expect(app.watch.byId(gid)?.where, Where.second);
      expect(app.authors.previousName(goodMod.authorKey), 'Ayse K.', reason: 'kurulunca yeni ad hatırlanır');
      expect(shows('*Garaj'), isTrue);
      link.dispose();
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 2));
      tmp.deleteSync(recursive: true);
    });

    testWidgets('başlıktaki mod adı yazarın dilinde okunur (ekran tr, ad yalnız en)', (t) async {
      const pv = ImportPreview(
        label: 'GA',
        size: 2458,
        watchFp: '3H8C2n 9E0r6G',
        fullFp: '5f3a 9c21 0b7e 44d8 a1c6 2e90 7f15 b3d4 8e07 c2d9 61fa 0b3e 9d44 27c1 e5a8 3f60',
        author: AuthorStatus.newAuthor,
        update: false,
        check: OpenCheck.ok,
        name: 'Garage',
        names: {'en': 'Garage'},
        authorName: 'Ayse K.',
        manifest: ManifestIssue.ok,
      );
      final (_, _, tmp) = await boot(t, start: 'idenetim', init: (s) => s.impPreview = pv);
      final head = t.getSemantics(find.bySemanticsLabel('Dosyadan eklenen mod: Garage'));
      final a = head.attributedLabel.attributes.whereType<LocaleStringAttribute>().single;
      expect(a.locale, const Locale('en'));
      expect(head.label.substring(a.range.start, a.range.end), 'Garage');
      await end(t, tmp);
    });
  });

  group('paket modu (Görev 7.6 M1): saatte olmayanın sayfası ve kurulumu', () {
    testWidgets('Modlar: "*Garaj" yüklü değil, ekran okuyucu "Uygulamayla gelen mod", tek dipnot; sayfası; Yer = yükle + yerleştir, saatte onay', (t) async {
      final (app, link, tmp) = await boot(
        t,
        start: 'modlar',
        make: (l, p, s) => BundleState(link: l, prefs: p, store: s),
        setup: (a) => a.watch.bundled[gid] = BundledMod(goodEntry, goodMod),
      );
      link.demoForeign.clear();
      await t.runAsync(app.readInstalled);
      await t.pump();
      await t.drag(find.byType(Scrollable).first, const Offset(0, -800));
      await t.pump(const Duration(milliseconds: 300));
      expect(find.text('*Garaj'), findsOneWidget);
      expect(find.bySemanticsLabel('Uygulamayla gelen mod: Garaj, yüklü değil'), findsOneWidget);
      expect(find.text('* Başka yazarın modu.'), findsOneWidget);
      await tap(t, '*Garaj');
      expect(page(t), 'iyabanci');
      expect(shows('Saatte\nyok.'), isTrue);
      expect(find.text('Garaj kapısını açar.'), findsOneWidget);
      expect(find.text('Saatte ne yapar'), findsOneWidget);
      expect(find.text('BLE91\u00a0güncellemesi'), findsOneWidget);
      expect(find.text('Ayse K.'), findsOneWidget);
      expect(find.text('Devam et'), findsNothing, reason: 'denetim sayfası yok');
      final b = app as BundleState;
      await tap(t, 'İkinci menü');
      await settle(t, 300);
      expect(page(t), 'iyukle');
      await settle(t, 600);
      expect(shows('Saatte\nonayla.'), isTrue);
      expect(find.text(watchFingerprint(goodMod.authorHash, watchFingerprintLength(app.watchVersion))), findsOneWidget, reason: 'saatte görülecek parmak izi');
      await settle(t, 1500);
      expect(b.bundles, [(goodEntry, Where.second)]);
      expect(page(t), 'iayar', reason: 'ayarı olan mod: kurulunca ilk sayfası');
      expect(find.text('İkinci menüye eklendi.'), findsOneWidget);
      expect(app.watch.byId(gid)?.where, Where.second);
      await tap(t, 'Mod hakkında');
      expect(find.text('BLE91\u00a0güncellemesi'), findsOneWidget, reason: 'kurulunca da Geldiği yer');
      await end(t, tmp);
    });

    testWidgets('kurulu paket modunda "Yeni sürümü var" satırı: dokununca yerinde yüklenir (Kapalı = yer değişmez)', (t) async {
      final (app, _, tmp) = await boot(
        t,
        start: 'iyabanci',
        make: (l, p, s) => BundleState(link: l, prefs: p, store: s),
        init: (s) {
          final a = s.app;
          a.watch.bundled[gid] = BundledMod(goodEntry, goodMod);
          a.watch.foreign[gid] = ForeignInfo(slot: 15, uid: gUid, time: 1999, label: 'GA', tag: Uint8List.fromList(goodMod.tag), manifest: goodMod.manifest.$1, source: ForeignSource.bundled);
          a.watch.modes.add(a.watch.foreignMode(gid, Where.second));
          s.curMode = gid;
        },
      );
      await t.pump(const Duration(milliseconds: 300));
      expect(find.text('Yeni sürümü var'), findsOneWidget);
      expect(find.text('1.0.2'), findsWidgets);
      await tap(t, 'Yeni sürümü var');
      await settle(t, 2500);
      expect((app as BundleState).bundles, [(goodEntry, Where.off)]);
      await end(t, tmp);
    });
  });

  // Görev 9.5 (dev22): yabancı mod kurulumunda sıra denetim, yer, "Saatte onayla" (veri henüz gitmedi), A, "Saate
  // gönderiliyor", kuruldu. Gerçek AppState ve sahte saat (FakeOpenWatch dev22 kipi); 'Y' 'D' onaydan önce günlükte yok.
  // dev21 saatte bugünkü sıra (önce gönderim, sonra onay); gösterim modunun testleri de bugünkü sırayı sınar.
  group('dev22 sırası (Görev 9.5): denetim, yer, Saatte onayla, A, Saate gönderiliyor, kuruldu', () {
    final tr = AppLocalizationsTr();
    late AppState app;
    late OpenLink link;
    late Directory tmp;
    ShellState shell(WidgetTester t) => t.state<ShellState>(find.byType(AppShell));
    Spec sendPage(WidgetTester t) => shell(t).spec('iyukle');
    bool tabsShown() => find.text('Ayarlar').evaluate().isNotEmpty;
    bool backOn(WidgetTester t) => t.widget<BackKey>(find.byType(BackKey)).onTap != null;
    String fp() => watchFingerprint(goodMod.authorHash, watchFingerprintLength(app.watchVersion));

    /// Gerçek zamanlı bekleme (t.runAsync içinde): koşul tutana ya da deneme bitene dek kare çizer.
    Future<void> until(WidgetTester t, bool Function() ok, {int tries = 80}) async {
      for (var i = 0; i < tries && !ok(); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        await t.pump(const Duration(milliseconds: 50));
      }
      await t.pump(const Duration(milliseconds: 300));
    }

    /// Uygulama Modlar'da açılır; dosyadan eklemede "Dosyadan mod ekle" -> denetim -> Devam et -> yer seçimi, paket modunda
    /// "*Garaj" (saatte yok) sayfası. [press]: saat onay beklerken basılan tuş (null: test kendisi).
    Future<void> boot95(WidgetTester t, String version, {bool bundled = false, String? press = 'A'}) async {
      t.view.physicalSize = const Size(390 * 3, 844 * 3);
      t.view.devicePixelRatio = 3;
      t.view.padding = const FakeViewPadding(top: 54 * 3, bottom: 34 * 3);
      addTearDown(t.view.reset);
      (app, link, tmp) = await openApp(version);
      link.fw.approveFirst = versionAtLeast(version, kApproveFirstMin);
      link.press = press;
      final bytes = vectorOpenFile('good');
      if (bundled) {
        app.bundledForeign = [goodEntry];
        app.bundledLoader = (a) async => a == goodEntry.asset ? Uint8List.fromList(bytes) : null;
        app.watch.bundled[gid] = BundledMod(goodEntry, goodMod);
      } else {
        debugPickFiles = ({bool many = true}) async => [(name: 'garaj.romod', size: bytes.length, bytes: bytes)];
        addTearDown(() => debugPickFiles = null);
      }
      await t.runAsync(() async {
        await app.readInstalled();
        await app.readSettings();
      });
      await t.pumpWidget(Ble91App(app: app, start: 'modlar'));
      await t.pump(const Duration(milliseconds: 300));
      await t.drag(find.byType(Scrollable).first, const Offset(0, -800));
      await t.pump(const Duration(milliseconds: 300));
      if (bundled) {
        await tap(t, '*Garaj');
        expect(page(t), 'iyabanci');
        return;
      }
      await t.runAsync(() async {
        await t.tap(find.text('Dosyadan mod ekle'));
        await until(t, () => page(t) == 'idenetim');
      });
      expect(page(t), 'idenetim');
      await tap(t, 'Devam et');
      expect(page(t), 'iyer');
    }

    Future<void> done95(WidgetTester t) async {
      link.dispose();
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 2));
      tmp.deleteSync(recursive: true);
    }

    testWidgets('dosyadan: yer seçilince ilk sayfa "Saatte onayla" ve veri gitmedi; A: "Saate gönderiliyor", onaylandı cümlesi; kuruldu', (t) async {
      await boot95(t, '0.2.0-dev22');
      expect(app.link.approveFirstOk, isTrue);
      Spec? first, atData;
      var waited = false, sending = 0;
      final gate = Completer<void>();
      link.beforeY = (cmd) {
        first ??= sendPage(t); // yer seçildikten sonra saate giden ilk 'Y' (liste okuması)
        if (cmd[1] == 0x44) atData ??= sendPage(t);
      };
      link.whileWaiting = () async {
        waited = true;
        await gate.future;
      };
      link.holdData = Completer<void>();
      await t.runAsync(() async {
        await t.tap(find.text('İkinci menü'));
        await until(t, () => waited && page(t) == 'iyukle');
        // saat parmak izini gösteriyor, A bekleniyor: onay görünümü; saate veri gitmedi
        expect(shows('Saatte\nonayla.'), isTrue);
        expect(shows('Saate\ngönderiliyor'), isFalse);
        expect(find.text(tr.importWaitBody), findsOneWidget);
        expect(find.text(fp()), findsOneWidget, reason: 'saatte görülecek parmak izi');
        expect(link.yCommands, contains('YT'));
        expect(link.yCommands, isNot(contains('YD')), reason: 'veri A\'dan önce gitmez');
        expect(tabsShown(), isFalse);
        expect(backOn(t), isFalse, reason: 'onay beklerken Geri kapalı');
        gate.complete(); // A
        await until(t, () => link.dataHeld);
        expect(shows('Saate\ngönderiliyor'), isTrue);
        expect(find.text(tr.importSendBodyApproved), findsOneWidget);
        expect(find.text(tr.importSendBody), findsNothing, reason: 'eski saatin cümlesi değil');
        expect(shows('Saatte\nonayla.'), isFalse);
        expect(find.text(fp()), findsNothing);
        expect(tabsShown(), isFalse);
        expect(backOn(t), isFalse);
        sending = link.yCommands.where((c) => c == 'YD').length;
        link.holdData!.complete();
        await until(t, () => page(t) == 'iayar');
      });
      expect(first!.head.join('\n'), tr.importWaitTitle, reason: 'ilk görünen başlık onay başlığı, gönderim başlığı değil');
      expect(first!.paras, [tr.importWaitBody]);
      expect(first!.timer!.text, tr.valueSecondsLeft(kImportWait), reason: 'saat parmak izini gösterene dek sayaç durur');
      expect(first!.progress, isNull);
      expect(atData!.head.join('\n'), tr.importSendTitle);
      expect(atData!.paras, [tr.importSendBodyApproved]);
      expect(atData!.progress, 0);
      expect(atData!.timer, isNull);
      expect(sending, 0, reason: 'ilk veri çerçevesi tutuldu');
      final log = link.yCommands;
      expect(log.indexOf('YT'), lessThan(log.indexOf('YD')));
      expect(log.last, isNot('YD'));
      expect(page(t), 'iayar', reason: 'ayarı olan mod: kurulunca ilk sayfası');
      expect(find.text('İkinci menüye eklendi.'), findsOneWidget);
      expect(app.watch.byId(gid)?.where, Where.second);
      expect(tabsShown(), isTrue);
      await done95(t);
    });

    testWidgets('saatte L: "Kurulmadı." ve importCancelled; saate veri gitmedi', (t) async {
      await boot95(t, '0.2.0-dev22', press: 'L');
      await t.runAsync(() async {
        await t.tap(find.text('Ana menü'));
        await until(t, () => page(t) == 'isonuc');
      });
      expect(page(t), 'isonuc');
      expect(shows('Kurulmadı.'), isTrue);
      expect(find.text(tr.importCancelled), findsOneWidget);
      expect(link.yCommands, contains('YT'));
      expect(link.yCommands, isNot(contains('YD')));
      expect(app.watch.foreign, isEmpty);
      expect(tabsShown(), isTrue);
      await tap(t, 'Devam et');
      expect(page(t), 'modlar');
      await done95(t);
    });

    testWidgets('onay beklerken bağlantı koptu: "Bağlantı koptu." ve "Mod kurulmadı."; A\'ya basarsan cümlesi yok', (t) async {
      await boot95(t, '0.2.0-dev22', press: 'L');
      var waited = false;
      final gate = Completer<void>();
      link.whileWaiting = () async {
        waited = true;
        await gate.future;
      };
      await t.runAsync(() async {
        await t.tap(find.text('İkinci menü'));
        await until(t, () => waited && page(t) == 'iyukle');
        expect(shows('Saatte\nonayla.'), isTrue);
        link.state = KernelState.idle;
        app.notifyListeners();
        await until(t, () => page(t) == 'isonuc');
        gate.complete(); // saat arkada L ile vazgeçer; sonucu bu sayfayı değiştirmez
        await until(t, () => false, tries: 10);
      });
      expect(page(t), 'isonuc');
      expect(shows('Bağlantı\nkoptu.'), isTrue);
      expect(find.text(tr.importLostEarlyBody), findsOneWidget);
      expect(find.text(tr.importLostBody), findsNothing);
      expect(find.text(tr.importLostSentBody), findsNothing);
      expect(link.yCommands, isNot(contains('YD')));
      expect(tabsShown(), isTrue);
      expect(backOn(t), isTrue);
      await done95(t);
    });

    testWidgets('onaydan sonra, veri bitmeden bağlantı koptu: "Mod kurulmadı."', (t) async {
      await boot95(t, '0.2.0-dev22');
      link.holdData = Completer<void>();
      await t.runAsync(() async {
        await t.tap(find.text('İkinci menü'));
        await until(t, () => link.dataHeld && page(t) == 'iyukle');
        expect(shows('Saate\ngönderiliyor'), isTrue);
        link.state = KernelState.idle;
        app.notifyListeners();
        await until(t, () => page(t) == 'isonuc');
        link.holdData!.complete();
        await until(t, () => false, tries: 10);
      });
      expect(page(t), 'isonuc');
      expect(shows('Bağlantı\nkoptu.'), isTrue);
      expect(find.text(tr.importLostEarlyBody), findsOneWidget);
      expect(find.text(tr.importLostSentBody), findsNothing);
      expect(find.text(tr.importLostBody), findsNothing);
      await done95(t);
    });

    testWidgets("veri bitti, 'Y' 'F' cevapsız: importLostSentBody; iptal ve A'ya basarsan cümleleri yok", (t) async {
      await boot95(t, '0.2.0-dev22');
      link.fw.silent.add(0x46);
      await t.runAsync(() async {
        await t.tap(find.text('İkinci menü'));
        await until(t, () => page(t) == 'isonuc');
      });
      expect(page(t), 'isonuc');
      expect(link.yCommands, contains('YD'));
      expect(shows('Bağlantı\nkoptu.'), isTrue);
      expect(find.text(tr.importLostSentBody), findsOneWidget);
      expect(find.text(tr.importCancelled), findsNothing);
      expect(find.text(tr.importLostBody), findsNothing);
      expect(find.text(tr.importLostEarlyBody), findsNothing);
      await done95(t);
    });

    testWidgets('onaydan sonra "cancelled" dönerse (işaret kalkmadı) iptal denmez: "Bağlantı koptu." ve importLostSentBody', (t) async {
      await boot95(t, '0.2.0-dev22');
      link.endAfterSending = OpenInstall.cancelled;
      await t.runAsync(() async {
        await t.tap(find.text('İkinci menü'));
        await until(t, () => page(t) == 'isonuc');
      });
      expect(shows('Bağlantı\nkoptu.'), isTrue);
      expect(shows('Kurulmadı.'), isFalse);
      expect(find.text(tr.importLostSentBody), findsOneWidget);
      expect(find.text(tr.importCancelled), findsNothing);
      await done95(t);
    });

    testWidgets('paket modu: Yer seçilince aynı sıra (önce saatte onay, sonra gönderim), kuruldu', (t) async {
      await boot95(t, '0.2.0-dev22', bundled: true);
      Spec? first, atData;
      bool? ydAtWait;
      link.beforeY = (cmd) {
        first ??= sendPage(t);
        if (cmd[1] == 0x44) atData ??= sendPage(t);
      };
      link.whileWaiting = () async => ydAtWait = link.yCommands.contains('YD');
      await t.runAsync(() async {
        await t.tap(find.text('İkinci menü'));
        await until(t, () => page(t) == 'iayar');
      });
      expect(first!.head.join('\n'), tr.importWaitTitle);
      expect(ydAtWait, isFalse, reason: 'veri A\'dan önce gitmez');
      expect(atData!.head.join('\n'), tr.importSendTitle);
      expect(atData!.paras, [tr.importSendBodyApproved]);
      expect(page(t), 'iayar');
      expect(app.watch.byId(gid)?.where, Where.second);
      expect(app.watch.foreign[gid]?.source, ForeignSource.bundled);
      await done95(t);
    });

    testWidgets('dev21 saat: bugünkü sıra (önce "Saate gönderiliyor" ve henüz kurulmadı, sonra onay); A kurar', (t) async {
      await boot95(t, '0.2.0-dev21');
      expect(app.link.approveFirstOk, isFalse);
      Spec? first, atData, atWait;
      bool? ydAtWait;
      link.beforeY = (cmd) {
        first ??= sendPage(t);
        if (cmd[1] == 0x44) atData ??= sendPage(t);
      };
      link.whileWaiting = () async {
        atWait = sendPage(t);
        ydAtWait = link.yCommands.contains('YD');
      };
      await t.runAsync(() async {
        await t.tap(find.text('İkinci menü'));
        await until(t, () => page(t) == 'iayar');
      });
      expect(first!.head.join('\n'), tr.importSendTitle);
      expect(first!.paras, [tr.importSendBody]);
      expect(atData!.paras, [tr.importSendBody]);
      expect(ydAtWait, isTrue, reason: 'eski sırada veri önce gider');
      expect(atWait!.head.join('\n'), tr.importWaitTitle);
      expect(page(t), 'iayar');
      expect(app.watch.byId(gid)?.where, Where.second);
      await done95(t);
    });
  });
}

/// Paket modu kurulumunu taklit eder: ilerleme, saatte onay, sonra saatte yuva 15'te "GA" ve menüye yerleşim.
class BundleState extends CountState {
  BundleState({required super.link, required super.prefs, required super.store});
  final List<(BundledForeign, Where)> bundles = [];

  @override
  Future<ForeignResult> installBundled(BundledForeign b, Where where, {void Function(double)? progress, void Function()? onWaiting, void Function()? onSending}) async {
    bundles.add((b, where));
    final l = link as DemoLink;
    for (var i = 1; i <= 4; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      progress?.call(i / 4);
    }
    onWaiting?.call();
    await Future<void>.delayed(const Duration(milliseconds: 600));
    final id = foreignId(b.uid);
    final mf = watch.bundled[id]!.manifest;
    l.demoForeign[15] = (uid: b.uid, label: 'GA');
    // saat kurulumu doğruladı: manifest "BLE91 güncellemesi" kaynağıyla önbelleğe (gösterimin yazar etiketi ve zamanıyla)
    await manifests.put(b.uid, Uint8List.fromList(const [0x5b, 0xaf, 0xc8, 0xe6, 0x12, 0x34, 0x56, 0x78]), 1766000000, mf.json, ForeignSource.bundled, label: 'GA', slot: 15, flags: 0);
    await readInstalled();
    final m = watch.byId(id);
    if (m == null) return ForeignResult(ForeignStatus.unplaced, id: id);
    if (where != Where.off && m.where == Where.off && !await changeWatch(() => watch.place(m, where))) return ForeignResult(ForeignStatus.unplaced, id: id);
    return ForeignResult(ForeignStatus.installed, id: id);
  }
}

// Görev 8.4/8.5 (Faz 8, dev21, Görev 8.10 madde 7): dosyayı hiç görmemiş cihaz yabancı yuvanın manifestini saatten okur
// ('Y' 'M'), Faz 7'nin doğrulayıcısından ve kimlik denetiminden (uid, başlıktaki etiket ve bayrak) geçirip önbelleğe yazar.
// Manifestteki "slot" (tercih yuvası) kurulu yuvayla karşılaştırılmaz.
void faz8() {
  group("manifest saatten ('Y' 'M', dev21)", () {
    const slot = 9;
    Future<(AppState, OpenLink, Directory, OpenModule)> watchWithGaraj({String version = '0.2.0-dev21', String name = 'GA', String? json}) async {
      final (app, link, tmp) = await openApp(version);
      final m = (await checkOpenModule(vectorOpenFile('good'))).module!;
      link.putForeign(slot, m.uid, time: m.time, tag: m.tag, name: name);
      link.fw.manifests[slot] = Uint8List.fromList(utf8.encode(json ?? m.manifest.$1!.json));
      return (app, link, tmp, m);
    }

    int ym(OpenLink l) => l.yCommands.where((c) => c == 'YM').length;

    Future<void> done(OpenLink link, Directory tmp) async {
      link.dispose();
      tmp.deleteSync(recursive: true);
    }

    test('manifest bilinmiyor: bir kez okunur, doğrulanır, önbelleğe yazılır ("*Garaj", şema); sonra hiç sorulmaz', () async {
      final (app, link, tmp, m) = await watchWithGaraj();
      final mf = m.manifest.$1!;
      expect(mf.slot, 15, reason: 'tercih yuvası 15, kurulu yuva 9: karşılaştırılmaz');
      expect(await app.readInstalled(), isTrue);
      final f = app.watch.foreign[foreignId(m.uid)]!;
      expect(f.manifest, isNotNull);
      expect(f.manifest!.json, mf.json);
      expect(f.manifest!.nameFor('tr'), 'Garaj');
      expect(f.manifest!.settings!.length, 3);
      final n = utf8.encode(mf.json).length;
      expect(ym(link), (n + 47) ~/ 48, reason: 'parça parça, bir kez');
      expect(app.manifests.lookup(m.uid, Uint8List.fromList(m.tag), m.time)?.json, mf.json, reason: 'cihazın önbelleğinde');
      await app.readInstalled();
      expect(ym(link), (n + 47) ~/ 48, reason: 'önbellekte: yeniden okunmaz');
      // aynı cihazda uygulama yeniden açıldı: önbellekten
      final again = AppState(link: link, prefs: app.prefs, store: FirmwareStore(tmp))..watchVersion = '0.2.0-dev21';
      await again.readInstalled();
      expect(again.watch.foreign[foreignId(m.uid)]!.manifest?.json, mf.json);
      expect(ym(link), (n + 47) ~/ 48);
      again.dispose();
      await done(link, tmp);
    });

    test('kimliği tutmayan JSON kullanılmaz ve bu oturumda yeniden sorulmaz: başka uid, başlıktaki etiket, bayrak', () async {
      final good = (await checkOpenModule(vectorOpenFile('good'))).module!.manifest.$1!.json;
      String edit(String k, Object v) => jsonEncode((jsonDecode(good) as Map<String, dynamic>)..[k] = v);
      for (final (why, json, name) in [
        ('uid', edit('uid', 1195463234), 'GA'),
        ('etiket', good, 'GB'),
        ('bayrak', edit('flags', 1), 'GA'),
      ]) {
        expect(json != good || name != 'GA', isTrue, reason: '$why: vektör değişmeli');
        final (app, link, tmp, m) = await watchWithGaraj(json: json, name: name);
        await app.readInstalled();
        expect(app.watch.foreign[foreignId(m.uid)]!.manifest, isNull, reason: why);
        expect(app.manifests.lookup(m.uid, Uint8List.fromList(m.tag), m.time), isNull, reason: why);
        final once = ym(link);
        expect(once, greaterThan(0));
        await app.readInstalled();
        expect(ym(link), once, reason: '$why: yeniden sorulmaz');
        await done(link, tmp);
      }
    });

    test('geçersiz manifest (bozuk JSON, ayrılmış yazar) ve bloksuz görüntü kullanılmaz', () async {
      final good = (await checkOpenModule(vectorOpenFile('good'))).module!.manifest.$1!.json;
      final reserved = jsonEncode((jsonDecode(good) as Map<String, dynamic>)..['author'] = 'BLE91');
      for (final json in [good.substring(0, good.length - 1), reserved]) {
        final (app, link, tmp, m) = await watchWithGaraj(json: json);
        await app.readInstalled();
        expect(app.watch.foreign[foreignId(m.uid)]!.manifest, isNull);
        await done(link, tmp);
      }
      final (app, link, tmp, m) = await watchWithGaraj();
      link.fw.manifests.remove(slot);
      await app.readInstalled();
      expect(app.watch.foreign[foreignId(m.uid)]!.manifest, isNull);
      expect(ym(link), 1, reason: '"YM|9|-": tek cevap');
      await done(link, tmp);
    });

    test('okuma yarıda koparsa "denendi" sayılmaz: aynı oturumda yeniden sorulur; bloksuz cevap ("YM|yuva|-") sayılır', () async {
      final (app, link, tmp, m) = await watchWithGaraj();
      final mf = m.manifest.$1!;
      final n = (utf8.encode(mf.json).length + 47) ~/ 48;
      // ilk parça gelir, ikincisinde saat susar
      var k = 0;
      link.beforeY = (c) {
        if (c.length >= 2 && c[1] == 0x4D && ++k == 2) link.fw.silent.add(0x4D);
      };
      await app.readInstalled();
      expect(app.watch.foreign[foreignId(m.uid)]!.manifest, isNull);
      expect(ym(link), 2);
      link.beforeY = null;
      link.fw.silent.remove(0x4D);
      await app.readInstalled();
      expect(app.watch.foreign[foreignId(m.uid)]!.manifest?.json, mf.json, reason: 'aynı oturumda yeniden okundu');
      expect(ym(link), 2 + n);
      await done(link, tmp);
      // bloksuz görüntü kesin sonuçtur: bu oturumda bir daha sorulmaz
      final (app2, link2, tmp2, m2) = await watchWithGaraj();
      link2.fw.manifests.remove(slot);
      await app2.readInstalled();
      await app2.readInstalled();
      expect(app2.watch.foreign[foreignId(m2.uid)]!.manifest, isNull);
      expect(ym(link2), 1);
      await done(link2, tmp2);
    });

    test("dev20: 'Y' 'M' gönderilmez, ad etikette kalır", () async {
      final (app, link, tmp, m) = await watchWithGaraj(version: '0.2.0-dev20');
      await app.readInstalled();
      expect(app.watch.foreign[foreignId(m.uid)]!.manifest, isNull);
      expect(ym(link), 0);
      await done(link, tmp);
    });
  });
}
