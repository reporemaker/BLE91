// Pil sayfası (Görev 10.8, kullanıcı kararı 25 Aralık 2026): "Pil takıldı" satırı yok; kalan gün gerilim ve son 4 günün
// ortalamasından. Gerçek AppState, sahte bağlantı (watch_light_test.dart gibi).
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart' hide Tab;
import 'package:flutter_test/flutter_test.dart';
import 'package:ble91/app/app_state.dart';
import 'package:ble91/kernel/firmware_store.dart';
import 'package:ble91/kernel/kernel_link.dart';
import 'package:ble91/kernel/protocol.dart';
import 'package:ble91/l10n/app_localizations_tr.dart';
import 'package:ble91/main.dart';
import 'package:ble91/screens/shell.dart';
import 'package:ble91/ui/page.dart' show InfoRow, Spec;
import 'package:shared_preferences/shared_preferences.dart';

/// Yalnız 'D' (pil defteri) cevap verir; öbür komutlar cevapsız.
class BattPageLink extends KernelLink {
  BattPageLink() {
    state = KernelState.ready;
    status = WatchStatus(
      version: '0.2.0-dev23',
      batteryMv: 2818,
      batteryPct: 61,
      secondMenu: false,
      face: 0,
      lost: false,
      crashes: 0,
      clockSource: 'E',
      buildTime: 1765000000,
    );
    autoReconnect = false;
  }

  @override
  Future<String?> command(Uint8List cmd, {Duration timeout = const Duration(seconds: 5)}) async =>
      cmd.length == 1 && cmd[0] == 0x44 ? 'D|76|61|1100|2775|7500|158160|25' : null;
}

void main() {
  final tr = AppLocalizationsTr();

  testWidgets('Pil sayfası: şarj, gerilim, ortalama akım; "Pil takıldı" yok', (t) async {
    t.view.physicalSize = const Size(390 * 3, 844 * 3);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    SharedPreferences.setMockInitialValues({'locale': 'tr', 'paired': 'fake', 'pairedWid': '0102030405060708'});
    final p = await SharedPreferences.getInstance();
    final tmp = Directory.systemTemp.createTempSync('ble91_batt_');
    final link = BattPageLink();
    final app = AppState(link: link, prefs: p, store: FirmwareStore(tmp))..watchVersion = '0.2.0-dev23';
    await t.runAsync(app.refreshWatch);
    await t.pumpWidget(Ble91App(app: app, start: 'pil'));
    await t.pump(const Duration(milliseconds: 300));

    final shell = t.state<ShellState>(find.byType(AppShell));
    final Spec s = shell.spec(shell.id);
    expect(shell.id, 'pil');
    expect(s.paras, [tr.batteryBody]);
    expect([for (final r in s.rows.whereType<InfoRow>()) r.label], [tr.rowCharge, tr.rowVoltage, tr.rowAverageDraw]);
    expect(find.textContaining('Pil takıldı'), findsNothing);

    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 2));
    link.dispose();
    tmp.deleteSync(recursive: true);
  });
}
