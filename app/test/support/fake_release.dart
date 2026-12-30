// Sahte yayın sunucusu: bilgi dosyası (imzalı) ve uygulama dosyası. Yalnız bu bilgisayarda dinler.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:ble91/app/app_update.dart';
import 'package:crypto/crypto.dart' as hash;
import 'package:cryptography/cryptography.dart';

final Uint8List kFakeApk = Uint8List.fromList(List.generate(300000, (i) => (i * 7) & 0xFF));

class FakeRelease {
  FakeRelease._(this.server, this.keys, this.pub);
  final HttpServer server;
  final SimpleKeyPair keys;
  final List<int> pub;

  String version = '9.0.0';
  Uint8List apk = kFakeApk;
  Uint8List? served; // sunucunun gerçekten yolladığı dosya (bozuk dosya denemesi)
  int infoStatus = 200;
  int? cutAt; // bu kadar bayttan sonra bağlantı kopar
  Duration gap = Duration.zero; // parçalar arası bekleme (iptal denemesi)
  bool mac = false;
  String? rawInfo;
  final hits = <String>[];

  String get base => 'http://127.0.0.1:${server.port}/releases';

  static Future<FakeRelease> start() async {
    final kp = await Ed25519().newKeyPairFromSeed(List.filled(32, 7));
    final f = FakeRelease._(await HttpServer.bind(InternetAddress.loopbackIPv4, 0), kp, (await kp.extractPublicKey()).bytes);
    f.server.listen(f._serve);
    return f;
  }

  AppUpdater updater(Directory dir) => AppUpdater(base: base, publicKey: pub, dir: () async => dir);

  Map<String, dynamic> payload() => {
    'format': 1,
    'version': version,
    'android': {'file': 'BLE91-$version.apk', 'size': apk.length, 'sha256': '${hash.sha256.convert(apk)}'},
    'mac': mac,
  };

  Future<String> info([Map<String, dynamic>? p]) => signed(jsonEncode(p ?? payload()), keys);

  static Future<String> signed(String payload, SimpleKeyPair k, {String label = kUpdateLabel}) async {
    final s = await Ed25519().sign(utf8.encode('$label$payload'), keyPair: k);
    return jsonEncode({'payload': payload, 'signature': s.bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join()});
  }

  Future<void> _serve(HttpRequest r) async {
    hits.add(r.uri.path);
    final res = r.response;
    try {
      if (r.uri.path == '/releases/latest/download/$kUpdateInfoFile') {
        // GitHub gibi: son sürümün dosyasına yönlendirir
        await res.redirect(Uri.parse('$base/info'), status: 302);
        return;
      }
      if (r.uri.path == '/releases/info') {
        res.statusCode = infoStatus;
        res.write(rawInfo ?? await info());
        await res.close();
        return;
      }
      if (r.uri.path == '/releases/download/v$version/BLE91-$version.apk') {
        final b = served ?? apk;
        if (cutAt != null) {
          // başlıkta tam boy yazar, yarısını yollayıp bağlantıyı keser
          final s = await res.detachSocket(writeHeaders: false);
          s.write('HTTP/1.1 200 OK\r\ncontent-length: ${b.length}\r\n\r\n');
          s.add(b.sublist(0, cutAt));
          await s.flush();
          await s.close();
          s.destroy();
          return;
        }
        for (var i = 0; i < b.length; i += 20000) {
          res.add(b.sublist(i, i + 20000 > b.length ? b.length : i + 20000));
          await res.flush();
          if (gap > Duration.zero) await Future<void>.delayed(gap);
        }
        await res.close();
        return;
      }
      res.statusCode = 404;
      await res.close();
    } catch (_) {}
  }

  Future<void> stop() => server.close(force: true);
}
