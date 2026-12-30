/// Tarama yardımcısı: koşula uyan ilk cihazı bulur.
library;

import 'dart:async';

import 'package:universal_ble/universal_ble.dart';

import 'link_log.dart';

const String kKernelName = 'BLE91';

const String kBootloaderName = 'STM_OTA';
const String kOtaService = '0000fe20-cc7a-482a-984a-7f2ed5b3e58f';

/// İşletim sistemi bir kez bağlandığı cihazın adını önbellekten verebilir ("BLEcore", "Ollee Watch"):
/// yayındaki ham ada da bakılır.
bool _named(BleDevice d, String name) => d.name == name || d.rawName == name;

bool isKernel(BleDevice d) => _named(d, kKernelName);

bool isBootloader(BleDevice d) => _named(d, kBootloaderName) || d.services.map((s) => s.toLowerCase()).contains(kOtaService);

/// Günlük için ilgili cihaz: çekirdek, bootloader ya da resmi Ollee adı (yakındaki başka cihazlar yazılmaz).
bool _watchLike(BleDevice d) => isKernel(d) || isBootloader(d) || (d.rawName ?? d.name ?? '').toLowerCase().startsWith('ollee');

String _seen(BleDevice d) => '${d.rawName ?? d.name ?? '?'} ${d.deviceId}${d.rssi == null ? '' : ' ${d.rssi} dBm'}';

/// Taramada görülen ilgili cihazlar, kimlik başına en güçlü sinyaliyle (günlük satırı için).
class _Seen {
  final _m = <String, BleDevice>{};
  void add(BleDevice d) {
    if (!_watchLike(d)) return;
    final old = _m[d.deviceId];
    if (old == null || (d.rssi ?? -999) > (old.rssi ?? -999)) _m[d.deviceId] = d;
  }

  @override
  String toString() => _m.isEmpty ? 'saat görülmedi' : 'görülen: ${_m.values.map(_seen).join('; ')}';
}

/// [match] tutan ilk cihaz; süre dolarsa null. Aynı anda tek tarama yürür.
/// Tarama tektir (universal_ble): biri bitirip stopScan derken ötekininki de durur. Taramalar sıraya girer.
Future<void> _scanTail = Future.value();
Future<T> _oneScan<T>(Future<T> Function() run) {
  final res = _scanTail.then((_) => run());
  _scanTail = res.then((_) {}, onError: (_) {});
  return res;
}

Future<BleDevice?> findDevice(bool Function(BleDevice) match, {Duration timeout = const Duration(seconds: 15)}) => _oneScan(() => _findDevice(match, timeout));

Future<BleDevice?> _findDevice(bool Function(BleDevice) match, Duration timeout) async {
  final done = Completer<BleDevice?>();
  final seen = _Seen();
  final clock = Stopwatch()..start();
  BleDevice? hit;
  var started = false;
  LinkLog.note('Tarama isteniyor (ilk uyan cihaz, en çok ${timeout.inSeconds} sn)');
  final sub = UniversalBle.scanStream.listen((d) {
    seen.add(d);
    if (!done.isCompleted && match(d)) done.complete(hit = d);
  });
  final timer = Timer(timeout, () {
    if (!done.isCompleted) done.complete(null);
  });
  try {
    await UniversalBle.startScan().timeout(const Duration(seconds: 5)); // takılırsa sıradaki taramalar beklemesin
    started = true; // başlamadıysa hatayı çağıran yazar
    return await done.future;
  } finally {
    timer.cancel();
    await sub.cancel();
    try {
      await UniversalBle.stopScan().timeout(const Duration(seconds: 3));
    } catch (_) {}
    final h = hit;
    if (started) LinkLog.note('Tarama bitti (${clock.elapsedMilliseconds} ms): ${h == null ? 'uyan yok' : 'uyan ${_seen(h)}'}; $seen');
  }
}

/// [window] boyunca tarar; koşula uyan ilk cihazdan sonra [settle] kadar daha bekler.
/// Görülen cihazlar sinyali güçlüden zayıfa sıralı döner; hiç yoksa boş liste.
Future<List<BleDevice>> findDevices(
  bool Function(BleDevice) match, {
  Duration window = const Duration(seconds: 20),
  Duration settle = const Duration(milliseconds: 1500),
}) => _oneScan(() => _findDevices(match, window, settle));

Future<List<BleDevice>> _findDevices(bool Function(BleDevice) match, Duration window, Duration settle) async {
  final seen = <String, BleDevice>{};
  final all = _Seen();
  var started = false;
  final clock = Stopwatch()..start();
  final done = Completer<void>();
  Timer? settleT;
  LinkLog.note('Tarama isteniyor (liste, en çok ${window.inSeconds} sn)');
  final sub = UniversalBle.scanStream.listen((d) {
    all.add(d);
    if (done.isCompleted || !match(d)) return;
    final old = seen[d.deviceId];
    if (old == null || (d.rssi ?? -999) > (old.rssi ?? -999)) seen[d.deviceId] = d;
    settleT ??= Timer(settle, () {
      if (!done.isCompleted) done.complete();
    });
  });
  final timer = Timer(window, () {
    if (!done.isCompleted) done.complete();
  });
  try {
    await UniversalBle.startScan().timeout(const Duration(seconds: 5)); // takılırsa sıradaki taramalar beklemesin
    started = true; // başlamadıysa hatayı çağıran yazar
    await done.future;
  } finally {
    timer.cancel();
    settleT?.cancel();
    await sub.cancel();
    try {
      await UniversalBle.stopScan().timeout(const Duration(seconds: 3));
    } catch (_) {}
    if (started) LinkLog.note('Tarama bitti (${clock.elapsedMilliseconds} ms): ${seen.length} uyan; $all');
  }
  final list = seen.values.toList()..sort((a, b) => (b.rssi ?? -999).compareTo(a.rssi ?? -999));
  return list;
}
