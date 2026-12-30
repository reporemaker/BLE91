/// Gösterim modu: çekirdeği taklit eder, saat olmadan bütün ekranlar görülebilir.
/// Çalıştırma: flutter run --dart-define=DEMO=true. Ekran görüntüsü testleri de bunu kullanır.
/// Saate hiçbir şey göndermez; Bluetooth'a dokunmaz.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show protected, visibleForTesting;
import 'package:universal_ble/universal_ble.dart';

import '../kernel/ble_fault.dart';
import '../kernel/firmware_store.dart';
import '../kernel/kernel_link.dart';
import '../kernel/module_import.dart';
import '../kernel/module_manifest.dart' show ManifestIssue, ModManifest;
import '../kernel/protocol.dart';
import '../kernel/updater.dart';
import 'app_state.dart';
import 'app_update.dart';
import 'author_book.dart';
import 'glyphs.dart';
import 'model.dart';

const bool kDemo = bool.fromEnvironment('DEMO');

class DemoLink extends KernelLink {
  DemoLink({this.ready = true, this.watches = 1}) {
    if (ready) {
      state = KernelState.ready;
      status = sample;
    }
    autoReconnect = false;
  }

  final bool ready;
  int watches;

  /// Gösterilen pil (pil az ekranı için değiştirilir).
  int batteryPct = 100;
  int? batteryDays = 124;

  /// İlk açılışta eşleşme sonucu (taslak düğmeleri için).
  KernelError? pairResult;

  static final sample = WatchStatus(
    version: '0.1.0',
    batteryMv: 2980,
    batteryPct: 100,
    secondMenu: false,
    face: 0,
    lost: false,
    crashes: 0,
    clockSource: 'E',
    buildTime: 1765000000,
  );

  @override
  Future<bool> connect({Duration scan = const Duration(seconds: 15), Duration pairingWait = const Duration(seconds: 90), bool direct = true}) async {
    state = KernelState.scanning;
    notifyListeners();
    await Future<void>.delayed(const Duration(seconds: 2));
    return _up();
  }

  @override
  Future<bool> connectTo(String id, {Duration pairingWait = const Duration(seconds: 60)}) async {
    state = KernelState.securing;
    notifyListeners();
    await Future<void>.delayed(const Duration(seconds: 3));
    if (pairResult != null) {
      error = pairResult;
      state = KernelState.idle;
      notifyListeners();
      return false;
    }
    return _up();
  }

  bool _up() {
    status = sample;
    state = KernelState.ready;
    deviceId = 'demo';
    notifyListeners();
    return true;
  }

  // Gösterim eşleşmesi: KernelLink'in eşleşme arayüzünü taklit eder; kod sorma adımı gezilebilir.
  // Kod kontrolü sahte: 6 haneli her kod tutar. [demoPairFail] verilirse deneme o sebeple biter (taslaklar için).
  PairFail? demoPairFail;

  /// Gösterimde saatte pencere önce kapalı (waitingWindow görünsün).
  bool demoWindowClosed = true;

  /// Taslaklar: eşleşme ekranının bir adımını ya da bitiş sebebini doğrudan gösterir.
  void demoShow(PairPhase p, {PairFail? fail}) => setPairPhase(p, fail: fail);

  /// Taslaklar: işletim sisteminin bağlantı hatası (hata dili).
  BleFault? demoFault;

  @override
  BleFault? get connectFault => demoFault;
  static const demoWid = '0123456789abcdef';
  int _demoRun = 0;

  void _demoFail(PairFail f) {
    setPairPhase(PairPhase.failed, fail: f);
    state = KernelState.idle;
    deviceId = null;
    notifyListeners();
  }

  @override
  Future<bool> startPairing(String id) async {
    final run = ++_demoRun;
    pairWid = null;
    state = KernelState.securing;
    setPairPhase(PairPhase.connecting);
    await Future<void>.delayed(const Duration(milliseconds: 1200));
    if (run != _demoRun) return false;
    if (demoPairFail == PairFail.connection || demoPairFail == PairFail.oldKernel) {
      _demoFail(demoPairFail!);
      return false;
    }
    pairWid = demoWid;
    if (demoWindowClosed) {
      setPairPhase(PairPhase.waitingWindow);
      await Future<void>.delayed(const Duration(milliseconds: 2500));
      if (run != _demoRun) return false;
      if (demoPairFail == PairFail.windowTimeout) {
        _demoFail(PairFail.windowTimeout);
        return false;
      }
    }
    setPairPhase(PairPhase.enterCode);
    return true;
  }

  @override
  Future<bool> submitCode(String typed) async {
    if (pairPhase != PairPhase.enterCode) return false;
    final run = _demoRun;
    if (!RegExp(r'^[0-9]{6}$').hasMatch(typed.trim()) || demoPairFail == PairFail.wrongCode) {
      _demoFail(PairFail.wrongCode);
      return false;
    }
    setPairPhase(PairPhase.pressA);
    await Future<void>.delayed(const Duration(milliseconds: 2000));
    if (run != _demoRun) return false;
    final f = demoPairFail;
    if (f == PairFail.pairedNoSession) {
      // eşleşti, kayıt yazıldı, ilk oturum kurulamadı
      pairedWid = demoWid;
      onPaired?.call(demoWid);
    }
    if (f != null) {
      _demoFail(f);
      return false;
    }
    pairedWid = demoWid;
    onPaired?.call(demoWid);
    setPairPhase(PairPhase.done);
    return _up();
  }

  @override
  void cancelPairing() {
    _demoRun++;
    setPairPhase(PairPhase.idle);
    state = KernelState.idle;
    deviceId = null;
    notifyListeners();
  }

  @override
  Future<bool> forgetOnWatch() async {
    await Future<void>.delayed(const Duration(milliseconds: 600));
    return isReady;
  }

  @override
  Future<List<FoundWatch>> scanWatches({Duration window = const Duration(seconds: 20), Duration settle = const Duration(milliseconds: 1500)}) async {
    await Future<void>.delayed(const Duration(milliseconds: 2600));
    return [for (var i = 0; i < watches; i++) FoundWatch('demo-$i', -50 - i * 20)];
  }

  @override
  Future<void> disconnect({bool keepRetry = false, String by = 'uygulama'}) async {
    state = KernelState.idle;
    deviceId = null;
    notifyListeners();
  }

  @override
  Future<bool> syncTime() async {
    await Future<void>.delayed(const Duration(milliseconds: 900));
    return isReady;
  }

  @override
  Future<bool> setTime(DateTime t) async {
    await Future<void>.delayed(const Duration(milliseconds: 600));
    return isReady;
  }

  List<WatchAlarm?> alarms = [const WatchAlarm(h: 7, m: 30), const WatchAlarm(h: 6, m: 45, days: WatchAlarm.weekdays, tune: 3), null, null, null, null];

  @override
  Future<List<WatchAlarm?>?> readAlarms() async => isReady ? [...alarms] : null;

  @override
  Future<bool> writeAlarms(List<WatchAlarm?> v) async {
    await Future<void>.delayed(const Duration(milliseconds: 600));
    alarms = [...v];
    return isReady;
  }

  @override
  Future<bool> playTune(int tune) async => isReady;

  WatchRun runNow = WatchRun(cdMs: 300000, at: DateTime.now());

  @override
  Future<WatchRun?> run([Uint8List? cmd]) async {
    if (!isReady) return null;
    final now = DateTime.now(), r = runNow;
    var (swOn, sw) = (r.swOn, r.sw(now).inMilliseconds);
    var (cd, left) = (r.cd, r.left(now).inMilliseconds);
    if (cd == 1 && left == 0) cd = 0;
    if (cmd != null && cmd.length == 3) {
      if (cmd[1] == 0x53) (swOn, sw) = cmd[2] == 0 ? (false, 0) : (cmd[2] == 1, sw);
      if (cmd[1] == 0x47) (cd, left) = cmd[2] == 0 ? (0, 300000) : (cmd[2], left);
    }
    return runNow = WatchRun(swOn: swOn, swMs: sw, cd: cd, cdMs: left, at: now);
  }

  @override
  Future<WatchStatus?> readStatus() async => isReady ? status : null;

  // Gösterim: modüller saatte hazır sayılır, modüle giden veri kabul edilir.
  @override
  Future<bool> sendToModule(int id, List<int> data) async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    if (!isReady) return false;
    if (id == AppState.kTotp && data.isNotEmpty) totpCommand(data);
    return true;
  }

  /// Gösterim: 2F modülündeki hesapların adları (saatte görünen 6 karakter). null: henüz bilinmiyor; ilk komutta
  /// [totpSeed]'den (telefondaki liste) alınır. Anahtarlar tutulmaz.
  List<String>? totpNames;
  List<String> Function()? totpSeed;

  /// watch/modules/totp/totp.c gibi: komutu uygular, sonra her komutta (geçersiz olsa da) önce 'L', sonra 'N'.
  @protected
  void totpCommand(List<int> d) {
    final names = totpNames ??= [for (final s in totpSeed?.call() ?? const <String>[]) _six(s.codeUnits)];
    final n = names.length;
    switch (d[0]) {
      case 0x53 when d.length >= 18 && d.length <= 40 && d[1] < 6 && d[1] <= n: // 'S' sıra ad[6] anahtar
        _put(names, d[1], _six(d.sublist(2, 8)));
      case 0x41 when d.length >= 14 && d.length <= 36 && d[1] < 6 && d[1] <= n: // 'A' sıra k0 k1 anahtar (eski)
        _put(names, d[1], _six(d.sublist(2, 4)));
      case 0x52 when d.length == 8 && d[1] < n: // 'R' sıra ad[6]
        names[d[1]] = _six(d.sublist(2, 8));
      case 0x44 when d.length == 2 && d[1] < n: // 'D' sıra
        names.removeAt(d[1]);
    }
    String hex(List<int> b) => b.map((v) => v.toRadixString(16).padLeft(2, '0')).join();
    emitEvent('J|01|${hex([0x4C, names.length, for (final s in names) ...s.codeUnits.take(2)])}');
    emitEvent('J|01|${hex([0x4E, names.length, for (final s in names) ...s.codeUnits])}');
  }

  static void _put(List<String> names, int at, String s) {
    if (at == names.length) {
      names.add(s);
    } else {
      names[at] = s;
    }
  }

  /// Modülün temizlemesi: izinli olmayan bayt boşluk olur, ad 6 karaktere tamamlanır.
  static String _six(List<int> b) => String.fromCharCodes([
    for (var i = 0; i < 6; i++)
      if (i < b.length && kTotpNameChar.hasMatch(String.fromCharCode(b[i]))) b[i] else 0x20,
  ]);

  @override
  Future<bool> deleteModule(int id) async {
    if (!isReady) return false;
    demoForeign.remove(id);
    return true;
  }

  // Gösterim: saatteki modüller. Bizim modlar telefondaki listeden ([demoOurs], tercih yuvalarında, güncel), yuva 9'da bir
  // yabancı mod ("dE"). Yazar görüntüsü ya da anahtarı yok: yalnız gösterim değerleri.
  /// Açık kurulumda saatin onay beklemesi (testler kısaltır).
  Duration demoWait = const Duration(seconds: 3);

  /// Telefonda saatte görünen bizim modlar (DemoState bağlar).
  List<String> Function()? demoOurs;

  /// Gösterimdeki yabancı modlar: yuva -> uid, ad.
  final Map<int, ({int uid, String label})> demoForeign = {9: (uid: kDemoForeignUid, label: 'dE')};

  @override
  Future<Map<int, WatchModule>?> readModules() async {
    if (!isReady) return null;
    final out = <int, WatchModule>{};
    for (final id in demoOurs?.call() ?? const <String>[]) {
      final s = kModulePref[id];
      if (s != null) out[s] = WatchModule(s, ModuleState.running, 0x7FFFFFFF, uid: kModuleUid[id], ours: true);
    }
    for (final e in demoForeign.entries) {
      out[e.key] = WatchModule(e.key, ModuleState.running, kDemoTime, uid: e.value.uid, ours: false);
    }
    return out;
  }

  @override
  bool get moduleInfoOk => true;

  @override
  Future<ModuleInfo?> readModuleInfo(int slot) async {
    final f = demoForeign[slot];
    if (!isReady || f == null) return null;
    return ModuleInfo(slot, f.label, kDemoTag, 1536, 0, false, nameBytes: [...f.label.codeUnits.take(4), ...List.filled(4 - f.label.length.clamp(0, 4), 0)]);
  }

  // Gösterim: yabancı modun ayarları (çekirdek 0.2.0-dev21 gibi). Değerler yalnız bu bellekte; manifest saatten okunmaz.
  /// Gösterimin saatindeki 6. anahtarlar: yuva -> değer.
  final Map<int, Uint8List> demoSettings = {};

  @override
  bool get modSettingsOk => true;

  @override
  Future<Uint8List?> readModSettings(int slot) async {
    if (!isReady || !demoForeign.containsKey(slot)) return null;
    return Uint8List.fromList(demoSettings[slot] ?? const []);
  }

  @override
  Future<SettingsWrite> writeModSettings(int slot, Uint8List v) async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    if (!isReady) return SettingsWrite.lost;
    if (!demoForeign.containsKey(slot) || v.length > 60) return SettingsWrite.refused;
    final had = demoSettings[slot] ?? Uint8List(0);
    if (had.length == v.length && Iterable<int>.generate(v.length).every((i) => had[i] == v[i])) return SettingsWrite.same;
    demoSettings[slot] = Uint8List.fromList(v);
    return SettingsWrite.ok;
  }

  @override
  Future<Uint8List?> readModManifest(int slot) async => isReady && demoForeign.containsKey(slot) ? Uint8List(0) : null;

  @override
  Future<(OpenInstall, String?)> installOpenModule(
    OpenModule m, {
    required int slot,
    void Function(int done, int total)? progress,
    void Function()? onWaiting,
    void Function()? onSending,
  }) async {
    if (!isReady) return (OpenInstall.lost, null);
    progress?.call(m.image.length, m.image.length);
    onWaiting?.call();
    await Future<void>.delayed(demoWait);
    if (!isReady) return (OpenInstall.lost, null);
    demoForeign[slot] = (uid: m.uid, label: m.label);
    return (OpenInstall.installed, null);
  }

  @override
  Future<BatteryLedger?> readBattery() async =>
      isReady ? BatteryLedger(days: batteryDays, pct: batteryPct, usedMah: 1.2, seedMah: 0, capacityMah: 90, age: const Duration(days: 3), rateUa: 25) : null;

  @override
  Future<AccelStatus?> readAccel() async => isReady ? AccelStatus(ok: true, taps: 0, lastSequence: 0, radioOn: true) : null;

  @override
  Future<StoreStatus?> readStore() async => isReady ? StoreStatus(ok: true, usedBytes: 212, compactions: 0, errors: 0) : null;

  @override
  Future<bool> setLostNumber(String number) async {
    await Future<void>.delayed(const Duration(milliseconds: 900));
    return isReady && lostNumberOk(number);
  }

  // Gösterim: kayıp ekranı anahtarı (çekirdek 0.2.0-dev18 gibi).
  @override
  Future<bool> setLostSwitch(bool on) async {
    await Future<void>.delayed(const Duration(milliseconds: 600));
    return isReady;
  }

  @override
  Future<LostSwitch?> readLostSwitch() async => null; // gösterim: telefondaki değer geçerli

  // Gösterim: saatin ışığı (çekirdek 0.2.0-dev22 gibi). Telefondaki değer geçerli (ilk açılışta 2 sn beyaz); yazma onaylanır.
  @override
  Future<({int dur, int color})?> readLight() async => null;

  @override
  Future<bool> writeLight(int dur, int color) async {
    await Future<void>.delayed(const Duration(milliseconds: 600));
    return isReady && dur >= 0 && dur < kLightSeconds.length && color >= 0 && color < kLightColors;
  }

  // Gösterim: sahip kartı (çekirdek 0.2.0-dev19 gibi). Telefondaki kopya geçerli; yazma onaylanır.
  @override
  Future<OwnerCard?> readOwner() async => null;

  @override
  Future<OwnerWrite> writeOwnerField(OwnerField field, String value) async {
    await Future<void>.delayed(const Duration(milliseconds: 600));
    if (!isReady) return OwnerWrite.failed;
    return ownerValueOk(field, value) ? OwnerWrite.ok : OwnerWrite.invalid;
  }

  /// Gösterim: bulunan saatin kartı okunmaz (eşleşme her zamanki gibi).
  @override
  Future<OwnerCard?> peekOwner(String id) async => null;
}

/// Gösterimdeki yabancı modların kimlikleri: saatte duran ("dE") ve içe aktarılan ("Hb").
const kDemoForeignUid = 0x44454E31;
const kDemoImportUid = 0x44454E32;

/// Gösterimin saatinin söylediği yazar etiketi ve bilet zamanı (bütün yabancı modlar için aynı).
final Uint8List kDemoTag = Uint8List.fromList(const [0x5b, 0xaf, 0xc8, 0xe6, 0x12, 0x34, 0x56, 0x78]);
const kDemoTime = 1766000000;

/// Gösterimde içe aktarılan "Hb" modunun manifesti (yazarın yazdığı metin: ARB'ye girmez, çevrilmez; yazar üç dilde
/// yazmış sayılır). Yuva kimliğin parçası, kurulumda belli olur; denetim sayfası için ilk boş yuvayla okunur.
String demoImportJson(int slot) => jsonEncode({
  'manifest': 1,
  'uid': kDemoImportUid,
  'label': 'Hb',
  'slot': slot,
  'flags': 0,
  'name': {'en': 'Hobby', 'tr': 'Hobi', 'de': 'Hobby'},
  'author': 'Ayse K.',
  'github': 'ayse-k',
  'version': '1.0.2',
  'about': {
    'en': 'Counts your hobby time. A starts or stops, L shows today\'s total.',
    'tr': 'Hobiye ayırdığın süreyi sayar. A başlatır ya da durdurur, L bugünün toplamını gösterir.',
    'de': 'Zählt deine Hobbyzeit. A startet oder stoppt, L zeigt die Summe von heute.',
  },
  'keys': [
    {
      'key': 'A',
      'text': {'en': 'Start or stop', 'tr': 'Başlat ya da durdur', 'de': 'Start oder Stopp'},
    },
    {
      'key': 'L',
      'text': {'en': "Today's total", 'tr': 'Bugünün toplamı', 'de': 'Summe von heute'},
    },
    {
      'key': 'A_LONG',
      'text': {'en': 'Reset', 'tr': 'Sıfırla', 'de': 'Zurücksetzen'},
    },
  ],
  // Faz 8 gösterimi: ayar şeması (bool, int, choice); değerler gösterimin saatinde ([DemoLink.demoSettings])
  'settings': [
    {
      'id': 1,
      'type': 'bool',
      'label': {'en': 'Beep at goal', 'tr': 'Hedefte bip', 'de': 'Piepton am Ziel'},
      'default': true,
    },
    {
      'id': 2,
      'type': 'int',
      'label': {'en': 'Daily goal', 'tr': 'Günlük hedef', 'de': 'Tagesziel'},
      'min': 15,
      'max': 240,
      'step': 15,
      'unit': {'en': 'min', 'tr': 'dk', 'de': 'min'},
      'default': 60,
    },
    {
      'id': 3,
      'type': 'choice',
      'label': {'en': 'L shows', 'tr': 'L gösterir', 'de': 'L zeigt'},
      'options': [
        {'en': 'Today', 'tr': 'Bugün', 'de': 'Heute'},
        {'en': 'Week', 'tr': 'Hafta', 'de': 'Woche'},
      ],
      'default': 0,
    },
  ],
});

class DemoUpdater extends Updater {
  DemoUpdater(super.link, super.store);

  @override
  Future<UpdateResult> update(Uint8List image, Uint8List ticket, {void Function(UpdateStep step, double progress)? onStep}) => _run(onStep);

  @override
  Future<UpdateResult> recover({void Function(UpdateStep step, double progress)? onStep, Uint8List? image, int? time}) => _run(onStep);

  @override
  Future<bool> needsRecovery({Duration scan = const Duration(seconds: 8)}) async => false;

  Future<UpdateResult> _run(void Function(UpdateStep, double)? onStep) async {
    onStep?.call(UpdateStep.sendingTicket, 0);
    for (var i = 0; i <= 20; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 200));
      onStep?.call(UpdateStep.uploading, i / 20);
    }
    onStep?.call(UpdateStep.done, 1);
    return UpdateResult.ok('demo');
  }
}

/// Gösterim modundaki durum: saat bağlı, ayarları alır, numara kayıtlı.
class DemoState extends AppState {
  DemoState({required DemoLink link, required super.prefs, required FirmwareStore store, this.withPending = false})
    : super(link: link, store: store, updater: DemoUpdater(link, store)) {
    bluetooth = AvailabilityState.poweredOn;
    watch.setAlarms([...link.alarms]);
    link.totpSeed ??= () => [for (final a in watch.totp) a.label];
    link.demoOurs ??= () => [
      for (final m in watch.modes)
        if (m.added && !isForeign(m.id)) m.id,
    ];
    if (link.ready) {
      pairedId ??= 'demo';
      lostNumber ??= '+00 12 345 67 89';
      lostOn ??= true;
      owner ??= OwnerCard.empty;
      light ??= kLightDefault;
      watchVersion = '0.1.0';
      lastSeen ??= DateTime.now().subtract(const Duration(days: 1)).copyWith(hour: 14, minute: 20);
      lastSync ??= DateTime.now().copyWith(hour: 22, minute: 41);
      battery ??= BatterySeen(100, 124, 2980);
      unawaited(refreshWatch());
    }
  }

  final bool withPending;

  @override
  bool get demo => true;

  // gösterim en yeni çekirdek gibi: kayıp ekranı 36 saat sonra
  @override
  bool get lostAfter36h => true;

  @override
  Caps get caps =>
      const Caps(
        settings: true,
        texts: true,
        dayDe: true,
        alarms: true,
        lostSwitch: true,
        quietOff: true,
        owner: true,
        openImport: true,
        moduleInfo: true,
        modSettings: true,
        light: true,
      );

  final Map<int, List<int>> _demoTexts = {}; // gösterim: saatin yazı depoları

  @override
  Future<String?> textCommand(Uint8List cmd) async {
    if (cmd[0] == 0x51) return 'OK Q';
    switch (cmd[1]) {
      case 0x57: // 'W'
        await Future<void>.delayed(const Duration(milliseconds: 600));
        _demoTexts[cmd[2]] = cmd.sublist(3);
        return 'OK VW';
      case 0x58: // 'X'
        await Future<void>.delayed(const Duration(milliseconds: 600));
        _demoTexts.remove(cmd[2]);
        return 'OK VX';
      case 0x4C: // 'L'
        return 'V|${_demoTexts.keys.fold<int>(0, (o, k) => o | 1 << k).toRadixString(16).padLeft(8, '0')}';
      case 0x52: // 'R'
        final b = _demoTexts[cmd[2]] ?? const [];
        return 'V|${cmd[2]}|${b.map((v) => v.toRadixString(16).padLeft(2, '0')).join()}';
    }
    return null;
  }

  @override
  Future<void> checkPending() async => notifyListeners();

  /// Testler: uygulamanın yeni sürümü.
  AppRelease? demoRelease;
  @override
  AppRelease? get appRelease => demoRelease ?? super.appRelease;

  /// Gösterim ağa çıkmaz.
  @override
  Future<bool> checkApp() async {
    lastCheck = DateTime.now();
    notifyListeners();
    return true;
  }

  /// Testler: gerçek denetim (sahte [updates] ile).
  @visibleForTesting
  Future<bool> checkAppReal() => super.checkApp();

  @override
  String pendingName() => '0.1.1';

  @override
  bool get hasUpdate => withPending;

  @override
  String? get storedName => withPending ? '0.1.1' : watchVersion;

  @override
  Future<void> readSettings() async {} // gösterim: telefondaki örnek ayarlar geçerli

  @override
  Future<void> reread(bool Function() still) async {}

  @override
  Future<bool> writeSettings() async {
    await Future<void>.delayed(const Duration(milliseconds: 900));
    notifyListeners();
    return true;
  }

  @override
  Future<bool> deleteModule(String modeId) async {
    if (isForeign(modeId)) {
      final f = watch.foreign[modeId];
      if (f != null) await link.deleteModule(f.slot);
      await readInstalled();
    }
    return true;
  }

  // Gösterim: içe aktarma. Gömülü dosya yok; ekran sabit gösterim değerleriyle gezilir (dosyanın baytlarına bakılmaz).
  bool _demoImported = false;

  /// İlk boş yuva (gösterimin saatinde); yoksa -1.
  int get _demoFreeSlot {
    final l = link as DemoLink;
    return [for (var s = 5; s < kModuleSlots; s++) s].firstWhere((s) => !l.demoForeign.containsKey(s), orElse: () => -1);
  }

  @override
  Future<ImportPreview> importModule(Uint8List file) async {
    _demoImported = true;
    final slot = _demoFreeSlot < 0 ? 15 : _demoFreeSlot;
    final mf = ModManifest.fromJson(demoImportJson(slot), uid: kDemoImportUid, label: 'Hb', slot: slot, flags: 0).$1!;
    return ImportPreview(
      label: 'Hb',
      size: 1536,
      watchFp: '4hC90r E2n6GH',
      fullFp: 'a3f0 19c4 7e2b 5d81 0c6a e9f3 4b27 d058 1f6e 83a9 c2d4 7b10 e5f8 2a6c 94d3 0b7e',
      author: AuthorStatus.newAuthor,
      update: false,
      check: OpenCheck.ok,
      // Faz 7 gösterim değerleri: manifestten (gömülü dosya yok); kurulunca aynı manifest önbelleğe yazılır
      name: mf.nameFor(locale), // manifestteki ad uygulamanın dilinde (de ve en aynı)
      authorName: mf.author,
      github: mf.github,
      version: mf.version,
      manifest: ManifestIssue.ok,
      about: mf.about,
      names: mf.name,
      keys: mf.keys,
    );
  }

  /// Gösterim: yükleme ilerler, saat onay bekler ([DemoLink.demoWait]), sonra kurulur ve seçilen menünün sonuna girer.
  /// Gösterim saati eski sırayı izler (sürümü dev22'den eski): önce gönderim, sonra onay; [onSending] çağrılmaz.
  @override
  Future<ForeignResult> installForeign(Where where, {void Function(double)? progress, void Function()? onWaiting, void Function()? onSending}) async {
    final l = link as DemoLink;
    if (!_demoImported) return const ForeignResult(ForeignStatus.blocked);
    for (var i = 1; i <= 10; i++) {
      await Future<void>.delayed(l.demoWait ~/ 30);
      progress?.call(i / 10);
    }
    onWaiting?.call();
    await Future<void>.delayed(l.demoWait);
    if (!l.isReady) return const ForeignResult(ForeignStatus.lost);
    _demoImported = false;
    final slot = _demoFreeSlot;
    if (slot < 0) return const ForeignResult(ForeignStatus.blocked, fault: OpenFault.full);
    l.demoForeign[slot] = (uid: kDemoImportUid, label: 'Hb');
    // saat kurulumu doğruladı: manifest önbelleğe (gerçek yoldaki gibi), ad ve açıklama kurulunca da kalır
    await manifests.put(kDemoImportUid, kDemoTag, kDemoTime, demoImportJson(slot), ForeignSource.file, label: 'Hb', slot: slot, flags: 0);
    await readInstalled();
    final id = foreignId(kDemoImportUid);
    final m = watch.byId(id);
    if (m == null) return ForeignResult(ForeignStatus.unplaced, id: id);
    if (where != Where.off && m.where == Where.off) {
      if (!watch.hasRoom(where) || !await changeWatch(() => watch.place(m, where))) return ForeignResult(ForeignStatus.unplaced, id: id);
    }
    notifyListeners();
    return ForeignResult(ForeignStatus.installed, id: id);
  }

  /// Gösterim: PL ayarı saate gitmiş sayılır.
  @override
  Future<bool> writeFind() async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    return link.isReady;
  }

  /// Gösterim: modül yüklenmiş sayılır (kapalı, menüde değil).
  @override
  Future<bool> installMode(String id, {void Function(double)? progress}) async {
    await Future<void>.delayed(const Duration(milliseconds: 900));
    if (!link.isReady) return false;
    watch.add(id, Where.off);
    notifyListeners();
    return true;
  }

  @override
  Future<UpdateResult> install(void Function(UpdateStep, double) onStep) => updater.update(Uint8List(0), Uint8List(0), onStep: onStep);

  @override
  Future<bool> hasStoredFirmware() async => true;

  // Demoda dönüş dosyası seçilmiş sayılır; dönüş yükleme gibi ilerler, saat unutulmaz.
  @override
  Future<void> checkRestore() async => hasRestore = demoRestore; // ekran zaten yeniden çiziliyor: bildirim gerekmez
  bool demoRestore = true;

  @override
  Future<OlleeTake> takeFromOllee() async {
    hasRestore = demoRestore = true;
    notifyListeners();
    return OlleeTake.ok;
  }

  @override
  Future<bool> setRestoreFile(Uint8List image, Uint8List ticket) async => true;

  @override
  Future<UpdateResult> restoreOfficial(void Function(UpdateStep, double) onStep) => updater.recover(onStep: onStep);

  @override
  Future<UpdateResult> finishRestore(void Function(UpdateStep, double) onStep) => updater.recover(onStep: onStep);

  @override
  Future<bool> ensurePermission() async => true;

  @override
  Future<AvailabilityState> bluetoothState() async => AvailabilityState.poweredOn;

  @override
  Stream<AvailabilityState> get bluetoothChanges => const Stream.empty();
}
