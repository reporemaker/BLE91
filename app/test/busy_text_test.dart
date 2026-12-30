// "Saat meşgul" (Görev 10.10): ekrandaki cümle ve ertelenebilir cevaplar.
import 'package:flutter_test/flutter_test.dart';
import 'package:ble91/app/app_state.dart';
import 'package:ble91/kernel/protocol.dart';
import 'package:ble91/l10n/app_localizations_tr.dart';
import 'package:ble91/screens/fault_text.dart';

void main() {
  final tr = AppLocalizationsTr();

  test('openBusyText: saniye biliniyorsa onunla, başka kurulum ayrı, yalın cevapta genel', () {
    expect(openBusyText(tr, OpenFault.busyCool, 40), tr.importBusySeconds(40));
    expect(tr.importBusySeconds(40), contains('40'));
    expect(openBusyText(tr, OpenFault.busyCool, null), tr.importBusy);
    expect(openBusyText(tr, OpenFault.busyWaiting, null), tr.importBusyWaiting);
    expect(openBusyText(tr, OpenFault.busy, null), tr.importBusy);
    expect(openBusyText(tr, null, null), tr.importBusy);
    expect(openFaultText(tr, OpenFault.busyWaiting), tr.importBusyWaiting);
    expect(openFaultText(tr, OpenFault.busyCool), tr.importBusy);
  });

  test('deferrable: bütün meşgul cevapları ve yarım veri', () {
    for (final r in ['ERR Y BUSY', 'ERR Y BUSY 42', 'ERR Y BUSY W', 'ERR YD', 'ERR YD 12']) {
      expect(AppState.deferrable(r), isTrue, reason: r);
    }
    for (final r in [null, 'ERR Y KEY', 'ERR YS BUSY', 'OK YT']) {
      expect(AppState.deferrable(r), isFalse, reason: '$r');
    }
  });
}
