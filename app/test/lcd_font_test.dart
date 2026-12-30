// Ekran yazıları: uygulamanın çekirdek kopyası çekirdeğin kendisiyle aynı mı, kayıtlar saatin beklediği biçimde mi.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ble91/app/app_state.dart';
import 'package:ble91/app/demo.dart';
import 'package:ble91/app/lcd_font.dart';
import 'package:ble91/app/lcd_glass.dart';
import 'package:ble91/app/screen_texts.dart';
import 'package:ble91/kernel/firmware_store.dart';
import 'package:ble91/kernel/protocol.dart';
import 'dart:typed_data';

import 'package:shared_preferences/shared_preferences.dart';

/// Saatin yazı depolarını taklit eder; hataları elle verilir.
class FakeTexts extends DemoState {
  FakeTexts({required super.link, required super.prefs, required super.store});
  final Map<int, List<int>> slots = {};
  String? listReply; // verilirse 'V' 'L' bunu döner
  final Set<int> unreadable = {};
  int busyLeft = 0; // kaç yazma 'ERR V BUSY' alır
  final log = <String>[];

  @override
  Future<String?> textCommand(Uint8List cmd) async {
    String h(List<int> b) => b.map((v) => v.toRadixString(16).padLeft(2, '0')).join();
    switch (cmd[1]) {
      case 0x4C:
        return listReply ?? 'V|${slots.keys.fold<int>(0, (o, k) => o | 1 << k).toRadixString(16).padLeft(8, '0')}';
      case 0x52:
        if (unreadable.contains(cmd[2])) return null;
        return 'V|${cmd[2]}|${h(slots[cmd[2]] ?? const [])}';
      case 0x57:
        if (busyLeft > 0) {
          busyLeft--;
          return 'ERR V BUSY';
        }
        log.add('W${cmd[2]}');
        slots[cmd[2]] = cmd.sublist(3);
        return 'OK VW';
      case 0x58:
        log.add('X${cmd[2]}');
        slots.remove(cmd[2]);
        return 'OK VX';
    }
    return null;
  }
}

Future<FakeTexts> fake() async {
  SharedPreferences.setMockInitialValues({});
  final prefs = await SharedPreferences.getInstance();
  final tmp = Directory.systemTemp.createTempSync('reollee');
  addTearDown(() => tmp.deleteSync(recursive: true));
  return FakeTexts(link: DemoLink(ready: true), prefs: prefs, store: FirmwareStore(tmp));
}

Set<int> litWires(int pos, int mask) => {
  for (final w in kWires[pos])
    if (w.bits & mask != 0) w.address,
};

String hex(List<int> b) => b.map((v) => v.toRadixString(16).padLeft(2, '0')).join();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('her hane her karakterde çekirdeğin yaktığı telleri yakar (display.c disp_char)', () {
    final lines = File('test/data/lcd_kernel.txt').readAsLinesSync().where((s) => !s.startsWith('#')).toList();
    expect(lines.length, 950);
    var diff = 0;
    for (final line in lines) {
      final f = line.trim().split(' ').map(int.parse).toList();
      final pos = f[0], c = String.fromCharCode(f[1]);
      final kernel = f.sublist(2).toSet();
      final app = litWires(pos, glyph(pos, c));
      if (!(kernel.length == app.length && kernel.containsAll(app))) {
        diff++;
        if (diff < 5) fail('hane $pos "$c": çekirdek $kernel, uygulama $app');
      }
    }
    expect(diff, 0);
  });

  test('cam: 64 rakam teli ve iki nokta; bağlı çizgiler çekirdekteki gibi', () {
    final all = <int>{
      for (final ws in kWires)
        for (final w in ws) w.address,
    };
    expect(all.length, 66);
    expect(kWires.fold<int>(0, (n, ws) => n + ws.where((w) => w.letters != 'p').length), 64);
    String tie(int p, int a) => kWires[p].firstWhere((w) => w.address == a).letters.split('').toSet().join();
    expect(tie(1, 1 << 6 | 28).length, 2); // sağdaki iki dikey
    expect(tie(1, 1 << 6 | 29).length, 2); // soldaki iki dikey
    expect(tie(2, 1 << 6 | 24).length, 3); // üst, alt, orta
    expect(tie(4, 1 << 6 | 18).length, 2);
    expect(tie(6, 0 << 6 | 5).length, 2);
    expect(kGlass[2].any((s) => s.letter == 'f'), isFalse);
    expect(allBits(0), 0x1FF);
    expect(allBits(1), 0x17F);
  });

  test('okuma: hane 4 n yazısını n okur, hane 1 bütün çizgileri 8 okur, Pazar P|0', () {
    expect(readGlyph(4, glyph(4, 'n'), 'n'), 'n');
    expect(readGlyph(1, allBits(1) & 0x7F), '8');
    expect(readGlyph(0, glyph(0, 'P')), 'P');
    expect(readGlyph(1, glyph(1, 'Z')), '0'); // Z ikinci hanede 0'a döner: saatteki "PO" budur
    expect(readGlyph(1, glyph(1, 'A')), 'A');
    expect(readGlyph(0, 0x7F), '8');
  });

  test('Pazar düzeltmesi saate yazılan kayıtla aynı (000002505a73007700)', () {
    // 0.2.0-dev4'te saate yazılan kayıt: asıl yazı PZ, çizgiler PA. dev6'da varsayılan PA olduğu için bu kayıt artık
    // hiçbir yazıyla eşleşmez (zararsız, bir yer tutar).
    final f = TextFix(TextCtx.saatTr, 0, 'PZ', drawText(0, 'PA'));
    expect(hex(f.bytes), '000002505a73007700');
    expect(screenTexts('saat').first.orig, 'PA');
    final back = TextFix.parse(f.bytes)!;
    expect(back.orig, 'PZ');
    expect(back.masks, f.masks);
    expect(hex(KernelCommands.textWrite(0, f.bytes)), '565700000002505a73007700');
  });

  test('bozuk kayıt reddedilir (çekirdeğin txt_parse kuralları)', () {
    expect(TextFix.parse([0x05, 0, 1, 0x41, 0x01, 0]), isNull); // bilinmeyen yer
    expect(TextFix.parse([0x01, 9, 2, 0x41, 0x41, 1, 0, 1, 0]), isNull); // 10. haneyi aşar
    expect(TextFix.parse([0x01, 4, 1, 0x41, 0x80, 0]), isNull); // h yalnız hane 0'da
    expect(TextFix.parse([0x01, 1, 1, 0x41, 0x00, 1]), isNotNull); // nokta hane 1'de olur
    expect(TextFix.parse([0x01, 2, 1, 0x41, 0x00, 1]), isNull); // hane 2'de nokta yok
    expect(TextFix.parse([0x01, 0, 7, 65, 65, 65, 65, 65, 65, 65, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]), isNull); // en çok 6 hane
  });

  test('cevaplar: dolu yerler ve kayıt', () {
    expect(parseTextSlots('V|00000005'), 5);
    expect(parseTextSlots('ERR ?'), isNull);
    expect(parseTextRecord('V|0|000002505a73007700', 0), [0, 0, 2, 0x50, 0x5A, 0x73, 0, 0x77, 0]);
    expect(parseTextRecord('V|3|', 3), isEmpty);
    expect(parseTextRecord('V|3|00', 2), isNull);
  });

  test('envanter: her yazı kendi hanelerinde, sol üst iki hane, en çok altı hane', () {
    for (final id in ['saat', 'al', 'st', '00', 'wa', 'PL', '2F', 'Ht', 'HA', '8']) {
      final list = screenTexts(id);
      expect(list, isNotEmpty, reason: id);
      for (final t in list) {
        expect(t.length, inInclusiveRange(1, 6));
        expect(t.from + t.length, lessThanOrEqualTo(10));
        if (t.group == TextGroup.topLeft || t.group == TextGroup.daysTr || t.group == TextGroup.daysEn) expect((t.from, t.length), (0, 2));
        final f = TextFix(t.ctx, t.from, t.orig, t.defaults);
        expect(TextFix.parse(f.bytes), isNotNull, reason: '$id "${t.orig}"');
      }
      // aynı yerde aynı yazı iki kez olmaz (saatte tek kayıt eşleşir)
      final keys = {for (final t in list) '${t.ctx}/${t.from}/${t.orig}'};
      expect(keys.length, list.length, reason: id);
    }
  });

  test('saatte gösterim: Pazar PA için yalnız o tellerin bitleri', () {
    final bits = rawBits({0: glyph(0, 'P'), 1: glyph(1, 'A')});
    final lit = <int>{
      for (var b = 0; b < 96; b++)
        if (bits[b >> 3] & (1 << (b & 7)) != 0) b,
    };
    final want = <int>{
      for (final p in [0, 1])
        for (final w in kWires[p])
          if (w.bits & glyph(p, p == 0 ? 'P' : 'A') != 0) w.com << 5 | w.seg,
    };
    expect(lit, want);
    expect(KernelCommands.raw(10, bits).length, 14);
  });

  test('saveText: yeni yer alır, aynı yazı aynı yere yazılır, varsayılana dönen silinir', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final tmp = Directory.systemTemp.createTempSync('reollee');
    addTearDown(() => tmp.deleteSync(recursive: true));
    final app = DemoState(link: DemoLink(ready: true), prefs: prefs, store: FirmwareStore(tmp));
    final days = screenTexts('saat');
    expect(await app.saveText(days[0], drawText(0, 'PO')), isTrue);
    expect(app.texts.keys, [0]);
    expect(app.textChanged(days[0]), isTrue);
    expect(await app.saveText(days[1], drawText(0, 'PL')), isTrue);
    expect(app.texts.keys.toSet(), {0, 1});
    expect(await app.saveText(days[0], drawText(0, 'P8')), isTrue);
    expect(app.texts.length, 2);
    expect(app.textMasks(days[0]), drawText(0, 'P8'));
    expect(await app.saveText(days[0], days[0].defaults), isTrue);
    expect(app.texts.keys, [1]);
    expect(app.textMasks(days[0]), days[0].defaults);
    expect(AppState.kTextSlots, 32);
  });

  test('readTexts: okunamayan yer dolu sayılır, üstüne yazılmaz', () async {
    final app = await fake();
    final pz = screenTexts('saat').first, pt = screenTexts('saat')[1];
    app.slots[1] = TextFix(pz.ctx, pz.from, pz.orig, drawText(0, 'PO')).bytes;
    app.unreadable.add(1);
    await app.readTexts();
    expect(app.texts, isEmpty);
    expect(await app.saveText(pt, drawText(0, 'PL')), isTrue);
    expect(app.log, ['W0']); // 1 değil
    expect(app.slots.keys.toSet(), {0, 1});
  });

  test('readTexts: eski çekirdek (ERR) gelince önceki saatin düzeltmeleri kalmaz', () async {
    final app = await fake();
    final pz = screenTexts('saat').first;
    app.slots[0] = TextFix(pz.ctx, pz.from, pz.orig, drawText(0, 'PO')).bytes;
    await app.readTexts();
    expect(app.textChanged(pz), isTrue);
    app.listReply = 'ERR ?';
    await app.readTexts();
    expect(app.texts, isEmpty);
    expect(app.textChanged(pz), isFalse);
  });

  test('aynı yazı iki yerdeyse sonuncusu geçerli; yazınca öbür kopya silinir', () async {
    final app = await fake();
    final pz = screenTexts('saat').first;
    app.slots[0] = TextFix(pz.ctx, pz.from, pz.orig, drawText(0, 'P8')).bytes;
    app.slots[3] = TextFix(pz.ctx, pz.from, pz.orig, drawText(0, 'PO')).bytes;
    await app.readTexts();
    expect(app.textMasks(pz), drawText(0, 'PO')); // saat de 3'ü çizer
    expect(await app.saveText(pz, drawText(0, 'Pb')), isTrue);
    expect(app.log, ['W3', 'X0']);
    expect(app.slots.keys, [3]);
  });

  test('saat meşgulse yeniden dener; hep meşgulse olmadı der', () async {
    final app = await fake();
    final pz = screenTexts('saat').first;
    app.busyLeft = 2;
    expect(await app.saveText(pz, drawText(0, 'PO')), isTrue);
    app.busyLeft = 10;
    expect(await app.saveText(pz, drawText(0, 'P8')), isFalse);
    expect(app.textMasks(pz), drawText(0, 'PO'));
  });

  test('32 yer doluysa yeni yazıya yer yok, var olan değişebilir', () async {
    final app = await fake();
    final st = screenTexts('st').first, pz = screenTexts('saat').first;
    for (var k = 0; k < 32; k++) {
      app.slots[k] = TextFix(0x01, 4, 'X$k'.padRight(3).substring(0, 3), drawText(4, '888')).bytes;
    }
    app.slots[31] = TextFix(st.ctx, st.from, st.orig, drawText(0, 'SE')).bytes;
    await app.readTexts();
    expect(app.textRoomFor(pz), isFalse);
    expect(await app.saveText(pz, drawText(0, 'PO')), isFalse);
    expect(app.textRoomFor(st), isTrue);
    expect(await app.saveText(st, drawText(0, 'S7')), isTrue);
  });
}
