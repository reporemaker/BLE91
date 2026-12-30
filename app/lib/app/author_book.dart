/// Güvenilen yazar hafızası (kullanıcı kararı 6, 23 Aralık 2026): saatte A ile kurulan başka yazar modunun açık anahtarı
/// telefonda hatırlanır; sonraki dosyada uygulama yazarın durumunu söyler. Faz 7: hafıza anahtarın yanında manifestteki
/// yazar adını ve GitHub adını da tutar (ad yazarın kendi yazdığıdır, doğrulanmaz; güvenilen parmak izidir). Liste ekranı yok.
/// Hafıza cihaza özeldir (SharedPreferences 'authors'): telefon ile Mac arasında taşınmaz, dışa aktarmaya girmez.
/// Açık anahtar gizli değildir. Hafıza, telefonu ele geçirmiş birine karşı korumaz: son kontrol saatteki parmak izidir.
/// Faz 10: saatte kurulu başka yazar modunun yazar etiketi (8 bayt, SHA-256(anahtar)[0:8], 'Y' 'I') da öğrenilir ([learn]): o
/// modu kullanıcı bir cihazda saatte A ile onaylayarak kurdu. Tam anahtar saatte olmadığı için bu kayıt yalnız etiketi tutar;
/// aynı etiketli anahtarın dosyası tanıdık sayılır, anahtarın tamamı ilk kurulumda ([remember]) kayda eklenir.
library;

import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart' as hash;
import 'package:shared_preferences/shared_preferences.dart';

import '../kernel/module_manifest.dart' show authorSkeleton;

/// Dosyanın yazarı: daha önce kuruldu (ad aynı ya da adsız), yeni, değişmiş (aynı modun kimliği başka bir anahtarla
/// biliniyor ya da saatteki aynı kimlikli mod başka bir yazarın), anahtar tanıdık ama adı değişmiş (bilgi), anahtar yeni
/// ama ad (ya da iskeleti) hafızada başka bir anahtarla (uyarı: taklit olabilir), anahtar tanıdık, adı değişmiş ve yeni ad
/// (ya da iskeleti) hafızada başka bir anahtarla (uyarı; Görev 7.7 kararı B, 24 Aralık 2026).
enum AuthorStatus { known, newAuthor, changed, nameChanged, nameTaken, nameChangedTaken }

class _Author {
  _Author(this.pk, this.uids, this.first, {required this.tag, this.name, this.github});
  final String pk; // 64 küçük onaltılık; saatten öğrenilen kayıtta boş
  final String tag; // 16 küçük onaltılık, SHA-256(pk)[0:8]; tam kayıtta anahtardan hesaplanır, yazılmaz
  final List<int> uids;
  final int first; // ilk kurulum ya da öğrenme, ms

  /// Manifestteki yazar adı ve GitHub adı (Faz 7); eski kayıtlarda ve manifestsiz kurulumda yok.
  String? name;
  String? github;

  bool get fromWatch => pk.isEmpty;

  Map<String, Object> toJson() => fromWatch
      ? {'tag': tag, 'uids': uids, 'first': first, 'name': ?name, 'github': ?github}
      : {'pk': pk, 'uids': uids, 'first': first, 'name': ?name, 'github': ?github};
}

class AuthorBook {
  AuthorBook(this._prefs);
  final SharedPreferences _prefs;

  static const _key = 'authors';

  /// En çok bu kadar yazar; fazlasında en uzun süredir kurulmayan düşer.
  static const kMax = 64;

  static String _hex(List<int> b) => b.map((v) => v.toRadixString(16).padLeft(2, '0')).join();

  static Uint8List _tag(List<int> pk) => Uint8List.fromList(hash.sha256.convert(pk).bytes.sublist(0, 8));

  static Uint8List _bytes(String hex) => Uint8List.fromList([for (var i = 0; i < hex.length; i += 2) int.parse(hex.substring(i, i + 2), radix: 16)]);

  /// Bu anahtarın kaydı mı: tam kayıtta anahtar, saatten öğrenilende etiket aynı.
  static bool Function(_Author) _mine(Uint8List pk) {
    final h = _hex(pk), th = _hex(_tag(pk));
    return (a) => a.fromWatch ? a.tag == th : a.pk == h;
  }

  String _encode(List<_Author> all) => jsonEncode([for (final a in all) a.toJson()]);

  static bool _same(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  /// Saklanan liste, eskiden yeniye. Bozuk JSON boş; bozuk girdi atlanır.
  List<_Author> _load() {
    final out = <_Author>[];
    try {
      final v = jsonDecode(_prefs.getString(_key) ?? '[]');
      if (v is! List) return out;
      for (final e in v) {
        if (e is! Map) continue;
        final pk = e['pk'], tag = e['tag'], uids = e['uids'], first = e['first'];
        if (uids is! List || first is! int || !uids.every((u) => u is int)) continue;
        // ad alanı olmayan eski kayıt okunur; bozuk ad alanı kaydı düşürmez, yalnız ad yok sayılır
        final name = e['name'], github = e['github'];
        final n = name is String ? name : null, g = name is String && github is String ? github : null;
        if (pk is String && RegExp(r'^[0-9a-f]{64}$').hasMatch(pk)) {
          out.add(_Author(pk, uids.cast<int>().toList(), first, tag: _hex(_tag(_bytes(pk))), name: n, github: g));
        } else if (pk == null && tag is String && RegExp(r'^[0-9a-f]{16}$').hasMatch(tag)) {
          out.add(_Author('', uids.cast<int>().toList(), first, tag: tag, name: n, github: g)); // Faz 10: saatten öğrenildi
        }
      }
    } catch (_) {
      return [];
    }
    return out;
  }

  /// Dosyanın yazar durumu. [watchTagForUid]: saatte aynı uid'li yabancı mod kuruluysa onun yazar etiketi ('Y' 'I', dev20).
  /// [name]: dosyanın geçerli manifestindeki yazar adı (manifestsiz dosyada null: ad karşılaştırılmaz). Sıra: yazar değişmiş
  /// (en güçlü uyarı), tanıdık anahtar (ad farklıysa adı değişmiş; yeni ad iskeletiyle başka anahtardaysa uyarı), yeni
  /// anahtar (ad hafızada başka anahtardaysa uyarı). Tanıdık anahtarın hafızada adı yoksa (manifestsiz kurulum) ve yeni ad
  /// başka anahtardaysa nameTaken: eski ad bilinmediği için "adını değiştirmiş" denemez, ama uyarı kaybolmaz.
  AuthorStatus status(Uint8List pk, int uid, {String? name, Uint8List? watchTagForUid}) {
    if (watchTagForUid != null && !_same(watchTagForUid, _tag(pk))) return AuthorStatus.changed;
    final mine = _mine(pk);
    final all = _load();
    if (all.any((a) => !mine(a) && a.uids.contains(uid))) return AuthorStatus.changed;
    final me = all.where(mine).firstOrNull;
    if (me != null) {
      if (name == null || me.name == name) return AuthorStatus.known;
      final taken = _owner(all, name, mine) != null;
      if (me.name == null) return taken ? AuthorStatus.nameTaken : AuthorStatus.known;
      return taken ? AuthorStatus.nameChangedTaken : AuthorStatus.nameChanged;
    }
    if (name != null && _owner(all, name, mine) != null) return AuthorStatus.nameTaken;
    return AuthorStatus.newAuthor;
  }

  /// [name] ile aynı iskeletli adı tutan, [skip] dışındaki en son kurulan yazar.
  static _Author? _owner(List<_Author> all, String name, bool Function(_Author)? skip) {
    final sk = authorSkeleton(name);
    if (sk.isEmpty) return null;
    for (final a in all.reversed) {
      final n = a.name;
      if ((skip == null || !skip(a)) && n != null && authorSkeleton(n) == sk) return a;
    }
    return null;
  }

  /// Bu anahtarın hafızadaki adı (son kurulumdaki manifestten). Bilinmiyorsa null.
  String? previousName(Uint8List pk) => _load().where(_mine(pk)).firstOrNull?.name;

  /// Bu anahtarın hafızadaki GitHub adı. Bilinmiyorsa null.
  String? previousGithub(Uint8List pk) => _load().where(_mine(pk)).firstOrNull?.github;

  /// Bu adı (iskeletle: "Ays3" "Ayse" sayılır) hafızada tutan yazarın kayıtlı adı; [except] anahtarı sayılmaz. Yoksa null.
  /// Denetim sayfası iki adı yan yana gösterir ("Dikkat: {name} adıyla daha önce başka bir parmak izi kurdun.").
  String? nameOwner(String name, {Uint8List? except}) => _owner(_load(), name, except == null ? null : _mine(except))?.name;

  /// Yalnız saat kurulumu doğruladıktan sonra (liste yeni modu yabancı ve biletin zamanıyla gösterince): dosyayı açmak
  /// yetmez. Uid bu yazara geçer (başka yazarın kaydından çıkar). [name] verilirse (geçerli manifest) ad ve GitHub adı
  /// yazılır ([github] null ise silinir); verilmezse (manifestsiz dosya) hafızadaki ad kalır.
  Future<void> remember(Uint8List pk, int uid, {String? name, String? github}) async {
    final h = _hex(pk), mine = _mine(pk);
    final all = _load();
    for (final a in all) {
      if (!mine(a)) a.uids.remove(uid);
    }
    final i = all.indexWhere(mine);
    final _Author a;
    if (i < 0) {
      a = _Author(h, [uid], DateTime.now().millisecondsSinceEpoch, tag: _hex(_tag(pk)));
    } else {
      // son kullanılan sona: 64 sınırında en uzun süredir kurulmayan yazar düşer. Saatten öğrenilen kayıt tam kayda döner.
      final o = all.removeAt(i);
      a = o.fromWatch ? _Author(h, o.uids, o.first, tag: o.tag, name: o.name, github: o.github) : o;
      if (!a.uids.contains(uid)) a.uids.add(uid);
    }
    if (name != null) {
      a
        ..name = name
        ..github = github;
    }
    all.add(a);
    while (all.length > kMax) {
      all.removeAt(0);
    }
    await _prefs.setString(_key, _encode(all));
  }

  /// Saatte kurulu bulunan yabancı modun yazarı ([tag] 8 bayt, 'Y' 'I'; adı ve GitHub adı manifest biliniyorsa). Kayıt yerinde
  /// güncellenir (sıra değişmez); yoksa sona eklenir. Uid bu yazara geçer (başka kayıttan çıkar). [name] null ise ad korunur.
  /// Hiçbir şey değişmediyse yazılmaz.
  Future<void> learn(Uint8List tag, int uid, {String? name, String? github}) async {
    if (tag.length != 8) return;
    final th = _hex(tag);
    final all = _load();
    final before = _encode(all);
    for (final a in all) {
      if (a.tag != th) a.uids.remove(uid);
    }
    var a = all.where((x) => x.tag == th).firstOrNull;
    if (a == null) {
      // dolu kitapta öğrenilen kayıt tam kaydı düşürmez: en eski etiket kaydı gider, yoksa öğrenilmez
      if (all.length >= kMax) {
        final i = all.indexWhere((x) => x.fromWatch);
        if (i < 0) return;
        all.removeAt(i);
      }
      a = _Author('', [], DateTime.now().millisecondsSinceEpoch, tag: th);
      all.add(a);
    }
    if (!a.uids.contains(uid)) a.uids.add(uid);
    // başka bir kaydın adı (iskeletle) ya da GitHub adı bu cihazda zaten tutuluyorsa öğrenilen kayda yazılmaz: başka cihazdaki
    // onay, bu cihazın taklit uyarısını silmesin. Anahtar yine tanıdıktır.
    final gl = github?.toLowerCase();
    final contested = name != null && (_owner(all, name, (x) => x.tag == th) != null || (gl != null && all.any((x) => x.tag != th && x.github?.toLowerCase() == gl)));
    if (name != null && !contested) {
      a
        ..name = name
        ..github = github;
    }
    final after = _encode(all);
    if (after != before || _prefs.getString(_key) != after) await _prefs.setString(_key, after);
  }

  /// Saatteki yazar etiketinin (8 bayt) tam anahtarı: kurulu modun tam parmak izi için. Bilinmiyorsa null.
  Uint8List? keyForTag(Uint8List tag) {
    if (tag.length != 8) return null;
    final th = _hex(tag);
    for (final a in _load()) {
      if (!a.fromWatch && a.tag == th) return _bytes(a.pk);
    }
    return null;
  }
}
