// Geliştirme denemesi: altyapıyı gerçek saatte sınar, sonucu konsola yazar ve kapanır.
// Çalıştırma: flutter run -d macos -t lib/dev/link_check.dart
// Uygulamanın parçası değildir (main.dart bunu içermez). Saatte hiçbir şeyi değiştirmez; yalnız saati eşitler.
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:ble91/kernel/kernel_link.dart';
import 'package:ble91/kernel/peer_store.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const SizedBox.shrink());
  final link = KernelLink(peers: await PeerStore.open())..autoReconnect = false;
  void out(String s) => stdout.writeln('CHECK $s');
  try {
    final ok = await link.connect();
    out('connect=$ok error=${link.lastError}');
    if (ok) {
      final s = link.status!;
      out('status version=${s.version} mv=${s.batteryMv} pct=${s.batteryPct} build=${s.buildTime} clock=${s.clockSource}');
      final b = await link.readBattery();
      out('battery days=${b?.days} pct=${b?.pct} used=${b?.usedMah} cap=${b?.capacityMah} age=${b?.age} rate=${b?.rateUa}');
      final a = await link.readAccel();
      out('accel ok=${a?.ok} taps=${a?.taps} last=${a?.lastSequence} radio=${a?.radioOn}');
      final k = await link.readStore();
      out('store ok=${k?.ok} used=${k?.usedBytes} errors=${k?.errors}');
      out('time=${await link.syncTime()}');
      await link.disconnect();
    }
  } catch (e) {
    out('exception $e');
  }
  out('done');
  exit(0);
}
