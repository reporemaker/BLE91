import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as hash;
import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ble91/app/app_state.dart' show kAppVersion;
import 'package:ble91/kernel/firmware_image.dart';
import 'package:ble91/kernel/firmware_store.dart';
import 'package:ble91/kernel/kernel_link.dart';
import 'package:ble91/kernel/pubkey.dart';

/// Bootloader'ın kabul edeceği biçimde, içinde derleme bilgisi olan küçük bir görüntü.
Uint8List fakeImage({int time = 2000, int hwMajor = 1, int hwMinor = 5, int size = 0x200, bool ours = true}) {
  final d = Uint8List(size);
  final b = ByteData.sublistView(d);
  b.setUint32(0, 0x20030000, Endian.little);
  b.setUint32(4, kAppBase + 0x151, Endian.little);
  b.setUint32(0x140, kAppBase + size - 4, Endian.little);
  b.setUint32(size - 4, kOtaMagic, Endian.little);
  if (ours) {
    d.setRange(0x160, 0x168, [0x52, 0x4F, 0x42, 0x54, 0xA5, 0x5A, 0x01, 0x00]);
    b.setUint32(0x168, time, Endian.little);
    d[0x16C] = hwMajor;
    d[0x16D] = hwMinor;
  }
  return d;
}

Future<Uint8List> signTicket(SimpleKeyPair key, Uint8List image, {int time = 2000, int hwMajor = 1, int hwMinor = 5, int flags = 0}) async {
  final body = Uint8List(48);
  body.setRange(0, 4, [0x52, 0x4F, 0x54, 0x31]);
  body[4] = hwMajor;
  body[5] = hwMinor;
  body[6] = flags;
  final b = ByteData.sublistView(body);
  b.setUint32(8, time, Endian.little);
  b.setUint32(12, image.length, Endian.little);
  body.setRange(16, 48, hash.sha256.convert(image).bytes);
  final sig = await Ed25519().sign(body, keyPair: key);
  return Uint8List.fromList([...body, ...sig.bytes]);
}

void main() {
  late SimpleKeyPair key;
  late List<int> pub;

  setUpAll(() async {
    key = await Ed25519().newKeyPair();
    pub = (await key.extractPublicKey()).bytes;
  });

  Future<List<String>> check(Uint8List image, Uint8List ticket, {int? watch, int hwMinor = 5}) =>
      checkUpdate(image: image, ticket: ticket, hwMajor: 1, hwMinor: hwMinor, watchBuildTime: watch, publicKey: pub);

  test('uygun görüntü ve bilet geçer', () async {
    final image = fakeImage();
    expect(checkImage(image), isEmpty);
    final info = BuildInfo.find(image)!;
    expect([info.time, info.hwMajor, info.hwMinor], [2000, 1, 5]);
    final ticket = await signTicket(key, image);
    expect(ticket.length, kTicketLength);
    expect(await check(image, ticket, watch: 1999), isEmpty);
  });

  test('bozuk görüntüler yakalanır', () {
    expect(checkImage(Uint8List(16)), isNotEmpty);
    final odd = Uint8List.fromList([...fakeImage(), 0]);
    expect(checkImage(odd), isNotEmpty);
    final noMagic = fakeImage()..[0x1FF] = 0;
    expect(checkImage(noMagic), isNotEmpty);
    final badSp = fakeImage();
    ByteData.sublistView(badSp).setUint32(0, 0x08000000, Endian.little);
    expect(checkImage(badSp), isNotEmpty);
    final badReset = fakeImage();
    ByteData.sublistView(badReset).setUint32(4, 0x08000101, Endian.little); // bootloader'ın içinde
    expect(checkImage(badReset), isNotEmpty);
  });

  test('reddedilen biletler', () async {
    final image = fakeImage();
    final ticket = await signTicket(key, image);

    expect(await check(image, ticket, watch: 2000), contains('saatteki sürüm aynı ya da daha yeni'));
    expect(await check(image, ticket, watch: 5000), isNotEmpty);
    expect(await check(image, ticket, hwMinor: 4), isNotEmpty); // başka kart

    final other = fakeImage()..[0x100] = 7; // bir bayt değişmiş görüntü
    expect(await check(other, ticket), contains('bilet başka bir görüntü için'));

    final tampered = Uint8List.fromList(ticket)..[8] ^= 1; // zamanı değiştirilmiş
    expect(await check(image, tampered), contains('imza tutmuyor'));
    final sigFlip = Uint8List.fromList(ticket)..[60] ^= 1;
    expect(await check(image, sigFlip), contains('imza tutmuyor'));

    final stranger = await signTicket(await Ed25519().newKeyPair(), image); // yabancı anahtar
    expect(await check(image, stranger), contains('imza tutmuyor'));

    expect(await check(image, ticket.sublist(0, 100)), contains('bilet biçimi yanlış'));
    final badMagic = Uint8List.fromList(ticket)..[0] = 0x58;
    expect(await check(image, badMagic), contains('bilet biçimi yanlış'));

    // bilet doğru imzalı ama görüntünün içindeki derleme zamanı başka
    final mismatch = await signTicket(key, image, time: 3000);
    expect(await check(image, mismatch), isNotEmpty);
  });

  test('bizim olmayan görüntü yalnız geri dönüş biletiyle gider', () async {
    final official = fakeImage(ours: false);
    expect(BuildInfo.find(official), isNull);
    expect(await check(official, await signTicket(key, official)), isNotEmpty);
    expect(await check(official, await signTicket(key, official, flags: kFlagRestore)), isEmpty);
  });

  test('depo: yalnız geçerli çiftler girer, son iyi sürüm korunur', () async {
    final tmp = await Directory.systemTemp.createTemp('fwstore');
    addTearDown(() => tmp.delete(recursive: true));
    // Depo uygulamanın gömülü anahtarını kullanır: sahte anahtarla imzalı çift girmemeli.
    final real = FirmwareStore(Directory('${tmp.path}/real'));
    final image = fakeImage();
    expect(await real.add(image, await signTicket(key, image)), contains('imza tutmuyor'));
    expect(await real.times(), isEmpty);
    expect(await real.lastGood(), isNull);
    expect(await real.newest(), isNull);
  });

  test('tek dosyalık paket ayrılır, geri dönüş dosyası sürüm deposuna girmez', () async {
    final tmp = await Directory.systemTemp.createTemp('fwrestore');
    addTearDown(() => tmp.delete(recursive: true));
    final store = FirmwareStore(tmp, publicKey: pub);
    final official = fakeImage(ours: false);
    final rt = await signTicket(key, official, flags: kFlagRestore);
    final b = splitBundle(Uint8List.fromList([...rt, ...official]))!;
    expect(b.$1, official);
    expect(b.$2, rt);
    expect(splitBundle(official), isNull); // bilet yok
    expect(splitBundle(rt), isNull); // görüntü yok
    // "güncelle" deposu geri dönüş dosyasını almaz; ayrı yerde saklanır
    expect(await store.add(official, rt), isNotEmpty);
    expect(await store.newest(), isNull);
    expect(await store.restore(), isNull);
    final ours = fakeImage();
    expect(await store.setRestore(ours, await signTicket(key, ours)), isNotEmpty); // geri dönüş bileti değil
    expect(await store.setRestore(official, rt), isEmpty);
    final r = (await store.restore())!;
    expect(r.$1, official);
    expect(await store.newest(), isNull);
    // saklanan dosya bozulursa kullanılmaz
    final f = File('${tmp.path}/restore.rofw');
    f.writeAsBytesSync(f.readAsBytesSync()..[200] ^= 1);
    expect(await store.restore(), isNull);
  });

  test('yeniden bağlanma aralığı 5 sn\'den 5 dk\'ya kadar uzar', () {
    var s = 5;
    final seen = <int>[];
    for (var i = 0; i < 12; i++) {
      seen.add(s);
      s = KernelLink.nextRetryDelay(s);
    }
    expect(seen.take(5), [5, 10, 20, 40, 80]);
    expect(seen.last, 300);
    expect(seen.every((x) => x <= 300), isTrue);
  });

  test('uygulamayla gelen çekirdek paketi geçerli ve en son derlemeyle aynı', () async {
    final f = File('assets/firmware/ble91.rofw');
    if (!f.existsSync()) return markTestSkipped('make release çalıştırılmamış');
    final b = splitBundle(f.readAsBytesSync())!;
    expect(UpdateTicket.parse(b.$2)!.isRestore, isFalse);
    expect(await checkUpdate(image: b.$1, ticket: b.$2, hwMajor: 1, hwMinor: 5), isEmpty);
    final built = File('../watch/firmware/build/ble91.rofw');
    if (built.existsSync()) expect(f.readAsBytesSync(), built.readAsBytesSync(), reason: 'make bundle yeniden çalıştırılmalı');
  });

  test('uygulama sürümü pubspec ile aynı, saat sürümünden ayrı', () {
    final m = RegExp(r'^version: ([0-9.]+)\+', multiLine: true).firstMatch(File('pubspec.yaml').readAsStringSync())!;
    expect(kAppVersion, m.group(1));
  });

  test('gömülü açık anahtar çekirdektekiyle aynı', () {
    final header = File('../watch/firmware/src/core/pubkey.h');
    if (!header.existsSync()) {
      markTestSkipped('pubkey.h yok');
      return;
    }
    final body = header.readAsStringSync().split('{')[1];
    final bytes = [for (final m in RegExp(r'0x([0-9A-Fa-f]{2})').allMatches(body)) int.parse(m.group(1)!, radix: 16)];
    expect(bytes, signPublicKey);
  });

  test('gerçek çekirdek görüntüsü ve bileti (derlenmişse)', () async {
    final bin = File('../watch/firmware/build/ollee_custom.bin');
    final tic = File('../watch/firmware/build/ollee_custom.bin.ticket');
    if (!bin.existsSync() || !tic.existsSync()) {
      markTestSkipped('derlenmiş görüntü yok');
      return;
    }
    final image = bin.readAsBytesSync(), ticket = tic.readAsBytesSync();
    expect(await checkUpdate(image: image, ticket: ticket, hwMajor: 1, hwMinor: 5), isEmpty);
    final t = UpdateTicket.parse(ticket)!;
    expect(BuildInfo.find(image)!.time, t.time);

    // Gerçek çiftle depo: ekleme, okuma, son iyi sürüm, bozulan dosyanın reddi.
    final tmp = await Directory.systemTemp.createTemp('fwstore');
    addTearDown(() => tmp.delete(recursive: true));
    final store = FirmwareStore(tmp);
    expect(await store.add(image, ticket), isEmpty);
    expect(await store.times(), [t.time]);
    expect((await store.newest())!.image, image);
    expect(await store.lastGood(), isNull);
    await store.markGood(t.time);
    expect((await store.lastGood())!.time, t.time);
    final f = File('${tmp.path}/${t.time}.bin');
    final broken = f.readAsBytesSync()..[0x200] ^= 1;
    f.writeAsBytesSync(broken);
    expect(await store.get(t.time), isNull); // diskte bozulan görüntü saate gönderilmez
  });
}
