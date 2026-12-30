/// Uygulama güncellemesi: yeni sürümü GitHub Releases'tan öğrenir, indirir ve doğrular. Saat yazılımı uygulamanın
/// içinde gelir; saat dosyası buradan inmez.
///
/// Bilgi dosyası (`ble91-update.json`, watch/ota/sign.py sign-app-update üretir):
///   `{"payload": "<JSON metni>", "signature": "<hex>"}`
/// İmza, saat yazılımını imzalayan anahtarla [kUpdateLabel] + payload üzerindedir. Etiket, imzanın başka bir imza
/// (saat ya da mod bileti) yerine kullanılmasını önler. Android ayrıca kurulu uygulamayla aynı imza anahtarını ister.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart' as hash;
import 'package:cryptography/cryptography.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../kernel/protocol.dart' show versionAtLeast;
import '../kernel/pubkey.dart';

/// Yayınların adresi: tek yer. Deneme yapısı --dart-define ile başka sunucu ve anahtar verebilir; yayın yapısı vermez.
const String kUpdateBase = String.fromEnvironment('BLE91_UPDATE_BASE', defaultValue: 'https://github.com/reporemaker/BLE91/releases');
const String _testKey = String.fromEnvironment('BLE91_UPDATE_KEY');

const String kUpdateInfoFile = 'ble91-update.json';
const String kUpdateLabel = 'BLE91 app update 1\n';
const int kUpdateInfoMax = 16 * 1024;
const int kAppFileMax = 200 * 1024 * 1024;

/// [space]: telefonda yer yok. [refused]: Android kurmadı.
enum UpdateFault implements Exception { network, badInfo, badFile, space, refused, cancelled }

/// Yeni sürüm nasıl kurulur: Android'de uygulamanın içinden, Mac'te yayın sayfasından, iPhone'da bilgisayardan.
enum AppInstallWay { install, page, computer }

class AppRelease {
  const AppRelease({required this.version, required this.file, required this.size, required this.sha256, this.mac = false});
  final String version;
  final String file;
  final int size;
  final String sha256;

  /// Yayında Mac sürümü de var.
  final bool mac;

  /// Boyut, megabayt (ekranda).
  int get megabytes => (size / 1000000).ceil();

  bool newerThan(String installed) => !versionAtLeast(installed, version);

  /// İmzası ve bütün alanları geçerliyse yayın; değilse [UpdateFault.badInfo].
  static Future<AppRelease> parse(String raw, {List<int> publicKey = signPublicKey}) async {
    try {
      final o = jsonDecode(raw) as Map<String, dynamic>;
      final payload = o['payload'] as String, sig = o['signature'] as String;
      if (!RegExp(r'^[0-9a-f]{128}$').hasMatch(sig)) throw UpdateFault.badInfo;
      final ok = await Ed25519().verify(
        utf8.encode('$kUpdateLabel$payload'),
        signature: Signature(_unhex(sig), publicKey: SimplePublicKey(publicKey, type: KeyPairType.ed25519)),
      );
      if (!ok) throw UpdateFault.badInfo;
      final p = jsonDecode(payload) as Map<String, dynamic>;
      final version = p['version'] as String;
      final a = p['android'] as Map<String, dynamic>;
      final r = AppRelease(version: version, file: a['file'] as String, size: a['size'] as int, sha256: a['sha256'] as String, mac: p['mac'] == true);
      final valid =
          p['format'] == 1 &&
          RegExp(r'^\d{1,4}\.\d{1,4}\.\d{1,4}$').hasMatch(version) &&
          r.file == 'BLE91-$version.apk' &&
          r.size > 0 &&
          r.size <= kAppFileMax &&
          RegExp(r'^[0-9a-f]{64}$').hasMatch(r.sha256);
      if (!valid) throw UpdateFault.badInfo;
      return r;
    } on UpdateFault {
      rethrow;
    } catch (_) {
      throw UpdateFault.badInfo;
    }
  }
}

List<int> _unhex(String s) => [for (var i = 0; i + 1 < s.length; i += 2) int.parse(s.substring(i, i + 2), radix: 16)];

class AppUpdater {
  AppUpdater({this.base = kUpdateBase, List<int>? publicKey, Future<Directory> Function()? dir})
    : publicKey = publicKey ?? (_testKey == '' ? signPublicKey : _unhex(_testKey)),
      _dir = dir ?? (() async => Directory('${(await getTemporaryDirectory()).path}/update'));

  final String base;
  final List<int> publicKey;
  final Future<Directory> Function() _dir;

  static const _ch = MethodChannel('ble91/update');
  static const _connect = Duration(seconds: 10), _idle = Duration(seconds: 20);

  /// Son yayının sayfası (Mac).
  String get page => '$base/latest';

  /// Son okunan bilgi dosyası, olduğu gibi (saklanır, açılışta yeniden doğrulanır).
  String? lastRaw;

  HttpClient? _busy;
  bool _cancelled = false;

  Future<AppRelease> fetch() async {
    final c = HttpClient()..connectionTimeout = _connect;
    final String raw;
    try {
      final req = await c.getUrl(Uri.parse('$base/latest/download/$kUpdateInfoFile')).timeout(_connect);
      final res = await req.close().timeout(_idle);
      if (res.statusCode != 200) throw UpdateFault.network;
      final b = <int>[];
      await for (final part in res.timeout(_idle)) {
        b.addAll(part);
        if (b.length > kUpdateInfoMax) throw UpdateFault.badInfo;
      }
      raw = utf8.decode(b, allowMalformed: true);
    } on UpdateFault {
      rethrow;
    } catch (_) {
      throw UpdateFault.network;
    } finally {
      c.close(force: true);
    }
    final r = await AppRelease.parse(raw, publicKey: publicKey);
    lastRaw = raw;
    return r;
  }

  /// Dosyayı indirir; boyu ve SHA-256'sı tutmazsa siler. Dosya ancak doğrulanınca son adını alır.
  Future<File> download(AppRelease r, void Function(double) onProgress) async {
    _busy?.close(force: true);
    final c = _busy = HttpClient()..connectionTimeout = _connect;
    _cancelled = false;
    IOSink? out;
    File? part;
    try {
      final d = await _dir();
      if (await d.exists()) await d.delete(recursive: true);
      await d.create(recursive: true);
      final p = part = File('${d.path}/${r.file}.part');
      final req = await c.getUrl(Uri.parse('$base/download/v${r.version}/${r.file}')).timeout(_connect);
      final res = await req.close().timeout(_idle);
      if (res.statusCode != 200) throw UpdateFault.network;
      final sink = out = p.openWrite();
      final digest = _Digest();
      final sha = hash.sha256.startChunkedConversion(digest);
      var n = 0;
      // Dosyaya yazma akışı yavaşlatır (addStream): büyük dosya belleğe yığılmaz.
      await sink.addStream(
        res.timeout(_idle).map((b) {
          n += b.length;
          if (n > r.size) throw UpdateFault.badFile;
          sha.add(b);
          if (!_cancelled) onProgress(n / r.size);
          return b;
        }),
      );
      sha.close();
      await sink.close();
      out = null;
      if (_cancelled) throw UpdateFault.cancelled;
      if (n != r.size || '${digest.value}' != r.sha256) throw UpdateFault.badFile;
      return await p.rename('${d.path}/${r.file}');
    } catch (e) {
      try {
        await out?.close();
      } catch (_) {}
      try {
        if (part != null && await part.exists()) await part.delete();
      } catch (_) {}
      if (_cancelled) throw UpdateFault.cancelled;
      if (e is UpdateFault) rethrow;
      throw e is FileSystemException ? UpdateFault.space : UpdateFault.network;
    } finally {
      if (identical(_busy, c)) _busy = null;
      c.close(force: true);
    }
  }

  void cancel() {
    if (_busy == null) return;
    _cancelled = true;
    _busy?.close(force: true);
  }

  /// Önceki açılıştan kalan indirmeler.
  Future<void> clean() async {
    try {
      final d = await _dir();
      if (await d.exists()) await d.delete(recursive: true);
    } catch (_) {}
  }

  /// Android'in kurulum onayını açar (Ble91App.kt). Kurulum olursa süreç kapanır ve cevap gelmez; kullanıcı
  /// vazgeçerse [UpdateFault.cancelled].
  Future<UpdateFault> install(File f) async {
    try {
      return switch (await _ch.invokeMethod<String>('install', f.path)) {
        'aborted' => UpdateFault.cancelled,
        'storage' => UpdateFault.space,
        _ => UpdateFault.refused,
      };
    } catch (_) {
      return UpdateFault.refused;
    }
  }
}

class _Digest implements Sink<hash.Digest> {
  hash.Digest? value;
  @override
  void add(hash.Digest d) => value = d;
  @override
  void close() {}
}
