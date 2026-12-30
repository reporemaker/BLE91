// BLE91 eşleşme kayıt deposu (lib/kernel/peer_store.dart): yaz, oku, sil; bozuk dosya boş; atomik yazma.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ble91/kernel/owner_only.dart';
import 'package:ble91/kernel/peer_store.dart';

Uint8List fill(int n, int x) => Uint8List.fromList(List.filled(n, x));

void main() {
  late Directory tmp;

  setUp(() async => tmp = await Directory.systemTemp.createTemp('peers'));
  tearDown(() async => tmp.delete(recursive: true));

  File file() => File('${tmp.path}/${PeerStore.fileName}');
  List<String> names() => tmp.listSync().map((e) => e.uri.pathSegments.last).toList()..sort();

  test('yaz, oku, değiştir, sil', () async {
    final s = PeerStore(tmp);
    await s.load();
    expect(s.get(fill(8, 1)), isNull);
    await s.put(fill(8, 1), fill(8, 2), fill(32, 3));
    await s.put(fill(8, 4), fill(8, 5), fill(32, 6));
    expect(names(), [PeerStore.fileName], reason: 'geçici dosya kalmaz');

    final r = PeerStore(tmp);
    await r.load();
    expect(r.get(fill(8, 1))!.id, fill(8, 2));
    expect(r.get(fill(8, 1))!.k, fill(32, 3));
    expect(r.get(fill(8, 4))!.k, fill(32, 6));
    expect(r.wids.length, 2);

    // yeni eşleşme eskinin yerine yazılır
    await r.put(fill(8, 1), fill(8, 7), fill(32, 8));
    await r.remove(fill(8, 4));
    await r.remove(fill(8, 9)); // olmayan kayıt: hata yok
    final q = PeerStore(tmp);
    await q.load();
    expect(q.get(fill(8, 1))!.id, fill(8, 7));
    expect(q.get(fill(8, 4)), isNull);
    expect(q.wids.length, 1);
    expect(names(), [PeerStore.fileName]);
  });

  test('dosya yok, bozuk ya da yanlış biçim: boş sayılır, çökmez', () async {
    final s = PeerStore(tmp);
    await s.load();
    expect(s.wids, isEmpty);
    for (final body in ['', '{', 'null', '[]', '{"v":2,"peers":{}}', '{"v":1,"peers":[]}', '\u0000\u00ff']) {
      await file().writeAsString(body);
      await s.load();
      expect(s.wids, isEmpty, reason: body);
    }
    await file().writeAsBytes([0xff, 0xfe, 0x00, 0x80]);
    await s.load();
    expect(s.wids, isEmpty);
    // geçersiz tek kayıtlar atlanır, geçerli olan kalır
    await file().writeAsString(
      jsonEncode({
        'v': 1,
        'peers': {
          '0101010101010101': {'id': '0202020202020202', 'k': '03' * 32},
          '0404040404040404': {'id': '05', 'k': '06' * 32},
          'XYZ': {'id': '0202020202020202', 'k': '03' * 32},
          '0707070707070707': {'id': '0202020202020202', 'k': ('0A' * 32)},
          '0808080808080808': 'x',
        },
      }),
    );
    await s.load();
    expect(s.wids.length, 1);
    expect(s.get(fill(8, 1))!.k, fill(32, 3));
    // bozuk dosyanın üzerine yazmak çalışır
    await s.put(fill(8, 9), fill(8, 9), fill(32, 9));
    final r = PeerStore(tmp);
    await r.load();
    expect(r.wids.length, 2);
  });

  test('atomik yazma: yarım kalan geçici dosya asıl kaydı bozmaz ve silinir', () async {
    final s = PeerStore(tmp);
    await s.put(fill(8, 1), fill(8, 2), fill(32, 3));
    // yazma yarıda kesilmiş gibi: geçici dosya yarım, asıl dosya tam
    await File('${file().path}.tmp').writeAsString('{"v":1,"pe');
    final r = PeerStore(tmp);
    await r.load();
    expect(r.get(fill(8, 1))!.k, fill(32, 3));
    expect(names(), [PeerStore.fileName]);
  });

  test('art arda yazmalar sırayla biter, son durum dosyada', () async {
    final s = PeerStore(tmp);
    await s.load();
    final futures = [for (var i = 0; i < 20; i++) s.put(fill(8, i), fill(8, i), fill(32, i))];
    futures.add(s.remove(fill(8, 0)));
    await Future.wait(futures);
    final r = PeerStore(tmp);
    await r.load();
    expect(r.wids.length, 19);
    expect(r.get(fill(8, 0)), isNull);
    expect(r.get(fill(8, 19))!.k, fill(32, 19));
    expect(names(), [PeerStore.fileName]);
  });

  test('yanlış uzunluk reddedilir; toString anahtarı göstermez', () async {
    final s = PeerStore(tmp);
    expect(() => s.put(fill(7, 1), fill(8, 2), fill(32, 3)), throwsArgumentError);
    expect(() => s.put(fill(8, 1), fill(8, 2), fill(31, 3)), throwsArgumentError);
    await s.put(fill(8, 1), fill(8, 2), fill(32, 0xab));
    expect(s.get(fill(8, 1)).toString(), isNot(contains('ab' * 4)));
    expect(s.get(fill(8, 1)).toString(), contains('02' * 8));
  });

  test('yazma başarısızsa bellekteki eski değer geri konur (put ve remove)', () async {
    final s = PeerStore(tmp);
    await s.load();
    await s.put(fill(8, 1), fill(8, 2), fill(32, 3));
    final before = file().readAsStringSync();
    Directory('${tmp.path}/${PeerStore.fileName}.tmp').createSync(); // geçici dosya yazılamaz
    await expectLater(s.put(fill(8, 1), fill(8, 7), fill(32, 8)), throwsA(isA<FileSystemException>()));
    expect(s.get(fill(8, 1))!.k, fill(32, 3), reason: 'eski kayıt geri kondu');
    await expectLater(s.put(fill(8, 4), fill(8, 5), fill(32, 6)), throwsA(isA<FileSystemException>()));
    expect(s.get(fill(8, 4)), isNull, reason: 'yeni kayıt geri alındı');
    await expectLater(s.remove(fill(8, 1)), throwsA(isA<FileSystemException>()));
    expect(s.get(fill(8, 1))!.k, fill(32, 3), reason: 'silinemeyen kayıt geri kondu');
    expect(file().readAsStringSync(), before);
    Directory('${tmp.path}/${PeerStore.fileName}.tmp').deleteSync();
    await s.remove(fill(8, 1)); // depo yine çalışır
    expect(s.get(fill(8, 1)), isNull);
  });

  // posix (macOS, Android, Linux): eşleşme anahtarları yalnız bu kullanıcının okuyabildiği dosyada.
  final posix = Platform.isMacOS || Platform.isLinux || Platform.isAndroid;

  test('izin 0600: geçici dosya içerik yazılmadan önce kısıtlanır; asıl dosya 0600', () async {
    final s = PeerStore(tmp);
    await s.load();
    final seen = <(int, int?)>[];
    s.debugBeforeWrite = (f) async => seen.add((f.lengthSync(), permissionsOf(f.path)));
    await s.put(fill(8, 1), fill(8, 2), fill(32, 3));
    await s.put(fill(8, 4), fill(8, 5), fill(32, 6));
    expect(seen, [(0, 0x180), (0, 0x180)], reason: 'boşken 0600');
    expect(permissionsOf(file().path), 0x180);
    expect(names(), [PeerStore.fileName]);
  }, skip: !posix);

  test('izin 0600: önceki sürümün yazdığı 0644 dosya açılışta kısıtlanır, içerik aynı', () async {
    final s = PeerStore(tmp);
    await s.load();
    await s.put(fill(8, 1), fill(8, 2), fill(32, 3));
    Process.runSync('chmod', ['644', file().path]);
    expect(permissionsOf(file().path), 0x1A4);
    final before = file().readAsStringSync();
    final r = PeerStore(tmp);
    await r.load();
    expect(permissionsOf(file().path), 0x180);
    expect(file().readAsStringSync(), before);
    expect(r.get(fill(8, 1))!.k, fill(32, 3));
  }, skip: !posix);

  test('restrictToOwner: dosya yoksa hata atmaz, false', () {
    expect(restrictToOwner('${tmp.path}/yok/yok'), isFalse);
    expect(permissionsOf('${tmp.path}/yok'), isNull);
  }, skip: !posix);
}
