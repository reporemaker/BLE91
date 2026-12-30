// PL: uygulama bağlı cihazın türünü ('D' + 0 telefon / 1 bilgisayar) find modülüne bildirir.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ble91/app/app_state.dart';
import 'package:ble91/app/demo.dart';
import 'package:ble91/kernel/firmware_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Link extends DemoLink {
  final sent = <(int, List<int>)>[];
  bool fail = false;
  @override
  Future<bool> sendToModule(int id, List<int> data) async {
    sent.add((id, List.of(data)));
    if (fail) throw StateError('ERR ?');
    return true;
  }
}

class _State extends DemoState {
  _State(this.kind, {required super.link, required super.prefs, required super.store});
  final int kind;
  @override
  int get findDeviceKind => kind;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  Future<(_State, _Link, Directory)> make(int kind, {bool withPl = true}) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final tmp = Directory.systemTemp.createTempSync('reollee');
    final link = _Link();
    final app = _State(kind, link: link, prefs: prefs, store: FirmwareStore(tmp));
    if (withPl) app.watch.add('PL');
    return (app, link, tmp);
  }

  for (final (kind, name) in [(0, 'telefon'), (1, 'bilgisayar')]) {
    test('PL menüde: $name için D $kind gider', () async {
      final (app, link, tmp) = await make(kind);
      await app.sendFindDeviceKind();
      expect(link.sent, hasLength(1));
      expect(link.sent[0].$1, AppState.kFind);
      expect(link.sent[0].$2, [0x44, kind]);
      tmp.deleteSync(recursive: true);
    });
  }

  test('PL menüde değilken hiçbir şey gitmez', () async {
    final (app, link, tmp) = await make(1, withPl: false);
    await app.sendFindDeviceKind();
    expect(link.sent, isEmpty);
    tmp.deleteSync(recursive: true);
  });

  test('gönderim hata verirse sessiz geçilir', () async {
    final (app, link, tmp) = await make(1);
    link.fail = true;
    await app.sendFindDeviceKind();
    expect(link.sent, hasLength(1));
    tmp.deleteSync(recursive: true);
  });

  test('varsayılan tür bu platforma göre (0 ya da 1)', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final tmp = Directory.systemTemp.createTempSync('reollee');
    final app = DemoState(link: DemoLink(), prefs: prefs, store: FirmwareStore(tmp));
    expect(app.findDeviceKind, Platform.isMacOS || Platform.isWindows || Platform.isLinux ? 1 : 0);
    tmp.deleteSync(recursive: true);
  });
}
