// 2F modülüyle konuşma (watch/modules/totp/totp.c): 'S' ile ekleme, 'R' ile ad değiştirme, 'N' ile eşitleme ve
// yazmanın doğrulanması. Saat yok: gösterim bağlantısı modülü taklit eder.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ble91/app/app_state.dart';
import 'package:ble91/app/demo.dart';
import 'package:ble91/app/model.dart';
import 'package:ble91/kernel/firmware_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Modüle giden komutları kaydeder; testten olay satırı gönderilebilir.
class TotpLink extends DemoLink {
  final sent = <List<int>>[];

  /// false: eski 2F modülü gibi ('S'/'R'yi tanımaz, yalnız 'L' gönderir).
  bool sendsN = true;

  /// 'S' ve 'R'de modül başka bir ad yazmış gibi.
  String? forceName;

  /// 'S'nin cevabından önce bir önceki komutun geç kalmış 'N'si gelir.
  bool staleFirst = false;

  void push(String line) => emitEvent(line);

  @override
  Future<bool> sendToModule(int id, List<int> data) {
    if (id == AppState.kTotp) sent.add(List.of(data));
    return super.sendToModule(id, data);
  }

  @override
  void totpCommand(List<int> d) {
    if (!sendsN) {
      final names = totpNames ??= [];
      if (d[0] == 0x44 && d.length == 2 && d[1] < names.length) names.removeAt(d[1]);
      emitEvent('J|01|${hexOf([0x4C, names.length, for (final s in names) ...s.codeUnits.take(2)])}');
      return;
    }
    if (staleFirst && d[0] == 0x53) emitEvent(nLine([for (final s in totpNames ?? const <String>[]) s.trimRight()]));
    final f = forceName;
    if (f != null && (d[0] == 0x53 || d[0] == 0x52)) d = [...d.sublist(0, 2), ...f.codeUnits, ...d.sublist(8)];
    super.totpCommand(d);
  }
}

String hexOf(List<int> b) => b.map((v) => v.toRadixString(16).padLeft(2, '0')).join();

/// 'N' olayı: adlar 6 karaktere tamamlanır.
String nLine(List<String> names) => 'J|01|${hexOf([0x4E, names.length, for (final s in names) ...s.padRight(6).codeUnits])}';

/// Ayar yazması hemen olur (modül saatte hazır sayılır).
class TotpState extends DemoState {
  TotpState({required super.link, required super.prefs, required super.store});
  @override
  Future<bool> writeSettings() async => true;
}

final d1 = DateTime(2026, 11, 3), d2 = DateTime(2026, 12, 12);
final secret = Uint8List.fromList(List.generate(10, (i) => i + 1));

Future<(TotpState, TotpLink, Directory)> boot(WidgetTester t, {List<TotpAccount> accounts = const []}) async {
  SharedPreferences.setMockInitialValues({'locale': 'tr'});
  final prefs = await SharedPreferences.getInstance();
  final tmp = Directory.systemTemp.createTempSync('reollee');
  final link = TotpLink();
  final app = TotpState(link: link, prefs: prefs, store: FirmwareStore(tmp));
  app.watch.totp.addAll(accounts);
  app.totpWait = const Duration(milliseconds: 300);
  return (app, link, tmp);
}

/// Olay akışı mikro görevle teslim eder.
Future<void> flush() => Future<void>.delayed(const Duration(milliseconds: 20));

void main() {
  testWidgets("'N': saatteki liste geçerli; aynı adlı hesabın uzun adı ve tarihi korunur, eski 2 harfli adlar kırpılarak eşleşir", (t) async {
    final gh = TotpAccount('GH', 'GitHub', d1), cf = TotpAccount('CF', 'Cloudflare', d2);
    final (app, link, tmp) = await boot(t, accounts: [gh, cf]);
    await t.runAsync(() async {
      app.prefs.setString('totp', 'dokunulmadı');
      link.push(nLine(['GH', 'CF'])); // eski kayıtlar saatte "GH    "
      await flush();
      expect(identical(app.watch.totp[0], gh) && identical(app.watch.totp[1], cf), isTrue);
      expect(app.prefs.getString('totp'), 'dokunulmadı', reason: 'liste aynı: yeniden kaydedilmez');
      link.push(nLine(['CF', 'Nextcl', 'GH']));
      await flush();
      expect([for (final a in app.watch.totp) a.label], ['CF', 'Nextcl', 'GH']);
      expect(identical(app.watch.totp[0], cf) && identical(app.watch.totp[2], gh), isTrue);
      expect(app.watch.totp[1].name, 'Nextcl', reason: 'telefonda yoksa ad = saatteki ad');
      expect(app.prefs.getString('totp'), contains('Cloudflare'));
      link.push('J|01|4e0347480000'); // kısa (3 hesap der, 1 ad var): yok sayılır
      await flush();
      expect(app.watch.totp.length, 3);
      link.push(nLine([]));
      await flush();
      expect(app.watch.totp, isEmpty);
    });
    tmp.deleteSync(recursive: true);
  });

  testWidgets("'L' artık listeyi değiştirmez", (t) async {
    final gh = TotpAccount('GitHub', 'GitHub', d1);
    final (app, link, tmp) = await boot(t, accounts: [gh]);
    await t.runAsync(() async {
      link.push('J|01|${hexOf([0x4C, 1, 0x47, 0x69])}'); // 'L' 1 "Gi": eski dal "GitHub"ı "Gi" yapardı
      link.push('J|01|${hexOf([0x4C, 0])}');
      await flush();
      expect(app.watch.totp.single, same(gh));
    });
    tmp.deleteSync(recursive: true);
  });

  testWidgets("ekleme: 'S' sıra ad[6] anahtar; 'N' adı doğrular, telefonda uzun ad durur", (t) async {
    final (app, link, tmp) = await boot(t, accounts: [TotpAccount('GH', 'GitHub', d1)]);
    await t.runAsync(() async {
      expect(await app.addTotp('Cloud', 'Cloudflare', secret), isTrue);
      expect(link.sent.first[0], 0x5A, reason: "önce saat dilimi ('Z')");
      expect(link.sent.last, [0x53, 1, ...'Cloud '.codeUnits, ...secret]);
      expect([for (final a in app.watch.totp) a.label], ['GH', 'Cloud']);
      expect(app.watch.totp[1].name, 'Cloudflare');
      expect(app.watch.totp[0].name, 'GitHub');
      expect(app.prefs.getString('totp'), contains('Cloudflare'));
      expect(await app.addTotp('', 'x', secret), isFalse, reason: 'boş ad yazılmaz');
      expect(await app.addTotp('1234567', 'x', secret), isFalse, reason: '6 karakterden uzun');
      expect(link.sent.length, 2, reason: 'geçersiz adla saate bir şey gitmez');
    });
    tmp.deleteSync(recursive: true);
  });

  testWidgets("doğrulama: 'N' gelmezse (eski modül) ya da ad tutmazsa yazma başarısız", (t) async {
    final (app, link, tmp) = await boot(t);
    await t.runAsync(() async {
      link.sendsN = false;
      expect(await app.addTotp('GitHub', 'GitHub', secret), isFalse, reason: "'OK J' tek başına yetmez");
      expect(app.watch.totp, isEmpty);
      link.sendsN = true;
      link.forceName = 'XXXXXX';
      expect(await app.addTotp('GitHub', 'GitHub', secret), isFalse);
      expect([for (final a in app.watch.totp) a.label], ['XXXXXX'], reason: 'liste yine saatinkine eşitlenir');
      link.forceName = null;
      expect(await app.addTotp('GitHub', 'GitHub', secret), isTrue);
      expect([for (final a in app.watch.totp) a.label], ['XXXXXX', 'GitHub']);
    });
    tmp.deleteSync(recursive: true);
  });

  testWidgets("ad değiştirme: 'R' sıra ad[6] (8 bayt), anahtar yok; uzun ad saatteki adla aynıysa o da değişir", (t) async {
    final gh = TotpAccount('GH', 'GH', d1), cf = TotpAccount('CF', 'Cloudflare', d2);
    final (app, link, tmp) = await boot(t, accounts: [gh, cf]);
    await t.runAsync(() async {
      expect(await app.renameTotp(cf, 'Cloud'), isTrue);
      expect(link.sent.last, [0x52, 1, ...'Cloud '.codeUnits]);
      expect(link.sent.last.length, 8);
      expect(app.watch.totp[1].label, 'Cloud');
      expect(app.watch.totp[1].name, 'Cloudflare', reason: 'uzun ad yalnız telefonda, korunur');
      expect(app.watch.totp[1].added, d2);
      expect(await app.renameTotp(app.watch.totp[0], 'GitHub'), isTrue);
      expect(app.watch.totp[0].label, 'GitHub');
      expect(app.watch.totp[0].name, 'GitHub', reason: 'eski ad kısa adla aynıydı');
      expect(app.watch.totp[0].added, d1);
      expect(link.sent.where((c) => c[0] == 0x53 || c[0] == 0x41), isEmpty, reason: 'anahtar gitmez');
      link.forceName = 'XXXXXX';
      expect(await app.renameTotp(app.watch.totp[0], 'GH'), isFalse, reason: 'ad tutmadı');
      link.forceName = null;
      link.sendsN = false;
      expect(await app.renameTotp(app.watch.totp[1], 'CF'), isFalse, reason: "'N' gelmedi");
      expect(await app.renameTotp(app.watch.totp[1], ''), isFalse);
    });
    tmp.deleteSync(recursive: true);
  });

  testWidgets("silme: 'D' sıra; 'N' ile eşitlenir, aynı adlı iki hesaptan doğrusu kalır; eski modülde de silinir", (t) async {
    final a = TotpAccount('GH', 'GitHub iş', d1), b = TotpAccount('GH', 'GitHub ev', d2);
    final (app, link, tmp) = await boot(t, accounts: [a, b]);
    await t.runAsync(() async {
      expect(await app.deleteTotp(b), isTrue);
      expect(link.sent.last, [0x44, 1]);
      expect(app.watch.totp.single, same(a));
      link.sendsN = false;
      link.totpNames = ['GH    '];
      expect(await app.deleteTotp(a), isTrue, reason: "silmede 'N' beklenmez");
      expect(app.watch.totp, isEmpty);
    });
    tmp.deleteSync(recursive: true);
  });

  testWidgets("önceki komutun geç gelen 'N'si yazmayı doğrulamaz", (t) async {
    final (app, link, tmp) = await boot(t);
    await t.runAsync(() async {
      // eski liste (yeni ad yok) 'S' beklenirken gelir: atlanır, 'S'nin cevabı beklenir
      link.staleFirst = true;
      expect(await app.addTotp('GitHub', 'GitHub', secret), isTrue);
      expect(app.watch.totp.single.label, 'GitHub');
      expect(app.watch.totp.single.name, 'GitHub');
    });
    tmp.deleteSync(recursive: true);
  });

  testWidgets('bağlantıdaki uzun ad ad değişince korunur; elle yazılan ad ona uyar', (t) async {
    final (app, link, tmp) = await boot(t);
    await t.runAsync(() async {
      expect(await app.addTotp('GitHub', 'GitHub', secret, fromLink: true), isTrue);
      expect(await app.addTotp('Mail', 'Mail', secret, fromLink: false), isTrue);
      expect(app.watch.totp[0].fromLink, isTrue);
      expect(await app.renameTotp(app.watch.totp[0], 'GH'), isTrue);
      expect(app.watch.totp[0].label, 'GH');
      expect(app.watch.totp[0].name, 'GitHub', reason: 'bağlantıdan geldi');
      expect(await app.renameTotp(app.watch.totp[1], 'ML'), isTrue);
      expect(app.watch.totp[1].name, 'ML', reason: 'elle yazılmıştı');
      expect(app.watch.totp[0].fromLink, isTrue);
      expect(app.prefs.getString('totp'), contains('true'));
      // 'N' ile bilinmeyen hesap: fromLink false
      link.push(nLine(['GH', 'ML', 'Yeni']));
      await flush();
      expect(app.watch.totp[2].fromLink, isFalse);
    });
    tmp.deleteSync(recursive: true);
  });

  testWidgets('eski 3 elemanlı kayıtlar yüklenir: fromLink = ad ≠ saatteki ad', (t) async {
    final (app, _, tmp) = await boot(t);
    app.prefs.setString(
      'totp',
      '[["GH","GitHub",${d1.millisecondsSinceEpoch}],["CF","CF",${d2.millisecondsSinceEpoch}],["AB","Ab",${d2.millisecondsSinceEpoch},true]]',
    );
    app.loadTotpForTest();
    expect([for (final a in app.watch.totp) a.fromLink], [true, false, true]);
    expect(app.watch.totp[0].name, 'GitHub');
    tmp.deleteSync(recursive: true);
  });

  testWidgets("eşzamanlı 2F komutları birbirinin 'N' beklemesini bozmaz", (t) async {
    final gh = TotpAccount('GH', 'GH', d1), cf = TotpAccount('CF', 'CF', d2);
    final (app, link, tmp) = await boot(t, accounts: [gh, cf]);
    await t.runAsync(() async {
      final r = await Future.wait([app.renameTotp(gh, 'GA'), app.renameTotp(cf, 'CA')]);
      expect(r, [true, true]);
      expect([for (final a in app.watch.totp) a.label], ['GA', 'CA']);
      expect(link.sent.length, 2);
    });
    tmp.deleteSync(recursive: true);
  });

  testWidgets("'N' 6'dan fazla hesap bildirirse ilk 6'sı alınır", (t) async {
    final (app, link, tmp) = await boot(t);
    await t.runAsync(() async {
      link.push(nLine(['A1', 'A2', 'A3', 'A4', 'A5', 'A6', 'A7', 'A8']));
      await flush();
      expect([for (final a in app.watch.totp) a.label], ['A1', 'A2', 'A3', 'A4', 'A5', 'A6']);
    });
    tmp.deleteSync(recursive: true);
  });
}
