/// Başka yazarların modül manifesti (Faz 7): imzalı görüntünün içindeki bloğu bulur ve okuyucu yolunun kurallarıyla
/// ayrıştırır. Tek kaynak watch/ota/modmanifest.py (read, read_json, locate, layout_problems, reserved_author,
/// skeleton); buradaki her kural oradaki sırayla ve sınırlarla aynıdır, ortak vektörlerle bağlıdır
/// (test/data/module_manifest_vectors.json). Uygulama manifesti yalnız checkOpenModule "ok" dedikten sonra okur.
///
/// Blok, görüntünün içinde, düzeltme tablosundan hemen önce durur ve tam reloc_off'ta biter:
///   [ JSON (n bayt, UTF-8) ][ 0x00 dolgu: 4'ün katına ][ n: u16 LE ][ biçim: u8 = 1 ][ 0 ][ "BMF1" ]
/// Başlığın 7. baytının 0. biti = 1: manifest var.
///
/// Okuyucu yolu: UTF-8 katı (vekil ve aşırı uzun kodlama ret), BOM ret, NFC yapılmaz (kümeler NFC'ye kapalı), NaN ve
/// Infinity ret, "-0" tam sayı sayılmaz, yinelenen anahtarda son değer geçer. Ayrılmış ad her şeyden önce ham author
/// değerine bakar. Bilinmeyen üst alanlar, dil kodları ve alt alanlar yok sayılır; bilinmeyen tuş adlı satır düşer.
/// Ad: baştaki "*" ve boşluklar atılır. Ayar bölümü bozuksa yalnız ayarlar düşer. Diğer her hata bütün manifesti
/// geçersiz yapar (uygulama yok sayar, kurulum serbest).
library;

import 'dart:convert';
import 'dart:typed_data';

/// Okuyucunun kararı. none: blok yok (ya da yerleşim kuralı tutmuyor), ok: geçerli, reserved: yazar adı ayrılmış
/// (kurulmaz). Diğerleri geçersiz manifestin bilgi amaçlı nedeni (Python'daki "code"; uygulama eşlemez):
/// format = biçim sürümü ("manifest" 1 değil; Python "version"), version = sürüm yazısı ya da min_kernel
/// (Python "version_text", "min_kernel"), text = about (Python "about"), identity = kimlik alanı ya da başlıkla tutmuyor.
enum ManifestIssue { none, ok, reserved, format, size, json, version, identity, name, author, github, text, keys }

/// JSON en çok bu kadar bayt.
const int kManifestMaxJson = 2048;

const int _headerLen = 48;
const int _modMagic = 0x314D4F52; // "ROM1", küçük uçlu
const int _rsvManifest = 0x01;
const int _settingsStoreMax = 60;

const List<String> _langs = ['en', 'tr', 'de']; // "en" zorunlu
const List<String> _keyNames = ['A', 'L', 'A_LONG', 'L_LONG'];

const String _alnum = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';
const String _tr = 'çğıöşüÇĞİÖŞÜ';
const String _de = 'äÄöÖüÜß';
final Set<int> _letters = {..._alnum.runes, ..._tr.runes, ..._de.runes}; // mod adında en az biri olmalı
final Set<int> _nameChars = {..._letters, ...' -.\''.runes};
final Set<int> _textChars = {..._nameChars, ...',;:!?()/%+"°'.runes};

// Python fullmatch karşılığı: ^...$ (çok satır kapalı; $ sondaki "\n"i kabul etmez).
final RegExp _author = RegExp(r'^[A-Za-z0-9._-]+(?: [A-Za-z0-9._-]+)*$');
final RegExp _github = RegExp(r'^[A-Za-z0-9]+(?:-[A-Za-z0-9]+)*$');
final RegExp _version = RegExp(r'^[0-9A-Za-z.+-]{1,12}$');
final RegExp _kernel = RegExp(r'^[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}(?:-dev[0-9]{1,4})?$');

/// Saatteki tuş satırı ("Saatte ne yapar").
class ModKey {
  const ModKey(this.key, this.text);

  /// A, L, A_LONG ya da L_LONG.
  final String key;

  /// Dil nesnesi, "en" zorunlu.
  final Map<String, String> text;
}

/// Ayar alanı (Faz 7 denetler ve saklar; Faz 8 çizer).
class ModSetting {
  const ModSetting({
    required this.id,
    required this.type,
    required this.label,
    required this.defaultValue,
    this.min,
    this.max,
    this.step,
    this.unit,
    this.options,
  });

  /// 1..15, benzersiz.
  final int id;

  /// bool, int ya da choice.
  final String type;
  final Map<String, String> label;

  /// bool türünde bool; int türünde min..max arası tam sayı (adım ızgarası denetlenmez); choice türünde seçeneğin sırası.
  final Object defaultValue;

  /// Yalnız int türünde.
  final int? min, max, step;
  final Map<String, String>? unit;

  /// Yalnız choice türünde: 2..6 dil nesnesi.
  final List<Map<String, String>>? options;

  /// Python okuyucusunun sonucuyla aynı biçim ve sıra.
  Map<String, Object?> toMap() => {
    'id': id,
    'type': type,
    'label': label,
    if (type == 'int') ...{'min': min, 'max': max, 'step': step, 'unit': ?unit},
    if (type == 'choice') 'options': options,
    'default': defaultValue,
  };
}

/// Uygulama diline göre dil nesnesinden metin; yoksa "en". Dil "tr_TR" ya da "tr-TR" gibi de olabilir.
String? langPick(Map<String, String>? m, String locale) {
  if (m == null) return null;
  final lang = locale.split(RegExp('[_-]')).first;
  return m[lang] ?? m['en'];
}

class _Bad implements Exception {
  const _Bad(this.issue);
  final ManifestIssue issue;
}

/// Geçerli manifest: yalnız bilinen alanlar.
class ModManifest {
  const ModManifest._({
    required this.uid,
    required this.label,
    required this.slot,
    required this.flags,
    required this.name,
    required this.author,
    required this.github,
    required this.version,
    required this.about,
    required this.keys,
    required this.hasKeys,
    required this.minKernel,
    required this.settings,
    required this.settingsDropped,
    required this.json,
  });

  /// Kimlik alanları (başlıkla aynı olduğu denetlenmiş).
  final int uid;
  final String label;
  final int slot, flags;

  /// Temizlenmiş ad (baştaki "*" ve boşluklar atılmış), "en" var. null: ad yok (her dilde boş kaldı ya da "en" boş);
  /// uygulama başlıktaki 2 harfe döner.
  final Map<String, String>? name;
  final String author;
  final String? github;
  final String? version;
  final Map<String, String>? about;

  /// Tuş satırları; bilinmeyen tuş adlı satırlar düşmüş. Alan yoksa ya da hepsi düştüyse boş.
  final List<ModKey> keys;

  /// Manifestte "keys" alanı vardı (hepsi düşse de). Yalnız toMap için.
  final bool hasKeys;
  final String? minKernel;

  /// Ayar alanları. null: alan yok ya da bölüm bozuk (settingsDropped); yalnız ayar bölümü gizlenir.
  final List<ModSetting>? settings;

  /// Ayar bölümü vardı ama bozuktu, düştü; manifestin geri kalanı geçerli.
  final bool settingsDropped;

  /// Önbellek için ham metin: bloktaki baytların katı UTF-8 çözümü, yeniden yazılmamış (utf8.encode ile aynı baytlar).
  final String json;

  /// Uygulama dilindeki ad, yoksa "en". Ad yoksa null (başlıktaki 2 harfe dönülür).
  String? nameFor(String locale) => langPick(name, locale);

  /// Python okuyucusunun "manifest" sonucuyla aynı alanlar ve sıra (vektör karşılaştırması için).
  Map<String, Object?> toMap() => {
    'manifest': 1,
    'uid': uid,
    'label': label,
    'slot': slot,
    'flags': flags,
    'name': ?name,
    'author': author,
    'github': ?github,
    'version': ?version,
    'about': ?about,
    if (hasKeys)
      'keys': [
        for (final k in keys) {'key': k.key, 'text': k.text},
      ],
    'min_kernel': ?minKernel,
    if (settings != null) 'settings': [for (final s in settings!) s.toMap()],
  };

  /// Görüntüden: bloğu bul (locate + yerleşim kuralı), ayrıştır, kimliği başlıkla karşılaştır (uid 44, etiket 36..37,
  /// yuva 4, bayrak 6). Blok yoksa ya da yerleşim tutmuyorsa (null, none).
  static (ModManifest?, ManifestIssue) fromImage(Uint8List image) {
    final loc = locateManifest(image);
    if (loc == null || !_layoutOk(image, loc.$1)) return (null, ManifestIssue.none);
    final (start, n) = loc;
    final r = fromBytes(Uint8List.sublistView(image, start, start + n));
    final m = r.$1;
    if (m == null) return r;
    final label = String.fromCharCodes(image.sublist(36, 38));
    return _sameIdentity(m, _le32(image, 44), label, image[4], image[6]) ? r : (null, ManifestIssue.identity);
  }

  /// Önbellekteki ham metinden: ayrıştır ve kimliği verilen başlık değerleriyle karşılaştır. label: başlığın 36..37.
  /// baytları, iki ASCII karakter.
  static (ModManifest?, ManifestIssue) fromJson(String json, {required int uid, required String label, required int slot, required int flags}) {
    final r = fromBytes(Uint8List.fromList(utf8.encode(json)));
    final m = r.$1;
    if (m == null) return r;
    return _sameIdentity(m, uid, label, slot, flags) ? r : (null, ManifestIssue.identity);
  }

  static bool _sameIdentity(ModManifest m, int uid, String label, int slot, int flags) =>
      m.uid == uid && m.label == label && m.slot == slot && m.flags == flags;

  /// Bloktaki JSON baytlarından okuyucu kararı (Python read_json; başlık karşılaştırması yok).
  static (ModManifest?, ManifestIssue) fromBytes(Uint8List data) {
    if (data.isEmpty || data.length > kManifestMaxJson) return (null, ManifestIssue.size);
    // BOM atılmaz: utf8.decode baştaki BOM'u sessizce atar, bu yüzden baytta bakılır.
    if (data.length >= 3 && data[0] == 0xEF && data[1] == 0xBB && data[2] == 0xBF) return (null, ManifestIssue.json);
    final String text;
    try {
      text = utf8.decode(data); // katı: vekil, aşırı uzun kodlama ve geçersiz bayt hata
    } on FormatException {
      return (null, ManifestIssue.json);
    }
    final Object? m;
    try {
      m = jsonDecode(_minusZeroAsDouble(text)); // yinelenen anahtar: son değer; NaN, Infinity hata
    } on FormatException {
      return (null, ManifestIssue.json);
    }
    if (m is! Map<String, dynamic>) return (null, ManifestIssue.json);
    final a = m['author'];
    if (a is String && reservedAuthor(a)) return (null, ManifestIssue.reserved);
    try {
      return (_check(m, text), ManifestIssue.ok);
    } on _Bad catch (e) {
      return (null, e.issue);
    }
  }
}

int _le32(Uint8List b, int o) => ByteData.sublistView(b).getUint32(o, Endian.little);

int _le16(Uint8List b, int o) => ByteData.sublistView(b).getUint16(o, Endian.little);

/// Dart jsonDecode "-0"ı tam sayı 0 yapar; Python okuyucusu -0.0 (tam sayı değil) okur. Dizgilerin dışındaki sayı
/// belirteçleri bütün olarak bulunur (başı "-" ya da rakam; sürer: rakam, ".", "e", "E", "+", "-") ve yalnız belirtecin
/// tamamı tam olarak "-0" ise "-0.0" yazılır, böylece Dart da double okur. Üs işareti ("1e-0", "2e-05") bir belirtecin
/// içinde kaldığı için hiç ayrı ele alınmaz; "-0.5", "-0e3" de bütün belirteç olarak dokunulmadan geçer. "-0" ile
/// "-0.0" ikisi de tam sayıdır ve ardından aynı karakterler gelebilir: geçerli JSON geçerli, geçersiz geçersiz kalır.
/// Ham metin (json alanı) değişmez; çeviri yalnız ayrıştırma içindir.
String _minusZeroAsDouble(String s) {
  bool numChar(int c) => (c >= 0x30 && c <= 0x39) || c == 0x2e || c == 0x45 || c == 0x65 || c == 0x2b || c == 0x2d;
  final out = StringBuffer();
  var inStr = false;
  var i = 0;
  while (i < s.length) {
    final c = s.codeUnitAt(i);
    if (inStr) {
      out.writeCharCode(c);
      i++;
      if (c == 0x5c && i < s.length) {
        out.writeCharCode(s.codeUnitAt(i++)); // kaçış: sonraki karakter dizgiyi bitirmez
      } else if (c == 0x22) {
        inStr = false;
      }
    } else if (c == 0x22) {
      out.writeCharCode(c);
      inStr = true;
      i++;
    } else if (c == 0x2d || (c >= 0x30 && c <= 0x39)) {
      // Sayı belirteci: en uzun sayı karakteri dizisi, karar bütün belirteç üzerinden.
      var j = i + 1;
      while (j < s.length && numChar(s.codeUnitAt(j))) {
        j++;
      }
      final token = s.substring(i, j);
      out.write(token == '-0' ? '-0.0' : token);
      i = j;
    } else {
      out.writeCharCode(c);
      i++;
    }
  }
  return out.toString();
}

/// Bloğun yeri: (başı, n). Hepsi tutmazsa null: ROM1 sihirli sayısı, API 2, rsv biti, 56 <= reloc_off <= boy,
/// reloc_off - 4'te "BMF1", biçim 1, ayrılmış bayt 0, n 1..2048, blok başı >= max(48, data_lma + data_size), dolgu sıfır.
/// Yerleşim kuralına bakmaz (Python locate gibi); fromImage ona ayrıca bakar.
(int, int)? locateManifest(Uint8List img) {
  if (img.length < _headerLen) return null;
  if (_le32(img, 0) != _modMagic || img[5] != 2 || img[7] & _rsvManifest == 0) return null;
  final dataLma = _le32(img, 16), dataSize = _le32(img, 24);
  final ro = _le32(img, 40);
  if (ro > img.length || ro < _headerLen + 8) return null;
  final n = _le16(img, ro - 8), fmt = img[ro - 6], zero = img[ro - 5];
  final end = img[ro - 4] == 0x42 && img[ro - 3] == 0x4D && img[ro - 2] == 0x46 && img[ro - 1] == 0x31; // "BMF1"
  if (!end || fmt != 1 || zero != 0 || n < 1 || n > kManifestMaxJson) return null;
  final start = ro - 8 - ((n + 3) & ~3);
  final floor = dataLma + dataSize > _headerLen ? dataLma + dataSize : _headerLen; // Dart int 64 bit: taşma yok
  if (start < floor) return null;
  for (var i = start + n; i < ro - 8; i++) {
    if (img[i] != 0) return null;
  }
  return (start, n);
}

/// Python layout_problems boş mu: blok .data ilk değerlerinin (4'e yuvarlı) hemen ardında başlar ve hiçbir düzeltme
/// girdisi bloğa düşmez. Tablonun sonundaki 0xFFFF dolgu girdileri sayılmaz.
bool _layoutOk(Uint8List img, int start) {
  final want = (_le32(img, 16) + _le32(img, 24) + 3) & ~3;
  if (start != want) return false;
  final ro = _le32(img, 40);
  var n = (img.length - ro) ~/ 2;
  while (n > 0 && img[ro + 2 * n - 2] == 0xFF && img[ro + 2 * n - 1] == 0xFF) {
    n--;
  }
  for (var k = 0; k < n; k++) {
    final w = (_le16(img, ro + 2 * k) & 0x3FFF) * 4;
    if (w + 4 > start && w < ro) return false;
  }
  return true;
}

// --- karakter kuralları (uzunluk kod noktasıyla: runes) ---

bool _nameOk(Object? s) {
  if (s is! String) return false;
  final r = s.runes.toList();
  return r.isNotEmpty && r.length <= 16 && r.every(_nameChars.contains) && r.first != 0x20 && r.last != 0x20 && !s.contains('  ') && r.any(_letters.contains);
}

bool Function(Object?) _text(int limit) => (Object? s) {
  if (s is! String) return false;
  final r = s.runes.toList();
  return r.isNotEmpty && r.length <= limit && r.every(_textChars.contains) && r.first != 0x20 && r.last != 0x20;
};

bool _authorOk(Object? s) => s is String && s.isNotEmpty && s.runes.length <= 18 && _author.hasMatch(s);

bool _githubOk(Object? s) => s is String && s.isNotEmpty && s.runes.length <= 39 && _github.hasMatch(s);

// --- iskelet ve ayrılmış ad ---

const String _skelFrom = '1i|035869q';
const String _skelTo = 'llloesbbgg';

/// İskelet ve her iskelet karakterinin ham dizgideki yeri (kod noktası sırası; rn -> m ve vv -> w ilk harfin yerini alır).
(String, List<int>) _skeletonPos(String s) {
  final chars = <(int, int)>[];
  var i = 0;
  for (var c in s.runes) {
    if (c >= 0x41 && c <= 0x5A) c += 32; // küçük harf yalnız A..Z (toLowerCase değil: "İ" iskelete girmez)
    final keep = (c >= 0x61 && c <= 0x7A) || (c >= 0x30 && c <= 0x39) || c == 0x7C;
    if (keep) {
      final k = _skelFrom.codeUnits.indexOf(c);
      chars.add((k < 0 ? c : _skelTo.codeUnitAt(k), i));
    }
    i++;
  }
  var cur = chars;
  for (final (a, b, one) in [(0x72, 0x6E, 0x6D), (0x76, 0x76, 0x77)]) {
    // rn -> m, sonra vv -> w; soldan sağa, örtüşmeden (str.replace gibi)
    final out = <(int, int)>[];
    var k = 0;
    while (k < cur.length) {
      if (k + 1 < cur.length && cur[k].$1 == a && cur[k + 1].$1 == b) {
        out.add((one, cur[k].$2));
        k += 2;
      } else {
        out.add(cur[k]);
        k++;
      }
    }
    cur = out;
  }
  return (String.fromCharCodes([for (final c in cur) c.$1]), [for (final c in cur) c.$2]);
}

/// Yazar adının iskeleti: küçük harf yalnız A..Z (+32), [a-z0-9|] dışı atılır, 1 i | -> l, 0 -> o, 3 -> e, 5 -> s,
/// 6 8 -> b, 9 q -> g, sonra rn -> m, vv -> w.
String authorSkeleton(String s) => _skeletonPos(s).$1;

final String _reservedSkeleton = authorSkeleton('ble91'); // "blegl"

bool _asciiLetter(int c) => (c >= 0x41 && c <= 0x5A) || (c >= 0x61 && c <= 0x7A);

/// Ham dizgide sözcük başı: dizgi başı, ASCII harf olmayan her karakterden sonra ya da küçükten büyük harfe geçişte.
bool _wordStart(List<int> r, int i) {
  if (i == 0 || !_asciiLetter(r[i - 1])) return true;
  return r[i - 1] >= 0x61 && r[i - 1] <= 0x7A && r[i] >= 0x41 && r[i] <= 0x5A;
}

/// Ayrılmış yazar adı: iskeleti "ble91"in iskeletine (blegl) eşit ya da onu içeriyor ve eşleşme ham dizgide bir sözcük
/// başında başlıyor ("ble 91", "TheBLE91", "BLE91 Team" ayrılmış; "Noble Girl", "Cable91" değil). Ham değere uygulanır.
bool reservedAuthor(String raw) {
  final (sk, pos) = _skeletonPos(raw);
  if (sk == _reservedSkeleton) return true;
  final r = raw.runes.toList();
  var k = sk.indexOf(_reservedSkeleton);
  while (k >= 0) {
    if (_wordStart(r, pos[k])) return true;
    k = sk.indexOf(_reservedSkeleton, k + 1);
  }
  return false;
}

// --- denetim (Python _check, okuyucu kipi; sıra aynı) ---

bool _isInt(Object? v) => v is int; // Dart'ta bool ve double int değil (Python _int gibi)

Map<String, String> _lang(Object? v, ManifestIssue issue, bool Function(Object?) ok) {
  if (v is! Map<String, dynamic>) throw _Bad(issue);
  if (!v.containsKey('en')) throw _Bad(issue);
  final out = <String, String>{};
  for (final k in _langs) {
    if (v.containsKey(k)) {
      final s = v[k];
      if (!ok(s)) throw _Bad(issue);
      out[k] = s as String;
    }
  }
  return out;
}

/// Baştaki "*" ve boşluklar atılır; boş kalan dil düşer; "en" düşerse null.
Map<String, String>? _readerName(Object? v) {
  if (v is! Map<String, dynamic>) throw const _Bad(ManifestIssue.name);
  if (!v.containsKey('en')) throw const _Bad(ManifestIssue.name);
  final out = <String, String>{};
  for (final k in _langs) {
    if (v.containsKey(k)) {
      var s = v[k];
      if (s is! String) throw const _Bad(ManifestIssue.name);
      s = s.replaceFirst(RegExp(r'^[* ]+'), '');
      if (s.isEmpty) continue;
      if (!_nameOk(s)) throw const _Bad(ManifestIssue.name);
      out[k] = s;
    }
  }
  return out.containsKey('en') ? out : null;
}

(int, String, int, int) _identity(Map<String, dynamic> m) {
  for (final k in const ['uid', 'label', 'slot', 'flags']) {
    if (!m.containsKey(k)) throw const _Bad(ManifestIssue.identity);
  }
  final uid = m['uid'];
  if (!_isInt(uid) || uid as int <= 0 || uid >= 1 << 32 || uid & 0xFFFF0000 == 0x42390000) throw const _Bad(ManifestIssue.identity);
  final lab = m['label'];
  if (lab is! String || lab.runes.length != 2 || !lab.runes.every((c) => c >= 0x20 && c <= 0x7E)) throw const _Bad(ManifestIssue.identity);
  final slot = m['slot'], flags = m['flags'];
  if (!_isInt(slot) || slot as int < 5 || slot > 15) throw const _Bad(ManifestIssue.identity);
  if (!_isInt(flags) || flags as int < 0 || flags > 255) throw const _Bad(ManifestIssue.identity);
  return (uid, lab, slot, flags);
}

List<ModKey> _keys(Object? v) {
  if (v is! List || v.length > 6) throw const _Bad(ManifestIssue.keys); // satırlar düşürmeden önce sayılır
  final out = <ModKey>[];
  for (final row in v) {
    if (row is! Map<String, dynamic>) throw const _Bad(ManifestIssue.keys);
    final key = row['key'];
    if (key is String && !_keyNames.contains(key)) continue; // bilinmeyen tuş adı: satır düşer (ileri uyum)
    if (key is! String) throw const _Bad(ManifestIssue.keys);
    out.add(ModKey(key, _lang(row['text'], ManifestIssue.keys, _text(24))));
  }
  return out;
}

const _bs = _Bad(ManifestIssue.none); // ayar hatası: yalnız ayar bölümü düşer

bool _i16(Object? v) => _isInt(v) && (v as int) >= -32768 && v <= 32767;

ModSetting _setting(Object? s, Set<int> seen) {
  if (s is! Map<String, dynamic>) throw _bs;
  final t = s['type'];
  if (t is! String || (t != 'bool' && t != 'int' && t != 'choice')) throw _bs; // "text" ve bilinmeyen tür ret
  final sid = s['id'];
  if (!_isInt(sid) || sid as int < 1 || sid > 15) throw _bs;
  if (!seen.add(sid)) throw _bs;
  final label = _lang(s['label'], ManifestIssue.none, _text(24));
  if (!s.containsKey('default')) throw _bs;
  final d = s['default'];
  switch (t) {
    case 'bool':
      if (d is! bool) throw _bs;
      return ModSetting(id: sid, type: t, label: label, defaultValue: d);
    case 'int':
      final min = s['min'], max = s['max'], step = s['step'];
      if (!_i16(min) || !_i16(max) || !_i16(step)) throw _bs;
      if (min as int >= (max as int)) throw _bs;
      if (step as int <= 0) throw _bs;
      if (!_isInt(d) || (d as int) < min || d > max) throw _bs; // adım ızgarası denetlenmez (bilerek)
      final unit = s.containsKey('unit') ? _lang(s['unit'], ManifestIssue.none, _text(6)) : null;
      return ModSetting(id: sid, type: t, label: label, defaultValue: d, min: min, max: max, step: step, unit: unit);
    default:
      final opts = s['options'];
      if (opts is! List || opts.length < 2 || opts.length > 6) throw _bs;
      final options = [for (final o in opts) _lang(o, ManifestIssue.none, _text(12))];
      if (!_isInt(d) || (d as int) < 0 || d >= opts.length) throw _bs;
      return ModSetting(id: sid, type: t, label: label, defaultValue: d, options: options);
  }
}

/// Kodlanmış değerlerin boyu: [1 (biçim)] + her alan için [id << 4 | tür] + değer (int 2, diğerleri 1 bayt).
int _settingsWorst(List<ModSetting> s) => 1 + s.fold(0, (a, e) => a + 1 + (e.type == 'int' ? 2 : 1));

List<ModSetting> _settings(Object? v) {
  if (v is! List || v.length > 8) throw _bs;
  final seen = <int>{};
  final out = [for (final s in v) _setting(s, seen)];
  if (_settingsWorst(out) > _settingsStoreMax) throw _bs;
  return out;
}

ModManifest _check(Map<String, dynamic> m, String text) {
  final v = m['manifest'];
  if (!_isInt(v) || v != 1) throw const _Bad(ManifestIssue.format);
  final (uid, label, slot, flags) = _identity(m);
  final name = _readerName(m['name']);
  final a = m['author'];
  if (!_authorOk(a)) throw const _Bad(ManifestIssue.author);
  String? github;
  if (m.containsKey('github')) {
    if (!_githubOk(m['github'])) throw const _Bad(ManifestIssue.github);
    github = m['github'] as String;
  }
  String? version;
  if (m.containsKey('version')) {
    final x = m['version'];
    if (x is! String || !_version.hasMatch(x)) throw const _Bad(ManifestIssue.version);
    version = x;
  }
  final about = m.containsKey('about') ? _lang(m['about'], ManifestIssue.text, _text(200)) : null;
  final keys = m.containsKey('keys') ? _keys(m['keys']) : const <ModKey>[];
  String? minKernel;
  if (m.containsKey('min_kernel')) {
    final x = m['min_kernel'];
    if (x is! String || !_kernel.hasMatch(x)) throw const _Bad(ManifestIssue.version);
    minKernel = x;
  }
  List<ModSetting>? settings;
  var dropped = false;
  if (m.containsKey('settings')) {
    try {
      settings = _settings(m['settings']);
    } on _Bad {
      dropped = true; // yalnız ayar bölümü düşer
    }
  }
  return ModManifest._(
    uid: uid,
    label: label,
    slot: slot,
    flags: flags,
    name: name,
    author: a as String,
    github: github,
    version: version,
    about: about,
    keys: keys,
    hasKeys: m.containsKey('keys'),
    minKernel: minKernel,
    settings: settings,
    settingsDropped: dropped,
    json: text,
  );
}
