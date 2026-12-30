/// BLE91 eşleşme kayıtları: saat kimliği (wid) → {cihaz kimliği (id), kalıcı anahtar (k)}.
/// Dosya: uygulama destek klasöründe `peers.json` (Android: uygulamanın özel deposu `files/`; macOS:
/// `~/Library/Application Support/<paket kimliği>/`). Anahtar gizlidir: uygulamalar arası senkrona, dışa aktarmaya
/// ve yedeğe girmez (Android'de yedek dışı kuralı: res/xml/backup_rules.xml ve data_extraction_rules.xml).
/// Yazma atomiktir (geçici dosya, sonra yeniden adlandırma); bozuk ya da okunamayan dosya boş sayılır.
/// İzin 0600 (yalnız bu kullanıcı): geçici dosya boşken kısıtlanır, içerik ondan sonra yazılır; açılışta eski dosya da
/// 0600'e çekilir (owner_only.dart).
library;

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:path_provider/path_provider.dart';

import 'owner_only.dart';

/// Bir saatin kaydı. toString K'yi göstermez.
class PeerRecord {
  PeerRecord(List<int> id, List<int> k) : id = Uint8List.fromList(id), k = Uint8List.fromList(k);
  final Uint8List id;
  final Uint8List k;

  @override
  String toString() => 'PeerRecord(id: ${_hex(id)})';
}

String _hex(List<int> b) => b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();

final RegExp _hexRe = RegExp(r'^[0-9a-f]*$');

Uint8List? _unhex(Object? v, int n) {
  if (v is! String || v.length != 2 * n || !_hexRe.hasMatch(v)) return null;
  final out = Uint8List(n);
  for (var i = 0; i < n; i++) {
    out[i] = int.parse(v.substring(2 * i, 2 * i + 2), radix: 16);
  }
  return out;
}

void _check(List<int> v, int n, String name) {
  if (v.length != n) throw ArgumentError('$name: $n bayt olmalı, ${v.length} geldi');
}

class PeerStore {
  /// [dir]: kayıt klasörü (test geçici klasör verir). Uygulama [PeerStore.open] kullanır.
  PeerStore(this.dir);

  /// Uygulama destek klasöründeki depo, yüklenmiş olarak.
  static Future<PeerStore> open() async {
    final s = PeerStore(await getApplicationSupportDirectory());
    await s.load();
    return s;
  }

  static const String fileName = 'peers.json';
  static const int _version = 1;

  final Directory dir;

  /// Her başarılı yazmadan sonra dosyayla çağrılır (macOS: Time Machine yedeğinden dışlama; yeniden adlandırma
  /// özniteliği taşımayabilir diye her yazmadan sonra). Hatası yazmayı bozmaz.
  Future<void> Function(File file)? onSaved;
  /// Test: geçici dosya oluşturulup kısıtlandıktan sonra, içerik yazılmadan önce çağrılır.
  @visibleForTesting
  Future<void> Function(File tmp)? debugBeforeWrite;

  final Map<String, PeerRecord> _peers = {};
  Future<void> _writes = Future<void>.value();

  File get file => File('${dir.path}/$fileName');
  File get _file => file;
  File get _tmp => File('${dir.path}/$fileName.tmp');

  /// Kayıtlı saatlerin wid'leri.
  Iterable<Uint8List> get wids => _peers.keys.map((h) => _unhex(h, 8)!);

  /// Dosyayı okur. Yoksa, bozuksa ya da okunamıyorsa depo boş sayılır; geçerli olmayan tek tek kayıtlar atlanır.
  /// Yarım kalmış bir yazmanın geçici dosyası silinir (asıl dosya hep tam haliyle kalır).
  Future<void> load() async {
    _peers.clear();
    try {
      if (await _tmp.exists()) await _tmp.delete();
    } catch (_) {}
    // Önceki sürümlerin yazdığı dosya (0644) yalnız bu kullanıcıya kısıtlanır.
    final mode = permissionsOf(_file.path);
    if (mode != null && mode != kOwnerOnly) restrictToOwner(_file.path);
    Object? js;
    try {
      js = jsonDecode(await _file.readAsString());
    } catch (_) {
      return;
    }
    if (js is! Map || js['v'] != _version || js['peers'] is! Map) return;
    (js['peers'] as Map).forEach((w, v) {
      if (w is! String || _unhex(w, 8) == null || v is! Map) return;
      final id = _unhex(v['id'], 8), k = _unhex(v['k'], 32);
      if (id != null && k != null) _peers[w] = PeerRecord(id, k);
    });
  }

  PeerRecord? get(List<int> wid) => _peers[_hex(wid)];

  /// Kaydı ekler ya da değiştirir (yeni eşleşme başarıyla bitince eskinin yerine yazılır, F8).
  /// Dosyaya yazılamazsa bellekteki eski değer geri konur (bellek ile disk ayrışmaz) ve hata döner.
  Future<void> put(List<int> wid, List<int> id, List<int> k) {
    _check(wid, 8, 'wid');
    _check(id, 8, 'id');
    _check(k, 32, 'k');
    final key = _hex(wid), old = _peers[key], rec = PeerRecord(id, k);
    _peers[key] = rec;
    return _save().catchError((Object e, StackTrace st) {
      if (identical(_peers[key], rec)) {
        if (old == null) {
          _peers.remove(key);
        } else {
          _peers[key] = old;
        }
      }
      Error.throwWithStackTrace(e, st);
    });
  }

  /// Kaydı siler. Dosyaya yazılamazsa kayıt bellekte geri konur ve hata döner.
  Future<void> remove(List<int> wid) {
    final key = _hex(wid), old = _peers.remove(key);
    if (old == null) return _writes;
    return _save().catchError((Object e, StackTrace st) {
      _peers.putIfAbsent(key, () => old);
      Error.throwWithStackTrace(e, st);
    });
  }

  /// Yazmalar sırayla: geçici dosyaya tam içerik (flush), sonra asıl dosyanın üzerine yeniden adlandırma.
  Future<void> _save() {
    final body = jsonEncode({
      'v': _version,
      'peers': {
        for (final e in _peers.entries) e.key: {'id': _hex(e.value.id), 'k': _hex(e.value.k)},
      },
    });
    final next = _writes.catchError((_) {}).then((_) async {
      await dir.create(recursive: true);
      // Geçici dosya boş açılır ve 0600'e çekilir; anahtarlar ancak ondan sonra yazılır (hiçbir an başkasına açık
      // bir dosyada durmaz). Kısıtlanamazsa yine yazılır: klasör zaten uygulamaya özel.
      if (await _tmp.exists()) await _tmp.delete();
      await _tmp.create(exclusive: true);
      restrictToOwner(_tmp.path);
      await debugBeforeWrite?.call(_tmp);
      await _tmp.writeAsString(body, flush: true);
      await _tmp.rename(_file.path);
      final hook = onSaved;
      if (hook != null) {
        try {
          await hook(_file);
        } catch (_) {}
      }
    });
    _writes = next;
    return next;
  }
}
