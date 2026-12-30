// Sahip kartı (çekirdek 0.2.0-dev19): protokol ('O' '?', 'O' 'W'), saatin denetiminin uygulamadaki karşılığı (bayt
// sınırı, UTF-8, '|', denetim ve yön karakterleri), sürüm kapısı (eski saate hiçbir 'O' komutu gitmez), yalnız kullanıcının
// değiştirdiği alanların ve yalnız "Saate yaz" ile yazılması (saatte her değişiklik flash sayfası siler), açılış ekranındaki
// kart, sahiplik ekranı ve saati bulan kişinin ekranı. Örnek veriler uydurmadır.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart' hide Tab;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ble91/app/app_state.dart';
import 'package:ble91/app/demo.dart';
import 'package:ble91/kernel/firmware_store.dart';
import 'package:ble91/kernel/kernel_link.dart';
import 'package:ble91/kernel/peer_store.dart';
import 'package:ble91/kernel/protocol.dart';
import 'package:ble91/l10n/app_localizations.dart';
import 'package:ble91/main.dart';
import 'package:ble91/screens/pair.dart';
import 'package:ble91/screens/shell.dart';
import 'package:ble91/ui/owner_card.dart';
import 'package:ble91/ui/parts.dart' show Cta, Pressable;
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_watch.dart';

const sample = OwnerCard(name: 'Emek Suna', mail: 'emek@example.org', phone: '+00 12 345 67 89');

/// Saatin şifreli cevabı bağlantıda bayt başına bir karakterdir (latin1).
String wire(String s) => latin1.decode(utf8.encode(s));

final l = lookupAppLocalizations(const Locale('tr'));

// ------------------------------------------------------------------ bağlantı düzeyi: gönderilen komutlar
/// Bluetooth'suz, oturumdaki bağlantı: komutları kaydeder, hazır cevap verir.
class RecLink extends KernelLink {
  RecLink(String version) {
    state = KernelState.ready;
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

  final List<Uint8List> sent = [];

  /// 'O' '?' cevabı (null: cevap yok).
  String? readReply;

  /// Sırayla verilecek 'O' 'W' cevapları; bitince [writeReply].
  final List<String?> writeQueue = [];
  String? writeReply;

  List<Uint8List> get oCommands => sent.where((c) => c.isNotEmpty && c[0] == 0x4F).toList();
  List<Uint8List> get oWrites => oCommands.where((c) => c.length >= 3 && c[1] == 0x57).toList();

  @override
  Future<String?> command(Uint8List cmd, {Duration timeout = const Duration(seconds: 5)}) async {
    sent.add(cmd);
    if (cmd[0] == 0x4F && cmd.length == 2 && cmd[1] == 0x3F) return readReply;
    if (cmd[0] == 0x4F) return writeQueue.isNotEmpty ? writeQueue.removeAt(0) : writeReply;
    return null;
  }

  @override
  Future<KernelSettings?> readSettings() async => null;

  @override
  Future<Map<int, WatchModule>?> readModules() async => const {};

  /// Bağlantı koptu ve yeniden kuruldu: AppState saatten okur.
  Future<void> reconnect() async {
    state = KernelState.idle;
    notifyListeners();
    state = KernelState.ready;
    notifyListeners();
    await Future<void>.delayed(const Duration(milliseconds: 300));
  }
}

Future<(AppState, RecLink, Directory)> realApp(String version, {Map<String, Object> prefs = const {}}) async {
  SharedPreferences.setMockInitialValues({'locale': 'tr', ...prefs});
  final p = await SharedPreferences.getInstance();
  final tmp = Directory.systemTemp.createTempSync('reollee');
  final link = RecLink(version);
  final app = AppState(link: link, prefs: p, store: FirmwareStore(tmp));
  app.watchVersion = version;
  return (app, link, tmp);
}

// ------------------------------------------------------------------ ekran düzeyi (gösterim)
/// Sahip kartı yazmasını kaydeden gösterim bağlantısı; cevaplar ve bulunan saatin kartı ayarlanır.
class OwnerLink extends DemoLink {
  OwnerLink({super.ready});
  final List<(OwnerField, String)> written = [];

  /// Bu alana verilecek cevap (yoksa OK).
  final Map<OwnerField, OwnerWrite> replies = {};
  OwnerCard? found;
  int peeks = 0;

  @override
  Future<OwnerWrite> writeOwnerField(OwnerField field, String value) async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    written.add((field, value));
    return replies[field] ?? OwnerWrite.ok;
  }

  @override
  Future<OwnerCard?> peekOwner(String id) async {
    peeks++;
    await Future<void>.delayed(const Duration(milliseconds: 400));
    return found;
  }
}

/// Sahip kartını bilmeyen çekirdek (dev18).
class Dev18State extends DemoState {
  Dev18State({required super.link, required super.prefs, required super.store});
  @override
  Caps get caps => const Caps(settings: true, texts: true, dayDe: true, alarms: true, lostSwitch: true, quietOff: true);
}

void viewPhone(WidgetTester t) {
  t.view.physicalSize = const Size(390 * 3, 844 * 3);
  t.view.devicePixelRatio = 3;
  t.view.padding = const FakeViewPadding(top: 54 * 3, bottom: 34 * 3);
  addTearDown(t.view.reset);
}

Future<(DemoState, OwnerLink, Directory)> boot(
  WidgetTester t, {
  String start = 'home',
  bool ready = true,
  bool dev18 = false,
  bool paired = true,
  OwnerCard? owner,
  void Function(DemoState)? setup,
}) async {
  viewPhone(t);
  SharedPreferences.setMockInitialValues({'locale': 'tr'});
  final prefs = await SharedPreferences.getInstance();
  final tmp = Directory.systemTemp.createTempSync('reollee');
  final link = OwnerLink(ready: ready);
  final store = FirmwareStore(tmp);
  final app = dev18 ? Dev18State(link: link, prefs: prefs, store: store) : DemoState(link: link, prefs: prefs, store: store);
  if (owner != null) app.owner = owner;
  if (!ready && paired) {
    app.pairedId = 'demo';
    app.lostNumber = '+00 12 345 67 89';
  }
  if (!paired) app.pairedId = null;
  setup?.call(app);
  if (ready) await t.runAsync(app.refreshWatch);
  await t.pumpWidget(Ble91App(app: app, start: paired ? start : null));
  await t.pump(const Duration(milliseconds: 300));
  return (app, link, tmp);
}

Future<void> end(WidgetTester t, Directory tmp) async {
  await t.pumpWidget(const SizedBox());
  await t.pump(const Duration(seconds: 2));
  tmp.deleteSync(recursive: true);
}

Future<void> tap(WidgetTester t, String text) async {
  final f = find.text(text);
  expect(f, findsWidgets, reason: 'ekranda yok: $text');
  await t.ensureVisible(f.first);
  await t.pump();
  await t.tap(f.first);
  await t.pump(const Duration(milliseconds: 50));
  await t.pump(const Duration(milliseconds: 300));
}

Future<void> settle(WidgetTester t, [int ms = 1200]) async {
  for (var i = 0; i < ms ~/ 100; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

String page(WidgetTester t) => t.state<ShellState>(find.byType(AppShell)).id;
bool shows(String s) => find.text(s).evaluate().isNotEmpty;
bool showsPart(String s) => find.textContaining(s).evaluate().isNotEmpty;

/// Sahiplik ekranındaki alanlar (sırayla ad, e-posta, telefon).
Finder fieldOf(OwnerField f) => find.descendant(of: find.byType(OwnerFieldRow).at(f.index), matching: find.byType(TextField));
String textOf(WidgetTester t, OwnerField f) => t.widget<TextField>(fieldOf(f)).controller!.text;

/// "Saate yaz" basılabilir mi (sönük düğme dokunmayı almaz).
bool ctaLive(WidgetTester t) {
  final cta = t.widget<Cta>(find.byType(Cta));
  return cta.onTap != null && cta.busyLabel == null;
}

Future<void> loadFonts() async {
  final loader = FontLoader('Overpass');
  for (final w in [400, 600, 700, 800, 900]) {
    loader.addFont(rootBundle.load('assets/fonts/Overpass-$w.ttf'));
  }
  await loader.load();
}

void main() {
  setUpAll(loadFonts);

  // ---------------------------------------------------------------- protokol
  group('protokol', () {
    test("'O' '?' tam 2 bayt; 'O' 'W' alan değer; boş değer 3 bayt (siler); kurala uymayan gönderilmez", () {
      expect(KernelCommands.ownerRead(), [0x4F, 0x3F]);
      expect(KernelCommands.ownerWrite(OwnerField.name, 'Ali'), [0x4F, 0x57, 0, 0x41, 0x6C, 0x69]);
      expect(KernelCommands.ownerWrite(OwnerField.mail, 'ş@x'), [0x4F, 0x57, 1, 0xC5, 0x9F, 0x40, 0x78]);
      expect(KernelCommands.ownerWrite(OwnerField.phone, ''), [0x4F, 0x57, 2]);
      expect(KernelCommands.ownerWrite(OwnerField.phone, '+00 76-1'), [0x4F, 0x57, 2, ...ascii.encode('+00 76-1')]);
      expect(KernelCommands.ownerWrite(OwnerField.phone, '0800 BLE'), isNull);
      expect(KernelCommands.ownerWrite(OwnerField.name, 'a|b'), isNull);
      // menü yerleşimi de 'O' ile başlar: sahip komutları ondan ikinci baytla ayrılır ('?' / 'W', sayı değil)
      expect(KernelCommands.writeMenu([0], [3]), [0x4F, 1, 0, 1, 3]);
    });

    test('cevap çözücü: O|||, tek alan, üç alan, UTF-8; bozuk cevap ve eski çekirdek null', () {
      expect(OwnerCard.parse('O|||'), OwnerCard.empty);
      expect(OwnerCard.parse('O|||')!.isEmpty, isTrue);
      expect(OwnerCard.parse('O||emek@example.org|'), const OwnerCard(mail: 'emek@example.org'));
      expect(OwnerCard.parse('O|||+00 12'), const OwnerCard(phone: '+00 12'));
      expect(
        OwnerCard.parse(wire('O|Emek Süna Öz|emek@example.org|+00 12 345 67 89')),
        const OwnerCard(name: 'Emek Süna Öz', mail: 'emek@example.org', phone: '+00 12 345 67 89'),
      );
      expect(OwnerCard.parseBytes(utf8.encode('O|Şule Ğ||')), const OwnerCard(name: 'Şule Ğ'));
      expect(sample.lines, ['Emek Suna', 'emek@example.org', '+00 12 345 67 89']);
      expect(const OwnerCard(phone: '1').lines, ['1']);
      for (final bad in [
        null,
        '',
        'O',
        'O|',
        'O||',
        'O||||',
        'O|a|b|c|d',
        'OK OW',
        'ERR OW',
        'ERR AUTH', // dev16–18 açık yol
        'ERR O', // dev16–18 şifreli yol (menü komutu)
        'ERR ?', // test yapısı
        'X|a|b|c',
        'O|||abc', // telefonda harf
        'O|${'a' * 41}||', // ad 40 baytı aşıyor
        'O||${'a' * 61}|',
        'O|||${'1' * 25}',
        'O|Ali|x\u0100|', // bayt dışı karakter: bağlantının dizesi değil
      ]) {
        expect(OwnerCard.parse(bad), isNull, reason: '$bad');
      }
      expect(OwnerCard.parseBytes([0x4F, 0x7C, 0xC5, 0x7C, 0x7C]), isNull, reason: 'yarım UTF-8 dizisi');
      expect(OwnerCard.parseBytes([0x4F, 0x7C, 0xFF, 0x7C, 0x7C]), isNull);
      // sınırda tam: 20 tane iki baytlık harf = 40 bayt
      expect(OwnerCard.parse(wire('O|${'ş' * 20}||'))!.name, 'ş' * 20);
      expect(OwnerCard.parse(wire('O|${'ş' * 20}a||')), isNull);
    });

    test('saatten okunan kartta denetim ve yön karakterleri ekrana basılmadan çıkarılır (C0, C1, U+200E/F, U+202A–E, U+2066–9)', () {
      const hidden = [
        '\u0001',
        '\u001F',
        '\u007F',
        '\u0080',
        '\u0085',
        '\u009F',
        '\u200E',
        '\u200F',
        '\u202A',
        '\u202B',
        '\u202C',
        '\u202D',
        '\u202E',
        '\u2066',
        '\u2067',
        '\u2068',
        '\u2069',
      ];
      for (final h in hidden) {
        final c = OwnerCard.parse(wire('O|Emek${h}Suna|em${h}ek@example.org|+00$h 12'));
        expect(
          c,
          const OwnerCard(name: 'EmekSuna', mail: 'emek@example.org', phone: '+00 12'),
          reason: 'U+${h.codeUnitAt(0).toRadixString(16)}',
        );
      }
      // sahte cihaz: ters yön işaretiyle adı ya da numarayı başka gösterme denemesi
      final spoof = OwnerCard.parseBytes(utf8.encode('O|\u202Eanus kemE||\u202D+00 99'))!;
      expect(spoof.name.runes.any(ownerHiddenChar), isFalse);
      expect(spoof.phone, '+00 99');
      // telefondaki kopya da temizlenir
      expect(OwnerCard.fromJson(jsonEncode({'n': 'A\u202Eb', 'm': '', 'p': '1\u200F2'})), const OwnerCard(name: 'Ab', phone: '12'));
      expect(OwnerCard.fromJson(sample.toJson()), sample);
      expect(OwnerCard.fromJson('bozuk'), isNull);
    });

    test('gönderme denetimi: bayt sınırı, UTF-8, |, C0, 0x7F, C1 ve yön karakterleri yasak; telefon [0-9+ -]', () {
      expect(ownerValueOk(OwnerField.name, ''), isTrue);
      expect(ownerValueOk(OwnerField.name, 'a' * 40), isTrue);
      expect(ownerValueOk(OwnerField.name, 'a' * 41), isFalse);
      expect(ownerValueOk(OwnerField.name, 'ğ' * 20), isTrue);
      expect(ownerValueOk(OwnerField.name, '${'ğ' * 20}a'), isFalse);
      expect(ownerValueOk(OwnerField.mail, 'a' * 60), isTrue);
      expect(ownerValueOk(OwnerField.mail, 'a' * 61), isFalse);
      expect(ownerValueOk(OwnerField.phone, '1' * 24), isTrue);
      expect(ownerValueOk(OwnerField.phone, '1' * 25), isFalse);
      expect(ownerValueOk(OwnerField.phone, '+00 76-123'), isTrue);
      expect(ownerValueOk(OwnerField.phone, '+00 (76)'), isFalse);
      expect(ownerValueOk(OwnerField.name, '😀' * 10), isTrue, reason: '4 baytlık karakterler: 40 bayt');
      expect(ownerValueOk(OwnerField.name, 'a|b'), isFalse);
      for (final r in [0x00, 0x09, 0x0A, 0x1F, 0x7F, 0x80, 0x85, 0x9F, 0x200E, 0x200F, 0x202A, 0x202C, 0x202E, 0x2066, 0x2069]) {
        expect(ownerValueOk(OwnerField.name, 'a${String.fromCharCode(r)}b'), isFalse, reason: 'U+${r.toRadixString(16)}');
        expect(ownerHasBadChar('x${String.fromCharCode(r)}'), isTrue);
        expect(KernelCommands.ownerWrite(OwnerField.mail, 'a${String.fromCharCode(r)}@b'), isNull);
      }
      // sınırdaki komşular geçer
      for (final r in [0x20, 0x7E, 0xA0, 0x200D, 0x2029, 0x202F, 0x2065, 0x206A]) {
        expect(ownerValueOk(OwnerField.name, 'a${String.fromCharCode(r)}b'), isTrue, reason: 'U+${r.toRadixString(16)}');
      }
      expect(ownerValueOk(OwnerField.name, 'a\uD800b'), isFalse, reason: 'eşsiz vekil geçerli UTF-8 değil');
    });

    test('çok baytlı karakter sınırda bölünmez (alanın bayt sınırı)', () {
      expect(ownerFit('aş', 2), 'a');
      expect(ownerFit('aş', 3), 'aş');
      expect(ownerFit('a😀', 4), 'a');
      expect(ownerFit('ğ' * 25, 40), 'ğ' * 20);
      const fmt = OwnerBytesFormatter(40);
      final pasted = fmt.formatEditUpdate(TextEditingValue.empty, TextEditingValue(text: 'ğ' * 30, selection: const TextSelection.collapsed(offset: 30)));
      expect(pasted.text, 'ğ' * 20);
      expect(utf8.encode(pasted.text).length, 40);
      final full = TextEditingValue(text: 'a' * 39, selection: const TextSelection.collapsed(offset: 39));
      expect(fmt.formatEditUpdate(full, TextEditingValue(text: '${'a' * 39}ş', selection: const TextSelection.collapsed(offset: 40))).text, 'a' * 39);
      final mid = TextEditingValue(text: 'a' * 40, selection: const TextSelection.collapsed(offset: 3));
      expect(fmt.formatEditUpdate(mid, TextEditingValue(text: 'aaab${'a' * 37}', selection: const TextSelection.collapsed(offset: 4))), mid);
    });

    test('yazma cevapları: OK OW, ERR OW, ERR OW STORE; başka her şey olmadı', () {
      expect(ownerWriteResult('OK OW'), OwnerWrite.ok);
      expect(ownerWriteResult('ERR OW'), OwnerWrite.invalid);
      expect(ownerWriteResult('ERR OW STORE'), OwnerWrite.store);
      for (final r in [null, 'OK O', 'ERR O', 'ERR ?', 'ERR AUTH']) {
        expect(ownerWriteResult(r), OwnerWrite.failed, reason: '$r');
      }
    });
  });

  // ---------------------------------------------------------------- bağlantı: şifreli yol, sürüm kapısı, yazma kuralı
  group('bağlantı', () {
    test("dev18 saate hiçbir 'O' sahip komutu gitmez: okuma, yazma, bağlanma", () async {
      final (app, link, tmp) = await realApp('0.2.0-dev18');
      link.readReply = 'O|Ali||';
      link.writeReply = 'OK OW';
      expect(app.caps.owner, isFalse);
      expect(await link.readOwner(), isNull);
      expect(await link.writeOwnerField(OwnerField.name, 'Ali'), OwnerWrite.unsupported);
      expect(await app.readOwner(), isFalse);
      expect(await app.writeOwner(sample), OwnerWrite.unsupported);
      await link.reconnect();
      expect(link.oCommands, isEmpty);
      expect(app.owner, isNull);
      link.dispose();
      tmp.deleteSync(recursive: true);
    });

    test('dev19: bağlanınca kart şifreli yoldan okunur, telefonda saklanır (gizli değil)', () async {
      final (app, link, tmp) = await realApp('0.2.0-dev19');
      link.readReply = wire('O|Emek Suna|emek@example.org|+00 12');
      expect(app.caps.owner, isTrue);
      await link.reconnect();
      expect(link.oCommands.single, [0x4F, 0x3F], reason: 'command() mühürler: şifreli yol');
      expect(app.owner, const OwnerCard(name: 'Emek Suna', mail: 'emek@example.org', phone: '+00 12'));
      expect(OwnerCard.fromJson(app.prefs.getString('owner')), app.owner);
      // bozuk cevap telefondaki kopyayı silmez
      link.readReply = 'ERR O';
      expect(await app.readOwner(), isFalse);
      expect(app.owner!.name, 'Emek Suna');
      link.dispose();
      tmp.deleteSync(recursive: true);
    });

    test('kendiliğinden yazma yok: telefondaki kopya saatten farklıyken bağlanınca yalnız okunur, kopya saatten güncellenir', () async {
      // telefonda eski kart, saatte başka bir cihazın yazdığı (ya da silinmiş) kart
      final (app, link, tmp) = await realApp('0.2.0-dev19', prefs: {'owner': sample.toJson()});
      link.readReply = wire('O|Başka Ad||');
      link.writeReply = 'OK OW';
      await link.reconnect();
      await link.reconnect(); // ikinci bağlantı da yalnız okur
      expect(link.oWrites, isEmpty, reason: "saatte kart her değiştiğinde flash sayfaları silinir: 'O' 'W' yalnız Saate yaz'dan");
      expect(link.oCommands.length, 2);
      expect(app.owner, const OwnerCard(name: 'Başka Ad'));
      link.readReply = 'O|||';
      await link.reconnect();
      expect(app.owner!.isEmpty, isTrue);
      expect(link.oWrites, isEmpty);
      // eşitleme ve okuma yolları da yazmaz
      await app.refreshWatch();
      await app.readOwner();
      expect(link.oWrites, isEmpty);
      link.dispose();
      tmp.deleteSync(recursive: true);
    });

    test("'O' 'W' gönderebilen tek yol: sahiplik ekranının Saate yaz düğmesi → AppState.writeOwner → bağlantı", () {
      final calls = <String>[];
      for (final f in Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart'))) {
        final src = f.readAsStringSync();
        for (final m in RegExp(r'\b(writeOwnerField|writeOwner|ownerWrite|writeOwnerCard)\(').allMatches(src)) {
          final before = src.substring(0, m.start);
          if (RegExp(r'(Future<\w+>|Uint8List\?|void)\s*$').hasMatch(before)) continue; // tanım
          calls.add('${f.path.replaceAll('\\', '/')}: ${m[1]}');
        }
        for (final m in RegExp(r'\? writeOwnerCard|writeOwnerCard :').allMatches(src)) {
          calls.add('${f.path.replaceAll('\\', '/')}: düğme ${m[0]}');
        }
      }
      calls.sort();
      expect(calls, [
        'lib/app/app_state.dart: writeOwnerField', // yalnız writeOwner içinde, değişen alan başına
        'lib/kernel/kernel_link.dart: ownerWrite', // komut yalnız writeOwnerField'da kurulur
        'lib/screens/sahiplik.dart: düğme ? writeOwnerCard', // yalnız Saate yaz düğmesi
        'lib/screens/sahiplik.dart: writeOwner', // writeOwnerCard içinde
      ]);
      final kl = File('lib/kernel/kernel_link.dart').readAsStringSync();
      expect(RegExp(r'KernelCommands\.ownerWrite\(').allMatches(kl).length, 1);
      // klavyenin "bitti" tuşu (Mac'te Enter) saate yazmaz: hiçbir onSubmitted ya da onEditingComplete yazma yoluna gitmez
      for (final path in ['lib/screens/sahiplik.dart', 'lib/ui/owner_card.dart']) {
        final src = File(path).readAsStringSync();
        expect(RegExp(r'(onSubmitted|onEditingComplete):[^\n]*(writeOwner|Cta|cta)').hasMatch(src), isFalse, reason: path);
      }
      expect(File('lib/screens/sahiplik.dart').readAsStringSync().contains('onSubmitted: f == OwnerField.phone ? ownerFocus[f.index].unfocus'), isTrue);
    });

    test('yalnız kullanıcının değiştirdiği alanlar yazılır; boşaltılan alan silinir (3 bayt)', () async {
      final (app, link, tmp) = await realApp('0.2.0-dev19', prefs: {'owner': sample.toJson()});
      expect(app.owner, sample);
      link.writeReply = 'OK OW';
      expect(await app.writeOwner(const OwnerCard(name: 'Emek Suna', mail: 'yeni@example.org', phone: '+00 12 345 67 89')), OwnerWrite.ok);
      expect(link.oWrites.single, [0x4F, 0x57, 1, ...ascii.encode('yeni@example.org')]);
      link.sent.clear();
      expect(await app.writeOwner(const OwnerCard(mail: 'yeni@example.org')), OwnerWrite.ok);
      expect(link.oWrites.map((c) => c.toList()).toList(), [
        [0x4F, 0x57, 0],
        [0x4F, 0x57, 2],
      ]);
      expect(app.owner, const OwnerCard(mail: 'yeni@example.org'));
      link.sent.clear();
      expect(await app.writeOwner(const OwnerCard(mail: 'yeni@example.org')), OwnerWrite.ok, reason: 'değişen yok');
      expect(link.oCommands, isEmpty, reason: 'değişen yoksa okuma da yok');
      link.dispose();
      tmp.deleteSync(recursive: true);
    });

    test('yazmadan önce saat yeniden okunur: başka cihazın yazdığı alan ezilmez, saatte zaten aynı olan yazılmaz', () async {
      final (app, link, tmp) = await realApp('0.2.0-dev19', prefs: {'owner': sample.toJson()});
      link.writeReply = 'OK OW';
      // ekran sample ile doldu; bu arada başka cihaz e-postayı değiştirdi ve adı kullanıcının yazacağı değere getirdi
      link.readReply = wire('O|Emek S.|ikinci@example.org|+00 12 345 67 89');
      final typed = const OwnerCard(name: 'Emek S.', mail: 'emek@example.org', phone: '+00 99'); // kullanıcı adı ve telefonu değiştirdi
      expect(await app.writeOwner(typed, base: sample), OwnerWrite.ok);
      expect(link.oWrites.single, [0x4F, 0x57, 2, ...ascii.encode('+00 99')], reason: 'ad saatte zaten aynı; e-postaya dokunulmadı');
      expect(app.owner, const OwnerCard(name: 'Emek S.', mail: 'ikinci@example.org', phone: '+00 99'));
      link.dispose();
      tmp.deleteSync(recursive: true);
    });

    test('ERR OW ve ERR OW STORE: durulur, o ana kadar yazılanlar kopyada; geçersiz karakterde hiçbir şey gitmez', () async {
      final (app, link, tmp) = await realApp('0.2.0-dev19', prefs: {'owner': OwnerCard.empty.toJson()});
      link.writeQueue.addAll(['OK OW', 'ERR OW STORE']);
      expect(await app.writeOwner(sample), OwnerWrite.store);
      expect(link.oWrites.length, 2, reason: 'telefon alanı denenmedi');
      expect(app.owner, const OwnerCard(name: 'Emek Suna'));
      link.sent.clear();
      link.writeQueue.add('ERR OW');
      expect(await app.writeOwner(sample), OwnerWrite.invalid);
      expect(link.oWrites.length, 1, reason: 'yalnız e-posta denendi, durdu');
      expect(app.owner, const OwnerCard(name: 'Emek Suna'));
      link.sent.clear();
      expect(await app.writeOwner(const OwnerCard(name: 'Emek\u202ESuna', mail: 'a@b')), OwnerWrite.invalid);
      expect(await app.writeOwner(const OwnerCard(name: 'Emek\u0085Suna')), OwnerWrite.invalid);
      expect(link.oCommands, isEmpty, reason: 'gönderilmeden reddedildi');
      link.writeReply = null; // saat cevap vermedi
      expect(await app.writeOwner(const OwnerCard(name: 'Emek Suna', mail: 'x@y')), OwnerWrite.failed);
      link.dispose();
      tmp.deleteSync(recursive: true);
    });

    test('saati unut: telefondaki kart kopyası silinir', () async {
      final (app, link, tmp) = await realApp('0.2.0-dev19', prefs: {'owner': sample.toJson()});
      await app.forget();
      expect(app.owner, isNull);
      expect(app.prefs.getString('owner'), isNull);
      tmp.deleteSync(recursive: true);
    });
  });

  group('eşleşmemiş cihaz: açık okuma (sahte saat)', () {
    const fast = LinkTimings(
      hello: Duration(milliseconds: 200),
      reply: Duration(milliseconds: 600),
      flow: Duration(milliseconds: 400),
      busyWait: Duration(milliseconds: 120),
      windowPoll: Duration(milliseconds: 20),
      windowMax: Duration(seconds: 3),
      pressPoll: Duration(milliseconds: 20),
      pressMax: Duration(seconds: 3),
    );
    late Directory tmp;
    setUp(() => tmp = Directory.systemTemp.createTempSync('ble91_owner_'));
    tearDown(() => tmp.deleteSync(recursive: true));

    List<Uint8List> oWrites(FakeWatch w) => w.writes.where((b) => b.isNotEmpty && b[0] == 0x4F).toList();

    test("dev19: selam, açık 'O' '?' (tam 2 bayt), kart; bağlantı kapatılır, içerik günlüğe girmez", () async {
      final w = FakeWatch()
        ..version = '0.2.0-dev19'
        ..openOwner = utf8.encode('O|Emek Süna|emek@example.org|+00 12 345 67 89');
      final link = KernelLink(transport: w, peers: PeerStore(tmp), timings: fast)..autoTime = false;
      final c = await link.peekOwner('fake');
      expect(c, const OwnerCard(name: 'Emek Süna', mail: 'emek@example.org', phone: '+00 12 345 67 89'));
      expect(oWrites(w).single, [0x4F, 0x3F]);
      expect(w.connected, isFalse);
      expect(link.state, KernelState.idle);
      expect(link.log.join('\n').contains('Süna'), isFalse);
      expect(link.log.join('\n').contains('emek@example.org'), isFalse);
      link.dispose();
    });

    test('dev19 boş kart O|||; sahte cihazın yön karakterleri çıkarılır', () async {
      final w = FakeWatch()
        ..version = '0.2.0-dev19'
        ..openOwner = utf8.encode('O|||');
      final link = KernelLink(transport: w, peers: PeerStore(tmp), timings: fast)..autoTime = false;
      expect((await link.peekOwner('fake'))!.isEmpty, isTrue);
      w.openOwner = utf8.encode('O|\u202Eanus\u2066||+00\u200F 1');
      expect(await link.peekOwner('fake'), const OwnerCard(name: 'anus', phone: '+00 1'));
      link.dispose();
    });

    test("dev18 ve eski çekirdek: 'O' hiç gönderilmez, null", () async {
      for (final w in [FakeWatch()..version = '0.2.0-dev18', FakeWatch(legacy: true)]) {
        w.openOwner = utf8.encode('O|Ali||');
        final link = KernelLink(transport: w, peers: PeerStore(tmp), timings: fast)..autoTime = false;
        expect(await link.peekOwner('fake'), isNull);
        expect(oWrites(w), isEmpty);
        expect(w.connected, isFalse);
        link.dispose();
      }
    });

    test('dev19 ama saat reddediyor (ERR AUTH): null, bağlantı durmaz', () async {
      final w = FakeWatch()..version = '0.2.0-dev19'; // openOwner yok: ERR AUTH
      final link = KernelLink(transport: w, peers: PeerStore(tmp), timings: fast)..autoTime = false;
      expect(await link.peekOwner('fake'), isNull);
      expect(oWrites(w).single, [0x4F, 0x3F]);
      expect(link.halted, isFalse);
      link.dispose();
    });

    test('oturumda kart şifreli okunur ve yazılır (dev19 sahte saat); oturumda açık O yok', () async {
      final w = FakeWatch()..version = '0.2.0-dev19';
      final link = KernelLink(transport: w, peers: PeerStore(tmp), timings: fast)..autoTime = false;
      expect(await link.startPairing('fake'), isTrue);
      w.onWait = w.pressA;
      expect(await link.submitCode(w.code!), isTrue);
      expect(link.isReady, isTrue);
      var owner = 'O|||';
      w.handlers[0x4F] = (pt) {
        if (pt.length == 2 && pt[1] == 0x3F) return owner;
        if (pt.length >= 3 && pt[1] == 0x57 && pt[2] == 0) {
          owner = 'O|${latin1.decode(pt.sublist(3))}||';
          return 'OK OW';
        }
        return 'ERR OW';
      };
      expect(await link.readOwner(), OwnerCard.empty);
      expect(await link.writeOwnerField(OwnerField.name, 'Şule'), OwnerWrite.ok);
      expect(await link.readOwner(), const OwnerCard(name: 'Şule'));
      expect(await link.writeOwnerField(OwnerField.mail, 'x'), OwnerWrite.invalid);
      expect(w.received.where((r) => r.startsWith('O')).length, 4);
      expect(oWrites(w), isEmpty, reason: 'oturumda açık O gönderilmez');
      link.dispose();
    });
  });

  // ---------------------------------------------------------------- açılış ekranı
  group('açılış ekranı', () {
    testWidgets('üç satır, kartın tamamı tek dokunma alanı → sahiplik ekranı; ekran okuyucu etiketi', (t) async {
      final sem = t.ensureSemantics();
      final (_, _, tmp) = await boot(t, owner: sample);
      for (final s in sample.lines) {
        expect(shows(s), isTrue, reason: s);
      }
      expect(shows(l.ownerAdd), isFalse);
      expect(find.bySemanticsLabel('Sahiplik, Emek Suna, emek@example.org, +00 12 345 67 89. Düzenle'), findsOneWidget);
      await t.tap(find.text('emek@example.org'));
      await t.pump(const Duration(milliseconds: 300));
      expect(page(t), 'owner');
      sem.dispose();
      await end(t, tmp);
    });

    testWidgets('yalnız ad; yalnız telefon: girilmeyen satırın yeri yok', (t) async {
      var (_, _, tmp) = await boot(t, owner: const OwnerCard(name: 'Emek Suna'));
      expect(shows('Emek Suna'), isTrue);
      expect(find.descendant(of: find.byType(OwnerCardView), matching: find.byType(Text)), findsOneWidget);
      await end(t, tmp);
      (_, _, tmp) = await boot(t, owner: const OwnerCard(phone: '+00 12 345 67 89'));
      expect(find.descendant(of: find.byType(OwnerCardView), matching: find.byType(Text)), findsOneWidget);
      expect(shows('+00 12 345 67 89'), isTrue);
      await end(t, tmp);
    });

    testWidgets('kart boş → "Sahiplik ekle" bağlantısı, dokununca sahiplik ekranı', (t) async {
      final (_, _, tmp) = await boot(t, owner: OwnerCard.empty);
      expect(find.byType(OwnerCardView), findsNothing);
      await tap(t, l.ownerAdd);
      expect(page(t), 'owner');
      expect(shows(l.ownerEmptyTitle), isTrue);
      await end(t, tmp);
    });

    testWidgets('saat bağlı değilken kart son kopyadan salt okunur; "Sahiplik ekle" gizli', (t) async {
      final sem = t.ensureSemantics();
      var (_, _, tmp) = await boot(t, ready: false, owner: sample);
      expect(shows('Emek Suna'), isTrue);
      expect(find.bySemanticsLabel('Sahiplik, Emek Suna, emek@example.org, +00 12 345 67 89'), findsOneWidget);
      await t.tap(find.text('Emek Suna'));
      await t.pump(const Duration(milliseconds: 300));
      expect(page(t), 'home', reason: 'salt okunur');
      await end(t, tmp);
      (_, _, tmp) = await boot(t, ready: false, owner: OwnerCard.empty);
      expect(shows(l.ownerAdd), isFalse);
      sem.dispose();
      await end(t, tmp);
    });

    testWidgets('eski çekirdek (dev18): kart ve "Sahiplik ekle" yok', (t) async {
      final (_, link, tmp) = await boot(t, dev18: true, owner: OwnerCard.empty);
      expect(shows(l.ownerAdd), isFalse);
      expect(find.byType(OwnerCardView), findsNothing);
      expect(link.written, isEmpty);
      await end(t, tmp);
    });

    testWidgets('kart henüz okunmadıysa (bilinmiyor) hiçbiri görünmez', (t) async {
      final (_, _, tmp) = await boot(t, setup: (s) => s.owner = null);
      expect(shows(l.ownerAdd), isFalse);
      expect(find.byType(OwnerCardView), findsNothing);
      await end(t, tmp);
    });
  });

  // ---------------------------------------------------------------- sahiplik ekranı
  group('sahiplik ekranı', () {
    testWidgets('boş: "Sahibi?", tek paragraf, düğme sönük; yazınca etkin; yazılıyor; bitince açılış ekranı ve kart', (t) async {
      final sem = t.ensureSemantics();
      final (app, link, tmp) = await boot(t, start: 'owner', owner: OwnerCard.empty);
      expect(shows(l.ownerEmptyTitle), isTrue);
      expect(showsPart('Saatini kaybedersen bulan kişi'), isTrue); // paragraf sayıdan sonraki boşluğu bölünmez yapar (BLE91)
      expect(shows(l.ownerClearBody), isFalse);
      expect(find.byType(OwnerFieldRow), findsNWidgets(3));
      expect(ctaLive(t), isFalse);
      await t.enterText(fieldOf(OwnerField.name), 'Emek Suna ');
      await t.enterText(fieldOf(OwnerField.phone), '+00 12abc');
      await t.pump();
      expect(textOf(t, OwnerField.phone), '+00 12', reason: 'telefon süzgeci');
      expect(ctaLive(t), isTrue);
      await tap(t, l.actionWriteToWatch);
      expect(shows(l.statusWriting), isTrue);
      expect(t.widget<TextField>(fieldOf(OwnerField.name)).enabled, isFalse, reason: 'yazarken alan basılmaz');
      await settle(t, 1500);
      expect(page(t), 'home');
      expect(link.written, [(OwnerField.name, 'Emek Suna'), (OwnerField.phone, '+00 12')], reason: 'e-posta değişmedi: gitmedi');
      expect(app.owner, const OwnerCard(name: 'Emek Suna', phone: '+00 12'));
      expect(shows('Emek Suna'), isTrue);
      sem.dispose();
      await end(t, tmp);
    });

    testWidgets('klavyenin "bitti" tuşu (Mac\'te Enter) yalnız klavyeyi kapatır; saate yalnız "Saate yaz" yazar', (t) async {
      final (app, link, tmp) = await boot(t, start: 'owner', owner: sample);
      await t.enterText(fieldOf(OwnerField.name), 'Emek S.');
      await t.tap(fieldOf(OwnerField.phone));
      await t.pump();
      expect(ctaLive(t), isTrue, reason: 'geçerli bir değişiklik var');
      await t.testTextInput.receiveAction(TextInputAction.done);
      await settle(t, 1500);
      expect(link.written, isEmpty, reason: '"bitti" saate yazmamalı');
      expect(page(t), 'owner');
      expect(textOf(t, OwnerField.name), 'Emek S.', reason: 'girilen kalır');
      expect(t.widget<TextField>(fieldOf(OwnerField.phone)).focusNode!.hasFocus, isFalse, reason: 'klavye kapandı');
      // ad alanında "sonraki" de yazmaz, yalnız odağı ilerletir
      await t.tap(fieldOf(OwnerField.name));
      await t.pump();
      await t.testTextInput.receiveAction(TextInputAction.next);
      await settle(t, 600);
      expect(link.written, isEmpty);
      expect(t.widget<TextField>(fieldOf(OwnerField.mail)).focusNode!.hasFocus, isTrue);
      await tap(t, l.actionWriteToWatch);
      await settle(t, 1500);
      expect(link.written, [(OwnerField.name, 'Emek S.')]);
      expect(app.owner!.name, 'Emek S.');
      await end(t, tmp);
    });

    testWidgets('alanın sonundaki sekme kırpılır: hata görünmez, düğme etkin, kırpılmış değer yazılır', (t) async {
      final (_, link, tmp) = await boot(t, start: 'owner', owner: OwnerCard.empty);
      await t.enterText(fieldOf(OwnerField.name), 'Emek Suna\t');
      await t.pump();
      expect(shows(l.ownerBadChar), isFalse);
      expect(ctaLive(t), isTrue);
      await t.enterText(fieldOf(OwnerField.name), 'Emek\tSuna');
      await t.pump();
      expect(shows(l.ownerBadChar), isTrue, reason: 'ortadaki sekme saate gider: hata');
      expect(ctaLive(t), isFalse);
      await t.enterText(fieldOf(OwnerField.name), 'Emek Suna\t');
      await t.pump();
      await tap(t, l.actionWriteToWatch);
      await settle(t, 1500);
      expect(link.written, [(OwnerField.name, 'Emek Suna')]);
      await end(t, tmp);
    });

    testWidgets('dolu: "Kayıtlı.", silme paragrafı; alanı boşaltınca yalnız o alan silinir', (t) async {
      final (app, link, tmp) = await boot(t, start: 'owner', owner: sample);
      expect(shows(l.lostSavedTitle), isTrue);
      expect(shows(l.ownerClearBody), isTrue);
      expect(textOf(t, OwnerField.mail), 'emek@example.org');
      await t.enterText(fieldOf(OwnerField.mail), '');
      await t.pump();
      await tap(t, l.actionWriteToWatch);
      await settle(t, 1500);
      expect(link.written, [(OwnerField.mail, '')]);
      expect(app.owner, const OwnerCard(name: 'Emek Suna', phone: '+00 12 345 67 89'));
      await end(t, tmp);
    });

    testWidgets('her alan boşaltılıp yazılınca kart kalkar, açılış ekranında yine "Sahiplik ekle"', (t) async {
      final (app, _, tmp) = await boot(
        t,
        start: 'owner',
        owner: const OwnerCard(name: 'Emek Suna'),
      );
      await t.enterText(fieldOf(OwnerField.name), '');
      await t.pump();
      await tap(t, l.actionWriteToWatch);
      await settle(t, 1500);
      expect(app.owner!.isEmpty, isTrue);
      expect(page(t), 'home');
      expect(shows(l.ownerAdd), isTrue);
      await end(t, tmp);
    });

    testWidgets('ekran açılıp kapanınca, değişiklik yokken hiçbir şey yazılmaz', (t) async {
      final (_, link, tmp) = await boot(t, start: 'owner', owner: sample);
      expect(ctaLive(t), isFalse);
      await tap(t, l.commonBack);
      expect(page(t), 'home');
      await settle(t, 1000);
      expect(link.written, isEmpty);
      await end(t, tmp);
    });

    testWidgets('saatin reddettiği karakter (yön, C1, |): alanın altında hata, düğme sönük, hiçbir şey gitmez', (t) async {
      final (_, link, tmp) = await boot(t, start: 'owner', owner: OwnerCard.empty);
      for (final bad in ['Emek\u202ESuna', 'Emek\u0085Suna', 'Emek|Suna', 'Emek\u2067Suna', 'Emek\u200FSuna']) {
        await t.enterText(fieldOf(OwnerField.name), bad);
        await t.pump();
        expect(shows(l.ownerBadChar), isTrue, reason: bad);
        expect(ctaLive(t), isFalse, reason: bad);
      }
      await t.enterText(fieldOf(OwnerField.name), 'Emek Suna');
      await t.pump();
      expect(shows(l.ownerBadChar), isFalse);
      expect(ctaLive(t), isTrue);
      expect(link.written, isEmpty);
      await end(t, tmp);
    });

    testWidgets('ERR OW STORE: "Olmadı" yer yok der; yeniden denemede alanlar yazılanla dolu, yazılan yeniden gitmez', (t) async {
      final (app, link, tmp) = await boot(t, start: 'owner', owner: OwnerCard.empty);
      link.replies[OwnerField.mail] = OwnerWrite.store;
      await t.enterText(fieldOf(OwnerField.name), 'Emek Suna');
      await t.enterText(fieldOf(OwnerField.mail), 'emek@example.org');
      await t.pump();
      await tap(t, l.actionWriteToWatch);
      await settle(t, 1500);
      expect(page(t), 'wrfail');
      expect(shows(l.ownerFaultStore), isTrue);
      expect(app.owner, const OwnerCard(name: 'Emek Suna'), reason: 'ad yazıldı, e-posta yazılmadı');
      await tap(t, l.actionRetry);
      expect(page(t), 'owner');
      expect(textOf(t, OwnerField.mail), 'emek@example.org');
      link.replies.clear();
      await tap(t, l.actionWriteToWatch);
      await settle(t, 1500);
      expect(link.written.last, (OwnerField.mail, 'emek@example.org'));
      expect(link.written.where((w) => w.$1 == OwnerField.name).length, 1, reason: 'ad yeniden gitmedi');
      await end(t, tmp);
    });

    testWidgets('ERR OW: "Olmadı" geçersiz karakter ya da uzunluk der', (t) async {
      final (_, link, tmp) = await boot(t, start: 'owner', owner: OwnerCard.empty);
      link.replies[OwnerField.name] = OwnerWrite.invalid;
      await t.enterText(fieldOf(OwnerField.name), 'Emek Suna');
      await t.pump();
      await tap(t, l.actionWriteToWatch);
      await settle(t, 1500);
      expect(shows(l.ownerFaultInvalid), isTrue);
      await end(t, tmp);
    });

    testWidgets('bayt sınırı: ada 40 bayttan fazlası yazılmaz, çok baytlı harf bölünmez', (t) async {
      final (_, _, tmp) = await boot(t, start: 'owner', owner: OwnerCard.empty);
      await t.enterText(fieldOf(OwnerField.name), 'ş' * 30);
      await t.pump();
      expect(textOf(t, OwnerField.name), 'ş' * 20);
      await end(t, tmp);
    });

    testWidgets('telefonda klavye açılınca odaktaki alan görünür (en alttaki telefon alanı)', (t) async {
      final (_, _, tmp) = await boot(t, start: 'owner', owner: sample);
      t.view.viewInsets = const FakeViewPadding(bottom: 336 * 3);
      await t.pump();
      await t.tap(fieldOf(OwnerField.phone));
      await settle(t, 600);
      final r = t.getRect(fieldOf(OwnerField.phone));
      expect(r.bottom, lessThanOrEqualTo(844 - 336.0), reason: 'alan klavyenin altında kaldı: $r');
      expect(r.top, greaterThanOrEqualTo(0));
      t.view.resetViewInsets();
      await end(t, tmp);
    });

    testWidgets('saat bağlı değilken alanlar kapalı, düğme yok', (t) async {
      final (_, _, tmp) = await boot(t, start: 'owner', ready: false, owner: sample);
      expect(t.widget<TextField>(fieldOf(OwnerField.name)).enabled, isFalse);
      expect(shows(l.actionWriteToWatch), isFalse);
      await end(t, tmp);
    });
  });

  // ---------------------------------------------------------------- saati bulan kişi
  group('saati bulan kişi', () {
    testWidgets('kart varken "Bulundu."dan sonra "Sahibi var."; "Bu saat benim" eşleşmeye geçer', (t) async {
      final (app, link, tmp) = await boot(t, ready: false, paired: false);
      link.found = sample;
      await tap(t, l.pairIdleAction);
      await settle(t, 3000);
      expect(shows(l.pairFoundTitle), isTrue);
      await settle(t, 2000);
      expect(link.peeks, 1);
      expect(app.foundOwner, sample);
      expect(shows(l.ownerFoundBody), isTrue);
      expect(shows('Emek Suna'), isTrue);
      expect(shows('emek@example.org'), isTrue);
      await tap(t, l.ownerMineAction);
      await settle(t, 400);
      expect(showsPart(l.pairAllow1Title.split('\n').last), isTrue, reason: 'eşleşmenin ilk adımı');
      await end(t, tmp);
    });

    testWidgets('"Bulundu." ekranında kart okunurken Vazgeç vardır ve başa döner', (t) async {
      final (app, link, tmp) = await boot(t, ready: false, paired: false);
      link.found = sample;
      await tap(t, l.pairIdleAction);
      await settle(t, 3000);
      expect(shows(l.pairFoundTitle), isTrue);
      expect(shows(l.commonCancel), isTrue);
      await tap(t, l.commonCancel);
      await settle(t, 2500);
      expect(shows(l.pairFoundTitle), isFalse);
      expect(shows(l.ownerFoundBody), isFalse, reason: 'vazgeçilen okuma "Sahibi var."a gitmez');
      expect(shows(l.pairIdleAction), isTrue);
      expect(app.paired, isFalse);
      await end(t, tmp);
    });

    testWidgets('kart yoksa (boş, eski çekirdek, okunamadı) bugünkü akış: "Bulundu."dan sonra eşleşme', (t) async {
      final (_, link, tmp) = await boot(t, ready: false, paired: false);
      link.found = null;
      await tap(t, l.pairIdleAction);
      await settle(t, 3000);
      expect(shows(l.pairFoundTitle), isTrue);
      await settle(t, 2000);
      expect(link.peeks, 1);
      expect(showsPart(l.pairAllow1Title.split('\n').last), isTrue);
      expect(shows(l.ownerMineAction), isFalse);
      await end(t, tmp);
    });

    testWidgets('yeniden eşleştirmede (onarım) saat yoklanmaz, "Sahibi var." çıkmaz', (t) async {
      viewPhone(t);
      SharedPreferences.setMockInitialValues({'locale': 'tr'});
      final prefs = await SharedPreferences.getInstance();
      final tmp = Directory.systemTemp.createTempSync('reollee');
      final link = OwnerLink(ready: false)..found = sample;
      final app = DemoState(link: link, prefs: prefs, store: FirmwareStore(tmp));
      app.pairedId = 'demo';
      app.repairing = true;
      await t.pumpWidget(Ble91App(app: app));
      var sawFound = false;
      for (var i = 0; i < 60; i++) {
        await t.pump(const Duration(milliseconds: 100));
        sawFound |= shows(l.pairFoundTitle);
        expect(shows(l.ownerFoundTitle), isFalse);
      }
      expect(sawFound, isTrue, reason: 'arama saati buldu');
      expect(link.peeks, 0);
      expect(app.foundOwner, isNull);
      await end(t, tmp);
    });

    Future<(DemoState, Directory)> owned(WidgetTester t, OwnerCard card) async {
      viewPhone(t);
      SharedPreferences.setMockInitialValues({'locale': 'tr'});
      final prefs = await SharedPreferences.getInstance();
      final tmp = Directory.systemTemp.createTempSync('reollee');
      final app = DemoState(link: OwnerLink(ready: false), prefs: prefs, store: FirmwareStore(tmp));
      app.pairedId = null;
      app.foundOwner = card;
      await t.pumpWidget(Ble91App(app: app, pairStart: PairStep.owned));
      await t.pump(const Duration(milliseconds: 300));
      return (app, tmp);
    }

    testWidgets('e-posta ve telefon yalnız düz yazı: dokunma alanı, alt çizgi, düğme yok; tek gövde; "Bu saat benim"', (t) async {
      final sem = t.ensureSemantics();
      var (_, tmp) = await owned(t, sample);
      expect(find.bySemanticsLabel(RegExp('^${l.a11yOwnerFound}')), findsOneWidget);
      expect(find.byType(OwnerFoundCard), findsOneWidget);
      expect(find.descendant(of: find.byType(OwnerFoundCard), matching: find.byType(Pressable)), findsNothing);
      expect(find.descendant(of: find.byType(OwnerFoundCard), matching: find.byType(GestureDetector)), findsNothing);
      for (final s in ['Emek Suna', 'emek@example.org', '+00 12 345 67 89']) {
        expect(t.widget<Text>(find.text(s)).style!.decoration, isNot(TextDecoration.underline), reason: s);
      }
      expect(t.widget<Text>(find.text('Emek Suna')).style!.fontWeight, FontWeight.w800);
      expect(t.widget<Text>(find.text('emek@example.org')).style!.fontWeight, FontWeight.w400);
      expect(shows(l.ownerFoundBody), isTrue);
      expect(l.ownerFoundBody, 'Bulduysan haber ver.');
      expect(find.byType(Cta), findsNothing, reason: 'düğme yok');
      expect(shows(l.ownerMineAction), isTrue);
      await end(t, tmp);
      (_, tmp) = await owned(t, const OwnerCard(mail: 'emek@example.org'));
      expect(shows(l.ownerFoundBody), isTrue, reason: 'adsız kartta da aynı gövde');
      expect(shows('emek@example.org'), isTrue);
      sem.dispose();
      await end(t, tmp);
    });

    testWidgets('sahte cihazın yön ve denetim karakterleri ekrana basılmaz', (t) async {
      final card = OwnerCard.parseBytes(utf8.encode('O|Emek\u202E Suna|em\u0085ek@example.org|+00\u2066 12'))!;
      final (_, tmp) = await owned(t, card);
      expect(shows('Emek Suna'), isTrue);
      expect(shows('emek@example.org'), isTrue);
      expect(shows('+00 12'), isTrue);
      for (final e in find.byType(Text).evaluate()) {
        final w = e.widget as Text;
        final s = w.data ?? w.textSpan?.toPlainText() ?? '';
        expect(s.runes.any((r) => r != 0x0A && ownerHiddenChar(r)), isFalse, reason: s); // başlığın satır sonu metnin içinde
      }
      await end(t, tmp);
    });
  });
}
