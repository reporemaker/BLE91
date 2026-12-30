#!/usr/bin/env python3
"""Mod manifesti (Faz 7): şema, karakter kümeleri, iskelet, ayrılmış ad, tek biçim, blok üretme ve bulma.
Tek kaynak: build.py (sys.path ile), sign.py ve app_vectors.py bunu kullanır; Dart ayrıştırıcı ortak vektörlerle aynı kurallar.
Yalnız standart kütüphane.

Blok, imzalı görüntünün içinde, düzeltme tablosundan hemen önce durur ve tam reloc_off'ta biter:
  [ JSON (n bayt, UTF-8) ][ 0x00 dolgu: 4'ün katına ][ n: u16 LE ][ biçim: u8 = 1 ][ 0 ][ "BMF1" ]
Başlığın 7. baytının (rsv) 0. biti = 1: manifest var.

İki yol var:
- Katı yol (yazarın manifest.json dosyası; build.py ve sign.py): load() + validate() + canonical() / block().
  BOM kabul, NFC yapılır, uid onaltılı yazı ("0x47415241") olabilir (tek biçimde tam sayı yazılır), yinelenen anahtar
  hata, dil nesnelerinde ve alt nesnelerde bilinmeyen anahtar hata, bilinmeyen üst alanlar aynen gömülür, ilk hata
  ManifestError olarak döner.
- Okuyucu yolu (uygulama, Dart Görev 7.4 bunu birebir yapar; 7.3 vektörleri bunun sonucunu taşır): read(img) ve read_json().
  * UTF-8 katı: geçersiz bayt, UTF-8 ile yazılmış vekil (ED A0 80) ve aşırı uzun kodlama (C0 80) JSON hatasıdır.
  * BOM atılmaz: baştaki EF BB BF JSON hatasıdır.
  * NFC yapılmaz: kümeler NFC'ye kapalı olduğundan NFC isteyen girdi ("o" + U+0308) katı yoldaki kümelerin
    reddettiği gibi reddedilir.
  * Yinelenen anahtarda son değer geçer (Dart jsonDecode gibi). NaN / Infinity JSON hatası. "-0" tam sayı sayılmaz
    (Dart'ta -0.0 olur); tam sayı isteyen alanda hatadır.
  * JSON en çok 2048 bayt; nesne değilse JSON hatası.
  * Ayrılmış ad her şeyden önce ham author değerine bakar (NFC yok); manifestin geri kalanı bozuk olsa da sonuç "reserved".
    Kural (iki yolda aynı, reserved_author): iskelet "blegl"e eşitse ya da "blegl" içeriyor ve eşleşme ham dizgide
    sözcük başında başlıyorsa (dizgi başı, ASCII harf olmayan karakterden sonra, küçükten büyük harfe geçiş).
  * uid yalnız JSON tam sayısı (onaltılı yazı geçersiz). read(img) ayrıca uid, label, slot, flags değerlerini
    görüntünün başlığıyla karşılaştırır (uid 44, ad 36..37, yuva 4, bayrak 6); tutmazsa geçersiz (code identity, field header).
  * Bilinmeyen üst alanlar yok sayılır ve sonuca girmez. Dil nesnelerinde bilinmeyen dil kodu yok sayılır ("en" yine
    zorunlu). Tuş satırlarında ve ayar alanlarında bilinmeyen alt alan yok sayılır. "key" değeri A, L, A_LONG, L_LONG
    dışında bir dizgiyse o satır düşer (ileri uyum; hepsi düşerse keys boş liste); dizgi değilse ya da yoksa geçersiz.
    Satır sayısı (en çok 6) düşürmeden önce sayılır. Ayar türü yine bool, int, choice olmalı.
  * Ad: her dilde baştaki "*" ve boşluklar atılır, sonra mod adı kuralı denetlenir. Atınca boş kalan dil düşer;
    "en" düşerse ad yok sayılır (sonuçta "name" yok, uygulama başlıktaki 2 harfe döner). Kalan metin kurala uymazsa geçersiz.
  * Ayar bölümü bozuksa (bilinmeyen ya da "text" türü, sınır dışı değer, 8'den çok alan, liste değil...) yalnız
    "settings" düşer, settings_dropped = True olur; manifestin geri kalanı geçerli kalır.
  * Diğer alanlarda (manifest, uid, label, slot, flags, name, author, github, version, about, keys, min_kernel) kural
    katı yolla aynı; biri tutmazsa bütün manifest geçersiz (uygulama yok sayar, kurulum serbest).
  * Sonuç hep aynı biçimde: {"status": "valid" | "reserved" | "invalid", "code", "field", "settings_dropped", "manifest"}.
    "manifest" yalnız valid'de dolu: bilinen alanlar, dil nesneleri en/tr/de sırasıyla. "code" ve "field" bilgi içindir;
    Dart'ın eşlemesi gerekenler status, settings_dropped ve manifest. read(img) blok yoksa (locate None) ya da
    yerleşim kuralı tutmuyorsa (layout_problems boş değil; araçla aynı tek kural) None döner: ikisi aynı sayılır.

Ayar değerleri (Faz 8, dev21): encode_settings / decode_settings / setting_fields / setting_value; kural "ayar değerleri"
bölümünde. C eşi watch/modules/sdk/settings.h, Dart eşi lib/kernel/mod_settings.dart; ortak vektörler
app_vectors.py --settings-json (app/test/data/module_settings_vectors.json).

Kullanım: modmanifest.py manifest.json   (katı yol: denetler, tek biçimli JSON'u ve boyunu yazar)"""
import json
import re
import struct
import sys
import unicodedata

MAX_JSON = 2048
FORMAT = 1
END = b"BMF1"
MOD_MAGIC = 0x314D4F52                       # "ROM1"
HEADER2_LEN = 48
RSV_MANIFEST = 0x01                          # başlığın 7. baytı, 0. bit
SETTINGS_STORE_MAX = 60                      # depo anahtarı sınırı (Faz 8)

LANGS = ("en", "tr", "de")                   # "en" zorunlu
KEYS = ("A", "L", "A_LONG", "L_LONG")

_ALNUM = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789"
_TR = "çğıöşüÇĞİÖŞÜ"
_DE = "äÄöÖüÜß"
_LETTERS = frozenset(_ALNUM + _TR + _DE)     # mod adında en az biri olmalı
NAME_CHARS = frozenset(_ALNUM + " " + _TR + _DE + "-.'")
TEXT_CHARS = NAME_CHARS | frozenset(',;:!?()/%+"°')

_AUTHOR = re.compile(r"[A-Za-z0-9._-]+(?: [A-Za-z0-9._-]+)*")
_GITHUB = re.compile(r"[A-Za-z0-9]+(?:-[A-Za-z0-9]+)*")
_VERSION = re.compile(r"[0-9A-Za-z.+-]{1,12}")
_KERNEL = re.compile(r"[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}(?:-dev[0-9]{1,4})?")
_HEXUID = re.compile(r"0[xX][0-9A-Fa-f]{1,8}")

# iskelet: küçük harf (yalnız ASCII), [a-z0-9|] dışı her şey atılır (ayırıcılar, görünmezler, ASCII dışı), benzer
# görünenler tek harfe iner
_SKEEP = frozenset("abcdefghijklmnopqrstuvwxyz0123456789|")
_SKEL = str.maketrans({"1": "l", "i": "l", "|": "l", "0": "o", "3": "e", "5": "s", "8": "b", "6": "b",
                       "9": "g", "q": "g"})

KNOWN = frozenset(("manifest", "uid", "label", "slot", "flags", "name", "author", "github", "version", "about", "keys",
                   "min_kernel", "settings"))


class ManifestError(ValueError):
    """field: alanın yolu (ör. "name.tr", "settings[1].default"); code: hata sınıfı (json, version, identity, name,
    author, reserved, github, version_text, about, keys, min_kernel, settings, size)."""

    def __init__(self, field: str, code: str, msg: str):
        super().__init__(f"{field}: {msg}" if field else msg)
        self.field, self.code = field, code


# --- karakter kuralları (Dart ile aynı; NFC çağıran yapar) ---

def name_ok(s) -> bool:
    """Mod adı: 1..16 kod noktası, mod adı kümesi, en az bir harf ya da rakam, başta ve sonda boşluk yok, iç çift
    boşluk yok ("*" kümede yok)."""
    return (isinstance(s, str) and 1 <= len(s) <= 16 and all(c in NAME_CHARS for c in s)
            and s[0] != " " and s[-1] != " " and "  " not in s and any(c in _LETTERS for c in s))


def text_ok(s, limit: int) -> bool:
    """Metin kümesi: 1..limit kod noktası, başta ve sonda boşluk yok."""
    return (isinstance(s, str) and 1 <= len(s) <= limit and all(c in TEXT_CHARS for c in s)
            and s[0] != " " and s[-1] != " ")


def author_ok(s) -> bool:
    """Yazar adı: ASCII harf, rakam, . _ - ve tek boşluk (başta, sonda, yan yana yok); 1..18."""
    return isinstance(s, str) and 1 <= len(s) <= 18 and _AUTHOR.fullmatch(s) is not None


def github_ok(s) -> bool:
    """GitHub adı: 1..39, harf ve rakam, tek tire; başta ve sonda tire yok."""
    return isinstance(s, str) and 1 <= len(s) <= 39 and _GITHUB.fullmatch(s) is not None


def _skeleton_pos(s: str) -> tuple[str, list[int]]:
    """İskelet ve her iskelet karakterinin ham dizgideki yeri (rn -> m ve vv -> w ilk harfin yerini alır)."""
    chars = []
    for i, c in enumerate(s):
        if "A" <= c <= "Z":
            c = chr(ord(c) + 32)
        if c in _SKEEP:
            chars.append((c.translate(_SKEL), i))
    for pair, one in (("rn", "m"), ("vv", "w")):         # str.replace gibi: soldan sağa, örtüşmeden
        out, k = [], 0
        while k < len(chars):
            if k + 1 < len(chars) and chars[k][0] + chars[k + 1][0] == pair:
                out.append((one, chars[k][1]))
                k += 2
            else:
                out.append(chars[k])
                k += 1
        chars = out
    return "".join(c for c, _ in chars), [i for _, i in chars]


def skeleton(s: str) -> str:
    """Küçük harf yalnız A..Z için (+32; Dart'ta toLowerCase değil), [a-z0-9|] dışı atılır, tablo, rn -> m, vv -> w."""
    return _skeleton_pos(s)[0]


RESERVED_SKELETON = skeleton("ble91")        # "blegl"


def _ascii_letter(c: str) -> bool:
    return "A" <= c <= "Z" or "a" <= c <= "z"


def _word_start(s: str, i: int) -> bool:
    """Ham dizgide sözcük başı: dizgi başı, ASCII harf olmayan her karakterden sonra (boşluk, rakam, noktalama,
    görünmez, ASCII dışı) ya da küçük harften büyük harfe geçişte ("TheBLE91")."""
    if i == 0 or not _ascii_letter(s[i - 1]):
        return True
    return "a" <= s[i - 1] <= "z" and "A" <= s[i] <= "Z"


def reserved_author(s) -> bool:
    """İskeleti "ble91"in iskeletine (blegl) eşit ya da onu içeriyor ve eşleşme ham dizgide bir sözcük başında
    başlıyor. Sözcük başından sonra ayırıcılar ve görünmezler yine atılır ("ble 91", "B" + U+200B + "LE91" ayrılmış);
    "Noble Girl", "Cable91" ayrılmamış. Dizgi değilse False."""
    if not isinstance(s, str):
        return False
    sk, pos = _skeleton_pos(s)
    if sk == RESERVED_SKELETON:
        return True
    k = sk.find(RESERVED_SKELETON)
    while k >= 0:
        if _word_start(s, pos[k]):
            return True
        k = sk.find(RESERVED_SKELETON, k + 1)
    return False


# --- okuma ---

def _bad_constant(c):
    raise ValueError(f"{c} JSON'da olamaz")


def _reader_int(t: str):
    return -0.0 if t == "-0" else int(t)     # Dart: -0 double olur


def loads(data: bytes, dup_error: bool = True) -> dict:
    """Katı yol: UTF-8 (baştaki BOM atılır) JSON nesnesi. dup_error: yinelenen anahtar hata. Okuyucu için read_json()."""
    def pairs(items):
        d = {}
        for k, v in items:
            if dup_error and k in d:
                raise ManifestError(k, "json", "anahtar iki kez yazılmış")
            d[k] = v
        return d
    try:
        m = json.loads(data.decode("utf-8-sig"), object_pairs_hook=pairs, parse_constant=_bad_constant)
    except ManifestError:
        raise
    except (UnicodeDecodeError, ValueError, RecursionError) as e:
        raise ManifestError("", "json", f"JSON okunamadı: {e}") from None
    if not isinstance(m, dict):
        raise ManifestError("", "json", "manifest bir JSON nesnesi olmalı")
    return m


def load(path) -> dict:
    """manifest.json dosyası; yinelenen anahtar hata. Denetim validate() ile."""
    try:
        with open(path, "rb") as f:
            data = f.read()
    except OSError as e:
        raise ManifestError("", "json", f"dosya okunamadı: {e}") from None
    return loads(data)


# --- denetim (strict: katı yol; değilse okuyucu yolu) ---

def _nfc(s):
    return unicodedata.normalize("NFC", s) if isinstance(s, str) else s


def _int(v) -> bool:
    return isinstance(v, int) and not isinstance(v, bool)


def _lang(v, field: str, code: str, ok, what: str, strict: bool) -> dict:
    if not isinstance(v, dict):
        raise ManifestError(field, code, 'dil nesnesi olmalı: {"en": ..., "tr": ..., "de": ...}')
    if strict:
        for k in v:
            if k not in LANGS:
                raise ManifestError(f"{field}.{k}", code, "bilinmeyen dil (yalnız en, tr, de)")
    if "en" not in v:
        raise ManifestError(field, code, '"en" zorunlu')
    out = {}
    for k in LANGS:
        if k in v:
            s = _nfc(v[k]) if strict else v[k]
            if not ok(s):
                raise ManifestError(f"{field}.{k}", code, what)
            out[k] = s
    return out


def _text(limit: int):
    return lambda s: text_ok(s, limit)


def _only(d: dict, allowed, field: str, code: str, strict: bool):
    if strict:
        for k in d:
            if k not in allowed:
                raise ManifestError(f"{field}.{k}", code, "bilinmeyen alan")


_NAME_RULE = "1..16 karakter: harf, rakam, boşluk, Türkçe ve Almanca harfler, - . '; en az bir harf ya da rakam; " \
             "başta * ve boşluk, iç çift boşluk yok"


def _reader_name(v):
    """Okuyucu: baştaki "*" ve boşluklar atılır; boş kalan dil düşer; "en" düşerse None (ad yok, etikete dönülür)."""
    if not isinstance(v, dict):
        raise ManifestError("name", "name", "dil nesnesi olmalı")
    if "en" not in v:
        raise ManifestError("name", "name", '"en" zorunlu')
    out = {}
    for k in LANGS:
        if k in v:
            s = v[k]
            if not isinstance(s, str):
                raise ManifestError(f"name.{k}", "name", _NAME_RULE)
            s = s.lstrip("* ")
            if not s:
                continue
            if not name_ok(s):
                raise ManifestError(f"name.{k}", "name", _NAME_RULE)
            out[k] = s
    return out if "en" in out else None


def identity(m: dict, strict: bool = True) -> dict:
    """Kimlik alanlarının (uid, label, slot, flags) tek kuralı: manifest denetimi ve manifestsiz build.py yolu bunu çağırır."""
    for k in ("uid", "label", "slot", "flags"):
        if k not in m:
            raise ManifestError(k, "identity", "zorunlu")
    uid = m["uid"]
    if strict and isinstance(uid, str) and _HEXUID.fullmatch(uid):
        uid = int(uid, 16)                   # yalnız kaynak dosyada; tek biçimde tam sayı yazılır
    if not _int(uid) or not 0 < uid < 1 << 32 or uid & 0xFFFF0000 == 0x42390000:
        raise ManifestError("uid", "identity", "0 olamaz, 32 bite sığmalı, 0x4239xxxx bizim modüllere ayrılmış")
    lab = m["label"]
    if not isinstance(lab, str) or len(lab) != 2 or not all(" " <= c <= "~" for c in lab):
        raise ManifestError("label", "identity", "saatte görünen tam iki ASCII karakter olmalı")
    slot, flags = m["slot"], m["flags"]
    if not _int(slot) or not 5 <= slot <= 15:
        raise ManifestError("slot", "identity", "5..15 olmalı (0..4 bizim modüllerin tercih yuvaları)")
    if not _int(flags) or not 0 <= flags <= 255:
        raise ManifestError("flags", "identity", "0..255 olmalı")
    return {"uid": uid, "label": lab, "slot": slot, "flags": flags}


def _keys(v, strict: bool) -> list:
    if not isinstance(v, list) or len(v) > 6:
        raise ManifestError("keys", "keys", "en çok 6 satırlık liste olmalı")
    out = []
    for i, row in enumerate(v):
        f = f"keys[{i}]"
        if not isinstance(row, dict):
            raise ManifestError(f, "keys", "nesne olmalı")
        _only(row, ("key", "text"), f, "keys", strict)
        if not strict and isinstance(row.get("key"), str) and row["key"] not in KEYS:
            continue                         # okuyucu: bilinmeyen tuş adı satırı düşer (ileri uyum)
        if row.get("key") not in KEYS:
            raise ManifestError(f"{f}.key", "keys", "A, L, A_LONG ya da L_LONG olmalı")
        out.append({"key": row["key"], "text": _lang(row.get("text"), f"{f}.text", "keys", _text(24),
                                                      "1..24 karakter, metin kümesi", strict)})
    return out


def _setting(s, i: int, seen: set, strict: bool) -> dict:
    f, c = f"settings[{i}]", "settings"
    if not isinstance(s, dict):
        raise ManifestError(f, c, "nesne olmalı")
    t = s.get("type")
    if t == "text":
        raise ManifestError(f"{f}.type", c, "yazı alanı yok (gizli veri riski)")
    if t not in ("bool", "int", "choice"):
        raise ManifestError(f"{f}.type", c, "bool, int ya da choice olmalı")
    extra = {"bool": (), "int": ("min", "max", "step", "unit"), "choice": ("options",)}[t]
    _only(s, ("id", "type", "label", "default", *extra), f, c, strict)
    sid = s.get("id")
    if not _int(sid) or not 1 <= sid <= 15:
        raise ManifestError(f"{f}.id", c, "1..15 olmalı")
    if sid in seen:
        raise ManifestError(f"{f}.id", c, "iki alanda aynı id")
    seen.add(sid)
    out = {"id": sid, "type": t, "label": _lang(s.get("label"), f"{f}.label", c, _text(24),
                                                "1..24 karakter, metin kümesi", strict)}
    if "default" not in s:
        raise ManifestError(f"{f}.default", c, "zorunlu")
    d = s["default"]
    if t == "bool":
        if not isinstance(d, bool):
            raise ManifestError(f"{f}.default", c, "true ya da false olmalı")
    elif t == "int":
        for k in ("min", "max", "step"):
            if not _int(s.get(k)) or not -32768 <= s[k] <= 32767:
                raise ManifestError(f"{f}.{k}", c, "-32768..32767 arası tam sayı olmalı")
        if s["min"] >= s["max"]:
            raise ManifestError(f"{f}.max", c, "min'den büyük olmalı")
        if s["step"] <= 0:
            raise ManifestError(f"{f}.step", c, "0'dan büyük olmalı")
        if not _int(d) or not s["min"] <= d <= s["max"]:          # adım ızgarası denetlenmez (bilerek)
            raise ManifestError(f"{f}.default", c, "min..max arası tam sayı olmalı")
        out.update(min=s["min"], max=s["max"], step=s["step"])
        if "unit" in s:
            out["unit"] = _lang(s["unit"], f"{f}.unit", c, _text(6), "1..6 karakter, metin kümesi", strict)
    else:
        opts = s.get("options")
        if not isinstance(opts, list) or not 2 <= len(opts) <= 6:
            raise ManifestError(f"{f}.options", c, "2..6 seçenek olmalı")
        out["options"] = [_lang(o, f"{f}.options[{k}]", c, _text(12), "1..12 karakter, metin kümesi", strict)
                          for k, o in enumerate(opts)]
        if not _int(d) or not 0 <= d < len(opts):
            raise ManifestError(f"{f}.default", c, "seçeneğin sırası (0'dan) olmalı")
    out["default"] = d
    return out


def settings_worst(settings: list) -> int:
    """Kodlanmış değerlerin boyu: [1 (biçim)] + her alan için [id << 4 | tür] + değer (int 2, diğerleri 1 bayt)."""
    return 1 + sum(1 + (2 if isinstance(s, dict) and s.get("type") == "int" else 1) for s in settings)


def _settings(v, strict: bool) -> list:
    if not isinstance(v, list) or len(v) > 8:
        raise ManifestError("settings", "settings", "en çok 8 alanlık liste olmalı")
    seen: set = set()
    out = [_setting(s, i, seen, strict) for i, s in enumerate(v)]
    if settings_worst(out) > SETTINGS_STORE_MAX:
        raise ManifestError("settings", "settings", f"kodlanmış boy {SETTINGS_STORE_MAX} baytı geçiyor")
    return out


# --- ayar değerleri (Faz 8, dev21): uygulama yazar ('Y' 'S'), modül 6. anahtardan okur (sdk/settings.h) ---
# Kodlama: [SETTINGS_FORMAT] + her alan için [id << 4 | tür kodu] + değer. bool 1 bayt (0/1), int 2 bayt işaretli LE,
# choice 1 bayt (seçeneğin sırası). Tür kodu 0 ve 4..15 tanımsız. Üç dil (Python, C settings.h, Dart mod_settings.dart)
# aynı kuralı uygular; ortak vektörler app_vectors.py --settings-json / --settings-c.
# Çözme kuralı:
#   * Değer yok (None ya da 0 bayt: anahtar silinmiş) ya da yalnız biçim baytı: bütün alanlar varsayılan.
#   * BOZUK (bütün değerler varsayılan): boy > 60, biçim baytı 1 değil, tanımsız tür kodu, id 0, değeri yarım kalan alan
#     (sonda fazla bayt dahil), aynı id iki kez. Yapı bütünüyle sağlam değilse hiçbir alana güvenilmez.
#   * Şemada olmayan id'li (yapısı sağlam) alan yok sayılır: C şemayı bilmez, modül yalnız kendi id'lerini sorar; eski ya da
#     yeni sürümün alanı böylece öbürünü bozmaz.
#   * Şemadaki alan yoksa ya da türü şemadakinden başkaysa o alan varsayılan.
#   * bool: sıfır olmayan bayt açık. int: min..max'a çekilir (adım ızgarasına oturtulmaz). choice: sıra >= seçenek sayısı
#     ise son seçenek.
# Kodlama kuralı: şemanın sırasıyla bütün alanlar yazılır; verilmeyen alan varsayılan; yanlış türdeki değer (bool alana
# sayı, int alana bool ya da kesirli sayı...) varsayılan; int ve choice sınıra çekilir; şemada olmayan id yok sayılır.
SETTINGS_FORMAT = 1
SETTING_TYPES = {"bool": 1, "int": 2, "choice": 3}
_SETTING_LEN = {1: 1, 2: 2, 3: 1}


def setting_fields(data) -> dict | None:
    """Şemasız yapı çözümü: {id: (tür kodu, değer)}; bool 0/1'e indirgenir, int işaretli. Değer yoksa {}, bozuksa None."""
    if not data:
        return {}
    b = bytes(data)
    if len(b) > SETTINGS_STORE_MAX or b[0] != SETTINGS_FORMAT:
        return None
    out: dict = {}
    i = 1
    while i < len(b):
        sid, t = b[i] >> 4, b[i] & 15
        n = _SETTING_LEN.get(t)
        if not sid or n is None or i + 1 + n > len(b) or sid in out:
            return None
        if t == 2:
            v = struct.unpack_from("<h", b, i + 1)[0]
        else:
            v = b[i + 1] if t == 3 else int(b[i + 1] != 0)
        out[sid] = (t, v)
        i += 1 + n
    return out


def setting_value(data, sid: int, default: int) -> int:
    """C'deki mod_setting(k, id, def)'in eşi: şemasız; id'nin değeri (bool 0/1, int işaretli, choice sıra) ya da default
    (değer yok, bozuk, id yok ya da 1..15 dışında)."""
    f = setting_fields(data)
    if not f or not isinstance(sid, int) or sid not in f:
        return default
    return f[sid][1]


def _clamp(v: int, lo: int, hi: int) -> int:
    return lo if v < lo else hi if v > hi else v


def _value_ok(s: dict, v) -> bool:
    return isinstance(v, bool) if s["type"] == "bool" else type(v) is int


def decode_settings(schema: list, data) -> dict:
    """Şema + 6. anahtardaki baytlar -> {id: değer} (bool True/False, int ve choice tam sayı). Kurallar yukarıda.
    Şema okuyucu yolunun kurallarıyla denetlenir; geçersizse ManifestError (uygulama ayar bölümünü hiç çizmez)."""
    sch = _settings(schema, False)
    f = setting_fields(data) or {}
    out = {}
    for s in sch:
        got = f.get(s["id"])
        if got is None or got[0] != SETTING_TYPES[s["type"]]:
            out[s["id"]] = s["default"]
        elif s["type"] == "bool":
            out[s["id"]] = bool(got[1])
        elif s["type"] == "int":
            out[s["id"]] = _clamp(got[1], s["min"], s["max"])
        else:
            out[s["id"]] = min(got[1], len(s["options"]) - 1)
    return out


def encode_settings(schema: list, values: dict) -> bytes:
    """Şema + {id: değer} -> 'Y' 'S' yükü (6. anahtara yazılacak baytlar). Kurallar yukarıda; boyu settings_worst(şema)."""
    sch = _settings(schema, False)
    out = bytearray([SETTINGS_FORMAT])
    for s in sch:
        v = values.get(s["id"], s["default"])
        if not _value_ok(s, v):
            v = s["default"]
        t = SETTING_TYPES[s["type"]]
        out.append(s["id"] << 4 | t)
        if t == 1:
            out.append(1 if v else 0)
        elif t == 2:
            out += struct.pack("<h", _clamp(v, s["min"], s["max"]))
        else:
            out.append(_clamp(v, 0, len(s["options"]) - 1))
    return bytes(out)


def _check(m: dict, strict: bool) -> tuple[dict, bool]:
    """Ayrılmış ad dışındaki bütün kurallar. (sonuç, ayarlar düştü mü)."""
    v = m.get("manifest")
    if not _int(v) or v != 1:
        raise ManifestError("manifest", "version", "1 olmalı")
    out = {k: x for k, x in m.items() if k not in KNOWN} if strict else {}
    out["manifest"] = 1
    out.update(identity(m, strict))
    if strict:
        out["name"] = _lang(m.get("name"), "name", "name", name_ok, _NAME_RULE, True)
    else:
        name = _reader_name(m.get("name"))
        if name is not None:
            out["name"] = name
    a = _nfc(m.get("author")) if strict else m.get("author")
    if not author_ok(a):
        raise ManifestError("author", "author", "1..18 karakter: ASCII harf, rakam, . _ - ve tek boşluk")
    out["author"] = a
    if "github" in m:
        if not github_ok(m["github"]):
            raise ManifestError("github", "github", "1..39 karakter: harf, rakam, tek tire; başta ve sonda tire yok")
        out["github"] = m["github"]
    if "version" in m:
        if not isinstance(m["version"], str) or not _VERSION.fullmatch(m["version"]):
            raise ManifestError("version", "version_text", "1..12 karakter: harf, rakam, . + -")
        out["version"] = m["version"]
    if "about" in m:
        out["about"] = _lang(m["about"], "about", "about", _text(200), "1..200 karakter, metin kümesi", strict)
    if "keys" in m:
        out["keys"] = _keys(m["keys"], strict)
    if "min_kernel" in m:
        if not isinstance(m["min_kernel"], str) or not _KERNEL.fullmatch(m["min_kernel"]):
            raise ManifestError("min_kernel", "min_kernel", "sürüm yazısı olmalı (ör. 0.2.0-dev20)")
        out["min_kernel"] = m["min_kernel"]
    dropped = False
    if "settings" in m:
        if strict:
            out["settings"] = _settings(m["settings"], True)
        else:
            try:
                out["settings"] = _settings(m["settings"], False)
            except ManifestError:
                dropped = True               # okuyucu: yalnız ayar bölümü düşer
    return out, dropped


def validate(m: dict) -> dict:
    """Katı yol (build.py, sign.py): NFC ve bütün kurallar; geçerse tek biçimli sözlük. Bilinmeyen üst alanlar
    denetlenmeden aynen kalır (ileri uyum). Ayrılmış ad denetimi her şeyden önce, ham author değerine uygulanır."""
    if not isinstance(m, dict):
        raise ManifestError("", "json", "manifest bir JSON nesnesi olmalı")
    try:
        return _validate(m)
    except RecursionError:
        raise ManifestError("", "json", "JSON çok derin iç içe") from None


def _validate(m: dict) -> dict:
    a = m.get("author")
    if reserved_author(a) or reserved_author(_nfc(a)):
        raise ManifestError("author", "reserved", "BLE91 adı ayrılmış; başka bir yazar adı seç")
    out, _ = _check(m, True)
    n = len(canonical(out))
    if n > MAX_JSON:
        raise ManifestError("", "size", f"JSON {n} bayt; en çok {MAX_JSON}")
    return out


# --- okuyucu yolu (uygulama) ---

def _result(status: str, code=None, field=None, manifest=None, dropped=False) -> dict:
    return {"status": status, "code": code, "field": field, "settings_dropped": dropped, "manifest": manifest}


def read_json(data: bytes) -> dict:
    """Okuyucu yolu: bloktaki JSON baytlarından uygulamanın vereceği karar (kurallar modül açıklamasında)."""
    data = bytes(data)
    if not 1 <= len(data) <= MAX_JSON:
        return _result("invalid", "size", "")
    try:
        text = data.decode("utf-8")          # katı: vekil ve aşırı uzun kodlama hata
    except UnicodeDecodeError:
        return _result("invalid", "json", "")
    if text.startswith("\ufeff"):
        return _result("invalid", "json", "")
    try:
        m = json.loads(text, parse_constant=_bad_constant, parse_int=_reader_int)   # yinelenen anahtar: son değer
    except (ValueError, RecursionError):
        return _result("invalid", "json", "")
    if not isinstance(m, dict):
        return _result("invalid", "json", "")
    if reserved_author(m.get("author")):
        return _result("reserved", "reserved", "author")
    try:
        out, dropped = _check(m, False)
    except ManifestError as e:
        return _result("invalid", e.code, e.field)
    return _result("valid", manifest=out, dropped=dropped)


def read(img: bytes) -> dict | None:
    """Okuyucu yolu: görüntüden (imza denetiminden sonra) karar. Blok yoksa ya da yerleşim kuralı tutmuyorsa
    (layout_problems boş değil: blok .data'nın hemen ardında değil ya da bir düzeltme girdisi bloğa düşüyor) None:
    manifest yok sayılır, kurulum serbest, ad etikete döner. Varsa read_json sonucu, geçerliyse kimlik alanları
    başlıkla da karşılaştırılır."""
    loc = locate(img)
    if loc is None or layout_problems(img):        # yerleşim kuralı tek yerde: araçla aynı layout_problems
        return None
    start, n = loc
    r = read_json(bytes(img[start:start + n]))
    if r["status"] == "valid":
        m = r["manifest"]
        hdr = (struct.unpack_from("<I", img, 44)[0], bytes(img[36:38]), img[4], img[6])
        if (m["uid"], m["label"].encode("ascii"), m["slot"], m["flags"]) != hdr:
            return _result("invalid", "identity", "header")
    return r


# --- tek biçim ve blok ---

def _nfc_all(x):
    if isinstance(x, str):
        return _nfc(x)
    if isinstance(x, dict):
        out = {}
        for k, v in x.items():
            nk = _nfc(k)
            if nk in out:
                raise ManifestError(nk, "json", "iki anahtar NFC'den sonra aynı")
            out[nk] = _nfc_all(v)
        return out
    if isinstance(x, list):
        return [_nfc_all(v) for v in x]
    return x


def canonical(m: dict) -> bytes:
    """NFC, anahtarlar sıralı, boşluksuz UTF-8. Kuralları denetlemez (bozuk vektör üretmek için de kullanılır);
    NFC'den sonra aynı olan iki anahtar ManifestError("json")."""
    try:
        return json.dumps(_nfc_all(m), ensure_ascii=False, sort_keys=True, separators=(",", ":"),
                          allow_nan=False).encode("utf-8")
    except RecursionError:
        raise ManifestError("", "json", "JSON çok derin iç içe") from None
    except (TypeError, ValueError) as e:                     # UnicodeEncodeError da ValueError
        if isinstance(e, ManifestError):
            raise
        raise ManifestError("", "json", f"JSON yazılamadı: {e}") from None


def pack(js: bytes) -> bytes:
    """Ham JSON baytlarından blok: JSON + 0 dolgu (4'ün katı) + n (u16 LE) + biçim + 0 + "BMF1". Denetlemez."""
    n = len(js)
    if not 1 <= n <= MAX_JSON:
        raise ManifestError("", "size", f"JSON {n} bayt; 1..{MAX_JSON} olmalı")
    return bytes(js) + b"\0" * (-n % 4) + struct.pack("<HBB", n, FORMAT, 0) + END


def block(m: dict) -> bytes:
    """Denetlenmiş manifestin bloğu."""
    return pack(canonical(validate(m)))


def locate(img: bytes) -> tuple[int, int] | None:
    """(blok başı, n). Hepsi tutmazsa None: ROM1 sihirli sayısı, API 2, rsv biti, reloc_off görüntü içinde,
    reloc_off - 4'te "BMF1", biçim 1, ayrılmış bayt 0, n 1..2048, dolgu sıfır, blok başı >= max(48, data_lma + data_size)."""
    if len(img) < HEADER2_LEN:
        return None
    magic, _id, api, _flags, rsv = struct.unpack_from("<I4B", img, 0)
    if magic != MOD_MAGIC or api != 2 or not rsv & RSV_MANIFEST:
        return None
    data_lma, _vma, data_size = struct.unpack_from("<III", img, 16)
    ro = struct.unpack_from("<I", img, 40)[0]
    if ro > len(img) or ro < HEADER2_LEN + 8:
        return None
    n, fmt, zero = struct.unpack_from("<HBB", img, ro - 8)
    if img[ro - 4:ro] != END or fmt != FORMAT or zero != 0 or not 1 <= n <= MAX_JSON:
        return None
    start = ro - 8 - ((n + 3) & ~3)
    if start < max(HEADER2_LEN, data_lma + data_size):
        return None
    if any(img[start + n:ro - 8]):
        return None
    return start, n


def layout_problems(img: bytes) -> list[str]:
    """rsv biti kurulu API 2 görüntüde blok yerleşiminin tek kuralı (build.py, sign.py ve okuyucu read çağırır):
    blok bulunmalı (locate), .data ilk değerlerinin (4'e yuvarlı) hemen ardında başlamalı, hiçbir düzeltme girdisi
    bloğa düşmemeli. Boş liste: tamam."""
    loc = locate(img)
    if loc is None:
        return ["manifest biti kurulu ama manifest bloğu bulunamadı (BMF1, biçim, boy ya da dolgu tutmuyor)"]
    start = loc[0]
    data_lma, _vma, data_size = struct.unpack_from("<III", img, 16)
    want = (data_lma + data_size + 3) & ~3
    bad = []
    if start != want:
        bad.append(f"manifest bloğu .data'nın hemen ardında değil (başı {start}, beklenen {want})")
    ro = struct.unpack_from("<I", img, 40)[0]
    n = (len(img) - ro) // 2
    while n and img[ro + 2 * n - 2:ro + 2 * n] == b"\xFF\xFF":
        n -= 1
    for k, e in enumerate(struct.unpack_from(f"<{n}H", img, ro)):
        w = (e & 0x3FFF) * 4
        if w + 4 > start and w < ro:
            bad.append(f"düzeltme girdisi {k} manifest bloğuna düşüyor (ofset {w})")
    return bad


# --- terminal ---

def printable(s) -> str:
    """Yazarın dosyasından gelen metni terminale güvenli yazar (build.py, sign.py ve bu araç): denetim (C0, C1), biçim
    (yön, görünmez), ayırıcı (boşluk dışı), birleşen işaret, vekil ve atanmamış karakterler \\uXXXX olur. Kural değil,
    yalnız gösterim; kümeler zaten beyaz liste."""
    out = []
    for c in str(s):
        cat = unicodedata.category(c)
        if c != " " and cat[0] in "CZM":
            o = ord(c)
            out.append(f"\\u{o:04x}" if o <= 0xFFFF else f"\\U{o:08x}")
        else:
            out.append(c)
    return "".join(out)


def main(argv) -> int:
    if len(argv) != 2:
        print("kullanım: modmanifest.py manifest.json", file=sys.stderr)
        return 2
    try:
        js = canonical(validate(load(argv[1])))
    except ManifestError as e:
        print(f"manifest geçersiz ({e.code}): {printable(e)}", file=sys.stderr)
        return 1
    except RecursionError:
        print("manifest geçersiz (json): JSON çok derin iç içe", file=sys.stderr)
        return 1
    print(printable(js.decode("utf-8")))           # bilinmeyen üst alanlar denetlenmeden gömülür
    print(f"geçerli: {len(js)} / {MAX_JSON} bayt, blok {len(pack(js))} bayt")
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
