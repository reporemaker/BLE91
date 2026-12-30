import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as hash;
import 'package:flutter_test/flutter_test.dart';
import 'package:ble91/kernel/firmware_image.dart';

/// Dönüş görüntüsü telefondaki Ollee uygulamasından alınır; uygulamada yalnız imzalı bilet durur.
void main() {
  Uint8List ticketFor(Uint8List image, {bool restore = true}) {
    final t = Uint8List(112);
    t.setAll(0, 'ROT1'.codeUnits);
    t[4] = 1;
    t[5] = 5;
    t[6] = restore ? kFlagRestore : 0;
    ByteData.sublistView(t).setUint32(12, image.length, Endian.little);
    t.setAll(16, hash.sha256.convert(image).bytes);
    return t;
  }

  Uint8List img(int seed, int n) => Uint8List.fromList(List.generate(n, (i) => (i * 7 + seed) & 0xFF));

  test('biletin parmak izine uyan görüntü seçilir', () {
    final right = img(1, 4000), wrongSameSize = img(2, 4000), other = img(1, 3999);
    final t = ticketFor(right);
    expect(matchRestoreImage([other, wrongSameSize, right], t), right);
    expect(matchRestoreImage([other, wrongSameSize], t), isNull);
    expect(matchRestoreImage(const [], t), isNull);
  });

  test('dönüş bileti olmayan biletle hiçbir görüntü seçilmez', () {
    final im = img(3, 1000);
    expect(matchRestoreImage([im], ticketFor(im, restore: false)), isNull);
    expect(matchRestoreImage([im], Uint8List(10)), isNull);
  });

  // Ollee izin verene kadar başkasına giden pakette Ollee yazılımı olmaz. Yerel deneme yapısı için tek istisna:
  // BLE91_OLLEE_GOMULU=1 ile çalıştırılınca ollee-resmi-hw1.5.bin kabul edilir, ama yalnız uygulamadaki biletin
  // parmak izine birebir uyan (değiştirilmemiş resmi) görüntü olarak. Bu değişken olmadan test o dosyada düşer.
  test('uygulamanın içinde Ollee yazılımı yok: yalnız bizim çekirdek ve dönüş bileti', () {
    final files = Directory('assets/firmware').listSync().whereType<File>().toList();
    expect(files, isNotEmpty);
    final local = Platform.environment['BLE91_OLLEE_GOMULU'] == '1';
    for (final f in files) {
      final b = f.readAsBytesSync();
      final name = f.uri.pathSegments.last;
      if (name == 'ollee-resmi-hw1.5.bin') {
        expect(local, isTrue, reason: '$name: Ollee yazılımı pakette. Ollee izin vermeden başkasına gidecek yapıdan çıkar');
        final t = File('assets/firmware/ollee-resmi-hw1.5.ticket').readAsBytesSync();
        expect(matchRestoreImage([b], t), isNotNull, reason: '$name: resmi görüntü değil ya da değiştirilmiş');
      } else if (name.endsWith('.ticket')) {
        expect(b.length, 112, reason: name);
        expect(UpdateTicket.parse(b)?.isRestore, isTrue, reason: name);
      } else {
        expect(name.endsWith('.rofw'), isTrue, reason: '$name: beklenmeyen dosya');
        final bundle = splitBundle(b);
        expect(bundle, isNotNull, reason: name);
        expect(BuildInfo.find(bundle!.$1), isNotNull, reason: '$name bizim derlememiz değil');
      }
    }
  });

  test('uygulamadaki dönüş bileti imzalı ve bu kart (01.05) için', () async {
    final t = UpdateTicket.parse(File('assets/firmware/ollee-resmi-hw1.5.ticket').readAsBytesSync())!;
    expect(t.isRestore, isTrue);
    expect((t.hwMajor, t.hwMinor), (1, 5));
    expect(await t.signatureOk(), isTrue);
  });

  // Resmi görüntü depoda yok ve olmaz. OLLEE_RESMI_DIR klasörü verilmezse test atlanır.
  final officialDir = Platform.environment['OLLEE_RESMI_DIR'] ?? 'resmi-yok';
  final official = File('$officialDir/OW-FW-APP_HW_01.05.00_FW_00.01.11.bin');
  test('bilet resmi 01.05.00 görüntüsüne uyuyor, diğer kartlarınkine uymuyor', () async {
    final ticket = File('assets/firmware/ollee-resmi-hw1.5.ticket').readAsBytesSync();
    final image = official.readAsBytesSync();
    final others = [
      for (final hw in ['01.04.00', '02.02.00']) File('$officialDir/OW-FW-APP_HW_${hw}_FW_00.01.11.bin').readAsBytesSync(),
    ];
    expect(matchRestoreImage([...others, image], ticket), image);
    expect(matchRestoreImage(others, ticket), isNull);
    expect(await checkUpdate(image: image, ticket: ticket, hwMajor: 1, hwMinor: 5), isEmpty);
  }, skip: official.existsSync() ? false : 'resmi görüntü bu bilgisayarda yok');
}
