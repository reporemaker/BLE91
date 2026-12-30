// Kullanıcı yolları: dokunarak baştan sona yürünür (gösterim modu, saat yok).
import 'dart:io';

import 'package:flutter/material.dart' hide Tab;
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ble91/app/app_state.dart';
import 'package:ble91/app/demo.dart';
import 'package:ble91/app/model.dart';
import 'package:ble91/kernel/firmware_store.dart';
import 'package:ble91/kernel/kernel_link.dart';
import 'package:ble91/kernel/peer_store.dart';
import 'package:ble91/kernel/protocol.dart';
import 'package:ble91/main.dart';
import 'package:ble91/screens/shell.dart';
import 'package:ble91/ui/parts.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Çekirdek 0.1 gibi: ayar almaz.
class OldKernelState extends DemoState {
  OldKernelState({required super.link, required super.prefs, required super.store});
  @override
  Caps get caps => const Caps();
  @override
  Future<bool> writeSettings() async => false;
}

/// Çekirdek 0.2.0-dev6 gibi: ayar alır, tek alarm bilir.
class Dev6State extends DemoState {
  Dev6State({required super.link, required super.prefs, required super.store});
  @override
  Caps get caps => const Caps(settings: true, texts: true, dayDe: true);
}

/// 2F modülü susabilir: 'N' göndermez (eski modül ya da kayıp cevap gibi).
class MuteTotpLink extends DemoLink {
  MuteTotpLink({super.ready});
  bool mute = false;
  @override
  void totpCommand(List<int> d) {
    if (!mute) super.totpCommand(d);
  }
}

/// Saat kaydı silmiyor ('K' 'X' cevapsız): "Saati unut" notu.
class NoForgetLink extends MuteTotpLink {
  NoForgetLink({super.ready});
  @override
  Future<bool> forgetOnWatch() async => false;
}

/// Kod alanına yazar (görünmez TextField).
Future<void> enterCode(WidgetTester t, String code) async {
  await t.enterText(find.byType(TextField), code);
  await t.pump();
}

Future<(DemoState, Directory)> boot(
  WidgetTester t, {
  bool paired = true,
  bool oldKernel = false,
  bool dev6 = false,
  String locale = 'tr',
  MuteTotpLink? link,
}) async {
  t.view.physicalSize = const Size(390 * 3, 844 * 3);
  t.view.devicePixelRatio = 3;
  t.view.padding = const FakeViewPadding(top: 54 * 3, bottom: 34 * 3);
  addTearDown(t.view.reset);
  SharedPreferences.setMockInitialValues({'locale': locale});
  final prefs = await SharedPreferences.getInstance();
  final tmp = Directory.systemTemp.createTempSync('reollee');
  link ??= MuteTotpLink(ready: paired);
  final app = oldKernel
      ? OldKernelState(link: link, prefs: prefs, store: FirmwareStore(tmp))
      : dev6
      ? Dev6State(link: link, prefs: prefs, store: FirmwareStore(tmp))
      : DemoState(link: link, prefs: prefs, store: FirmwareStore(tmp));
  await t.runAsync(app.refreshWatch);
  await t.pumpWidget(Ble91App(app: app));
  await t.pump();
  return (app, tmp);
}

Future<void> end(WidgetTester t, Directory tmp) async {
  await t.pumpWidget(const SizedBox());
  await t.pump(const Duration(seconds: 2));
  tmp.deleteSync(recursive: true);
}

/// Dokun ve geçişin bitmesini bekle (solma 100 + 180 ms, yazma 900 ms).
Future<void> tap(WidgetTester t, String text, {Duration wait = const Duration(milliseconds: 50)}) async {
  final f = find.text(text);
  expect(f, findsWidgets, reason: 'ekranda yok: $text');
  await t.ensureVisible(f.first);
  await t.pump();
  await t.tap(f.first);
  await t.pump(wait);
  await t.pump(const Duration(milliseconds: 300));
}

Future<void> settle(WidgetTester t, [int ms = 1200]) async {
  for (var i = 0; i < ms ~/ 100; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

/// Ekran okuyucu etiketiyle bulunan parçaya dokun (önce görünür yere kaydır: sayfanın gövdesi kayar).
Future<void> tapLabel(WidgetTester t, String label) async {
  final f = find.bySemanticsLabel(label);
  await t.ensureVisible(f);
  await t.pump();
  await t.tap(f);
}

bool shows(String s) => find.text(s).evaluate().isNotEmpty || find.textContaining(s).evaluate().isNotEmpty;

void main() {
  setUpAll(() async {
    final loader = FontLoader('Overpass');
    for (final w in [400, 600, 700, 800, 900]) {
      loader.addFont(rootBundle.load('assets/fonts/Overpass-$w.ttf'));
    }
    await loader.load();
  });

  testWidgets('ilk açılış: ara, bul, 00, bL OPEn, kod, bağlandı, devam', (t) async {
    final (app, tmp) = await boot(t, paired: false);
    expect(shows('Saatini\nbağla'), isTrue);
    await tap(t, 'Saati ara');
    await settle(t, 3400);
    await settle(t, 600);
    expect(shows('Bulundu.'), isTrue);
    await settle(t, 2000);
    expect(shows('00’a\ngeç.'), isTrue);
    await tap(t, '00 göründü');
    await settle(t, 300);
    await tap(t, 'bL OPEn yazdı');
    await settle(t, 300);
    expect(shows('Bağlanıyor'), isTrue);
    await settle(t, 1200);
    expect(shows('Pencere\nkapalı.'), isTrue); // gösterimde pencere önce kapalı
    await settle(t, 2600);
    expect(shows('Kodu\nyaz.'), isTrue);
    await enterCode(t, '12345');
    await tap(t, 'Onayla'); // 5 hane: düğme basılmaz
    expect(shows('Kodu\nyaz.'), isTrue);
    await enterCode(t, '123456');
    await tap(t, 'Onayla');
    expect(shows('Doğru.\nA’ya bas.'), isTrue);
    expect(find.text('123456'), findsNothing); // alan onaylanınca silindi
    await settle(t, 2200);
    await settle(t, 1200);
    expect(shows('Bağlandı.'), isTrue);
    expect(app.paired, isTrue);
    expect(app.pairedWid, DemoLink.demoWid);
    await tap(t, 'Devam et');
    await settle(t, 300);
    expect(shows('Bağlı.'), isTrue);
    await end(t, tmp);
  });

  /// İlk açılışı kod adımına kadar yürür.
  Future<(DemoState, Directory)> toCode(WidgetTester t, {PairFail? fail}) async {
    final (app, tmp) = await boot(t, paired: false);
    (app.link as DemoLink)
      ..demoPairFail = fail
      ..demoWindowClosed = false;
    await tap(t, 'Saati ara');
    await settle(t, 4000);
    await settle(t, 2000);
    await tap(t, '00 göründü');
    await settle(t, 300);
    await tap(t, 'bL OPEn yazdı');
    await settle(t, 1600);
    return (app, tmp);
  }

  testWidgets('eşleşme: yanlış kod, tek hak, yeniden dene 2. adımdan', (t) async {
    final (app, tmp) = await toCode(t, fail: PairFail.wrongCode);
    expect(shows('Kodu\nyaz.'), isTrue);
    await enterCode(t, '000000');
    await tap(t, 'Onayla');
    await settle(t, 300);
    expect(shows('Kod\ntutmadı.'), isTrue);
    expect(shows('pencereyi kapattı'), isTrue);
    expect(app.paired, isFalse);
    await tap(t, 'Yeniden dene');
    expect(shows('Basılı\ntut.'), isTrue);
    await end(t, tmp);
  });

  testWidgets('eşleşme: eşleşti ama oturum kurulamadı, başarı sayılır', (t) async {
    final (app, tmp) = await toCode(t, fail: PairFail.pairedNoSession);
    await enterCode(t, '123456');
    await tap(t, 'Onayla');
    await settle(t, 2400);
    expect(shows('Eşleşti.'), isTrue);
    expect(app.paired, isTrue);
    expect(app.pairedWid, DemoLink.demoWid);
    expect(app.link.autoReconnect, isTrue);
    await settle(t, 5200); // yeniden bağlanma kuruldu (5 sn sonra), gösterim bağlantısı 2 sn'de bağlanır
    await settle(t, 2200);
    expect(app.connected, isTrue);
    await tap(t, 'Devam et');
    await settle(t, 300);
    expect(find.text('Eşleşti.'), findsNothing);
    await end(t, tmp);
  });

  testWidgets('eşleşme: kayıt yazılamadı, saatte bütün cihazları unut yolu', (t) async {
    final (app, tmp) = await toCode(t, fail: PairFail.storeWrite);
    await enterCode(t, '123456');
    await tap(t, 'Onayla');
    await settle(t, 2400);
    expect(find.text('Olmadı.'), findsOneWidget);
    expect(shows('kaydedilemedi'), isTrue);
    expect(shows('kodu onaylama'), isFalse); // kod zaten onaylandı
    expect(app.paired, isFalse);
    await end(t, tmp);
  });

  testWidgets('eşleşme: bağlantı koptu, M ve eski yazılım ihtimali', (t) async {
    final (app, tmp) = await boot(t, paired: false);
    (app.link as DemoLink).demoPairFail = PairFail.connection;
    await tap(t, 'Saati ara');
    await settle(t, 4000);
    await settle(t, 2000);
    await tap(t, '00 göründü');
    await settle(t, 300);
    await tap(t, 'bL OPEn yazdı');
    await settle(t, 1600);
    expect(find.text('Olmadı.'), findsOneWidget);
    expect(shows('kodu onaylama'), isTrue);
    await tap(t, 'Saatte eski yazılım olabilir');
    expect(shows('Eski\nyazılım.'), isTrue);
    await tap(t, 'bOOt yazdı');
    expect(shows('bOOt'), isTrue);
    await end(t, tmp);
  });

  testWidgets('eşleşme: kod adımında vazgeç, deneme iptal', (t) async {
    final (app, tmp) = await toCode(t);
    await enterCode(t, '123');
    await tap(t, 'Vazgeç');
    expect(shows('Saatini\nbağla'), isTrue);
    expect(app.link.pairPhase, PairPhase.idle);
    await end(t, tmp);
  });

  testWidgets('saat bu cihazı tanımıyor: yeniden eşleştir, vazgeç uygulamaya döner', (t) async {
    final (app, tmp) = await boot(t);
    app.link.error = KernelError.needsPairing;
    await app.link.disconnect(); // gösterim bağlantısı: yeniden denemez
    await t.pump();
    await settle(t, 300);
    expect(shows('Yeniden\neşleştir.'), isTrue);
    await tap(t, 'Eşleştir');
    await settle(t, 300);
    expect(shows('Aranıyor'), isTrue);
    await tap(t, 'Vazgeç');
    await settle(t, 300);
    expect(app.repairing, isFalse);
    expect(app.paired, isTrue);
    app.link.error = KernelError.authFailed;
    app.startRepair();
    app.endRepair();
    await settle(t, 300);
    expect(shows('anahtarını doğrulamadı'), isTrue);
    await end(t, tmp);
  });

  testWidgets('Saat: pil sayfası ve geri', (t) async {
    final (_, tmp) = await boot(t);
    await tap(t, 'Pil');
    expect(shows('124 gün'), isTrue);
    await tap(t, 'Geri');
    expect(shows('Bağlı.'), isTrue);
    await end(t, tmp);
  });

  testWidgets('Saat: şimdi ayarla, yazıldı', (t) async {
    final (_, tmp) = await boot(t);
    await tap(t, 'Saat ayarı');
    await tap(t, 'Şimdi ayarla');
    expect(shows('Yazılıyor'), isTrue);
    await settle(t, 1600);
    await settle(t, 600);
    expect(shows('Ayarlı.'), isTrue);
    expect(shows('Şimdi ayarla'), isTrue);
    await end(t, tmp);
  });

  testWidgets('Yüzler: Modlar\'dan tek işlemle ekle (yükle + menüye), ayar sayfası onay satırıyla, kaldır', (t) async {
    final (app, tmp) = await boot(t);
    await tap(t, 'Yüzler');
    await tap(t, 'Modlar');
    expect(shows('Mod ekle'), isFalse, reason: '"Mod ekle" düğmesi kalktı');
    await tap(t, '2F');
    expect(shows('Saatte\nyok.'), isTrue);
    await tap(t, 'İkinci menü');
    expect(shows('Ekleniyor'), isTrue);
    await settle(t, 1600);
    await settle(t, 600);
    expect(app.watch.byId('2F')?.where, Where.second, reason: 'tek işlem: yüklendi ve ikinci menünün sonuna girdi');
    expect(shows('İkinci menüye eklendi.'), isTrue, reason: 'ayar sayfası onay satırıyla açıldı');
    expect(shows('Menüye ekle'), isFalse);
    expect(shows('Menüden kaldır'), isTrue);
    await tap(t, 'Geri');
    expect(shows('İkinci\nmenüde.'), isTrue, reason: 'Geri modun sayfasına döner');
    await tap(t, 'Geri');
    expect(shows('2F'), isTrue);
    await tap(t, '2F');
    expect(shows('İkinci\nmenüde.'), isTrue);
    await tap(t, 'Saatten kaldır');
    expect(shows('Modu\nkaldır?'), isTrue);
    await tap(t, 'Saatten kaldır');
    await settle(t, 1600);
    await settle(t, 600);
    expect(app.watch.byId('2F'), isNull);
    expect(app.watch.catalog.contains('2F'), isTrue);
    await end(t, tmp);
  });

  testWidgets('Yüzler: ekran okuyucuyla yukarı taşı, hemen saate yazılır', (t) async {
    final (app, tmp) = await boot(t);
    await tap(t, 'Yüzler');
    expect(find.text('Sırayı değiştir'), findsNothing, reason: 'ayrı sıralama düğmesi yok');
    final node = t.getSemantics(find.bySemanticsLabel(RegExp(r'^Geri sayım')));
    final id = node.getSemanticsData().customSemanticsActionIds!.firstWhere((i) => CustomSemanticsAction.getAction(i)!.label == 'Yukarı taşı: Geri sayım');
    node.owner!.performAction(node.id, SemanticsAction.customAction, id);
    await t.pump();
    expect(app.watch.inMenu(Where.main).map((m) => m.id).toList(), ['saat', 'st', 'al', '00']);
    await settle(t, 1800);
    expect(app.watch.inMenu(Where.main).map((m) => m.id).toList(), ['saat', 'st', 'al', '00']);
    await end(t, tmp);
  });

  testWidgets('Alarmlar: ekle, günlerini seç, yaz, kapat, sil', (t) async {
    final (app, tmp) = await boot(t);
    await tap(t, 'Yüzler');
    await tap(t, 'Alarm');
    expect(shows('06:45'), isTrue);
    expect(shows('hafta içi'), isTrue);
    await tap(t, 'Alarm ekle');
    await t.tap(find.bySemanticsLabel('Saat: artır'));
    await t.pump(const Duration(milliseconds: 100));
    for (final d in ['Pazartesi', 'Salı', 'Çarşamba', 'Perşembe', 'Cuma']) {
      await t.tap(find.bySemanticsLabel(d));
      await t.pump(const Duration(milliseconds: 50));
    }
    expect(shows('hafta sonu'), isTrue);
    await tap(t, 'Hızlı');
    await tap(t, 'Saate yaz');
    await settle(t);
    final link = app.link as DemoLink;
    expect(link.alarms[2]!.bytes, [8, 0, WatchAlarm.weekend, 0xCA]);
    expect(shows('08:00'), isTrue);
    // listede kapat: yalnız o alarm değişir
    await t.tap(find.bySemanticsLabel('Kapalı').at(2));
    await settle(t);
    expect(link.alarms.map((a) => a?.on).toList(), [true, true, false, null, null, null]);
    await t.tap(find.text('08:00'));
    await settle(t, 400);
    await tap(t, 'Alarmı sil');
    await settle(t);
    expect(link.alarms[2], isNull);
    // saatin kendi alarmı silinemez
    await t.tap(find.text('07:30').last);
    await settle(t, 400);
    expect(shows('Alarmı sil'), isFalse);
    await end(t, tmp);
  });

  testWidgets('Geri sayım ve kronometre uygulamadan çalışır', (t) async {
    final (app, tmp) = await boot(t);
    await tap(t, 'Yüzler');
    await tap(t, 'Geri sayım');
    await settle(t, 300);
    await tap(t, '10');
    expect(app.watch.cm, 10);
    await tapLabel(t, 'Kronometre: Başlat');
    await settle(t, 300);
    expect(app.run!.swOn, isTrue);
    await tapLabel(t, 'Geri sayım: Başlat');
    await settle(t, 1500);
    expect(app.run!.cd, 1);
    await tapLabel(t, 'Geri sayım: Duraklat');
    await settle(t, 300);
    expect(app.run!.cd, 2);
    await tapLabel(t, 'Kronometre: Durdur');
    await settle(t, 300);
    await tapLabel(t, 'Kronometre: Sıfırla');
    await settle(t, 300);
    expect([app.run!.swOn, app.run!.swMs], [false, 0]);
    await tap(t, 'Geri');
    expect(app.watch.cm, 10); // başlatırken saate yazıldı
    await end(t, tmp);
  });

  testWidgets('Saati elle ayarla: otomatik ayar kapanır, geri açılabilir', (t) async {
    final (app, tmp) = await boot(t);
    await tap(t, 'Yüzler');
    await tap(t, 'Saat', wait: const Duration(milliseconds: 300));
    if (!shows('Saati elle ayarla')) {
      // "Saat" sekme adı da: yüz satırı listededir
      await tap(t, 'Yüzler');
      await t.tap(find.text('Saat').first);
      await settle(t, 400);
    }
    await tap(t, 'Saati elle ayarla');
    await t.tap(find.bySemanticsLabel('Yıl: artır'));
    await t.pump(const Duration(milliseconds: 100));
    await tap(t, 'Saate yaz');
    await settle(t);
    expect(app.autoTime, isFalse);
    expect(app.link.autoTime, isFalse);
    expect(app.prefs.getBool('autoTime'), isFalse);
    await tap(t, 'Otomatik');
    await settle(t, 1500);
    expect(app.link.autoTime, isTrue);
    await end(t, tmp);
  });

  testWidgets('Eski çekirdek: alarm saatini değiştir, yazmadan çık, eski değer kalır', (t) async {
    final (app, tmp) = await boot(t, dev6: true);
    await tap(t, 'Yüzler');
    await tap(t, 'Alarm');
    await tap(t, 'Alarm saatini değiştir');
    await t.tap(find.bySemanticsLabel('Saat: artır'));
    await t.pump(const Duration(milliseconds: 100));
    expect(app.watch.ah, 8);
    await tap(t, 'Geri');
    expect(app.watch.ah, 7);
    expect(shows('07:30'), isTrue);
    await end(t, tmp);
  });

  testWidgets('Kayıp ekranı: numara yaz', (t) async {
    final (app, tmp) = await boot(t);
    app.lostNumber = null;
    // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
    app.notifyListeners();
    await t.pump();
    await tap(t, 'Kayıp ekranına numara yaz');
    expect(shows('Numara?'), isTrue);
    await t.enterText(find.byType(TextField), '+00 79 000 00 00');
    await t.pump();
    await tap(t, 'Saate yaz');
    await settle(t, 1600);
    await settle(t, 600);
    expect(app.lostNumber, '+00 79 000 00 00');
    expect(shows('Kayıtlı.'), isTrue);
    await end(t, tmp);
  });

  // ── İkinci menü
  Future<void> openMode(WidgetTester t, DemoState app, String id, String name) async {
    app.watch.add(id);
    // ignore: invalid_use_of_protected_member, invalid_use_of_visible_for_testing_member
    app.notifyListeners();
    await tap(t, 'Yüzler');
    await tap(t, 'İkinci menü');
    await tap(t, name);
  }

  testWidgets('2F: otpauth bağlantısıyla hesap ekle (ad önerilir, önizleme notu engellemez), adı değiştir, sil', (t) async {
    final (app, tmp) = await boot(t);
    await openMode(t, app, '2F', '2FA kodları');
    expect(shows('Hesap\nyok.'), isTrue);
    expect(find.textContaining('L kodu gösterir', findRichText: true), findsOneWidget, reason: 'tuşlar anlatılır');
    expect(find.textContaining('ışığı yakar', findRichText: true), findsNothing, reason: '2F artık ışık yakmaz: ışık M basılıyken L');
    await tap(t, 'Hesap ekle');
    expect(shows('Anahtar?'), isTrue);
    await t.enterText(find.byType(TextField), 'kısa');
    await t.pump();
    await tap(t, 'Devam et');
    expect(shows('Anahtar?'), isTrue, reason: 'geçersiz anahtarla ilerlenmez');
    await t.enterText(find.byType(TextField), 'otpauth://totp/Nextcloud%20ki%C5%9Fisel:ben?secret=JBSWY3DPEHPK3PXP');
    await t.pump();
    await tap(t, 'Devam et');
    expect(shows('Saatteki\nad?'), isTrue);
    expect(t.widget<TextField>(find.byType(TextField)).controller!.text, 'Nextcl', reason: 'bağlantıdaki addan ilk 6 izinli karakter');
    expect(find.bySemanticsLabel('Saatte: Nextcl'), findsOneWidget, reason: 'saat önizlemesi');
    expect(find.textContaining('Saatte farklı görünebilir: N, x.', findRichText: true), findsOneWidget, reason: '1. hanede N = n, 3. hanede x = H');
    await t.enterText(find.byType(TextField), '');
    await t.enterText(find.byType(TextField), 'Tü.7Ab9cd'); // ü ve . girmez, 6'dan sonrası kesilir
    await t.pump();
    expect(t.widget<TextField>(find.byType(TextField)).controller!.text, 'T7Ab9c');
    expect(find.textContaining('Saatte farklı görünebilir: T, A.', findRichText: true), findsOneWidget);
    await t.enterText(find.byType(TextField), 'TaTa');
    await t.pump();
    expect(find.textContaining('Saatte farklı görünebilir: T.', findRichText: true), findsOneWidget);
    await tap(t, 'Saate yaz'); // not yazmayı engellemez
    await settle(t, 1600);
    await settle(t, 600);
    expect(app.watch.totp.single.label, 'TaTa');
    expect(app.watch.totp.single.name, 'Nextcloud kişisel');
    expect(shows('1 hesap.'), isTrue);
    await tap(t, 'Nextcloud kişisel');
    expect(find.text('Saatteki ad'), findsOneWidget);
    await tap(t, 'Saatteki adı değiştir');
    expect(shows('Yeni ad?'), isTrue);
    expect(t.widget<TextField>(find.byType(TextField)).controller!.text, 'TaTa', reason: 'alan saatteki adla dolu');
    await t.enterText(find.byType(TextField), ' Next ');
    await t.pump();
    await tap(t, 'Saate yaz');
    await settle(t, 1000);
    await settle(t, 600);
    expect(app.watch.totp.single.label, 'Next', reason: 'kenar boşlukları kırpılır');
    expect(app.watch.totp.single.name, 'Nextcloud kişisel', reason: 'uzun ad yalnız telefonda, değişmez');
    expect(find.text('Next'), findsWidgets);
    await tap(t, 'Saatten sil');
    expect(shows('Hesabı\nsil?'), isTrue);
    await tap(t, 'Saatten sil');
    await settle(t, 1600);
    await settle(t, 600);
    expect(app.watch.totp, isEmpty);
    expect(shows('Hesap\nyok.'), isTrue);
    await end(t, tmp);
  });

  testWidgets('2F: boş ad yazılmaz; ad değiştirme yazılamazsa yeniden denemede alan yazılanla dolu, anahtar bellekte yok', (t) async {
    final (app, tmp) = await boot(t);
    app.watch.totp.add(TotpAccount('GH', 'GH', DateTime(2026, 11, 3)));
    await openMode(t, app, '2F', '2FA kodları');
    await tap(t, 'GH');
    await tap(t, 'Saatteki adı değiştir');
    await t.enterText(find.byType(TextField), '   ');
    await t.pump();
    expect(t.widget<Cta>(find.byType(Cta)).onTap, isNull, reason: 'boş ad');
    await t.enterText(find.byType(TextField), 'GitHub');
    await t.pump();
    final link = app.link as MuteTotpLink;
    link.mute = true; // saat 'N' ile adı bildirmez: yazılmamış sayılır
    await tap(t, 'Saate yaz');
    await settle(t, 2600);
    await settle(t, 600);
    link.mute = false;
    expect(shows('Olmadı.'), isTrue);
    expect(app.link.isReady, isTrue);
    expect(app.watch.totp.single.label, 'GH');
    await tap(t, 'Yeniden dene');
    expect(shows('Yeni ad?'), isTrue);
    expect(t.widget<TextField>(find.byType(TextField)).controller!.text, 'GitHub');
    final shell = t.state<ShellState>(find.byType(AppShell));
    expect(shell.totpSecret, isNull, reason: 'ad değiştirmede anahtar yok');
    expect(shell.keyText, isNull);
    await tap(t, 'Saate yaz');
    await settle(t, 1000);
    await settle(t, 600);
    expect(app.watch.totp.single.label, 'GitHub');
    expect(app.watch.totp.single.name, 'GitHub', reason: 'uzun ad eski adla aynıydı: birlikte değişir');
    await end(t, tmp);
  });

  testWidgets('Ht: A tuşuna istek kaydet, telefonda kalır, boşalt', (t) async {
    final (app, tmp) = await boot(t);
    await openMode(t, app, 'Ht', 'Telefondan istek');
    expect(shows('Boş.'), isTrue);
    await tap(t, 'A');
    expect(shows('İstek?'), isTrue);
    await t.enterText(find.byType(TextField), 'ev.local/isik');
    await t.pump();
    await tap(t, 'POST');
    await tap(t, 'Kaydet');
    expect(shows('1 istek.'), isTrue);
    expect(app.httpButtons[0].url, 'https://ev.local/isik');
    expect(app.httpButtons[0].post, isTrue);
    expect(app.prefs.getString('ht0'), isNotNull);
    await tap(t, 'A');
    await tap(t, 'Tuşu boşalt');
    expect(shows('Boş.'), isTrue);
    expect(app.httpButtons[0].empty, isTrue);
    await end(t, tmp);
  });

  testWidgets('HA: anahtar üret, yenisini üret', (t) async {
    final (app, tmp) = await boot(t);
    await openMode(t, app, 'HA', 'Home Assistant');
    expect(shows('Anahtar\nyok.'), isTrue);
    await tap(t, 'Anahtar üret');
    await settle(t, 1600);
    await settle(t, 600);
    final k1 = app.haKey;
    expect(k1, matches(RegExp(r'^[0-9a-f]{32}$')));
    expect(shows('Anahtar.'), isTrue);
    await tap(t, 'Yeni anahtar üret');
    expect(shows('Yeni\nanahtar?'), isTrue);
    await tap(t, 'Yeni anahtar üret');
    await settle(t, 1600);
    await settle(t, 600);
    expect(app.haKey, isNot(k1));
    await end(t, tmp);
  });

  testWidgets('PL: saat telefonu çaldırır, Sustur önceki ekrana döner', (t) async {
    final (app, tmp) = await boot(t);
    await tap(t, 'Ayarlar');
    app.startRing();
    await settle(t, 600);
    expect(shows('Çalıyor.'), isTrue);
    await tap(t, 'Sustur');
    expect(app.ringing, isFalse);
    expect(shows('Ayarlar'), isTrue);
    await end(t, tmp);
  });

  testWidgets('Çekirdek 0.1: ikinci menü yüzü de "Yazılım eski." gösterir', (t) async {
    final (app, tmp) = await boot(t, oldKernel: true);
    await openMode(t, app, 'PL', 'Telefon - laptop');
    expect(shows('Yazılım\neski.'), isTrue);
    await end(t, tmp);
  });

  testWidgets('Ayarlar: koyu tema, dil listesi (İngilizce, Almanca, telefonun dili)', (t) async {
    final (app, tmp) = await boot(t);
    await tap(t, 'Ayarlar');
    await tap(t, 'Koyu');
    expect(app.theme, 1);
    await tap(t, 'Uygulama dili');
    // "Telefonun dili" satırının değeri de telefonun dilinin adıdır (testte English): dil satırı sonuncusu
    await t.tap(find.text('English').last);
    await t.pump(const Duration(milliseconds: 300));
    await settle(t, 300);
    expect(app.locale, 'en');
    expect(app.localePref, 'en');
    expect(shows('English.'), isTrue); // başlık seçilen dilin kendi adı
    expect(shows('Settings'), isTrue); // geri bağlantısı
    expect(shows('Ayarlar'), isFalse);
    await tap(t, 'Deutsch');
    await settle(t, 300);
    expect(app.locale, 'de');
    expect(shows('Deutsch.'), isTrue);
    await tap(t, 'Telefonsprache'); // ekran Almanca
    await settle(t, 300);
    expect(app.localePref, 'system');
    await end(t, tmp);
  });

  testWidgets('Ayarlar: saate ulaşılamazsa not, sonra unutur ve kaydı siler', (t) async {
    final (app, tmp) = await boot(t, link: NoForgetLink(ready: true));
    final peers = PeerStore(Directory('${tmp.path}/peers'));
    app.link.peers = peers;
    const wid = '0123456789abcdef';
    await t.runAsync(() => peers.put([1, 35, 69, 103, 137, 171, 205, 239], List.filled(8, 7), List.filled(32, 9)));
    app.link.onPaired!(wid);
    await tap(t, 'Ayarlar');
    await tap(t, 'Saati unut');
    await tap(t, 'Saati unut');
    await settle(t, 400);
    expect(shows('Saat\nbiliyor.'), isTrue);
    expect(app.paired, isTrue); // not okunana kadar hiçbir şey silinmedi
    await tap(t, 'Devam et');
    for (var i = 0; i < 10 && app.paired; i++) {
      // kayıt dosyası gerçek dosya işlemiyle silinir
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await t.pump();
    }
    await settle(t, 400);
    expect(app.paired, isFalse);
    expect(app.pairedWid, isNull);
    expect(peers.get([1, 35, 69, 103, 137, 171, 205, 239]), isNull);
    expect(shows('Saatini\nbağla'), isTrue);
    await end(t, tmp);
  });

  testWidgets('Ayarlar: saati unut, ilk açılışa döner', (t) async {
    final (app, tmp) = await boot(t);
    await tap(t, 'Ayarlar');
    await tap(t, 'Saati unut');
    expect(shows('Saati\nunut?'), isTrue);
    await tap(t, 'Saati unut');
    await settle(t, 700);
    await settle(t, 400);
    expect(app.paired, isFalse);
    expect(shows('Saatini\nbağla'), isTrue);
    await end(t, tmp);
  });

  testWidgets('Çekirdek 0.1: yüz ayarı yerine "Yazılım eski."', (t) async {
    final (_, tmp) = await boot(t, oldKernel: true);
    await tap(t, 'Yüzler');
    await tap(t, 'Alarm');
    expect(shows('Yazılım\neski.'), isTrue);
    await tap(t, 'Geri');
    await tap(t, 'Modlar');
    await tap(t, 'Kayıp ekranı');
    expect(shows('Kayıpken.'), isTrue);
    await tap(t, 'Mod ayarları');
    expect(shows('Kayıtlı.'), isTrue);
    await end(t, tmp);
  });
}
