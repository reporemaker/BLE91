/// Başka yazarların modlarının manifest önbelleği (Faz 7, karar 8): dosyanın kendisi telefonda saklanmaz, ama manifestin
/// metni (ad, yazar, GitHub adı, ayar şeması) cihazda saklanır; yoksa uygulama yeniden açılınca "*Garaj" yerine "*GA"
/// görünür. Cihaza özeldir (SharedPreferences 'foreignManifests'): uygulamalar arası senkrona ve dışa aktarmaya girmez.
/// Gizli veri yoktur: yalnız manifest metni ve onu saatteki modla eşlemek için gereken kimlik (uid, yazar etiketi, bilet
/// zamanı, başlığın etiket/yuva/bayrak baytları).
///
/// Girdi yalnız saat kurulumu doğruladıktan sonra yazılır; anahtar uid + yazar etiketi. Saatte aynı uid + etiket + bilet
/// zamanı görünürse kullanılır, yoksa etikete dönülür. Mod saatten kaldırılınca girdi silinir; en çok [kMax] girdi.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:shared_preferences/shared_preferences.dart';

import '../kernel/module_manifest.dart';

/// Yabancı modun kaynağı: dosyadan eklendi ya da BLE91 uygulama güncellemesiyle geldi (paket modu).
enum ForeignSource { file, bundled }

class _Entry {
  _Entry({
    required this.uid,
    required this.tag,
    required this.time,
    required this.json,
    required this.source,
    required this.label,
    required this.slot,
    required this.flags,
  });
  final int uid;
  final String tag; // 16 küçük onaltılık
  final int time;
  final String json;
  final ForeignSource source;

  /// Görüntü başlığının ham kimliği (36..37. baytlar, yuva 4, bayrak 6): okurken manifestle yeniden karşılaştırılır.
  final String label;
  final int slot, flags;

  Map<String, Object> toJson() => {'uid': uid, 'tag': tag, 'time': time, 'json': json, 'source': source.name, 'label': label, 'slot': slot, 'flags': flags};
}

class ManifestCache {
  ManifestCache(this._prefs);
  final SharedPreferences _prefs;

  static const _key = 'foreignManifests';

  /// En çok bu kadar girdi; fazlasında en uzun süredir yazılmayan düşer.
  static const kMax = 32;

  static String _hex(List<int> b) => b.map((v) => v.toRadixString(16).padLeft(2, '0')).join();

  static final _tagRe = RegExp(r'^[0-9a-f]{16}$');

  /// Saklanan liste, eskiden yeniye. Bozuk JSON boş; bozuk girdi atlanır.
  List<_Entry> _load() {
    final out = <_Entry>[];
    try {
      final v = jsonDecode(_prefs.getString(_key) ?? '[]');
      if (v is! List) return out;
      for (final e in v) {
        if (e is! Map) continue;
        final uid = e['uid'], tag = e['tag'], time = e['time'], json = e['json'], src = e['source'];
        final label = e['label'], slot = e['slot'], flags = e['flags'];
        if (uid is! int || tag is! String || !_tagRe.hasMatch(tag) || time is! int || json is! String) continue;
        if (label is! String || slot is! int || flags is! int) continue;
        final source = ForeignSource.values.where((s) => s.name == src).firstOrNull;
        if (source == null) continue;
        out.add(_Entry(uid: uid, tag: tag, time: time, json: json, source: source, label: label, slot: slot, flags: flags));
      }
    } catch (_) {
      return [];
    }
    return out;
  }

  Future<void> _save(List<_Entry> all) => _prefs.setString(_key, jsonEncode([for (final e in all) e.toJson()]));

  _Entry? _find(int uid, Uint8List tag, int time) {
    if (tag.length != 8) return null;
    final t = _hex(tag);
    for (final e in _load()) {
      if (e.uid == uid && e.tag == t) return e.time == time ? e : null;
    }
    return null;
  }

  /// Saatteki modun (uid, yazar etiketi, bilet zamanı) önbellekteki manifesti. Zaman ya da etiket tutmazsa, metin geçersizse
  /// ya da saklanan başlık kimliğiyle tutmazsa null (etikete dönülür).
  ModManifest? lookup(int uid, Uint8List tag, int time) {
    final e = _find(uid, tag, time);
    if (e == null) return null;
    final (m, issue) = ModManifest.fromJson(e.json, uid: uid, label: e.label, slot: e.slot, flags: e.flags);
    return issue == ManifestIssue.ok ? m : null;
  }

  /// Aynı modun kaynağı ([lookup] ile aynı eşleşme; manifest geçersiz olsa da girdiye bakar). Yoksa null.
  ForeignSource? source(int uid, Uint8List tag, int time) => _find(uid, tag, time)?.source;

  /// Yalnız saat kurulumu doğruladıktan sonra. Aynı uid + etiketin eski girdisinin yerine geçer (yeni sürüm) ve sona gider.
  /// [label], [slot], [flags]: görüntü başlığının ham 36..37. baytları, 4. ve 6. baytı.
  Future<void> put(int uid, Uint8List tag, int time, String json, ForeignSource source, {required String label, required int slot, required int flags}) async {
    if (tag.length != 8) return;
    final t = _hex(tag);
    final all = _load()..removeWhere((e) => e.uid == uid && e.tag == t);
    all.add(_Entry(uid: uid, tag: t, time: time, json: json, source: source, label: label, slot: slot, flags: flags));
    while (all.length > kMax) {
      all.removeAt(0);
    }
    await _save(all);
  }

  /// Mod saatten kaldırıldı: girdisi silinir. [tag] null (saat yazar etiketini söylemedi, dev19): o uid'in bütün girdileri.
  Future<void> drop(int uid, Uint8List? tag) async {
    final all = _load();
    final t = tag == null ? null : _hex(tag);
    final n = all.length;
    all.removeWhere((e) => e.uid == uid && (t == null || e.tag == t));
    if (all.length != n) await _save(all);
  }
}
