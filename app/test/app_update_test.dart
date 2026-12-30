// Uygulama güncellemesi (lib/app/app_update.dart): imzalı bilgi dosyası, sürüm karşılaştırması, indirme ve doğrulama.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:ble91/app/app_state.dart' show kAppVersion;
import 'package:ble91/app/app_update.dart';
import 'package:cryptography/cryptography.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/fake_release.dart';

void main() {
  late FakeRelease srv;
  late Directory dir;
  late AppUpdater up;

  setUp(() async {
    srv = await FakeRelease.start();
    dir = Directory.systemTemp.createTempSync('ble91upd');
    up = srv.updater(dir);
  });
  tearDown(() async {
    await srv.stop();
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });

  Future<UpdateFault?> faultOf(Future<Object?> f) async {
    try {
      await f;
      return null;
    } on UpdateFault catch (e) {
      return e;
    }
  }

  List<String> left() => !dir.existsSync() ? [] : dir.listSync(recursive: true).whereType<File>().map((f) => f.path).toList();

  test('sürüm pubspec ile aynı', () {
    expect(File('pubspec.yaml').readAsStringSync(), contains('\nversion: $kAppVersion+'));
  });

  test('yayın adresi https ve tek yerde', () {
    expect(kUpdateBase, startsWith('https://github.com/'));
  });

  test('sign.py ile üretilen bilgi dosyası okunur', () async {
    final v = jsonDecode(File('test/data/app_update_vector.json').readAsStringSync()) as Map<String, dynamic>;
    final pub = v['public'] as String;
    final r = await AppRelease.parse(v['raw'] as String, publicKey: [for (var i = 0; i < 64; i += 2) int.parse(pub.substring(i, i + 2), radix: 16)]);
    expect((r.version, r.file, r.mac), ('1.2.3', 'BLE91-1.2.3.apk', true));
    await expectLater(AppRelease.parse(v['raw'] as String), throwsA(UpdateFault.badInfo), reason: 'deneme anahtarı uygulamanın anahtarı değil');
  });

  group('bilgi dosyası', () {
    test('imzalı bilgi okunur; GitHub yönlendirmesi izlenir', () async {
      final r = await up.fetch();
      expect(r.version, '9.0.0');
      expect(r.size, kFakeApk.length);
      expect(r.newerThan(kAppVersion), isTrue);
      expect(srv.hits, ['/releases/latest/download/ble91-update.json', '/releases/info']);
    });

    test('aynı ve eski sürüm yeni sayılmaz', () async {
      for (final (v, now, want) in [
        ('0.9.0', '0.9.0', false),
        ('0.8.9', '0.9.0', false),
        ('0.9.1', '0.9.0', true),
        ('0.10.0', '0.9.9', true),
        ('1.0.0', '0.9.0', true),
      ]) {
        srv.version = v;
        expect((await up.fetch()).newerThan(now), want, reason: '$v, kurulu $now');
      }
    });

    test('başka anahtar, değişmiş içerik ve başka amaçla atılmış imza reddedilir', () async {
      final other = await Ed25519().newKeyPairFromSeed(List.filled(32, 8));
      final p = jsonEncode(srv.payload());
      srv.rawInfo = await FakeRelease.signed(p, other);
      expect(await faultOf(up.fetch()), UpdateFault.badInfo);
      final good = jsonDecode(await FakeRelease.signed(p, srv.keys)) as Map<String, dynamic>;
      srv.rawInfo = jsonEncode({...good, 'payload': p.replaceFirst('9.0.0', '9.0.1')});
      expect(await faultOf(up.fetch()), UpdateFault.badInfo);
      srv.rawInfo = await FakeRelease.signed(p, srv.keys, label: '');
      expect(await faultOf(up.fetch()), UpdateFault.badInfo);
    });

    test('imzası doğru ama alanı bozuk bilgi reddedilir', () async {
      Map<String, dynamic> android(Map<String, dynamic> x) => {
        ...srv.payload(),
        'android': {...srv.payload()['android'] as Map<String, dynamic>, ...x},
      };
      for (final p in [
        {...srv.payload(), 'format': 2},
        {...srv.payload(), 'version': '9.0'},
        {...srv.payload(), 'version': '../9.0.0'},
        {...srv.payload(), 'android': null},
        android({'file': '../x.apk'}),
        android({'file': 'BLE91-8.0.0.apk'}),
        android({'size': 0}),
        android({'size': kAppFileMax + 1}),
        android({'size': '5'}),
        android({'sha256': 'ab'}),
      ]) {
        srv.rawInfo = await srv.info(p);
        expect(await faultOf(up.fetch()), UpdateFault.badInfo, reason: '$p');
      }
      for (final raw in ['', '[]', '{}', '{"payload":1,"signature":2}', 'x' * 20000]) {
        srv.rawInfo = raw;
        expect(await faultOf(up.fetch()), UpdateFault.badInfo, reason: raw.length > 40 ? 'çok uzun' : raw);
      }
    });

    test('yayın yok ya da sunucuya ulaşılamıyor: ağ hatası', () async {
      srv.infoStatus = 404;
      expect(await faultOf(up.fetch()), UpdateFault.network);
      await srv.stop();
      expect(await faultOf(up.fetch()), UpdateFault.network);
    });
  });

  group('indirme', () {
    test('dosya iner, ilerleme artar, içerik doğrulanır', () async {
      final r = await up.fetch();
      final seen = <double>[];
      final f = await up.download(r, seen.add);
      expect(f.readAsBytesSync(), kFakeApk);
      expect(seen.last, 1);
      expect([...seen]..sort(), seen);
      expect(left(), [f.path], reason: 'yarım dosya kalmaz');
    });

    test('bozuk, kısa ve fazla uzun dosya silinir', () async {
      final r = await up.fetch();
      final bad = [...kFakeApk]..[1234] ^= 1;
      for (final b in [bad, kFakeApk.sublist(0, 299999), [...kFakeApk, 0], [...kFakeApk, ...kFakeApk]]) {
        srv.served = Uint8List.fromList(b);
        expect(await faultOf(up.download(r, (_) {})), UpdateFault.badFile, reason: '${b.length} bayt');
        expect(left(), isEmpty);
      }
    });

    test('yarıda kopan bağlantı: ağ hatası, dosya kalmaz, yeniden denenince iner', () async {
      final r = await up.fetch();
      srv.cutAt = 100000;
      expect(await faultOf(up.download(r, (_) {})), UpdateFault.network);
      expect(left(), isEmpty);
      srv.cutAt = null;
      expect((await up.download(r, (_) {})).lengthSync(), kFakeApk.length);
    });

    test('vazgeçilince durur ve dosya kalmaz', () async {
      final r = await up.fetch();
      srv.gap = const Duration(milliseconds: 40);
      final f = faultOf(up.download(r, (p) => p > 0.2 ? up.cancel() : null));
      expect(await f, UpdateFault.cancelled);
      expect(left(), isEmpty);
    });

    test('temizlik eski indirmeleri siler', () async {
      final f = await up.download(await up.fetch(), (_) {});
      expect(f.existsSync(), isTrue);
      await up.clean();
      expect(left(), isEmpty);
    });
  });
}
