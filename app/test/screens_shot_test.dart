// Her ekranı 390×844 (iPhone, durum çubuğu 54, alt çizgi 34) PNG'ye çevirir.
// Çalıştırma: flutter test test/screens_shot_test.dart --dart-define=SHOT_DIR=/bir/klasör [--dart-define=SHOT_LANG=en] [--dart-define=SHOT_THEME=dark]
// SHOT_DIR verilmezse ekranlar yalnız çizilir (taşma ve hata denetimi), dosya yazılmaz.
// --dart-define=SHOT_MAC=true: Mac penceresi (varsayılan 312 × 640, çentik yok, platform macOS).
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show debugDefaultTargetPlatformOverride;
import 'package:flutter/material.dart' hide Tab;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ble91/app/app_state.dart';
import 'package:ble91/app/app_update.dart';
import 'package:ble91/app/author_book.dart';
import 'package:ble91/app/bundled_foreign.dart';
import 'package:ble91/app/demo.dart';
import 'package:ble91/app/lcd_font.dart';
import 'package:ble91/app/licences.dart';
import 'package:ble91/app/mac_lock.dart';
import 'package:ble91/app/model.dart';
import 'package:ble91/kernel/ble_fault.dart';
import 'package:ble91/kernel/firmware_store.dart';
import 'package:ble91/kernel/kernel_link.dart';
import 'package:ble91/kernel/module_import.dart';
import 'package:ble91/kernel/module_manifest.dart';
import 'package:ble91/kernel/protocol.dart';
import 'package:ble91/l10n/app_localizations.dart';
import 'package:ble91/main.dart';
import 'package:ble91/screens/pair.dart';
import 'package:ble91/screens/shell.dart';
import 'package:ble91/ui/desk_scale.dart';
import 'package:ble91/ui/lcd.dart' show chip;
import 'package:ble91/ui/page.dart' show ChoiceRow;
import 'package:shared_preferences/shared_preferences.dart';

import 'support/open_file.dart' show vectorOpenFile;

const shotDir = String.fromEnvironment('SHOT_DIR');
const lang = String.fromEnvironment('SHOT_LANG', defaultValue: 'tr');
const dark = String.fromEnvironment('SHOT_THEME') == 'dark';
const mac = bool.fromEnvironment('SHOT_MAC');

Future<void> loadFonts() async {
  final loader = FontLoader('Overpass');
  for (final w in [400, 600, 700, 800, 900]) {
    loader.addFont(rootBundle.load('assets/fonts/Overpass-$w.ttf'));
  }
  await loader.load();
}

class Case {
  Case(
    this.name, {
    this.start,
    this.pair,
    this.ready = true,
    this.setup,
    this.init,
    this.pending = false,
    this.found,
    this.board,
    this.after,
    this.size = const Size(390, 844),
    this.textScale = 1,
    this.keyboard = 0,
    this.dev19 = false,
    this.dev20 = false,
    this.ysAnswer,
  });

  /// Saat yazılımı dev20 gibi: başka yazarın modunun ayarlarını almaz (Faz 8).
  final bool dev20;

  /// Verilirse gösterim saati ayar yazmasına ('Y' 'S') hep bunu der (busy, full).
  final SettingsWrite? ysAnswer;

  /// Saat yazılımı dev19 gibi: dosyadan eklenen modun adı ve yazarı saatten okunamaz ('Y' 'I' yok).
  final bool dev19;

  /// Telefonun boyu (mantıksal piksel), yazı büyütmesi, açık klavyenin yüksekliği.
  final Size size;
  final double textScale;
  final double keyboard;
  final String name;
  final String? start;
  final PairStep? pair;
  final bool ready;
  final bool pending;
  final void Function(DemoState s, DemoLink l)? setup;
  final void Function(ShellState s)? init;
  final List<FoundWatch>? found;
  final String? board;

  /// Açıldıktan sonra (alana yazmak gibi).
  final Future<void> Function(WidgetTester t)? after;
}

/// Bağlantı günlüğü sayfası için örnek dosya içeriği (gerçek biçim: lib/kernel/link_log.dart). Sayfa satırları
/// göstermez; içerik yalnız "dolu" halin düğmelerini açar.
const sampleLinkLog = '''2026-12-23 14:02:11.204  Uygulama açıldı: BLE91 0.2.0, macos Version 26.2
2026-12-23 14:02:11.390  Durum: idle -> scanning
2026-12-23 14:02:11.391  Tarama isteniyor (ilk uyan cihaz, en çok 15 sn)
2026-12-23 14:02:12.877  Tarama bitti (1486 ms): uyan BLE91 3f2a9c1e-77b0-4d1a-9e55-0c1b2d3e4f50 -61 dBm; görülen: BLE91 3f2a9c1e-77b0-4d1a-9e55-0c1b2d3e4f50 -61 dBm
2026-12-23 14:02:12.879  Durum: scanning -> connecting
2026-12-23 14:02:12.880  Bağlanılıyor: 3f2a9c1e-77b0-4d1a-9e55-0c1b2d3e4f50 (autoConnect false, süre 20 sn)
2026-12-23 14:02:13.412  BLE 3f2a9c1e-77b0-4d1a-9e55-0c1b2d3e4f50: bağlandı
2026-12-23 14:02:13.655  Durum: connecting -> securing
2026-12-23 14:02:13.731  Selam: sürüm 0.2.0-dev17, wid 90ea3aafa19b792e, pencere kapalı, oturum bayrağı 0
2026-12-23 14:02:13.733  Oturum kuruluyor (A1/A2)
2026-12-23 14:02:14.020  Durum: securing -> ready
2026-12-23 14:02:14.021  Bağlandı (şifreli): 0.2.0-dev17, pil 2980 mV
2026-12-23 14:40:02.118  BLE 3f2a9c1e-77b0-4d1a-9e55-0c1b2d3e4f50: koptu (tür connectionTimeout, yerel kod 6)
2026-12-23 14:40:02.120  Bağlantı kesildi: 3f2a9c1e-77b0-4d1a-9e55-0c1b2d3e4f50 (saat ya da sistem kopardı); bağlantı nesnesi kapatılıyor
2026-12-23 14:40:02.121  Durum: ready -> idle
''';

void addSecond(DemoState s) {
  for (final c in ['PL', '2F', 'Ht']) {
    s.watch.add(c);
  }
}

void accounts(DemoState s) => s.watch.totp
  ..add(TotpAccount('GitHub', 'GitHub', DateTime(2026, 11, 3)))
  ..add(TotpAccount('CF', 'Cloudflare', DateTime(2026, 12, 12))); // eski uygulamanın yazdığı 2 harfli ad

void requests(DemoState s) => s
  ..setHttpButton(0, const HttpButton(url: 'https://ev.local/isik'))
  ..setHttpButton(1, const HttpButton(url: 'https://ev.local/kapi', post: true));

void haKey(DemoState s) {
  s.prefs.setString('haKey', '5f3a9c210b7e44d8a1c62e907f15b3d4');
  s.pairedId = 'AA:BB:CC:DD:4F:2A';
}

/// Dosyadan eklenen mod (taslaktaki örnek): saatte yuva 9'da "dE"; dev19'da adı ve yazar etiketi bilinmez.
void foreignDe(DemoState s, {Where where = Where.second, bool info = true}) {
  final id = foreignId(kDemoForeignUid);
  // etiket: saatteki parmak izi "3H8C2n 9E0r6G" (uydurma)
  s.watch.foreign[id] = ForeignInfo(
    slot: 9,
    uid: kDemoForeignUid,
    time: 1766000000,
    label: info ? 'dE' : null,
    tag: info ? Uint8List.fromList(const [0x3C, 0x79, 0x2E, 0x8A, 0x0F, 0x6B, 0, 0]) : null,
  );
  s.watch.modes.add(s.watch.foreignMode(id, where));
}

/// Denetim sayfasının örnek dosyası (taslaktaki değerler; uydurma parmak izleri).
ImportPreview preview({AuthorStatus author = AuthorStatus.newAuthor, bool update = false, OpenCheck check = OpenCheck.ok, OpenFault? blocked}) => ImportPreview(
  label: check == OpenCheck.magic ? '' : 'dE',
  size: 2458,
  watchFp: '3H8C2n 9E0r6G',
  fullFp: '5f3a 9c21 0b7e 44d8 a1c6 2e90 7f15 b3d4 8e07 c2d9 61fa 0b3e 9d44 27c1 e5a8 3f60',
  author: author,
  update: update,
  check: check,
  blocked: blocked,
);

/// İkinci menüyü doldurur (6/6): beş mod ve bir uydurma mod.
void secondFull(DemoState s) {
  for (final c in ['PL', '2F', 'Ht', 'HA', '8']) {
    s.watch.add(c);
  }
  s.watch.modes.add(Mode(id: 'x0', chip: (_) => 'x0', name: (_) => 'x0', where: Where.second, added: true));
}

/// Saat yazılımı dev20: başka yazarın modunun ayarları yok (Faz 8 eski saat).
class Dev20Demo extends DemoState {
  Dev20Demo({required super.link, required super.prefs, required super.store});
  @override
  Caps get caps =>
      const Caps(settings: true, texts: true, dayDe: true, alarms: true, lostSwitch: true, quietOff: true, owner: true, openImport: true, moduleInfo: true);
}

/// Ayar yazmasına hep aynı cevabı veren gösterim saati.
class AnswerLink extends DemoLink {
  AnswerLink({super.ready, required this.answer});
  final SettingsWrite answer;
  @override
  Future<SettingsWrite> writeModSettings(int slot, Uint8List v) async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    return answer;
  }
}

class Dev19Demo extends DemoState {
  Dev19Demo({required super.link, required super.prefs, required super.store});
  @override
  Caps get caps => const Caps(settings: true, texts: true, dayDe: true, alarms: true, lostSwitch: true, quietOff: true, owner: true, openImport: true);
}

/// Sahip kartı: örnek (uydurma) veri.
const ownerSample = OwnerCard(name: 'Emek Suna', mail: 'emek@example.org', phone: '+00 12 345 67 89');
const ownerLong = OwnerCard(
  name: 'Emek Suna Kaya-Öztürkoğlu Yılmazer',
  mail: 'emek.suna.kaya.ozturkoglu@uzun-alan-adi.example',
  phone: '+00 12 345 67 89 01 23',
);

const release91 = AppRelease(version: '0.9.1', file: 'BLE91-0.9.1.apk', size: 58200000, sha256: '');

final cases = <Case>[
  Case('home'),
  // Sahip kartı (dev19): açılış ekranında kart (üç satır, yalnız ad, yalnız telefon, uzun satırlar), boşken "Sahiplik ekle"
  Case('home_sahip', setup: (s, _) => s.owner = ownerSample),
  Case('home_sahip_ad', setup: (s, _) => s.owner = const OwnerCard(name: 'Emek Suna')),
  Case('home_sahip_tel', setup: (s, _) => s.owner = const OwnerCard(phone: '+00 12 345 67 89')),
  Case('home_sahip_uzun', setup: (s, _) => s.owner = ownerLong),
  Case('home_sahip_kucuk', size: const Size(320, 568), setup: (s, _) => s.owner = ownerSample),
  Case('home_sahip_buyuk_yazi', textScale: 1.6, setup: (s, _) => s.owner = ownerSample),
  Case(
    'home_sahip_numara_yok',
    setup: (s, _) => s
      ..owner = ownerSample
      ..lostNumber = null,
  ),
  Case('home_sahip_bagli_degil', ready: false, setup: (s, _) => s.owner = ownerSample),
  Case(
    'home_sahip_araniyor',
    ready: false,
    setup: (s, l) {
      s.owner = ownerSample;
      l.state = KernelState.scanning;
    },
  ),
  Case('owner_bos', start: 'owner'),
  Case('owner_dolu', start: 'owner', setup: (s, _) => s.owner = ownerSample),
  Case('owner_uzun', start: 'owner', setup: (s, _) => s.owner = ownerLong),
  Case('owner_yaziliyor', start: 'owner', setup: (s, _) => s.owner = ownerSample, init: (s) => s.busy = true),
  Case('owner_klavye', start: 'owner', keyboard: 336, setup: (s, _) => s.owner = ownerSample, after: (t) => t.tap(find.byType(TextField).last)),
  Case('owner_hata', start: 'owner', after: (t) => t.enterText(find.byType(TextField).first, 'Emek\u202ESuna')),
  Case('owner_se', start: 'owner', size: const Size(375, 667), setup: (s, _) => s.owner = ownerSample),
  Case('owner_kucuk', start: 'owner', size: const Size(320, 568), setup: (s, _) => s.owner = ownerSample),
  Case('owner_buyuk_yazi', start: 'owner', textScale: 1.6, setup: (s, _) => s.owner = ownerSample),
  Case('owner_bagli_degil', start: 'owner', ready: false, setup: (s, _) => s.owner = ownerSample),
  // saati bulan kişi: e-posta ve telefon düz yazı, düğme yok (ilk_owned eşleşme adımları döngüsünden gelir)
  Case(
    'ilk_owned_adsiz',
    pair: PairStep.owned,
    ready: false,
    setup: (s, _) => s.foundOwner = const OwnerCard(mail: 'emek@example.org'),
  ),
  Case('ilk_owned_uzun', pair: PairStep.owned, ready: false, setup: (s, _) => s.foundOwner = ownerLong),
  Case('ilk_owned_se', pair: PairStep.owned, ready: false, size: const Size(375, 667), setup: (s, _) => s.foundOwner = ownerSample),
  Case('ilk_owned_buyuk_yazi', pair: PairStep.owned, ready: false, textScale: 1.3, setup: (s, _) => s.foundOwner = ownerSample),
  Case('home_numara_yok', setup: (s, _) => s.lostNumber = null),
  Case('home_yeni_yazilim', pending: true),
  Case(
    'home_pil_az',
    setup: (s, l) => l
      ..batteryPct = 8
      ..batteryDays = 6,
  ),
  Case('home_bagli_degil', ready: false),
  Case('home_araniyor', ready: false, setup: (s, l) => l.state = KernelState.scanning),
  Case('home_boot', ready: false, setup: (s, _) => s.bootSeen = true),
  Case('homehelp', start: 'homehelp', ready: false),
  Case('async', start: 'async'),
  Case('pil', start: 'pil'),
  Case('upnone', start: 'upnone'),
  Case('asaat', start: 'asaat'),
  Case('upready', start: 'upready', pending: true),
  Case('homeupdate', pending: true),
  Case('upnoneupdate', start: 'upnone', pending: true),
  // Uygulamanın yeni sürümü (guncelle.dart)
  Case('home_uygulama', setup: (s, _) => s.demoRelease = release91),
  Case('upnone_uygulama', start: 'upnone', setup: (s, _) => s.demoRelease = release91),
  Case('upnone_ikisi', start: 'upnone', pending: true, setup: (s, _) => s.demoRelease = release91),
  Case('upnone_uygulama_bagli_degil', start: 'upnone', ready: false, setup: (s, _) => s.demoRelease = release91),
  Case('upnone_kontrol', start: 'upnone', init: (s) => s.busy = true),
  Case('upnone_hata', start: 'upnone', init: (s) => s.inlineErr = lookupAppLocalizations(Locale(lang)).appCheckFail),
  Case('upnone_hata_kucuk', start: 'upnone', size: const Size(320, 568), init: (s) => s.inlineErr = lookupAppLocalizations(Locale(lang)).appCheckFail),
  for (final (n, w) in [('android', AppInstallWay.install), ('mac', AppInstallWay.page), ('iphone', AppInstallWay.computer)])
    Case('uanew_$n', start: 'uanew', setup: (s, _) => (s.demoRelease = release91, s.installWay = w)),
  Case('uadown', start: 'uadown', init: (s) => s.progress = 0.42),
  Case('uainst', start: 'uainst'),
  Case('uainst_kucuk', start: 'uainst', size: const Size(320, 568)),
  Case('uainst_buyuk_yazi', start: 'uainst', textScale: 1.6),
  for (final f in [UpdateFault.network, UpdateFault.badFile, UpdateFault.space, UpdateFault.refused])
    Case('uafail_${f.name}', start: 'uafail', init: (s) => s.appFault = f),
  Case('uprun', start: 'uprun', init: (s) => s.progress = 0.42),
  Case('updone', start: 'updone'),
  Case('upfail', start: 'upfail', ready: false),
  Case('upfail_ollee', start: 'upfail', ready: false, setup: (s, _) => s.returnHalfway = true),
  Case('upfail_ollee_se', start: 'upfail', ready: false, size: const Size(320, 568), setup: (s, _) => s.returnHalfway = true),
  Case('uprefused', start: 'uprefused'),
  Case('upoff', start: 'upoff'),
  Case(
    'upoff_android',
    start: 'upoff',
    setup: (s, _) {
      s.olleeSource = true;
      s.demoRestore = false;
    },
  ),
  Case('upoffdone', start: 'upoffdone'),
  Case('upbad', start: 'upbad'),
  Case('yuzler', start: 'yuzler'),
  Case('yuzler2_bos', start: 'yuzler2'),
  Case('yuzler2_dolu', start: 'yuzler2', setup: (s, _) => addSecond(s)),
  Case('modlar', start: 'modlar', setup: (s, _) => addSecond(s)),
  Case(
    'yuzler2_uzun_adlar',
    start: 'yuzler2',
    setup: (s, _) {
      for (final c in ['PL', 'HA', '8', 'Ht']) {
        s.watch.add(c);
      }
    },
  ),
  Case('yuzler2_tek', start: 'yuzler2', setup: (s, _) => s.watch.add('8')),
  Case('yuzler_kucuk', start: 'yuzler', size: const Size(320, 568)),
  Case('yuzler_buyuk_yazi', start: 'yuzler', textScale: 1.6),
  Case('yuzler2_bagli_degil', start: 'yuzler2', ready: false, setup: (s, _) => addSecond(s)),
  Case('modyer', start: 'modyer', init: (s) => s.curMode = 'al'),
  Case('modyer_00', start: 'modyer', init: (s) => s.curMode = '00'),
  Case('modyer_eklenen', start: 'modyer', setup: (s, _) => addSecond(s), init: (s) => s.curMode = 'PL'),
  Case('modsil', start: 'modsil', setup: (s, _) => addSecond(s), init: (s) => s.curMode = 'PL'),
  // Mod ekleme: saatte olmayan modun sayfası (Yer: Ana / İkinci), dolu menü ve iki menü doluyken, eklenirken, eklenince
  Case('modyer_yok', start: 'modyer', init: (s) => s.curMode = '2F'),
  Case('modyer_yok_dolu', start: 'modyer', setup: (s, _) => s.watch.add('PL', Where.main), init: (s) => s.curMode = '2F'),
  Case(
    'modyer_yok_iki_dolu',
    start: 'modyer',
    setup: (s, _) {
      s.watch.add('PL', Where.main);
      for (final id in ['x0', 'x1', 'x2', 'x3', 'x4', 'x5']) {
        s.watch.modes.add(Mode(id: id, chip: (_) => id, name: (_) => id, where: Where.second, added: true));
      }
    },
    init: (s) => s.curMode = 'Ht',
  ),
  Case(
    'modyer_ekleniyor',
    start: 'modyer',
    init: (s) => s
      ..curMode = 'HA'
      ..busy = true
      ..busyText = lookupAppLocalizations(Locale(lang)).statusAdding,
  ),
  Case(
    'modyer_ekleniyor_yuzde',
    start: 'modyer',
    init: (s) => s
      ..curMode = 'HA'
      ..busy = true
      ..busyText = lookupAppLocalizations(Locale(lang)).statusAdding
      ..addProgress = 0.4,
  ),
  Case(
    'fbu_eklendi',
    start: 'fbu',
    setup: (s, _) => s.watch.add('PL', Where.main),
    init: (s) => s
      ..up = 'modyer'
      ..curMode = 'PL'
      ..addedNote = lookupAppLocalizations(Locale(lang)).addedToMain
      ..addedAt = 'fbu',
  ),
  Case(
    'f2f_eklendi',
    start: 'f2f',
    setup: (s, _) => s.watch.add('2F', Where.second),
    init: (s) => s
      ..up = 'modyer'
      ..curMode = '2F'
      ..addedNote = lookupAppLocalizations(Locale(lang)).addedToSecond
      ..addedAt = 'f2f',
  ),
  Case(
    'modyer_eklendi',
    start: 'modyer',
    setup: (s, _) => s.watch.add('8', Where.second),
    init: (s) => s
      ..curMode = '8'
      ..addedNote = lookupAppLocalizations(Locale(lang)).addedToSecond
      ..addedAt = 'modyer',
  ),
  Case('yuzler_dolu', start: 'yuzler', setup: (s, _) => s.watch.add('PL', Where.main)),
  // listenin sonu: sabit SET, +1 kayıp ekranı ve Modlar'a yönlendiren cümle
  Case('yuzler_alt', start: 'yuzler', after: (t) => t.drag(find.byType(Scrollable).first, const Offset(0, -800))),
  Case('modyer_kapali', start: 'modyer', setup: (s, _) => s.watch.add('2F', Where.off), init: (s) => s.curMode = '2F'),
  // durmuş modül (çöktü ya da bozuk): menüde silik, yer tutar; "Durdu" sayfası
  Case(
    'yuzler_durdu',
    start: 'yuzler',
    setup: (s, _) => s.watch
      ..add('PL', Where.main)
      ..stopped.add('PL'),
  ),
  Case(
    'modyer_durdu',
    start: 'modyer',
    setup: (s, _) => s.watch
      ..add('PL', Where.main)
      ..stopped.add('PL'),
    init: (s) => s.curMode = 'PL',
  ),
  Case(
    'modlar_durdu',
    start: 'modlar',
    setup: (s, _) => s.watch
      ..add('8', Where.off)
      ..stopped.add('8'),
  ),
  // kapalı AL, ST (dev18: susar) ve PL (geride kaldı uyarısı çalışmaz)
  Case('modyer_al_kapali', start: 'modyer', setup: (s, _) => s.watch.place(s.watch.byId('al')!, Where.off), init: (s) => s.curMode = 'al'),
  Case('modyer_st_kapali', start: 'modyer', setup: (s, _) => s.watch.place(s.watch.byId('st')!, Where.off), init: (s) => s.curMode = 'st'),
  Case('fst_kapali', start: 'fst', setup: (s, _) => s.watch.place(s.watch.byId('st')!, Where.off), init: (s) => s.up = 'modyer'),
  Case(
    'fst_kapali_ret',
    start: 'fst',
    setup: (s, _) => s.watch.place(s.watch.byId('st')!, Where.off),
    init: (s) => s.inlineErr = lookupAppLocalizations(Locale(lang)).runStOffInline,
  ),
  Case('modyer_pl_kapali', start: 'modyer', setup: (s, _) => s.watch.add('PL', Where.off), init: (s) => s.curMode = 'PL'),
  Case('fbu_kapali', start: 'fbu', setup: (s, _) => s.watch.add('PL', Where.off), init: (s) => s.up = 'modyer'),
  Case('fsaat', start: 'fsaat'),
  Case('fal', start: 'fal'),
  Case('fal_kapali', start: 'fal', setup: (s, l) => s.watch.setAlarms(l.alarms = [for (final a in l.alarms) a?.copy(on: false)])),
  Case(
    'fal_dolu',
    start: 'fal',
    setup: (s, l) => s.watch.setAlarms(
      l.alarms = [
        for (var i = 0; i < 6; i++) WatchAlarm(h: 6 + i, m: 5 * i, days: [127, 62, 65, 0, 42, 85][i], on: i.isEven),
      ],
    ),
  ),
  Case('falbir_yeni', start: 'falbir', init: (s) => s.alSlot = null),
  Case(
    'falbir',
    start: 'falbir',
    init: (s) => s
      ..alSlot = 1
      ..alDraft = const WatchAlarm(h: 6, m: 45, days: 85, tune: 3),
  ),
  Case('falbir_kucuk', start: 'falbir', size: const Size(320, 568), init: (s) => s.alSlot = 1),
  Case('falbir_buyuk_yazi', start: 'falbir', textScale: 1.6, init: (s) => s.alSlot = 1),
  Case('fal_kucuk', start: 'fal', size: const Size(320, 568)),
  Case('fsaatset', start: 'fsaatset', init: (s) => s.tmDraft = DateTime(2026, 9, 30, 14, 32)),
  Case('fsaat_elle', start: 'fsaat', setup: (s, _) => s.autoTime = false),
  Case('async_elle', start: 'async', setup: (s, _) => s.autoTime = false),
  Case(
    'fst_calisiyor',
    start: 'fst',
    setup: (s, l) => s.run = l.runNow = WatchRun(swOn: true, swMs: 754000, cd: 1, cdMs: 200000, at: DateTime.now()),
  ),
  Case('faledit', start: 'faledit'),
  Case('fst', start: 'fst'),
  Case('f00', start: 'f00'),
  Case('fwa', start: 'fwa'),
  Case('fwanone', start: 'fwanone', setup: (s, _) => s.lostNumber = null),
  Case('fwa_kapali', start: 'fwa', setup: (s, _) => s.lostOn = false),
  Case('yuzler_wa_kapali', start: 'yuzler', setup: (s, _) => s.lostOn = false),
  Case('fwa_okunuyor', start: 'fwa', setup: (s, _) => s.lostOn = null), // saatten henüz okunmadı: hiçbir parça seçili değil
  Case('fwanew', start: 'fwanew', setup: (s, _) => s.lostNumber = null),
  Case('fwaedit', start: 'fwaedit'),
  Case('wrold', start: 'wrold', init: (s) => s.oldFace = 'AL'),
  Case(
    'wrfail',
    start: 'wrfail',
    init: (s) => s
      ..failBack = 'fal'
      ..oldFace = 'AL',
  ),
  // modül yüklemesinde saatin nedeni (ERR Y STORE): tek cümle
  Case(
    'wrfail_depo',
    start: 'wrfail',
    setup: (s, _) => s.moduleFault = ModuleFault.store,
    init: (s) => s
      ..failBack = 'modyer'
      ..oldFace = 'Ht',
  ),
  // mod eklemede yüklendi ama menüye giremedi: kapalı kaldı, yeniden denemede yalnız menüye eklenir
  Case(
    'wrfail_yari',
    start: 'wrfail',
    init: (s) => s
      ..failBack = 'modyer'
      ..oldFace = 'PL'
      ..failNote = lookupAppLocalizations(Locale(lang)).addPlaceFailBody,
  ),
  Case('fal_bagli_degil', start: 'fal', ready: false),
  Case('yuzler_bagli_degil', start: 'yuzler', ready: false),
  Case('modlar_bagli_degil', start: 'modlar', ready: false, setup: (s, _) => addSecond(s)),
  // İkinci menünün yüzleri
  Case('fbu', start: 'fbu', init: (s) => s.up = 'yuzler2'),
  Case('fbu_uyari', start: 'fbu', setup: (s, _) => s.watch.leftBehind = true, init: (s) => s.up = 'yuzler2'),
  Case('fbu_bagli_degil', start: 'fbu', ready: false, init: (s) => s.up = 'yuzler2'),
  Case('fring', start: 'fring'),
  Case('f2f_bos', start: 'f2f', init: (s) => s.up = 'yuzler2'),
  Case('f2f', start: 'f2f', setup: (s, _) => accounts(s), init: (s) => s.up = 'yuzler2'),
  Case('f2fkey', start: 'f2fkey'),
  Case(
    'f2fname',
    start: 'f2fname',
    init: (s) => s
      ..totpSecret = Uint8List(10)
      ..totpName = 'GitHub',
  ),
  Case('f2fname_bos', start: 'f2fname', init: (s) => s.totpSecret = Uint8List(10)),
  Case('f2fname_farkli', start: 'f2fname', init: (s) => s.totpSecret = Uint8List(10), after: (t) => t.enterText(find.byType(TextField), 'TUQ7')),
  Case('f2fname_klavye', start: 'f2fname', keyboard: 336, init: (s) => s.totpSecret = Uint8List(10)),
  Case('f2facc', start: 'f2facc', setup: (s, _) => accounts(s)),
  Case('f2facc_uzun_ad', start: 'f2facc', setup: (s, _) => s.watch.totp.add(TotpAccount('Nextcl', 'Nextcloud kişisel', DateTime(2026, 12, 1)))),
  Case('f2facc_bagli_degil', start: 'f2facc', ready: false, setup: (s, _) => accounts(s)),
  Case('f2fren', start: 'f2fren', setup: (s, _) => accounts(s)),
  Case('f2fren_se', start: 'f2fren', size: const Size(375, 667), setup: (s, _) => accounts(s)),
  Case('f2fdel', start: 'f2fdel', setup: (s, _) => accounts(s)),
  Case('fht_bos', start: 'fht', init: (s) => s.up = 'yuzler2'),
  Case('fht', start: 'fht', setup: (s, _) => requests(s), init: (s) => s.up = 'yuzler2'),
  Case('fhtedit', start: 'fhtedit', setup: (s, _) => requests(s), init: (s) => s.htKey = 0),
  Case('fhtedit_yeni', start: 'fhtedit', setup: (s, _) => requests(s), init: (s) => s.htKey = 2),
  Case('fha_anahtarsiz', start: 'fha', init: (s) => s.up = 'yuzler2'),
  Case('fha', start: 'fha', setup: (s, _) => haKey(s), init: (s) => s.up = 'yuzler2'),
  Case('fhakey', start: 'fhakey', setup: (s, _) => haKey(s)),
  Case('fhanew', start: 'fhanew', setup: (s, _) => haKey(s)),
  Case('fball', start: 'fball', init: (s) => s.up = 'yuzler2'),
  Case('fball_menude', start: 'fball', setup: (s, _) => s.watch.add('8'), init: (s) => s.up = 'yuzler2'),
  Case('modyer_yok_adlar', start: 'modyer', init: (s) => s.curMode = 'Ht'),
  Case(
    'yazilar_saat',
    start: 'yazilar',
    init: (s) => s
      ..txMode = 'saat'
      ..txBack = 'fsaat',
  ),
  Case(
    'yazilar_8',
    start: 'yazilar',
    init: (s) => s
      ..txMode = '8'
      ..txBack = 'fball',
  ),
  Case(
    'yazilar_00',
    start: 'yazilar',
    init: (s) => s
      ..txMode = '00'
      ..txBack = 'f00',
  ),
  Case(
    'yazi_pazar',
    start: 'yazi',
    init: (s) => s
      ..txMode = 'saat'
      ..txIdx = 0
      ..txDraft = drawText(0, 'PA'),
  ),
  Case(
    'yazi_pazar_pa',
    start: 'yazi',
    init: (s) => s
      ..txMode = 'saat'
      ..txIdx = 0
      ..txDraft = drawText(0, 'PO'),
  ),
  Case(
    'yazi_evet',
    start: 'yazi',
    init: (s) => s
      ..txMode = '8'
      ..txIdx = 1
      ..txDraft = drawText(4, '   YES')
      ..txSel = 3,
  ),
  Case(
    'yazi_saniye',
    start: 'yazi',
    init: (s) => s
      ..txMode = '00'
      ..txIdx = 6
      ..txDraft = drawText(7, 'SEC'),
  ),
  Case(
    'yazi_gun_isareti',
    start: 'yazi',
    init: (s) => s
      ..txMode = '00'
      ..txIdx = 4
      ..txDraft = drawText(5, 'd'),
  ),
  // küçük telefon (320×568), büyük yazı, açık klavye
  Case(
    'yazi_pazar_kucuk',
    start: 'yazi',
    size: const Size(320, 568),
    init: (s) => s
      ..txMode = 'saat'
      ..txIdx = 0
      ..txDraft = drawText(0, 'PA'),
  ),
  Case(
    'yazi_evet_kucuk',
    start: 'yazi',
    size: const Size(320, 568),
    init: (s) => s
      ..txMode = '8'
      ..txIdx = 1
      ..txDraft = drawText(4, '   YES'),
  ),
  Case(
    'yazi_pazar_buyuk_yazi',
    start: 'yazi',
    textScale: 1.6,
    init: (s) => s
      ..txMode = 'saat'
      ..txIdx = 0
      ..txDraft = drawText(0, 'PA'),
  ),
  Case(
    'yazi_pazar_klavye',
    start: 'yazi',
    keyboard: 336,
    init: (s) => s
      ..txMode = 'saat'
      ..txIdx = 0
      ..txDraft = drawText(0, 'PA'),
  ),
  Case('fwanew_klavye', start: 'fwanew', keyboard: 336),
  Case(
    'yazilar_se',
    start: 'yazilar',
    size: const Size(375, 667),
    init: (s) => s
      ..txMode = '00'
      ..txBack = 'f00',
  ),
  Case(
    'yazi_evet_se',
    start: 'yazi',
    size: const Size(375, 667),
    init: (s) => s
      ..txMode = '8'
      ..txIdx = 1
      ..txDraft = drawText(4, '   YES'),
  ),
  Case('fst_se', start: 'fst', size: const Size(375, 667)),
  // Dosyadan mod ekle (Faz 4, onaylı taslak 23 Aralık 2026): liste, denetim, kabul edilmez, eski yazılım, yer, yükleme,
  // saatte onay, sonuçlar, dosyadan eklenen modun sayfası ve kaldırma; dev19 halleri
  // Mac'te ilk Scrollable sayfa değil (-800 sürükleme boşa gider): listenin dibine atlanır ("*dE", satır, dipnot)
  Case(
    'modlar_yabanci',
    start: 'modlar',
    setup: (s, _) => foreignDe(s),
    after: (t) async {
      if (!mac) return t.drag(find.byType(Scrollable).first, const Offset(0, -800));
      for (final e in find.byType(Scrollable).evaluate()) {
        final pos = (e as StatefulElement).state is ScrollableState ? (e.state as ScrollableState).position : null;
        if (pos != null && pos.maxScrollExtent > 0) pos.jumpTo(pos.maxScrollExtent);
      }
    },
  ),
  Case('modlar_yabanci_ust', start: 'modlar', setup: (s, _) => foreignDe(s)),
  Case('modlar_yabanci19', start: 'modlar', dev19: true, setup: (s, _) => foreignDe(s, info: false), after: (t) => t.drag(find.byType(Scrollable).first, const Offset(0, -800))),
  Case('modlar_yabanci_bagli_degil', start: 'modlar', ready: false, setup: (s, _) => foreignDe(s), after: (t) => t.drag(find.byType(Scrollable).first, const Offset(0, -800))),
  Case('yuzler2_yabanci', start: 'yuzler2', setup: (s, _) => foreignDe(s)),
  Case('idenetim_yeni', start: 'idenetim', init: (s) => s.impPreview = preview()),
  Case('idenetim_yeni_alt', start: 'idenetim', init: (s) => s.impPreview = preview(), after: (t) => t.drag(find.byType(Scrollable).first, const Offset(0, -800))),
  Case('idenetim_tanidik_guncelleme', start: 'idenetim', init: (s) => s.impPreview = preview(author: AuthorStatus.known, update: true)),
  Case('idenetim_degismis', start: 'idenetim', init: (s) => s.impPreview = preview(author: AuthorStatus.changed)),
  Case('idenetim_kucuk', start: 'idenetim', size: const Size(320, 568), init: (s) => s.impPreview = preview()),
  Case('idenetim_buyuk_yazi', start: 'idenetim', textScale: 1.6, init: (s) => s.impPreview = preview()),
  Case('iret_bozuk', start: 'iret', init: (s) => s.impPreview = preview(check: OpenCheck.sig)),
  Case('iret_dosya_degil', start: 'iret', init: (s) => s.impPreview = preview(check: OpenCheck.magic)),
  Case('iret_numara', start: 'iret', init: (s) => s.impPreview = preview(check: OpenCheck.uid)),
  Case('iret_baska_yazar', start: 'iret', init: (s) => s.impPreview = preview(author: AuthorStatus.changed, blocked: OpenFault.slotBusy)),
  Case('iret_ayni_surum', start: 'iret', init: (s) => s.impPreview = preview(author: AuthorStatus.known, update: true, blocked: OpenFault.sameVersion)),
  Case('iret_liste_bozuk', start: 'iret', init: (s) => s.impPreview = preview(blocked: OpenFault.listBroken)),
  Case('ieski', start: 'ieski'),
  Case('iyer', start: 'iyer', init: (s) => s.impPreview = preview()),
  Case('iyer_dolu', start: 'iyer', setup: (s, _) => secondFull(s), init: (s) => s.impPreview = preview()),
  Case(
    'iyukle',
    start: 'iyukle',
    init: (s) => s
      ..impPreview = preview()
      ..busy = true
      ..impProgress = 0.4,
  ),
  Case(
    'ionay',
    start: 'iyukle',
    init: (s) => s
      ..impPreview = preview()
      ..busy = true
      ..impWaiting = true
      ..impLeft = 29,
  ),
  Case(
    'ionay_kucuk',
    start: 'iyukle',
    size: const Size(320, 568),
    init: (s) => s
      ..impPreview = preview()
      ..busy = true
      ..impWaiting = true
      ..impLeft = 12,
  ),
  Case(
    'ikuruldu',
    start: 'iyabanci',
    setup: (s, _) => foreignDe(s),
    init: (s) => s
      ..curMode = foreignId(kDemoForeignUid)
      ..addedNote = lookupAppLocalizations(Locale(lang)).addedToSecond
      ..addedAt = 'iyabanci',
  ),
  Case(
    'iguncel',
    start: 'iyabanci',
    setup: (s, _) => foreignDe(s),
    init: (s) => s
      ..curMode = foreignId(kDemoForeignUid)
      ..addedNote = lookupAppLocalizations(Locale(lang)).importUpdated
      ..addedAt = 'iyabanci',
  ),
  Case(
    'iyerlesmedi',
    start: 'iyabanci',
    setup: (s, _) => foreignDe(s, where: Where.off),
    init: (s) => s
      ..curMode = foreignId(kDemoForeignUid)
      ..addedNote = lookupAppLocalizations(Locale(lang)).importUnplaced
      ..addedAt = 'iyabanci',
  ),
  Case(
    'ikurulmadi',
    start: 'isonuc',
    init: (s) => s
      ..impPreview = preview()
      ..impResult = const ForeignResult(ForeignStatus.cancelled),
  ),
  Case(
    'imesgul',
    start: 'isonuc',
    init: (s) => s
      ..impPreview = preview()
      ..impResult = const ForeignResult(ForeignStatus.busy, fault: OpenFault.busyCool, busySeconds: 40),
  ),
  Case(
    'imesgul2',
    start: 'isonuc',
    init: (s) => s
      ..impPreview = preview()
      ..impResult = const ForeignResult(ForeignStatus.busy, fault: OpenFault.busy),
  ),
  Case(
    'imesgul3',
    start: 'isonuc',
    init: (s) => s
      ..impPreview = preview()
      ..impResult = const ForeignResult(ForeignStatus.busy, fault: OpenFault.busyWaiting),
  ),
  Case(
    'ikoptu',
    start: 'isonuc',
    ready: false,
    init: (s) => s
      ..impPreview = preview()
      ..impResult = const ForeignResult(ForeignStatus.lost),
  ),
  Case(
    'ikoptu_erken',
    start: 'isonuc',
    ready: false,
    init: (s) => s
      ..impPreview = preview()
      ..impLostEarly = true
      ..impResult = const ForeignResult(ForeignStatus.lost),
  ),
  Case(
    'ireddetti',
    start: 'isonuc',
    init: (s) => s
      ..impPreview = preview()
      ..impResult = const ForeignResult(ForeignStatus.refused, fault: OpenFault.sig),
  ),
  Case('iyabanci', start: 'iyabanci', setup: (s, _) => foreignDe(s), init: (s) => s.curMode = foreignId(kDemoForeignUid)),
  Case('iyabanci_kapali', start: 'iyabanci', setup: (s, _) => foreignDe(s, where: Where.off), init: (s) => s.curMode = foreignId(kDemoForeignUid)),
  Case('iyabanci_bagli_degil', start: 'iyabanci', ready: false, setup: (s, _) => foreignDe(s), init: (s) => s.curMode = foreignId(kDemoForeignUid)),
  Case('iyabancisil', start: 'iyabancisil', setup: (s, _) => foreignDe(s), init: (s) => s.curMode = foreignId(kDemoForeignUid)),
  Case(
    'iyabanci19',
    start: 'iyabanci',
    dev19: true,
    setup: (s, _) => foreignDe(s, info: false),
    init: (s) => s.curMode = foreignId(kDemoForeignUid),
  ),
  Case(
    'iyabancisil19',
    start: 'iyabancisil',
    dev19: true,
    setup: (s, _) => foreignDe(s, info: false),
    init: (s) => s.curMode = foreignId(kDemoForeignUid),
  ),
  Case('ayarlar', start: 'ayarlar'),
  // saatin ışığı (Görev 9.6, dev22): gösterim 2 sn beyaz; eski saat (dev20 gösterimi, ışık yok) "önce güncelle"; bağlı değil
  Case('aisik', start: 'aisik'),
  Case('aisik_alt', start: 'aisik', after: toEnd),
  Case('aisikeski', start: 'aisik', dev20: true),
  Case('aisik_bagli_degil', start: 'aisik', ready: false, setup: (s, _) => s.light = kLightDefault),
  Case('adil', start: 'adil'),
  Case('amac', start: 'amac'),
  Case('abag', start: 'abag'),
  Case('abild', start: 'abild'),
  Case('aapp', start: 'aapp'),
  Case(
    'lisanslar',
    start: 'aapp',
    after: (t) async {
      registerAppLicences();
      await t.tap(find.text(lookupAppLocalizations(Locale(lang)).rowLicences));
      await t.pump(const Duration(seconds: 1));
      await t.pump(const Duration(seconds: 1));
    },
  ),
  // PL sayfası, Mac, kilit kapalı: Mac hiçbir şey yapmaz cümlesi (MacLock testte zorla açılır)
  Case('fbumac', start: 'fbu', setup: (s, _) => (MacLock.debugSupported = true, s.macLockFind = false), init: (s) => s.up = 'yuzler2'),
  Case('alog', start: 'alog', init: (s) => s.linkLogText = sampleLinkLog),
  Case('alog_bos', start: 'alog'),
  Case('aforget', start: 'aforget'),
  for (final p in PairStep.values)
    Case(
      'ilk_${p.name}',
      pair: p,
      ready: p == PairStep.done,
      found: p == PairStep.pick ? [FoundWatch('a', -50), FoundWatch('b', -75)] : null,
      board: p == PairStep.stockWrong ? '02.02.00' : '01.05.00',
      setup: p == PairStep.owned ? (s, _) => s.foundOwner = ownerSample : null,
    ),
  // İlk kurulumda dönüş kopyası (stockNoCopy ve onay)
  for (final r in [OlleeTake.noApp, OlleeTake.failed, OlleeTake.noMatch])
    Case('ilk_kopyasiz_${r.name}', pair: PairStep.stockNoCopy, ready: false, setup: (s, _) => s.lastTake = r),
  Case('ilk_kopyasiz_se', pair: PairStep.stockNoCopy, ready: false, size: const Size(320, 568), setup: (s, _) => s.lastTake = OlleeTake.noMatch),
  Case('ilk_onay_hazir', pair: PairStep.stockConfirm, ready: false, board: '01.05.00', setup: (s, _) => s.hasRestore = true),
  Case('ilk_onay_kopyasiz', pair: PairStep.stockConfirm, ready: false, board: '01.05.00', setup: (s, _) => (s.hasRestore = false, s.olleeSource = true)),
  Case('ilk_onay_mac', pair: PairStep.stockConfirm, ready: false, board: '01.05.00', setup: (s, _) => (s.hasRestore = false, s.olleeSource = false)),
  Case('upoff_mac', start: 'upoff', setup: (s, _) => (s.olleeSource = false, s.demoRestore = false)),
  for (final r in [OlleeTake.noApp, OlleeTake.noMatch])
    Case(
      'upoff_${r.name}',
      start: 'upoff',
      size: r == OlleeTake.noMatch ? const Size(320, 568) : const Size(390, 844),
      setup: (s, _) => (s.olleeSource = true, s.demoRestore = false, s.lastTake = r),
      init: (s) => s.inlineErr = r == OlleeTake.noApp
          ? lookupAppLocalizations(Locale(lang)).restoreOlleeNoApp
          : lookupAppLocalizations(Locale(lang)).restoreOlleeNoMatch(chip('bOOt')),
    ),
  // Eşleşme (5.4): pencere kapalı, yazılmış kod, açık klavye, bitiş sebepleri, işletim sisteminin hata kodu.
  Case('ilk_connect_pencere', pair: PairStep.connect, ready: false, setup: (_, l) => l.demoShow(PairPhase.waitingWindow)),
  Case('ilk_code_yazildi', pair: PairStep.code, ready: false, after: (t) => t.enterText(find.byType(TextField), '4815')),
  Case('ilk_code_klavye', pair: PairStep.code, ready: false, keyboard: 336, after: (t) => t.enterText(find.byType(TextField), '481516')),
  Case('ilk_code_se', pair: PairStep.code, ready: false, size: const Size(375, 667), keyboard: 260),
  for (final f in [PairFail.windowTimeout, PairFail.pressTimeout, PairFail.rejected, PairFail.storeWrite])
    Case(
      'ilk_abort_${f.name}',
      pair: PairStep.abort,
      ready: false,
      setup: (_, l) => l.demoShow(PairPhase.failed, fail: f),
    ),
  Case(
    'ilk_abort_cberror14',
    pair: PairStep.abort,
    ready: false,
    setup: (_, l) => l
      ..demoShow(PairPhase.failed, fail: PairFail.connection)
      ..demoFault = const BleFault(14),
  ),
  Case(
    'ilk_abort_se_buyuk_yazi',
    pair: PairStep.abort,
    ready: false,
    size: const Size(375, 667),
    textScale: 1.3,
    setup: (_, l) => l
      ..demoShow(PairPhase.failed, fail: PairFail.connection)
      ..demoFault = const BleFault(14),
  ),
  Case('ilk_stockFail_cberror14', pair: PairStep.stockFail, ready: false, setup: (s, _) => s.stockFault = const BleFault(14)),
  // Uygulamanın içinde: saat bu cihazı tanımıyor, anahtar tutmuyor, başka saat, eski yazılım, bağlantı reddedildi.
  Case('home_yeniden_eslestir', ready: false, setup: (_, l) => l.error = KernelError.needsPairing),
  Case('home_anahtar_tutmuyor', ready: false, setup: (_, l) => l.error = KernelError.authFailed),
  Case('home_baska_saat', ready: false, setup: (_, l) => l.error = KernelError.otherWatch),
  Case('home_eski_yazilim', ready: false, setup: (_, l) => l.error = KernelError.oldKernel),
  Case(
    'home_baglanamadi',
    ready: false,
    setup: (_, l) => l
      ..error = KernelError.connectFailed
      ..demoFault = const BleFault(14),
  ),
  Case('aforgetnote', start: 'aforgetnote'),
];


// ------------------------------------------------------------------ Görev 7.8 (Faz 7): mod bilgisi, paket modları, özetler
/// Taslaktaki örnek veriler (yazarın yazdığı, çevrilmez; yazar üç dilde yazmış sayılır). Ad her dilde "Garaj".
const f7About = {
  'tr': 'Garaj kapısının açılışlarını sayar. A kapıyı açar ya da kapatır, L sayacı gösterir.',
  'en': 'Counts garage door openings. A opens or closes the door, L shows the counter.',
  'de': 'Zählt, wie oft das Garagentor geöffnet wird. A öffnet oder schließt, L zeigt den Zähler.',
};
const f7Keys = [
  ModKey('A', {'tr': 'Aç ya da kapat', 'en': 'Open or close', 'de': 'Öffnen/schließen'}),
  ModKey('L', {'tr': 'Kapı ya da sayaç', 'en': 'Door or counter', 'de': 'Tor oder Zähler'}),
  ModKey('A_LONG', {'tr': 'Sayacı sıfırla', 'en': 'Reset counter', 'de': 'Zähler auf null'}),
];

/// Manifestli denetim sayfası örneği (Görev 7.8 sırası: açıklama, Saatte ne yapar, kimlik bölümü).
ImportPreview preview7({AuthorStatus author = AuthorStatus.newAuthor, String authorName = 'Ayse Kaya', String? previous, String? github = 'ayse-kaya'}) =>
    ImportPreview(
      label: 'GA',
      size: 2458,
      watchFp: '3H8C2n 9E0r6G',
      fullFp: '5f3a 9c21 0b7e 44d8 a1c6 2e90 7f15 b3d4 8e07 c2d9 61fa 0b3e 9d44 27c1 e5a8 3f60',
      author: author,
      update: false,
      check: OpenCheck.ok,
      name: 'Garaj',
      authorName: authorName,
      github: github,
      version: '1.0.0',
      manifest: ManifestIssue.ok,
      previousName: previous,
      about: f7About,
      keys: f7Keys,
    );

/// Gösterimin saatindeki yabancı modun manifesti (yuva, etiket ve uid başlıkla aynı); önbelleğe yazılır, uygulama saatteki
/// modla (gösterimin yazar etiketi ve bilet zamanı) eşler.
String f7Json({
  required int uid,
  required String label,
  required int slot,
  String name = 'Garaj',
  String author = 'Ayse Kaya',
  String? github = 'ayse-kaya',
  String version = '1.0.0',
}) =>
    '{"manifest":1,"uid":$uid,"label":"$label","slot":$slot,"flags":0,'
    '"name":{"en":"$name","tr":"$name","de":"$name"},"author":"$author",${github == null ? '' : '"github":"$github",'}"version":"$version",'
    '"about":{"en":"${f7About['en']}","tr":"${f7About['tr']}","de":"${f7About['de']}"},'
    '"keys":[{"key":"A","text":{"en":"Open or close","tr":"Aç ya da kapat","de":"Öffnen/schließen"}},'
    '{"key":"L","text":{"en":"Door or counter","tr":"Kapı ya da sayaç","de":"Tor oder Zähler"}},'
    '{"key":"A_LONG","text":{"en":"Reset counter","tr":"Sayacı sıfırla","de":"Zähler auf null"}}]}';

/// Gösterimin 'Y' 'I' yazar etiketi ve bilet zamanı (lib/app/demo.dart).
final demoTag = Uint8List.fromList(const [0x5b, 0xaf, 0xc8, 0xe6, 0x12, 0x34, 0x56, 0x78]);
const demoTime = 1766000000;

/// Saatteki yabancı mod, manifesti ve kaynağıyla (uygulamanın saatten okuyup önbellekle eşlediği hal; görüntü düzeninde
/// `readInstalled` koşmaz, ForeignInfo doğrudan kurulur). Varsayılan: gösterimin "dE" modu, yuva 9, ikinci menü.
void f7Foreign(
  DemoState s, {
  int uid = kDemoForeignUid,
  String label = 'dE',
  int slot = 9,
  Where where = Where.second,
  ForeignSource source = ForeignSource.file,
  String name = 'Garaj',
  String author = 'Ayse Kaya',
  String? github = 'ayse-kaya',
  String version = '1.0.0',
  Uint8List? tag,
  int time = demoTime,
}) {
  final id = foreignId(uid);
  final mf = ModManifest.fromJson(
    f7Json(uid: uid, label: label, slot: slot, name: name, author: author, github: github, version: version),
    uid: uid,
    label: label,
    slot: slot,
    flags: 0,
  ).$1;
  if (mf == null) throw StateError('f7Json okunamadı');
  s.watch.foreign[id] = ForeignInfo(
    slot: slot,
    uid: uid,
    time: time,
    label: label,
    tag: tag ?? Uint8List.fromList(const [0x3C, 0x79, 0x2E, 0x8A, 0x0F, 0x6B, 0, 0]),
    manifest: mf,
    source: source,
  );
  s.watch.modes.add(s.watch.foreignMode(id, where));
}

/// Ortak vektörün "good" dosyası (Garaj, yazar "Ayse K.", yalnız en ve tr açıklama): uygulamayla gelen paket modu örneği.
late OpenModule goodMod;
const goodUid = 0x47415241;
final goodId = foreignId(goodUid);
BundledForeign goodEntry({String version = '1.0.2'}) => BundledForeign(
  file: 'garaj.romod',
  uid: goodUid,
  authorFp: fullFingerprint(goodMod.authorKey),
  imageSha256: imageDigest(goodMod.image),
  license: 'MIT',
  source: 'https://example.invalid/ayse-k/garaj (işlem 1a2b3c4)',
  version: version,
);

/// Karma Modlar listesi: saatteki paket modu "Tempo" (yuva 10, BLE91 güncellemesiyle gelmiş), saatte olmayan paket modu
/// "Garaj" (vektör) ve dosyadan eklenmiş manifestsiz "dE" (yuva 9). Sıra: paket grubu, sonra dosya grubu.
const tempoUid = 0x54454D50;
void bundledPair(DemoState s, DemoLink l) {
  s.watch.bundled[goodId] = BundledMod(goodEntry(), goodMod);
  l.demoForeign[10] = (uid: tempoUid, label: 'TP');
  f7Foreign(s, uid: tempoUid, label: 'TP', slot: 10, source: ForeignSource.bundled, name: 'Tempo', tag: Uint8List.fromList(demoTag));
  foreignDe(s);
}

/// Listenin ya da sayfanın sonuna (Mac'te ilk Scrollable sayfa olmayabilir: hepsi denenir).
Future<void> toEnd(WidgetTester t) async {
  for (final e in find.byType(Scrollable).evaluate()) {
    final pos = (e as StatefulElement).state is ScrollableState ? (e.state as ScrollableState).position : null;
    if (pos != null && pos.maxScrollExtent > 0) pos.jumpTo(pos.maxScrollExtent);
  }
}

/// Denetim sayfasının ortası: saatte görülecek parmak izi ekranın alt yarısında, üstünde yazar cümlesi (dilden bağımsız
/// bulunur: parmak izi metni her dilde aynı).
Future<void> toPrints(WidgetTester t) async {
  final f = find.text('3H8C2n 9E0r6G');
  if (f.evaluate().isEmpty) return;
  await Scrollable.ensureVisible(f.evaluate().first, alignment: 0.75);
}

final f7cases = <Case>[
  // denetim sayfası: yeni yazar, B uyarısı, adı değişmiş (bilgi), bozuk manifest, ayrılmış ad; alt yarısı ayrı kare
  Case('f7_denetim_yeni', start: 'idenetim', init: (s) => s.impPreview = preview7()),
  Case('f7_denetim_yeni_alt', start: 'idenetim', init: (s) => s.impPreview = preview7(), after: toEnd),
  Case(
    'f7_denetim_b_uyari',
    start: 'idenetim',
    init: (s) => s.impPreview = preview7(author: AuthorStatus.nameChangedTaken, previous: 'Mert Demir', github: null),
  ),
  Case(
    'f7_denetim_b_uyari_orta',
    start: 'idenetim',
    init: (s) => s.impPreview = preview7(author: AuthorStatus.nameChangedTaken, previous: 'Mert Demir', github: null),
    after: toPrints,
  ),
  Case(
    'f7_denetim_b_uyari_alt',
    start: 'idenetim',
    init: (s) => s.impPreview = preview7(author: AuthorStatus.nameChangedTaken, previous: 'Mert Demir', github: null),
    after: toEnd,
  ),
  Case(
    'f7_denetim_ad_alinmis',
    start: 'idenetim',
    init: (s) => s.impPreview = preview7(author: AuthorStatus.nameTaken, authorName: 'Ays3 Kaya', previous: 'Ayse Kaya', github: 'ays3-kaya'),
  ),
  Case(
    'f7_denetim_ad_degisti_nokta',
    start: 'idenetim',
    init: (s) => s.impPreview = preview7(author: AuthorStatus.nameChanged, authorName: 'Ayse K.', previous: 'Ayse Kaya'),
    after: toPrints,
  ),
  Case(
    'f7_denetim_bozuk',
    start: 'idenetim',
    init: (s) => s.impPreview = ImportPreview(
      label: 'GA',
      size: 2458,
      watchFp: '3H8C2n 9E0r6G',
      fullFp: '5f3a 9c21 0b7e 44d8 a1c6 2e90 7f15 b3d4 8e07 c2d9 61fa 0b3e 9d44 27c1 e5a8 3f60',
      author: AuthorStatus.newAuthor,
      update: false,
      check: OpenCheck.ok,
      manifest: ManifestIssue.json,
    ),
  ),
  Case('f7_denetim_kucuk', start: 'idenetim', size: const Size(320, 568), init: (s) => s.impPreview = preview7()),
  // modun sayfası: dosyadan eklenen (manifestli), paket (saatte), yeni sürümü var, kurulmamış paket, açıklamasız (manifestsiz)
  Case('f7_mod_dosya', start: 'iyabanci', setup: (s, _) => f7Foreign(s), init: (s) => s.curMode = foreignId(kDemoForeignUid)),
  Case('f7_mod_dosya_alt', start: 'iyabanci', setup: (s, _) => f7Foreign(s), init: (s) => s.curMode = foreignId(kDemoForeignUid), after: toEnd),
  Case(
    'f7_mod_paket',
    start: 'iyabanci',
    setup: (s, _) => f7Foreign(s, source: ForeignSource.bundled),
    init: (s) => s.curMode = foreignId(kDemoForeignUid),
  ),
  Case(
    'f7_mod_paket_alt',
    start: 'iyabanci',
    setup: (s, _) => f7Foreign(s, source: ForeignSource.bundled),
    init: (s) => s.curMode = foreignId(kDemoForeignUid),
    after: toEnd,
  ),
  // saatte 1.0.0 (eski bilet), uygulamadaki paket 1.1.0
  Case(
    'f7_mod_yeni_surum',
    start: 'iyabanci',
    setup: (s, _) {
      s.watch.bundled[goodId] = BundledMod(goodEntry(version: '1.1.0'), goodMod);
      f7Foreign(
        s,
        uid: goodUid,
        label: goodMod.label,
        slot: 15,
        source: ForeignSource.bundled,
        author: 'Ayse K.',
        github: 'ayse-k',
        tag: Uint8List.fromList(goodMod.tag),
        time: 1999,
      );
    },
    init: (s) => s.curMode = goodId,
  ),
  Case('f7_mod_kurulmamis', start: 'iyabanci', setup: (s, _) => s.watch.bundled[goodId] = BundledMod(goodEntry(), goodMod), init: (s) => s.curMode = goodId),
  Case(
    'f7_mod_kurulmamis_alt',
    start: 'iyabanci',
    setup: (s, _) => s.watch.bundled[goodId] = BundledMod(goodEntry(), goodMod),
    init: (s) => s.curMode = goodId,
    after: toEnd,
  ),
  Case('f7_mod_aciklamasiz', start: 'iyabanci', setup: (s, _) => foreignDe(s), init: (s) => s.curMode = foreignId(kDemoForeignUid)),
  // Modlar listesi: paket modları (saatte ve saatte değil), dosyadan eklenen, tek dipnot
  Case('f7_modlar', start: 'modlar', setup: (s, l) => bundledPair(s, l), after: toEnd),
  Case('f7_modlar_ust', start: 'modlar', setup: (s, l) => bundledPair(s, l)),
  // bizim modların kısa özeti (karar 11): saat yüzü, AL, kayıp ekranı, PL (saatte), 2F ve 8 (saatte yok)
  Case('f7_ozet_saat', start: 'modyer', init: (s) => s.curMode = 'saat'),
  Case('f7_ozet_al', start: 'modyer', init: (s) => s.curMode = 'al'),
  Case('f7_ozet_wa', start: 'modyer', init: (s) => s.curMode = 'wa'),
  Case('f7_ozet_pl', start: 'modyer', setup: (s, _) => addSecond(s), init: (s) => s.curMode = 'PL'),
  Case('f7_ozet_2f', start: 'modyer', init: (s) => s.curMode = '2F'),
  Case('f7_ozet_8', start: 'modyer', init: (s) => s.curMode = '8'),
  Case('f7_ozet_2f_kucuk', start: 'modyer', size: const Size(320, 568), init: (s) => s.curMode = '2F'),
  Case('f7_ozet_2f_buyuk', start: 'modyer', textScale: 1.3, init: (s) => s.curMode = '2F'),
  Case('f7_ozet_al_kucuk', start: 'modyer', size: const Size(320, 568), init: (s) => s.curMode = 'al'),
];

// ------------------------------------------------------------------ Faz 8: başka yazarın modunun ayar sayfası (Görev 8.7)
/// Gösterimin "Hb" modu saatte (yuva 11, ikinci menü), manifestinde üç dilde ayar şeması (Hedefte bip, Günlük hedef, L
/// gösterir); [settings] verilirse şema onunla değişir. Taslak aynı düzeni garaj şemasıyla gösterir.
const f8Slot = 11;
final f8Id = foreignId(kDemoImportUid);
void f8Hobby(DemoState s, DemoLink l, {List<Object?>? settings}) {
  final m = jsonDecode(demoImportJson(f8Slot)) as Map<String, dynamic>;
  if (settings != null) m['settings'] = settings;
  l.demoForeign[f8Slot] = (uid: kDemoImportUid, label: 'Hb');
  s.watch.foreign[f8Id] = ForeignInfo(
    slot: f8Slot,
    uid: kDemoImportUid,
    time: kDemoTime,
    label: 'Hb',
    tag: kDemoTag,
    manifest: ModManifest.fromJson(jsonEncode(m), uid: kDemoImportUid, label: 'Hb', slot: f8Slot, flags: 0).$1,
    source: ForeignSource.file,
  );
  s.watch.modes.add(s.watch.foreignMode(f8Id, Where.second));
}

/// İlk sayfada "L gösterir" ikinci seçeneğe geçer ve yazma durulunca gider (busy/full cevabı için). Satırlar: Yeri, Hedefte
/// bip, Günlük hedef, L gösterir, not, Mod hakkında.
Future<void> f8Change(WidgetTester t) async {
  final st = t.state<ShellState>(find.byType(AppShell));
  final row = st.spec('iayar').rows[3] as ChoiceRow;
  row.onSelect!(1);
  for (var i = 0; i < 30; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

/// 5 seçenekli alan (liste) ve birimsiz sayı: yazar üç dilde.
const f8ListSchema = [
  {
    'id': 1,
    'type': 'int',
    'label': {'en': 'Laps', 'tr': 'Tur', 'de': 'Runden'},
    'min': 1,
    'max': 9,
    'step': 1,
    'default': 3,
  },
  {
    'id': 2,
    'type': 'choice',
    'label': {'en': 'Color', 'tr': 'Renk', 'de': 'Farbe'},
    'options': [
      {'en': 'Red', 'tr': 'Kırmızı', 'de': 'Rot'},
      {'en': 'Green', 'tr': 'Yeşil', 'de': 'Grün'},
      {'en': 'Blue', 'tr': 'Mavi', 'de': 'Blau'},
      {'en': 'Black', 'tr': 'Siyah', 'de': 'Schwarz'},
      {'en': 'White', 'tr': 'Beyaz', 'de': 'Weiß'},
    ],
    'default': 1,
  },
];

final f8cases = <Case>[
  // Görev 8.7b, taslak i8hakkinda: modun sayfası; Yeri ve "Ayarları" yok, "Uygulamada ayarı yok." yazmaz, Geri ilk sayfaya
  Case('f8_hakkinda', start: 'iyabanci', setup: (s, l) => f8Hobby(s, l), init: (s) => s.curMode = f8Id),
  // Görev 8.7b, taslak i8ilk: ilk sayfa; başlık modun adı, Yeri, üç tür ayar, sabit not, en altta Mod hakkında
  Case('f8_ilk', start: 'iayar', setup: (s, l) => f8Hobby(s, l), init: (s) => s.curMode = f8Id),
  Case('f8_ilk_alt', start: 'iayar', setup: (s, l) => f8Hobby(s, l), init: (s) => s.curMode = f8Id, after: toEnd),
  // taslak i8mesgul ve i8dolu: üstte paragraf, satırlar durur
  Case(
    'f8_mesgul',
    start: 'iayar',
    ysAnswer: SettingsWrite.busy,
    // yeniden deneme (gerçekte 10 dk) test bitmeden çalışsın: zamanlayıcı açık kalmasın; o da busy alır, paragraf durur
    setup: (s, l) => f8Hobby(s..foreignRetryDelay = const Duration(seconds: 1), l),
    init: (s) => s.curMode = f8Id,
    after: f8Change,
  ),
  Case('f8_dolu', start: 'iayar', ysAnswer: SettingsWrite.full, setup: (s, l) => f8Hobby(s, l), init: (s) => s.curMode = f8Id, after: f8Change),
  // taslak i8eski: yalnız tek cümle (ayar satırı ve not yok; Yeri ve Mod hakkında kalır)
  Case('f8_eski', start: 'iayar', dev20: true, setup: (s, l) => f8Hobby(s, l), init: (s) => s.curMode = f8Id),
  // 5..6 seçenek: grup başlığı ve seçilebilir satırlar; birimsiz sayı
  Case('f8_liste', start: 'iayar', setup: (s, l) => f8Hobby(s, l, settings: f8ListSchema), init: (s) => s.curMode = f8Id),
  // bağlı değilken: durum cümlesi, son okunan değer yok (bu oturumda okunmadı): yalnız not
  Case('f8_bagli_degil', start: 'iayar', ready: false, setup: (s, l) => f8Hobby(s, l), init: (s) => s.curMode = f8Id),
  // küçük ekran ve büyük yazı
  Case('f8_ayar_kucuk', start: 'iayar', size: const Size(320, 568), setup: (s, l) => f8Hobby(s, l), init: (s) => s.curMode = f8Id),
  Case('f8_ayar_buyuk', start: 'iayar', textScale: 1.3, setup: (s, l) => f8Hobby(s, l), init: (s) => s.curMode = f8Id),
];

void main() {
  setUpAll(() async {
    await loadFonts();
    goodMod = (await checkOpenModule(vectorOpenFile('good'))).module!;
  });

  for (final c in [...cases, ...f7cases, ...f8cases]) {
    testWidgets(c.name, (tester) async {
      if (mac) {
        debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      }
      // Mac: varsayılan pencere 312 × 640 (telefon boyundaki ekranlar), öbürleri telefon boyu × ölçek
      final win = mac ? (c.size == const Size(390, 844) ? const Size(312, 640) : c.size * kDeskScale) : c.size;
      tester.view.physicalSize = win * 3;
      tester.view.devicePixelRatio = 3;
      tester.view.padding = mac
          ? FakeViewPadding.zero
          : c.size.height < 700
          ? const FakeViewPadding(top: 20 * 3)
          : const FakeViewPadding(top: 54 * 3, bottom: 34 * 3);
      tester.view.viewInsets = FakeViewPadding(bottom: c.keyboard * 3);
      tester.platformDispatcher.textScaleFactorTestValue = c.textScale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({'locale': lang, 'theme': dark ? 1 : 0});
      final prefs = await SharedPreferences.getInstance();
      final tmp = Directory.systemTemp.createTempSync('reollee');
      final link = c.ysAnswer != null ? AnswerLink(ready: c.ready, answer: c.ysAnswer!) : DemoLink(ready: c.ready);
      final app = c.dev19
          ? Dev19Demo(link: link, prefs: prefs, store: FirmwareStore(tmp))
          : c.dev20
          ? Dev20Demo(link: link, prefs: prefs, store: FirmwareStore(tmp))
          : DemoState(link: link, prefs: prefs, store: FirmwareStore(tmp), withPending: c.pending);
      if (!c.ready) {
        app.pairedId = 'demo';
        app.lastSeen = DateTime.now().subtract(const Duration(days: 1)).copyWith(hour: 14, minute: 20);
        app.battery = BatterySeen(100, 124, 2980);
        app.lostNumber = '+00 12 345 67 89';
      }
      c.setup?.call(app, link);
      if (c.ready) await tester.runAsync(app.refreshWatch);
      final key = GlobalKey();
      await tester.pumpWidget(
        RepaintBoundary(
          key: key,
          child: Ble91App(
            app: app,
            start: c.pair == null ? (c.start ?? 'home') : null,
            pairStart: c.pair,
            debugInit: c.init,
            debugFound: c.found,
            debugBoard: c.board,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(milliseconds: 300));
      if (c.after != null) {
        await c.after!(tester);
        await tester.pump(const Duration(milliseconds: 300));
      }
      expect(tester.takeException(), isNull);
      if ((c.name.startsWith('f7_') || c.name.startsWith('f8_')) && c.start != null) {
        expect(tester.state<ShellState>(find.byType(AppShell)).id, c.start, reason: '${c.name} istenen sayfada değil');
      }
      if (shotDir.isNotEmpty) {
        final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
        await tester.runAsync(() async {
          final img = await boundary.toImage(pixelRatio: 2);
          final data = await img.toByteData(format: ui.ImageByteFormat.png);
          Directory(shotDir).createSync(recursive: true);
          File('$shotDir/${c.name}.png').writeAsBytesSync(data!.buffer.asUint8List());
        });
      }
      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 2));
      debugDefaultTargetPlatformOverride = null;
      MacLock.debugSupported = null;
      tmp.deleteSync(recursive: true);
    });
  }
}
