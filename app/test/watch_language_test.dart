// Saatin dili uygulamanın dilidir (Görev 10.9, kullanıcı kararı 25 Aralık 2026): bağlanınca ve dil değişince 'E' ile yazılır;
// aynıysa hiçbir şey gitmez; dev6'dan eski saat Almancayı bilmez (İngilizce). Gerçek AppState, sahte bağlantı.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ble91/app/app_state.dart';
import 'package:ble91/app/model.dart';
import 'package:ble91/kernel/firmware_store.dart';
import 'package:ble91/kernel/kernel_link.dart';
import 'package:ble91/kernel/protocol.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 'G' ayar satırı (dil alanı [lang]), 'E' 12 bayt -> "OK E" (dil 8. bayt), 'O' -> "OK O". Başka komuta cevap yok.
class LangLink extends KernelLink {
  LangLink(String version, {this.lang = 0, bool ready = true}) {
    state = ready ? KernelState.ready : KernelState.idle;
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

  int lang;
  bool failE = false;
  final List<Uint8List> sent = [];

  List<int> get langWrites => [
    for (final c in sent)
      if (c.length == 12 && c[0] == 0x45) c[7],
  ];

  @override
  Future<String?> command(Uint8List cmd, {Duration timeout = const Duration(seconds: 5)}) async {
    sent.add(cmd);
    if (cmd.length == 1 && cmd[0] == 0x47) return 'G|7|30|1|0|1|1|$lang|0|0|5|0|00010203|';
    if (cmd.length == 12 && cmd[0] == 0x45) {
      if (failE) return 'ERR E';
      lang = cmd[7];
      return 'OK E';
    }
    if (cmd.isNotEmpty && cmd[0] == 0x4F) return 'OK O';
    return null;
  }
}

void main() {
  Future<(AppState, LangLink)> make(WidgetTester t, String locale, String version, {int lang = 0, bool ready = true}) async {
    SharedPreferences.setMockInitialValues({'locale': locale, 'paired': 'fake', 'pairedWid': '0102030405060708'});
    final p = await SharedPreferences.getInstance();
    final tmp = Directory.systemTemp.createTempSync('ble91_lang_');
    addTearDown(() => tmp.deleteSync(recursive: true));
    final link = LangLink(version, lang: lang, ready: ready);
    addTearDown(link.dispose);
    final app = AppState(link: link, prefs: p, store: FirmwareStore(tmp))..watchVersion = version;
    if (ready) await t.runAsync(app.readSettings);
    link.sent.clear();
    return (app, link);
  }

  test('dayLangFor: tr 0, de 2 (eski saatte 1), gerisi 1', () {
    expect(dayLangFor('tr'), 0);
    expect(dayLangFor('en'), 1);
    expect(dayLangFor('de'), 2);
    expect(dayLangFor('de', german: false), 1);
    expect(dayLangFor('fr'), 1);
  });

  testWidgets('uygulama Türkçe, saat İngilizce: saate Türkçe yazılır', (t) async {
    final (app, link) = await make(t, 'tr', '0.2.0-dev23', lang: 1);
    expect(await t.runAsync(app.syncWatchLanguage), isTrue);
    expect(link.langWrites, [0]);
    expect(app.watch.dayLang, 0);
  });

  testWidgets('aynı dil: hiçbir şey gönderilmez', (t) async {
    final (app, link) = await make(t, 'tr', '0.2.0-dev23', lang: 0);
    expect(await t.runAsync(app.syncWatchLanguage), isTrue);
    expect(link.langWrites, isEmpty);
  });

  testWidgets('Almanca; dev6dan eski saatte İngilizce', (t) async {
    final (app, link) = await make(t, 'de', '0.2.0-dev22', lang: 0);
    await t.runAsync(app.syncWatchLanguage);
    expect(link.langWrites, [2]);
    final (old, oldLink) = await make(t, 'de', '0.2.0-dev5', lang: 0);
    await t.runAsync(old.syncWatchLanguage);
    expect(oldLink.langWrites, [1]);
  });

  testWidgets('uygulamanın dili değişince saate yazılır', (t) async {
    final (app, link) = await make(t, 'tr', '0.2.0-dev23', lang: 0);
    await t.runAsync(() async {
      app.setLocale('en');
      await pumpEventQueue();
    });
    expect(link.langWrites, [1]);
  });

  testWidgets('saat yazmazsa telefondaki kopya geri döner', (t) async {
    final (app, link) = await make(t, 'tr', '0.2.0-dev23', lang: 1);
    link.failE = true;
    expect(await t.runAsync(app.syncWatchLanguage), isFalse);
    expect(app.watch.dayLang, 1);
  });

  testWidgets('bağlı değilken gönderilmez', (t) async {
    final (app, link) = await make(t, 'tr', '0.2.0-dev23', ready: false);
    expect(await t.runAsync(app.syncWatchLanguage), isFalse);
    expect(link.sent, isEmpty);
  });
}
