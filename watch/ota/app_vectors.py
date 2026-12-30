#!/usr/bin/env python3
"""Açık modül dosyası (.romod: 144 baytlık açık bilet + görüntü) için ortak, belirlenimli vektörler. Aynı dosyayı çekirdek
(firmware-test, C), sign.py ve uygulamanın Dart ayrıştırıcısı okur; üçü de her durumda aynı sonucu vermeli.

Yazar anahtarları sabit tohumludur (sha256 "app-vec-A" ve "app-vec-B"): yalnız deneme anahtarıdır, tohumları herkese açıktır,
hiçbir yerde güvenilen yazar sayılmaz. Çekirdeğin gerçek imza anahtarı hiç kullanılmaz; "our_key" yalnız açık anahtardır.
Aynı girdiyle her çalıştırmada bayt bayt aynı çıktı verir (Ed25519 imzası belirlenimlidir).

Kullanım: app_vectors.py --json YOL            (app/test/data/module_open_vectors.json)
          app_vectors.py --c YOL               (firmware/build/open_app_vectors.h, git dışı)
          app_vectors.py --manifest-json YOL   (app/test/data/module_manifest_vectors.json, Faz 7)
          app_vectors.py --settings-json YOL   (app/test/data/module_settings_vectors.json, Faz 8)
          app_vectors.py --settings-c YOL      (modules/build/settings_vectors.h, git dışı; test_modules.c)
Sonuç adları (çekirdeğin ModResult'ı): ok, len, magic, id, api, size, key, sig, hash, header, uid.
Derin başlık denetimi (düzeltme tablosu, giriş adresi) burada yok: Dart onu yapmaz, saat yapar.

Manifest vektörleri (--manifest-json, Görev 7.3): modmanifest.py'nin iki yolundan üretilir. Uygulamanın beklentisi
(names.read/clean, authors.reserved/read, manifests.result/settings_ok/manifest, images.locate/result/manifest) okuyucu
yolundan (read, read_json); aracın kabulü (names/authors/github "ok", manifests "tool") katı yoldan (loads + validate).
images.check build.py ve sign.py'nin yerleşim kararıdır (locate + layout_problems); okuyucu read de aynı
layout_problems'ı uygular (yerleşim yanlışsa blok yok sayılır, result none). Her durumun beklentisi aşağıdaki
tablolarda elle yazılıdır; üretilen değer ayrışırsa üretim durur (vektör sessizce kaymaz)."""
import hashlib
import json
import struct
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import modmanifest as MM  # noqa: E402
import sign as S  # noqa: E402
from open_vectors import pk_edge_vectors  # noqa: E402
from testimg import api2_image  # noqa: E402

SEED_A, SEED_B = hashlib.sha256(b"app-vec-A").digest(), hashlib.sha256(b"app-vec-B").digest()
WHEN = 2000
FP_LEN = 12


def raw_ticket(secret: bytes, rom: bytes, *, id_=None, api=None, flags=0, size=None) -> bytes:
    """Her alanı elle verilebilen imzalı açık bilet (make_open_ticket kuralları atlanır: bozuk bilet üretmek için)."""
    pk = S.public_key(secret)
    body = (S.OPEN_MAGIC + bytes([rom[4] if id_ is None else id_, rom[5] if api is None else api, flags, 0])
            + struct.pack("<II", WHEN, len(rom) if size is None else size) + hashlib.sha256(rom).digest() + pk)
    return body + S.sign(secret, body)


def patched(b: bytes, at: int, value: int | bytes) -> bytes:
    v = bytes([value]) if isinstance(value, int) else value
    return b[:at] + v + b[at + len(v):]


def flip(b: bytes, at: int, mask: int = 1) -> bytes:
    return patched(b, at, b[at] ^ mask)


def build_cases(ours: bytes) -> list[dict]:
    """[{name, file, result, sign_clean}]; sign_clean: sign.check_open_module bu durumu temiz sayar mı (derin başlık yalnız çekirdekte)."""
    img = api2_image()
    ta = raw_ticket(SEED_A, img)
    tb = raw_ticket(SEED_B, img)
    assert ta == S.make_open_ticket(SEED_A, img, WHEN)
    cases = []

    def add(name, ticket, rom, result, sign_clean=None, note=None):
        cases.append(dict(name=name, file=ticket + rom, result=result, note=note,
                          sign_clean=(result in ("ok", "header")) if sign_clean is None else sign_clean))

    add("valid_a", ta, img, "ok")
    add("valid_b", tb, img, "ok")
    add("short_file", ta[:143], b"", "len")
    add("magic_rom1", patched(ta, 3, ord("1")), img, "magic")
    add("id_16", patched(ta, 4, 16), img, "id")
    add("api_1", patched(ta, 5, 1), img, "api")
    add("api_3", patched(ta, 5, 3), img, "api")
    for nm, n in (("size_40", 40), ("size_not_mult_8", 68)):
        add(nm, raw_ticket(SEED_A, img[:n]), img[:n], "size")
    big = img + bytes(0x4008 - len(img))
    add("size_over_16k", raw_ticket(SEED_A, big), big, "size")
    add("key_ours", patched(ta, 48, ours), img, "key")
    ident = bytes([1]) + bytes(31)
    add("key_small_order", patched(ta, 48, ident), img, "key")
    add("key_noncanonical", patched(ta, 48, int.to_bytes(S.p + 1, 32, "little")), img, "key")
    sig = ta[80:]
    s_plus_l = int.to_bytes(int.from_bytes(sig[32:], "little") + S.L, 32, "little")
    add("sig_bit", flip(ta, 80), img, "sig")
    add("sig_time", flip(ta, 8), img, "sig")
    add("sig_flags", flip(ta, 6), img, "sig")
    add("sig_s_plus_L", patched(ta, 112, s_plus_l), img, "sig")
    add("hash_flip", ta, flip(img, 20), "hash")
    add("header_magic", raw_ticket(SEED_A, flip(img, 0)), flip(img, 0), "header")
    other_id = api2_image(mid=4)
    add("header_id_differs", raw_ticket(SEED_A, other_id, id_=3), other_id, "header", sign_clean=False)
    # API 1 görüntüsü, yuva 9 ve bilet kimliği 9: mod_header_check geçer, düşen yer API eşitliği (görüntü API 1, bilet API 2)
    api1 = bytearray(48)
    struct.pack_into("<I4BI", api1, 0, 0x314D4F52, 9, 1, 0, 0, 48)
    struct.pack_into("<IIIIII", api1, 12, 0x08028000 + 9 * 0x4000 + 40 + 1, 0, 0, 0, 0, 0)
    api1 = bytes(api1)
    add("header_api_differs", raw_ticket(SEED_A, api1, api=2), api1, "header", sign_clean=False,
        note="görüntü API 1 ve başlığı yuva 9 için geçerli; yalnız API eşitliği düşer (derin başlık yuva 9 varsayar)")
    # çoklu hata: çekirdek sırasıyla ilk düşen ad
    add("multi_id16_api1", patched(patched(ta, 4, 16), 5, 1), img, "id", note="kimlik API'den önce denetlenir")
    sz40 = raw_ticket(SEED_A, img[:40])
    add("multi_size_key_ours", patched(sz40, 48, ours), img[:40], "size", note="boyut anahtardan önce denetlenir")
    # görüntü uzunluğu biletteki boyuta uymuyor: çekirdekte yüklemede 'Y' 'D' reddeder (ERR YD, ModResult yok); vektörde "size"
    add("image_short", ta, img[:64], "size", sign_clean=False, note="görüntü biletteki boydan kısa: çekirdekte ERR YD/YF, burada size")
    add("image_extra", ta, img + bytes(8), "size", sign_clean=False, note="görüntü biletteki boydan uzun: çekirdekte ERR YD, burada size")
    for nm, uid in (("uid_0", 0), ("uid_ours", 0x42391234)):
        im = api2_image(uid=uid)
        add(nm, raw_ticket(SEED_A, im), im, "uid", sign_clean=False)
    return cases


def build() -> dict:
    ours = S.public_from_header()
    cases = build_cases(ours)
    out = []
    for c in cases:
        f = c["file"]
        ticket, rom = (f[:144], f[144:]) if len(f) >= 144 else (f, b"")
        # sign.py ile çapraz denetim: kendi kurallarıyla temiz mi (derin başlık ve görüntü sihri yalnız çekirdekte)
        bad = S.check_open_module(ticket, rom, ours)
        if bool(bad) == c["sign_clean"]:
            sys.exit(f"{c['name']}: sign.py ile beklenti ayrıştı (beklenen temiz={c['sign_clean']}, sign.py: {bad})")
        e = {"name": c["name"], "file": f.hex(), "result": c["result"], "note": c["note"], "tag": None, "fp": None, "full": None}
        if c["result"] == "ok":
            pk = ticket[48:80]
            e.update(tag=S.author_tag(pk).hex(), fp=S.fingerprint(pk), full=S.fingerprint_full(pk))
        out.append(e)
    return {"fp_len": FP_LEN, "our_key": ours.hex(), "cases": out,
            "pk_edge": [{"pk": k.hex(), "ok": ok} for k, ok in pk_edge_vectors()]}


def to_json() -> str:
    return json.dumps(build(), indent=1, sort_keys=False) + "\n"


def c_bytes(name: str, b: bytes) -> str:
    return f"static const uint8_t {name}[{max(len(b), 1)}] = {{ " + (", ".join(f"0x{x:02x}" for x in b) or "0") + " };\n"


def to_c() -> str:
    d = build()
    s = "/* make firmware-test üretir (ota/app_vectors.py --c): ortak açık modül vektörleri. Elle değiştirme. */\n"
    for i, c in enumerate(d["cases"]):
        s += c_bytes(f"APPV_FILE_{i}", bytes.fromhex(c["file"]))
    s += "typedef struct { const char *name, *result, *tag, *fp; const uint8_t *file; int len; } AppVec;\n"
    s += f"#define APPV_N {len(d['cases'])}\n#define APPV_FP_LEN {d['fp_len']}\nstatic const AppVec APPV[APPV_N] = {{\n"
    for i, c in enumerate(d["cases"]):
        q = lambda x: "0" if x is None else f'"{x}"'  # noqa: E731
        s += f'    {{ "{c["name"]}", "{c["result"]}", {q(c["tag"])}, {q(c["fp"])}, APPV_FILE_{i}, {len(c["file"]) // 2} }},\n'
    s += "};\n"
    s += f"#define APPV_PK_N {len(d['pk_edge'])}\nstatic const uint8_t APPV_PK[APPV_PK_N][32] = {{\n"
    s += "".join("    { " + ", ".join(f"0x{x:02x}" for x in bytes.fromhex(p["pk"])) + " },\n" for p in d["pk_edge"]) + "};\n"
    s += "static const uint8_t APPV_PK_OK[APPV_PK_N] = { " + ", ".join("1" if p["ok"] else "0" for p in d["pk_edge"]) + " };\n"
    s += to_c_manifest()
    return s


def to_c_manifest() -> str:
    """Manifest bloğu bulucusu (dev21 'Y' 'M', core/module.c mod_manifest_find) için görüntü vektörleri: images durumlarının
    yalnız görüntüsü (bilet yok) ve okuyucunun blok kararı: found = locate bulur ve layout_problems boş (read'in None
    olmadığı durum), start ve n MM.locate'ten. Çekirdek aynı kararı bağlanmamış görüntüde ve mod_bind'la bir yuvaya bağlanmış
    halinde vermeli."""
    cases = image_cases()
    s = ""
    for i, (_name, img, *_rest) in enumerate(cases):
        s += c_bytes(f"MMV_IMG_{i}", img)
    s += "typedef struct { const char *name; const uint8_t *img; int len, found, start, n; } MmVec;\n"
    s += f"#define MMV_N {len(cases)}\nstatic const MmVec MMV[MMV_N] = {{\n"
    for i, (name, img, *_rest) in enumerate(cases):
        loc = MM.locate(img)
        found = loc is not None and not MM.layout_problems(img)
        start, n = loc if found else (0, 0)
        s += f'    {{ "{name}", MMV_IMG_{i}, {len(img)}, {int(found)}, {start}, {n} }},\n'
    s += "};\n"
    return s


# --- manifest vektörleri (Faz 7, Görev 7.3) ---

MM_GOOD = {                                  # test_modmanifest.good() ile aynı (altın baytlar orada da sabit)
    "manifest": 1,
    "uid": 0x47415241, "label": "GA", "slot": 15, "flags": 0,
    "name": {"en": "Garage", "tr": "Garaj", "de": "Garage"},
    "author": "Ayse K.",
    "github": "ayse-k",
    "version": "1.0.2",
    "about": {"en": "Opens the garage door.", "tr": "Garaj kapısını açar."},
    "keys": [{"key": "A", "text": {"en": "Open", "tr": "Aç"}},
             {"key": "L_LONG", "text": {"en": "Close"}}],
    "min_kernel": "0.2.0-dev20",
    "settings": [
        {"id": 1, "type": "bool", "label": {"en": "Beep"}, "default": True},
        {"id": 2, "type": "int", "label": {"en": "Delay"}, "min": 0, "max": 60, "step": 5,
         "unit": {"en": "s"}, "default": 10},
        {"id": 3, "type": "choice", "label": {"en": "Door"},
         "options": [{"en": "Left"}, {"en": "Right", "tr": "Sağ"}], "default": 0},
    ],
}
MM_MIN = {"manifest": 1, "uid": 0x12345678, "label": "TT", "slot": 5, "flags": 0,   # test_modmanifest.minimal()
          "name": {"en": "Test"}, "author": "Bob"}
MM_SLIDER = [{"id": 1, "type": "slider", "label": {"en": "S"}, "default": 0}]

MM_LEGEND = {
    "names": "s: mod adı (name.en). ok: ARAÇ kabulü (katı yol, NFC sonrası; build.py ve sign.py). read: OKUYUCU sonucu "
             "(read_json, en küçük manifestte name = {\"en\": s}): valid ya da invalid. clean: uygulamanın göstereceği "
             "ad (baştaki * ve boşluk atılmış); null: ad yok (valid ise etikete dönülür) ya da manifest geçersiz.",
    "authors": "s: yazar adı. ok: ARAÇ kabulü (katı yol; ayrılmış ad da ret). reserved: OKUYUCU, ham değere "
               "reserved_author (uygulama kurmaz). read: OKUYUCU sonucu (en küçük manifestte author = s): valid, "
               "reserved ya da invalid.",
    "github": "s: GitHub adı. ok: kural (iki yolda aynı; okuyucu da bunu uygular).",
    "skeleton": "a, b: iki ad; ska, skb: iskeletleri (küçük harf yalnız A..Z); same: iskeletler eşit mi.",
    "manifests": "json: bloktaki JSON baytları (onaltılık). result: OKUYUCU (read_json) valid / reserved / invalid; "
                 "settings_ok: valid ise ayar bölümü kaldı mı (false: yalnız settings düştü), değilse null; manifest: "
                 "valid ise uygulamanın kullanacağı bilinen alanlar (dil nesneleri en, tr, de sırasıyla), değilse null. "
                 "tool: ARAÇ (katı yol: loads + validate) kararı, ok ya da ManifestError kodu; yalnız bilgi, uygulama "
                 "eşlemez. note: açıklama.",
    "images": "file: 144 baytlık açık bilet (sabit tohumlu A anahtarı) + görüntü (onaltılık). open: Faz 4 "
              "checkOpenModule beklenen sonucu (uygulama manifesti yalnız ok sonrası okur). locate: blok [başı, n] "
              "ya da null (modmanifest.locate'in ham sonucu, yerleşim denetimi yok; Dart birebir). result: OKUYUCU "
              "read(img): none (blok yok: locate null ya da yerleşim kuralı tutmuyor, layout_problems; ikisi aynı "
              "sayılır: manifest yok sayılır, kurulum serbest, ad etikete döner), valid, reserved, invalid (kimlik "
              "başlıkla da karşılaştırılır). Yani check layout ise result none. settings_ok ve manifest: manifests'teki "
              "gibi. check: ARAÇ yerleşim kararı (build.py ve sign.py: locate + layout_problems): ok, none (araç "
              "manifeste hiç bakmaz: görüntü 48 bayttan kısa, sihirli sayı ROM1 değil, API 2 değil ya da rsv biti "
              "yok), not_found (ROM1, API 2, bit var, blok bulunamadı), layout (blok bulundu ama yerleşim yanlış: "
              ".data'nın hemen ardında değil ya da düzeltme girdisi bloğa düşüyor); uygulama check'i ayrıca eşlemez "
              "(kararı result'a yansır). reason: açıklama.",
}
MM_ABOUT = ("Ortak manifest vektörleri (Faz 7, Görev 7.3). ota/app_vectors.py --manifest-json üretir; elle değiştirme. "
            "Kurallar watch/ota/modmanifest.py: uygulamanın beklentisi okuyucu yolundan (read, read_json), ARAÇ "
            "sütunları (ok, tool, check) katı yoldan; ikisi ayrı sütunlardadır. Dizgiler \\uXXXX kaçışıyla yazılır.")


def mm_js(m, ascii_: bool = False) -> bytes:
    """Okuyucu girdisi: NFC yapılmaz (canonical yapardı), anahtarlar sıralı, boşluksuz. ascii_: ASCII dışı \\uXXXX."""
    return json.dumps(m, ensure_ascii=ascii_, sort_keys=True, separators=(",", ":")).encode("utf-8")


def mm_add(js: bytes, raw: bytes) -> bytes:
    """JSON nesnesinin sonuna ham "anahtar":değer çiftleri (yinelenen anahtar ve bozuk değer yazabilmek için)."""
    return js[:-1] + b"," + raw + b"}"


def mm_strict(js: bytes) -> str:
    """Katı yolun (build.py, sign.py) kararı: "ok" ya da ManifestError kodu."""
    try:
        MM.validate(MM.loads(js))
        return "ok"
    except MM.ManifestError as e:
        return e.code


def mm_base() -> bytes:
    return MM.canonical(MM.validate(MM_MIN))


def mm_sized(n: int) -> bytes:
    """Bilinmeyen üst alanla tam n bayta doldurulmuş en küçük manifest (tek biçimi de aynı baytlar)."""
    head = mm_add(mm_base(), b'"x":"')
    js = head[:-1] + b"y" * (n - len(head) - 1) + b'"}'
    assert len(js) == n
    return js


def manifest_cases() -> list[tuple]:
    """(ad, JSON baytları, beklenen result, settings_ok, tool, not). Beklentiler elle yazılıdır."""
    G, N, base = MM_GOOD, MM_MIN, mm_base()

    def w(**kw):
        return {**N, **kw}

    def gw(**kw):
        return {**G, **kw}
    V, R, X = "valid", "reserved", "invalid"
    deep = 500
    return [
        ("golden_good", MM.canonical(MM.validate(G)), V, True, "ok", "altın tek biçim: bütün alanlar dolu"),
        ("golden_minimal", base, V, True, "ok", "altın tek biçim: yalnız zorunlu alanlar"),
        ("uid_hex_text", mm_js(w(uid="0x12345678")), X, None, "ok",
         "onaltılı uid yazısı: araç kaynak dosyada kabul eder, okuyucu yalnız JSON tam sayısı"),
        ("uid_over_64bit", base.replace(b'"uid":305419896', b'"uid":18446744073709551616'), X, None, "identity",
         "2^64: Dart'ta double olur; iki tarafta da aralık dışı"),
        ("uid_true", mm_js(w(uid=True)), X, None, "identity", "true tam sayı değil (Dart: bool is int yanlış)"),
        ("uid_ours", mm_js(w(uid=0x42390001)), X, None, "identity", "0x4239xxxx bizim modüllere ayrılmış"),
        ("flags_minus_zero", base.replace(b'"flags":0', b'"flags":-0'), X, None, "ok",
         "-0: okuyucu tam sayı saymaz (Dart'ta -0.0); katı yol 0 okur"),
        ("flags_float", base.replace(b'"flags":0', b'"flags":0.0'), X, None, "identity", "0.0 double: tam sayı değil"),
        ("flags_exp", base.replace(b'"flags":0', b'"flags":0e0'), X, None, "identity", "0e0 double: tam sayı değil"),
        # "-0" ve üs işareti (Görev 7.4 düzeltmesi): -0 yalnız bütün sayı belirteci "-0" ise; üsteki "-0" sayı değil.
        ("exp_minus_zero", mm_add(base, b'"x":1e-0'), V, True, "ok",
         "bilinmeyen alanda 1e-0: üssün işareti, -0 sayısı değil; geçerli JSON"),
        ("exp_minus_zero_forms", mm_add(base, b'"x":[1E-0,2.5e-0,2e-05,-0e-0]'), V, True, "ok",
         "üs biçimleri: 1E-0, 2.5e-0, 2e-05, -0e-0 bütün belirteç olarak dokunulmaz"),
        ("exp_minus_zero_reserved", mm_add(mm_js(w(author="BLE91")), b'"x":1e-0'), R, None, "reserved",
         "ayrılmış ad ve bilinmeyen alanda 1e-0: JSON hatası değil, ayrılmış"),
        ("exp_minus_zero_settings",
         mm_js(w(settings=[{"id": 1, "type": "bool", "label": {"en": "Beep"}, "default": True, "x": 7}])).replace(
             b'"x":7', b'"x":1e-0'), V, True, "settings",
         "ayar alanının bilinmeyen alt alanında 1e-0: yok sayılır, ayarlar kalır"),
        ("flags_exp_minus_zero", base.replace(b'"flags":0', b'"flags":1e-0'), X, None, "identity",
         "bayrak 1e-0: double, tam sayı değil (JSON hatası değil)"),
        ("minus_zero_unknown_field", mm_add(base, b'"x":-0'), V, True, "ok", "bilinmeyen alanda -0 sayısı: yok sayılır"),
        ("minus_zero_forms", mm_add(base, b'"x":[-0.5,-0e3,-0E-0,-0,{"-0":-0}]'), V, True, "ok",
         "-0.5, -0e3, -0E-0 dokunulmaz; dizideki ve nesnedeki -0 sayısı (anahtar \"-0\" dizgi)"),
        ("minus_zero_in_string", mm_js(w(about={"en": "Set -0 or 1e-0"})), V, True, "ok",
         "dizgi içindeki -0 ve 1e-0 metin: about aynen kalır"),
        ("minus_zero_escaped_quote", mm_js(w(about={"en": 'Say "-0" now'})), V, True, "ok",
         "kaçışlı tırnaklar arasında -0: hâlâ dizgi içinde, about aynen kalır"),
        ("minus_zero_after_backslash_string", b'{"a":"x\\\\",' + base[1:].replace(b'"flags":0', b'"flags":-0'), X, None,
         "ok", "ters bölüyle biten dizgiden sonra bayrak -0: dizgi dışında, okuyucu tam sayı saymaz"),
        ("manifest_2", mm_js(w(manifest=2)), X, None, "version", "manifest 1 değil: yok sayılır"),
        ("manifest_float", base.replace(b'"manifest":1', b'"manifest":1.0'), X, None, "version", "1.0 double"),
        ("name_en_missing", mm_js(w(name={"tr": "Garaj"})), X, None, "name", "ad dil nesnesinde en zorunlu"),
        ("about_en_missing", mm_js(w(about={"tr": "Merhaba"})), X, None, "about", "about dil nesnesinde en zorunlu"),
        ("name_bidi_escape", mm_js(w(name={"en": "Gar\u202eaj"}), True), X, None, "name",
         "yön karakteri JSON'da \\u202e kaçışıyla"),
        ("about_bidi_raw", mm_js(w(about={"en": "Hi\u2066there"})), X, None, "about",
         "yön karakteri (U+2066) ham UTF-8"),
        ("author_bidi_escape", mm_js(w(author="Bo\u202eb"), True), X, None, "author", "yazar adında yön karakteri"),
        ("name_zwsp", mm_js(w(name={"en": "Gar\u200baj"}), True), X, None, "name", "görünmez karakter (U+200B)"),
        ("name_combining_not_nfc", mm_js(w(name={"en": "Do\u0308r"})), X, None, "ok",
         "birleşen işaret (o + U+0308): araç NFC ile Dör yapar ve kabul eder; okuyucu NFC yapmaz, reddeder"),
        ("name_combining_no_compose", mm_js(w(name={"en": "Ax\u0323"})), X, None, "name",
         "birleşmeyen işaret (x + U+0323): NFC'den sonra da kalır, iki yol da reddeder"),
        ("name_precomposed", mm_js(w(name={"en": "D\u00f6r"})), V, True, "ok", "tek kod noktalı ö"),
        ("name_nonbmp_escape", mm_js(w(name={"en": "A\U0001d400"}), True), X, None, "name",
         "BMP dışı harf (vekil çifti kaçışı): kümede yok; Dart'ta runes ile tek karakter"),
        ("name_lone_surrogate_escape", mm_js(w(name={"en": "A\ud800"}), True), X, None, "name",
         "tek vekil kaçışı (\\ud800): JSON geçerli, kümede yok"),
        ("name_16_turkish", mm_js(w(name={"en": "Çğıöşü ÇĞİÖŞÜ ab"})), V, True, "ok", "16 kod noktası, Türkçe harfler"),
        ("name_17", mm_js(w(name={"en": "Çğıöşü ÇĞİÖŞÜ abc"})), X, None, "name", "17 kod noktası"),
        ("name_degree", mm_js(w(name={"en": "20°C"})), X, None, "name", "° yalnız metin kümesinde, ad kümesinde yok"),
        ("about_degree", mm_js(w(about={"en": "20°C"})), V, True, "ok", "° metin kümesinde"),
        ("about_200", mm_js(w(about={"en": "a" * 200})), V, True, "ok", "about 200 karakter"),
        ("about_201", mm_js(w(about={"en": "a" * 201})), X, None, "about", "about 201 karakter"),
        ("author_18", mm_js(w(author="a" * 18)), V, True, "ok", "yazar adı 18 karakter"),
        ("author_19", mm_js(w(author="a" * 19)), X, None, "author", "yazar adı 19 karakter"),
        ("author_newline", mm_js(w(author="Bob\n")), X, None, "author", "sondaki \\n (Dart $ ve Python fullmatch ret)"),
        ("author_kelvin_sign", mm_js(w(author="\u212aim")), X, None, "ok",
         "Kelvin işareti (U+212A): araç NFC ile K yapar ve kabul eder; okuyucu ASCII dışı diye reddeder"),
        ("author_turkish", mm_js(w(author="Ay\u015fe")), X, None, "author", "yazar adı yalnız ASCII"),
        ("min_kernel_newline", mm_js(w(min_kernel="0.2.0-dev20\n")), X, None, "min_kernel", "sondaki \\n"),
        ("min_kernel_plain", mm_js(w(min_kernel="1.2.3")), V, True, "ok", "-dev eki isteğe bağlı"),
        ("min_kernel_short", mm_js(w(min_kernel="0.2")), X, None, "min_kernel", "üç sayı gerekir"),
        ("github_newline", mm_js(w(github="ayse\n")), X, None, "github", "sondaki \\n"),
        ("version_13", mm_js(w(version="1" * 13)), X, None, "version_text", "sürüm yazısı 13 karakter"),
        ("reserved_plain", mm_js(w(author="BLE91")), R, None, "reserved", "ayrılmış ad"),
        ("reserved_zwsp", mm_js(w(author="B\u200bLE91"), True), R, None, "reserved",
         "araya görünmez karakter: iskelette atılır"),
        ("reserved_middot", mm_js(w(author="BLE\u00b791")), R, None, "reserved", "araya orta nokta"),
        ("reserved_homoglyph", mm_js(w(author="6LEq1")), R, None, "reserved", "benzer görünen harfler"),
        ("reserved_the", mm_js(w(author="TheBLE91")), R, None, "reserved", "küçükten büyük harfe geçiş sözcük başı"),
        ("reserved_rest_broken", mm_js({"author": "BLE91", "manifest": 7}), R, None, "reserved",
         "geri kalanı bozuk olsa da ayrılmış ad önce"),
        ("not_reserved_dotted_i", mm_js(w(author="BLE9\u0130")), X, None, "author",
         "BLE9 + İ: ayrılmış değil (iskelette küçük harf yalnız A..Z), yazar kuralına uymaz"),
        ("not_reserved_noble", mm_js(w(author="Noble Girl")), V, True, "ok", "iskelette blegl var ama sözcük başında değil"),
        ("dup_author_last_wins", mm_add(base, b'"author":"Ann"'), V, True, "json",
         "yinelenen anahtar: okuyucuda son değer (Ann), araçta hata"),
        ("dup_reserved_then_ok", mm_add(base, b'"author":"BLE91","author":"Bob2"'), V, True, "json",
         "ayrılmış ad önce, sonra başka ad: son değer geçer, ayrılmış değil"),
        ("dup_ok_then_reserved", mm_add(base, b'"author":"Bob2","author":"BLE91"'), R, None, "json",
         "son değer ayrılmış ad"),
        ("dup_name_lang", mm_add(base, b'"name":{"en":"A","en":"Bee"}'), V, True, "json",
         "iç nesnede yinelenen anahtar: son değer"),
        ("settings_unknown_type", mm_js(gw(settings=MM_SLIDER)), V, False, "settings",
         "bilinmeyen ayar türü: yalnız settings düşer"),
        ("settings_text_type", mm_js(gw(settings=[{"id": 1, "type": "text", "label": {"en": "S"}, "default": "x"}])),
         V, False, "settings", "yazı alanı yok: settings düşer"),
        ("settings_nine", mm_js(gw(settings=[{"id": k, "type": "bool", "label": {"en": "S"}, "default": False}
                                             for k in range(1, 10)])), V, False, "settings", "8'den çok alan"),
        ("settings_options_plain", mm_js(gw(settings=[{"id": 1, "type": "choice", "label": {"en": "S"},
                                                       "options": ["a", "b"], "default": 0}])),
         V, False, "settings", "seçenekler düz yazı (dil nesnesi olmalı)"),
        ("settings_not_list", mm_js(gw(settings="x")), V, False, "settings", "settings liste değil"),
        ("settings_empty", mm_js(w(settings=[])), V, True, "ok", "boş ayar listesi kabul"),
        ("settings_extra_subfield", mm_js(w(settings=[{"id": 1, "type": "bool", "label": {"en": "Beep"},
                                                       "default": True, "help": "x"}])), V, True, "settings",
         "ayar alanında bilinmeyen alt alan: okuyucu yok sayar, araç reddeder"),
        ("settings_int_off_grid", mm_js(w(settings=[{"id": 1, "type": "int", "label": {"en": "Delay"}, "min": 0,
                                                     "max": 60, "step": 5, "default": 7}])), V, True, "ok",
         "varsayılan adım ızgarasında değil: bilerek denetlenmez"),
        ("settings_bad_and_name_bad", mm_js(w(settings=MM_SLIDER, name={"en": "Bad!"})), X, None, "name",
         "ayar bozuk ve ad bozuk: ad yüzünden bütün manifest geçersiz"),
        ("name_star", mm_js(w(name={"en": "*Garaj"})), V, True, "name", "baştaki *: okuyucu atar (Garaj), araç reddeder"),
        ("name_star_space", mm_js(w(name={"en": "* *Garaj", "tr": "  Garaj"})), V, True, "name",
         "baştaki * ve boşluklar her dilde atılır"),
        ("name_star_only", mm_js(w(name={"en": "*"})), V, True, "name", "en boş kalır: ad yok, etikete dönülür"),
        ("name_star_tr_only", mm_js(w(name={"en": "Garage", "tr": "**"})), V, True, "name", "boş kalan tr düşer"),
        ("name_star_inner", mm_js(w(name={"en": "Ga*raj"})), X, None, "name", "içteki * atılmaz"),
        ("name_star_trailing_space", mm_js(w(name={"en": "*Garaj "})), X, None, "name", "sondaki boşluk atılmaz"),
        ("bom", b"\xef\xbb\xbf" + base, X, None, "ok", "BOM: okuyucu atmaz (JSON hatası), araç atar"),
        ("utf8_surrogate", mm_add(base, b'"x":"\xed\xa0\x80"'), X, None, "json", "UTF-8 ile yazılmış vekil (ED A0 80)"),
        ("utf8_overlong", mm_add(base, b'"x":"\xc0\x80"'), X, None, "json", "aşırı uzun kodlama (C0 80)"),
        ("utf8_bad_byte", mm_add(base, b'"x":"\xff"'), X, None, "json", "geçersiz UTF-8 baytı"),
        ("nan", mm_add(base, b'"x":NaN'), X, None, "json", "NaN JSON değil"),
        ("infinity", mm_add(base, b'"x":-Infinity'), X, None, "json", "Infinity JSON değil"),
        ("not_object", b"[1]", X, None, "json", "nesne değil"),
        ("trailing_garbage", base + b"x", X, None, "json", "nesneden sonra fazla bayt"),
        ("empty", b"", X, None, "json", "boş"),
        ("size_2048", mm_sized(MM.MAX_JSON), V, True, "ok", "tam 2048 bayt (bilinmeyen üst alanla)"),
        ("size_2049", mm_sized(MM.MAX_JSON + 1), X, None, "size", "2049 bayt"),
        ("deep_500", mm_add(base, b'"x":' + b"[" * deep + b"]" * deep), V, True, "ok",
         "bilinmeyen alanda 500 düzey iç içe dizi: yok sayılır"),
        ("unknown_top_field", mm_js(w(license="MIT", x="a\u202eb")), V, True, "ok",
         "bilinmeyen üst alanlar: okuyucu yok sayar (sonuca girmez), araç denetlemeden gömer"),
        ("unknown_lang", mm_js(w(name={"en": "Test", "fr": "Essai"})), V, True, "name",
         "bilinmeyen dil kodu: okuyucu yok sayar, araç reddeder"),
        ("keys_unknown_row", mm_js(w(keys=[{"key": "M_LONG", "text": {"en": "Future"}},
                                           {"key": "A", "text": {"en": "Open"}}])), V, True, "keys",
         "bilinmeyen tuş adlı satır düşer"),
        ("keys_all_unknown", mm_js(w(keys=[{"key": "B", "text": {"en": "x"}}])), V, True, "keys",
         "bütün satırlar düşer: keys boş liste"),
        ("keys_seven_rows", mm_js(w(keys=[{"key": "M_LONG", "text": {"en": "x"}}] * 7)), X, None, "keys",
         "satır sayısı düşürmeden önce sayılır"),
        ("keys_same_key_twice", mm_js(w(keys=[{"key": "A", "text": {"en": "One"}},
                                              {"key": "A", "text": {"en": "Two"}}])), V, True, "ok",
         "aynı tuş iki satırda"),
        ("keys_key_not_string", mm_js(w(keys=[{"key": 5, "text": {"en": "x"}}])), X, None, "keys",
         "tuş adı dizgi değil"),
    ]


NAME_CASES = [  # (s, ok: araç, clean: uygulama, read: okuyucu)
    ("Garaj", True, "Garaj", "valid"),
    ("Çğıöşü ÇĞİÖŞÜ", True, "Çğıöşü ÇĞİÖŞÜ", "valid"),
    ("Straße", True, "Straße", "valid"),
    ("İstanbul", True, "İstanbul", "valid"),
    ("O'Neil", True, "O'Neil", "valid"),
    ("A B", True, "A B", "valid"),
    ("A" * 16, True, "A" * 16, "valid"),
    ("A" * 17, False, None, "invalid"),
    ("*Garaj", False, "Garaj", "valid"),
    (" Garaj", False, "Garaj", "valid"),
    ("* *Garaj", False, "Garaj", "valid"),
    ("**Garaj", False, "Garaj", "valid"),
    ("*" + "A" * 16, False, "A" * 16, "valid"),
    ("*", False, None, "valid"),
    ("", False, None, "valid"),
    (" * ", False, None, "valid"),
    ("Garaj ", False, None, "invalid"),
    ("Ga*raj", False, None, "invalid"),
    ("A  B", False, None, "invalid"),
    (".", False, None, "invalid"),
    ("-", False, None, "invalid"),
    ("*.", False, None, "invalid"),
    ("Garaj!", False, None, "invalid"),
    ("20°C", False, None, "invalid"),
    ("\u00a0Garaj", False, None, "invalid"),
    ("Gar\u202eaj", False, None, "invalid"),
    ("Gar\u200baj", False, None, "invalid"),
    ("Gar\u00adaj", False, None, "invalid"),
    ("\ufeffGaraj", False, None, "invalid"),
    ("Do\u0308r", True, None, "invalid"),
    ("D\u00f6r", True, "D\u00f6r", "valid"),
    ("Ax\u0323", False, None, "invalid"),
    ("A\U0001d400", False, None, "invalid"),
    ("Bob\n", False, None, "invalid"),
    ("Bob\t", False, None, "invalid"),
]

AUTHOR_CASES = [  # (s, ok: araç, reserved: okuyucu ham değer, read: okuyucu)
    ("Bob", True, False, "valid"),
    ("Ayse K.", True, False, "valid"),
    ("a_b-c.d", True, False, "valid"),
    ("a" * 18, True, False, "valid"),
    ("a" * 19, False, False, "invalid"),
    ("a  b", False, False, "invalid"),
    (" Bob", False, False, "invalid"),
    ("Bob ", False, False, "invalid"),
    ("", False, False, "invalid"),
    ("Bob\n", False, False, "invalid"),
    ("Ay\u015fe", False, False, "invalid"),
    ("\u212aim", True, False, "invalid"),
    ("BLE91", False, True, "reserved"),
    ("ble91", False, True, "reserved"),
    ("ble 91", False, True, "reserved"),
    ("b.l.e.9.1", False, True, "reserved"),
    ("BLEg1", False, True, "reserved"),
    ("BLEq1", False, True, "reserved"),
    ("6LE91", False, True, "reserved"),
    ("8LE91", False, True, "reserved"),
    ("B1E9l", False, True, "reserved"),
    ("BIE91", False, True, "reserved"),
    ("8|e91", False, True, "reserved"),
    ("B\u200bLE91", False, True, "reserved"),
    ("BLE\u00b791", False, True, "reserved"),
    ("B\u202eLE91", False, True, "reserved"),
    ("ble\u00a091", False, True, "reserved"),
    ("x\u200bBLE91", False, True, "reserved"),
    ("ble91fan", False, True, "reserved"),
    ("BLE91 Team", False, True, "reserved"),
    ("TheBLE91", False, True, "reserved"),
    ("My-Ble91", False, True, "reserved"),
    ("Noble BLE91", False, True, "reserved"),
    ("Noble Girl", True, False, "valid"),
    ("Table Glass", True, False, "valid"),
    ("Cable91", True, False, "valid"),
    ("Marble91", True, False, "valid"),
    ("Blue9", True, False, "valid"),
    ("BLE9", True, False, "valid"),
    ("ABLE91", True, False, "valid"),
    ("theble91", True, False, "valid"),
    ("BLE9\u0130", False, False, "invalid"),
]

GITHUB_CASES = [  # (s, ok)
    ("ayse-k", True), ("a", True), ("a" * 39, True), ("a" * 40, False), ("A1-b2-C3", True),
    ("-a", False), ("a-", False), ("a--b", False), ("a_b", False), ("a.b", False), ("a b", False), ("", False),
    ("Bob\n", False), ("ay\u015fe", False), ("\uff21", False),
]

SKELETON_CASES = [  # (a, b, same)
    ("BLE91", "blegl", True), ("BLE91", "b.l_e-9 1", True), ("rn", "m", True), ("r n", "m", True),
    ("vv", "w", True), ("rnrn", "mm", True), ("rrn", "rm", True), ("vvv", "wv", True), ("1il|", "llll", True),
    ("0o3e5s8b", "ooeessbb", True), ("9gqG6bB8", "ggggbbbb", True), ("Ayse K.", "ayse-k", True),
    ("Bob", "B0b", True), ("Bob", "Rob", False), ("Ab", "AB", True), ("a\u200bb\u00b7c!d", "abcd", True),
    ("\u0130", "i", False), ("\u0130", "", True), ("\u00c4B", "b", True), ("Noble Girl", "nobleglrl", True),
    ("m", "nn", False),
]


def mm_image(js: bytes | None, ident: dict, *, bit: bool = True, gap: int = 0, table: bool = True) -> bytearray:
    """testimg yerleşimi (kod + .data 64 bayta kadar), [gap sıfır], blok, düzeltme tablosu (2 girdi + 0xFFFF dolgu,
    boy 8'in katı: çekirdek ve checkOpenModule ister). Kimlik alanları başlığa yazılır (okuyucu karşılaştırır).
    table=False: tablo yok, reloc_off görüntü sonuna eşit (build.py ABS32 düzeltmesi olmayan modülde böyle yazar);
    gövde 8'in katı olmalı."""
    im = bytearray(api2_image()[:64])
    im[4], im[6] = ident["slot"], ident["flags"]
    im[36:38] = ident["label"].encode("ascii")
    struct.pack_into("<I", im, 44, ident["uid"])
    if bit:
        im[7] |= MM.RSV_MANIFEST
    body = im + bytes(gap) + (MM.pack(js) if js is not None else b"")
    table = struct.pack("<HH", 52 // 4, 0x8000 | 60 // 4) + b"\xff\xff" * 2 if table else b""
    assert table or len(body) % 8 == 0
    if (len(body) + len(table)) % 8:
        table += b"\xff\xff" * 2
    img = body + table
    struct.pack_into("<I", img, 40, len(body))
    struct.pack_into("<I", img, 8, len(img))
    return img


def mm_ro(img) -> int:
    return struct.unpack_from("<I", img, 40)[0]


def image_cases() -> list[tuple]:
    """(ad, görüntü, bilet API'si ya da None, beklenen open, check, result, settings_ok, neden). Elle yazılı beklentiler."""
    G, N = MM_GOOD, MM_MIN
    nj = mm_base()
    out = []

    def add(name, img, open_, check, result, settings_ok, reason, api=None):
        out.append((name, bytes(img), api, open_, check, result, settings_ok, reason))

    def bad(name, at, val, reason, open_="ok", check="not_found", src=None, api=None):
        im = bytearray(src if src is not None else mm_image(nj, N))
        im[at:at + len(val)] = val
        add(name, im, open_, check, "none", None, reason, api=api)

    add("good", mm_image(MM.canonical(MM.validate(G)), G), "ok", "ok", "valid", True, "bütün alanlı geçerli manifest")
    add("minimal", mm_image(nj, N), "ok", "ok", "valid", True, "yalnız zorunlu alanlar")
    pads = {}
    for k in range(1, 5):
        js = MM.canonical(MM.validate({**N, "version": "1" * k}))
        pads[len(js) % 4] = js
    assert sorted(pads) == [0, 1, 2, 3]
    for r in range(4):
        add(f"pad_{r}", mm_image(pads[r], N), "ok", "ok", "valid", True, f"n % 4 = {r}: dolgu {-r % 4} bayt")
    add("max_2048", mm_image(mm_sized(MM.MAX_JSON), N), "ok", "ok", "valid", True,
        "n = 2048 (bilinmeyen üst alan sonuca girmez)")
    add("settings_dropped", mm_image(mm_js({**G, "settings": MM_SLIDER}), G), "ok", "ok", "valid", False,
        "bilinmeyen ayar türü: manifest geçerli, settings düşer")
    add("reserved_author", mm_image(mm_js({**N, "author": "BLE91"}), N), "ok", "ok", "reserved", None,
        "yazar adı BLE91: uygulama kurmaz")
    add("name_star", mm_image(mm_js({**N, "name": {"en": "*Garaj"}}), N), "ok", "ok", "valid", True,
        "baştaki * okuyucuda atılır")
    add("manifest_2", mm_image(mm_js({**N, "manifest": 2}), N), "ok", "ok", "invalid", None, "manifest 2: yok sayılır")
    add("bom", mm_image(b"\xef\xbb\xbf" + nj, N), "ok", "ok", "invalid", None, "BOM'lu JSON: okuyucu reddeder")
    add("no_rsv_bit", mm_image(nj, N, bit=False), "ok", "none", "none", None,
        "geçerli blok var ama rsv biti yok: manifest yok sayılır")
    add("plain_faz4", api2_image(), "ok", "none", "none", None, "manifestsiz Faz 4 görüntüsü")
    nb = bytearray(api2_image())
    nb[7] |= MM.RSV_MANIFEST
    add("bit_no_block", nb, "ok", "not_found", "none", None, "rsv biti var, blok yok")

    g = mm_image(nj, N)
    ro, n = mm_ro(g), len(nj)
    padded = (n + 3) & ~3
    bad("end_bmf2", ro - 4, b"BMF2", "son BMF1 değil")
    bad("format_2", ro - 6, b"\x02", "biçim 2")
    bad("reserved_byte_1", ro - 5, b"\x01", "ayrılmış bayt 0 değil")
    bad("n_0", ro - 8, struct.pack("<H", 0), "n = 0")
    bad("n_2049", ro - 8, struct.pack("<H", MM.MAX_JSON + 1), "n > 2048")
    bad("n_overlaps_data", ro - 8, struct.pack("<H", n + 8), "n büyük: blok başı .data ve koda taşar")
    bad("data_size_overlaps_block", 24, struct.pack("<I", 8), ".data boyu blokla çakışıyor")
    p1 = next(js for js in pads.values() if len(js) % 4 == 1)
    src = mm_image(p1, N)
    bad("pad_nonzero", mm_ro(src) - 9, b"\x20", "dolgu baytı sıfır değil", src=src)
    bad("reloc_off_past_end", 40, struct.pack("<I", len(g) + 8), "reloc_off görüntünün dışında")
    bad("reloc_off_55", 40, struct.pack("<I", 55), "reloc_off < 56")
    bad("reloc_off_0", 40, struct.pack("<I", 0), "reloc_off 0")
    bad("reloc_off_ffffffff", 40, struct.pack("<I", 0xFFFFFFFF), "reloc_off 0xFFFFFFFF")
    bad("data_lma_ffffffff", 16, struct.pack("<I", 0xFFFFFFFF), "data_lma 0xFFFFFFFF")
    bad("data_size_ffffffff", 24, struct.pack("<I", 0xFFFFFFFF), "data_size 0xFFFFFFFF")
    vma = struct.unpack_from("<I", g, 20)[0]
    bad("data_lma_size_33bit", 16, struct.pack("<III", 0xFFFFFFF0, vma, 0x20),
        "data_lma 0xFFFFFFF0 + data_size 0x20 = 0x100000010 (33 bit): 32 bitte 0x10'a saran gerçekleme blok başı "
        "64 >= 48 der ve kabul eder; doğrusu taşma yok, ret")
    bad("api_1", 5, b"\x01", "görüntü API 1 (bilet API 2): checkOpenModule header; araç manifeste bakmaz",
        open_="header", check="none", api=2)
    bad("magic_romx", 0, b"ROMX", "görüntü sihirli sayısı ROM1 değil: checkOpenModule header; araç manifeste bakmaz",
        open_="header", check="none")
    add("short_40", g[:40], "size", "none", "none", None, "görüntü 48 bayttan kısa")
    lo = bytearray(g)
    struct.pack_into("<III", lo, 16, 0, 0, 0)                     # .data yok: alt sınır yalnız 48
    below = bytearray(lo)
    struct.pack_into("<H", below, ro - 8, padded + 20)            # blok başı 44
    add("start_below_48", below, "ok", "not_found", "none", None, ".data yok, blok başı 44 < 48")
    at48 = bytearray(lo)
    struct.pack_into("<H", at48, ro - 8, padded + 16)             # blok başı tam 48
    add("start_48_layout", at48, "ok", "layout", "none", None,
        ".data yok, blok başı 48: locate bulur ama .data'nın hemen ardında değil; okuyucu da yok sayar")
    add("gap_after_data", mm_image(nj, N, gap=8), "ok", "layout", "none", None,
        "blok .data'dan 8 bayt sonra: locate bulur, yerleşim kuralı tutmaz; araç reddeder, okuyucu yok sayar")
    rb = bytearray(g)
    struct.pack_into("<H", rb, ro, MM.locate(bytes(g))[0] // 4)
    add("reloc_into_block", rb, "ok", "layout", "none", None,
        "düzeltme girdisi bloğa düşüyor: locate bulur, yerleşim kuralı tutmaz; araç reddeder, okuyucu yok sayar")
    eq = next(js for js in pads.values() if (64 + len(MM.pack(js))) % 8 == 0)
    add("reloc_off_eq_len", mm_image(eq, N, table=False), "ok", "ok", "valid", True,
        "düzeltme tablosu boş: reloc_off görüntü sonuna eşit (sınır 56 <= reloc_off <= len, eşitlik kabul)")
    add("n_1", mm_image(b"{", N), "ok", "ok", "invalid", None,
        "n = 1 (alt sınır): blok bulunur, tek bayt JSON nesnesi değil: okuyucu geçersiz der (none değil)")
    for k, v, why in (("uid", 0x12345679, "uid"), ("label", "TU", "etiket"), ("slot", 6, "yuva"),
                      ("flags", 1, "bayrak")):
        add(f"{k}_differs", mm_image(nj, {**N, k: v}), "ok", "ok", "invalid", None,
            f"başlıktaki {why} manifesttekinden farklı: manifest geçersiz")
    return out


def mm_check(img: bytes) -> str:
    """Araç yerleşim kararı (build.py ve sign.py): ok, none, not_found, layout. Ön koşul sign.py manifest_problems ile
    aynı: görüntü 48 bayttan kısa, sihirli sayı ROM1 değil, API 2 değil ya da rsv biti yoksa araç manifeste hiç bakmaz
    (none; build.py de yalnız API 2'de bakar)."""
    if (len(img) < MM.HEADER2_LEN or struct.unpack_from("<I", img, 0)[0] != MM.MOD_MAGIC or img[5] != 2
            or not img[7] & MM.RSV_MANIFEST):
        return "none"
    if MM.locate(img) is None:
        return "not_found"
    return "layout" if MM.layout_problems(img) else "ok"


def manifest_vectors() -> dict:
    """Bütün manifest vektörleri; her durumun beklentisi modmanifest'in iki yolundan yeniden hesaplanıp denetlenir."""
    def fail(where, want, got):
        sys.exit(f"manifest vektörü {where}: beklenen {want!r}, modmanifest {got!r}")

    names = []
    for s, ok, clean, read in NAME_CASES:
        m = {**MM_MIN, "name": {"en": s}}
        r = MM.read_json(mm_js(m, True))
        got = (mm_strict(mm_js(m, True)) == "ok", (r["manifest"] or {}).get("name", {}).get("en"), r["status"])
        if got != (ok, clean, read):
            fail(f"names {s!r}", (ok, clean, read), got)
        names.append({"s": s, "ok": ok, "clean": clean, "read": read})
    authors = []
    for s, ok, reserved, read in AUTHOR_CASES:
        m = {**MM_MIN, "author": s}
        got = (mm_strict(mm_js(m, True)) == "ok", MM.reserved_author(s), MM.read_json(mm_js(m, True))["status"])
        if got != (ok, reserved, read):
            fail(f"authors {s!r}", (ok, reserved, read), got)
        authors.append({"s": s, "ok": ok, "reserved": reserved, "read": read})
    github = []
    for s, ok in GITHUB_CASES:
        m = {**MM_MIN, "github": s}
        got = (MM.github_ok(s), mm_strict(mm_js(m, True)) == "ok", MM.read_json(mm_js(m, True))["status"] == "valid")
        if got != (ok, ok, ok):
            fail(f"github {s!r}", (ok, ok, ok), got)
        github.append({"s": s, "ok": ok})
    skel = []
    for a, b, same in SKELETON_CASES:
        ska, skb = MM.skeleton(a), MM.skeleton(b)
        if (ska == skb) != same:
            fail(f"skeleton {a!r} {b!r}", same, (ska, skb))
        skel.append({"a": a, "b": b, "same": same, "ska": ska, "skb": skb})
    mans = []
    for name, js, result, settings_ok, tool, note in manifest_cases():
        r = MM.read_json(js)
        got = (r["status"], (not r["settings_dropped"]) if r["status"] == "valid" else None, mm_strict(js))
        if got != (result, settings_ok, tool):
            fail(f"manifests {name}", (result, settings_ok, tool), got)
        mans.append({"name": name, "json": js.hex(), "result": result, "settings_ok": settings_ok,
                     "manifest": r["manifest"], "tool": tool, "note": note})
    ours = S.public_from_header()
    imgs = []
    for name, img, api, open_, check, result, settings_ok, reason in image_cases():
        ticket = raw_ticket(SEED_A, img, api=api)
        if open_ == "ok" and S.check_open_module(ticket, img, ours):
            fail(f"images {name} (sign.py)", [], S.check_open_module(ticket, img, ours))
        r = MM.read(img)
        loc = MM.locate(img)
        st = "none" if r is None else r["status"]
        got = (mm_check(img), st, (not r["settings_dropped"]) if st == "valid" else None)
        if got != (check, result, settings_ok):
            fail(f"images {name}", (check, result, settings_ok), got)
        imgs.append({"name": name, "file": (ticket + img).hex(), "open": open_,
                     "locate": None if loc is None else list(loc), "check": check, "result": result,
                     "settings_ok": settings_ok, "manifest": r["manifest"] if st == "valid" else None,
                     "reason": reason})
    return {"about": MM_ABOUT, "legend": MM_LEGEND, "names": names, "authors": authors, "github": github,
            "skeleton": skel, "manifests": mans, "images": imgs}


def to_manifest_json() -> str:
    return json.dumps(manifest_vectors(), indent=1, sort_keys=False) + "\n"


# --- ayar değeri vektörleri (Faz 8, Görev 8.3) ---

def _sch(raw: list) -> list:
    """Şema, katı yolun tek biçimiyle (okuyucu da aynısını üretir)."""
    return MM._settings(raw, True)


def _int(i, lo, hi, d, step=1):
    return {"id": i, "type": "int", "label": {"en": f"N{i}"}, "min": lo, "max": hi, "step": step, "default": d}


SV_SCHEMAS = {
    # watch/modules/test/fixtures/garaj/manifest.json'un şeması aynen (test_manifest_vectors denetler)
    "garaj": _sch([
        {"id": 1, "type": "bool", "label": {"en": "Beep on open", "tr": "Açılınca bip", "de": "Piepton"}, "default": True},
        {"id": 2, "type": "int", "label": {"en": "Auto close", "tr": "Otomatik kapanma", "de": "Auto schließen"},
         "min": 0, "max": 600, "step": 30, "unit": {"en": "s", "tr": "sn", "de": "s"}, "default": 120},
        {"id": 3, "type": "choice", "label": {"en": "Display", "tr": "Ekran", "de": "Anzeige"},
         "options": [{"en": "Door", "tr": "Kapı", "de": "Tor"}, {"en": "Counter", "tr": "Sayaç", "de": "Zähler"}],
         "default": 0}]),
    # en kötü boy: 8 int alan = 1 + 8 x 3 = 25 bayt; 16 bitin iki ucu, eksi aralık, ızgara dışı varsayılan, id 15
    "wide": _sch([_int(1, -32768, 32767, -32768), _int(2, -32768, 32767, 32767), _int(3, -100, 100, 3, 7),
                  _int(4, 0, 1, 1), _int(5, -5, -1, -3), _int(7, 1000, 2000, 1000, 250), _int(12, 0, 255, 255),
                  _int(15, 256, 32767, 256, 256)]),
    # 6 ve 5 seçenekli choice, ikinci bool
    "six": _sch([{"id": 9, "type": "bool", "label": {"en": "B"}, "default": False},
                 {"id": 10, "type": "choice", "label": {"en": "C6"}, "options": [{"en": f"o{k}"} for k in range(6)],
                  "default": 5},
                 {"id": 11, "type": "choice", "label": {"en": "C5"}, "options": [{"en": f"o{k}"} for k in range(5)],
                  "default": 2}]),
    "empty": [],
}

SV_GOOD = bytes([1, 0x11, 0, 0x22, 0x5A, 0x00, 0x33, 1])     # garaj: bip kapalı, 90 sn, sayaç


def _b(*xs) -> bytes:
    return bytes(xs)


def settings_decode_cases() -> list[tuple]:
    """(ad, şema, baytlar ya da None, açıklama). Beklenti modmanifest.decode_settings / setting_fields'tan üretilir;
    birkaç durumun beklentisi ayrıca elle denetlenir (settings_vectors)."""
    g = SV_GOOD
    return [
        ("valid", "garaj", g, "üç alan, şemanın sırasıyla"),
        ("absent", "garaj", None, "6. anahtar yok ('Y' 'G' cevabı -): bütün alanlar varsayılan"),
        ("empty", "garaj", b"", "0 bayt (silinmiş anahtar gibi): bütün alanlar varsayılan"),
        ("format_only", "garaj", _b(1), "yalnız biçim baytı, alan yok: bütün alanlar varsayılan"),
        ("defaults_encoded", "garaj", MM.encode_settings(SV_SCHEMAS["garaj"], {}), "varsayılanların kodlanmışı"),
        ("reordered", "garaj", _b(1, 0x33, 1, 0x22, 0x5A, 0, 0x11, 0), "alan sırası serbest"),
        ("bad_format", "garaj", _b(2) + g[1:], "biçim baytı 2: BOZUK, bütün alanlar varsayılan"),
        ("bad_format_zero", "garaj", _b(0) + g[1:], "biçim baytı 0: BOZUK"),
        ("missing_field", "garaj", _b(1, 0x11, 0), "yalnız 1. alan: eksikler varsayılan"),
        ("unknown_field", "garaj", g + _b(0xF3, 4), "şemada olmayan id 15 (choice): yok sayılır, öbürleri geçerli"),
        ("unknown_field_int", "garaj", _b(1, 0x52, 0x34, 0x12) + g[1:], "şemada olmayan id 5 (int) başta: yok sayılır"),
        ("extra_byte", "garaj", g + _b(0), "sonda fazla bayt (0x00: id 0): BOZUK"),
        ("extra_tag", "garaj", g + _b(0x41), "sonda değersiz alan başı: BOZUK"),
        ("truncated_int", "garaj", _b(1, 0x11, 0, 0x22, 0x5A), "int'in 2. baytı yok: BOZUK"),
        ("duplicate_id", "garaj", _b(1, 0x11, 0, 0x11, 1, 0x22, 0x5A, 0), "aynı id iki kez: BOZUK"),
        ("unknown_type", "garaj", _b(1, 0x11, 0, 0x24, 0), "tür kodu 4: BOZUK (boyu bilinmez)"),
        ("type_zero", "garaj", _b(1, 0x10, 0), "tür kodu 0: BOZUK"),
        ("type_fifteen", "garaj", _b(1, 0x1F, 0), "tür kodu 15: BOZUK"),
        ("id_zero", "garaj", _b(1, 0x01, 0), "id 0: BOZUK"),
        ("type_mismatch", "garaj", _b(1, 0x13, 1, 0x22, 0x5A, 0, 0x31, 1),
         "1. alan choice, 3. alan bool yazılmış: o iki alan varsayılan, 2. alan geçerli"),
        ("int_max_edge", "garaj", _b(1, 0x22, 0x58, 0x02), "600 = max: aynen"),
        ("int_clamp_high", "garaj", _b(1, 0x22, 0x59, 0x02), "601: max'a (600) çekilir"),
        ("int_clamp_low", "garaj", _b(1, 0x22, 0xFF, 0xFF), "-1: min'e (0) çekilir"),
        ("int_off_grid", "garaj", _b(1, 0x22, 95, 0), "95 (adım 30 ızgarasında değil): aynen, ızgaraya oturtulmaz"),
        ("choice_clamp", "garaj", _b(1, 0x33, 2), "seçenek 2 (yalnız 0..1 var): son seçeneğe çekilir"),
        ("choice_clamp_ff", "garaj", _b(1, 0x33, 0xFF), "seçenek 255: son seçenek"),
        ("bool_nonzero", "garaj", _b(1, 0x11, 2), "bool baytı 2: açık"),
        ("too_long", "garaj", g + _b(0xF1, 0) * 27, "62 bayt (> 60): BOZUK"),
        ("bounds_wide", "wide", MM.encode_settings(SV_SCHEMAS["wide"], {1: 32767, 2: -32768, 3: -100, 4: 0, 5: -1,
                                                                        7: 2000, 12: 0, 15: 32767}),
         "8 int alan, 25 bayt: 16 bitin iki ucu ve her alanın öbür sınırı"),
        ("wide_defaults", "wide", None, "değer yok: ızgara dışı varsayılan (3) dahil aynen"),
        ("wide_clamp", "wide", _b(1, 0x42, 2, 0, 0x52, 0, 0, 0x72, 0xE7, 0x03, 0xC2, 0, 1, 0xF2, 0xFF, 0x00),
         "4: 2 -> 1, 5: 0 -> -1, 7: 999 -> 1000, 12: 256 -> 255, 15: 255 -> 256"),
        ("six_values", "six", _b(1, 0x91, 1, 0xA3, 5, 0xB3, 4), "6 seçenekte 5, 5 seçenekte 4 (sınırlar)"),
        ("six_clamp", "six", _b(1, 0xA3, 6, 0xB3, 5), "6 seçenekte 6 -> 5, 5 seçenekte 5 -> 4"),
        ("empty_schema", "empty", g, "şemasız mod: değerler yok sayılır, sonuç boş"),
    ]


def settings_encode_cases() -> list[tuple]:
    """(ad, şema, girdi değerleri {id: değer}, açıklama). Değerler JSON'da da taşınabilir türlerdir."""
    return [
        ("defaults", "garaj", {}, "değer verilmezse varsayılanlar; şemanın bütün alanları yazılır"),
        ("values", "garaj", {1: False, 2: 90, 3: 1}, "üç alan"),
        ("partial", "garaj", {2: 300}, "verilmeyen alanlar varsayılan"),
        ("clamp", "garaj", {2: 700, 3: 5}, "int max'a, choice son seçeneğe çekilir"),
        ("clamp_low", "garaj", {2: -30, 3: -1}, "int min'e, choice ilk seçeneğe çekilir"),
        ("wrong_type", "garaj", {1: 1, 2: True, 3: "1"}, "yanlış tür (bool alana sayı, int alana bool, choice alana yazı): varsayılan"),
        ("wrong_type_float", "garaj", {2: 1.5, 3: None}, "kesirli sayı ve null: varsayılan"),
        ("unknown_id", "garaj", {9: 1, 15: True}, "şemada olmayan id yok sayılır"),
        ("off_grid", "garaj", {2: 95}, "adım ızgarasına oturtulmaz"),
        ("bounds_wide", "wide", {1: -32768, 2: 32767, 3: 100, 4: 1, 5: -5, 7: 1750, 12: 128, 15: 512},
         "8 int alan, 25 bayt; eksi sayılar ikiye tümleyen LE"),
        ("six", "six", {9: True, 10: 3, 11: 4}, "bool ve iki choice"),
        ("empty_schema", "empty", {1: True}, "şemasız: yalnız biçim baytı"),
    ]


SV_LEGEND = {
    "types": "tür kodları: alan başı baytı id << 4 | kod. 0 ve 4..15 tanımsız (BOZUK).",
    "schemas": "şemalar, manifestteki settings'in okuyucu yolundan geçmiş tek biçimi (Dart ModSetting listesi).",
    "decode": "schema: şemanın adı. data: 6. anahtardaki baytlar (onaltılık) ya da null (anahtar yok, 'Y' 'G' -). ok: yapı "
              "sağlam mı (false: BOZUK, bütün değerler varsayılan). fields: şemasız yapı çözümü {id: [tür kodu, değer]} "
              "(bool 0/1, int işaretli, choice sıra; C settings.h mod_setting bunu verir) ya da BOZUK ise null. values: "
              "uygulamanın ve C'nin türlü yardımcılarının (mod_setting_bool/int/choice) sonucu {id: değer}: bool true/false, "
              "int min..max'a çekilmiş, choice son seçeneğe çekilmiş; eksik alan ya da tür tutmuyorsa varsayılan. "
              "note: açıklama.",
    "encode": "values: kodlayıcının girdisi {id: değer} (yanlış türler bilerek var). data: 'Y' 'S' yükü (onaltılık). "
              "decoded: data'nın çözümü (decode kuralı).",
}
SV_ABOUT = ("Ortak ayar değeri vektörleri (Faz 8, Görev 8.3). ota/app_vectors.py --settings-json üretir; elle değiştirme. "
            "Kural watch/ota/modmanifest.py (encode_settings, decode_settings, setting_fields); C eşi "
            "watch/modules/sdk/settings.h (test_modules.c bu vektörlerin C halini, --settings-c, kullanır).")


def _jv(d: dict) -> dict:
    return {str(k): v for k, v in d.items()}


def settings_vectors() -> dict:
    """Bütün ayar vektörleri; beklentiler modmanifest'ten, birkaç sabit beklenti elle denetlenir (kayma olursa üretim durur)."""
    sch = SV_SCHEMAS
    dec = []
    for name, s, data, note in settings_decode_cases():
        f = MM.setting_fields(data)
        dec.append({"name": name, "schema": s, "data": None if data is None else data.hex(), "ok": f is not None,
                    "fields": None if f is None else {str(k): list(v) for k, v in f.items()},
                    "values": _jv(MM.decode_settings(sch[s], data)), "note": note})
    enc = []
    for name, s, vals, note in settings_encode_cases():
        b = MM.encode_settings(sch[s], vals)
        enc.append({"name": name, "schema": s, "values": _jv(vals), "data": b.hex(),
                    "decoded": _jv(MM.decode_settings(sch[s], b)), "note": note})
    by = {e["name"]: e for e in dec}
    fixed = {"valid": {"1": False, "2": 90, "3": 1}, "absent": {"1": True, "2": 120, "3": 0},
             "bad_format": {"1": True, "2": 120, "3": 0}, "missing_field": {"1": False, "2": 120, "3": 0},
             "unknown_field": {"1": False, "2": 90, "3": 1}, "extra_byte": {"1": True, "2": 120, "3": 0},
             "type_mismatch": {"1": True, "2": 90, "3": 0}, "int_clamp_high": {"1": True, "2": 600, "3": 0},
             "choice_clamp": {"1": True, "2": 120, "3": 1}, "empty_schema": {}}
    for k, want in fixed.items():
        if by[k]["values"] != want:
            sys.exit(f"ayar vektörü {k}: beklenen {want!r}, modmanifest {by[k]['values']!r}")
    e0 = {e["name"]: e for e in enc}
    if e0["values"]["data"] != SV_GOOD.hex() or len(bytes.fromhex(e0["bounds_wide"]["data"])) != 25:
        sys.exit("ayar vektörü: kodlama sabit baytlardan ayrıştı")
    return {"about": SV_ABOUT, "legend": SV_LEGEND, "format": MM.SETTINGS_FORMAT, "max": MM.SETTINGS_STORE_MAX,
            "types": dict(MM.SETTING_TYPES), "schemas": sch, "decode": dec, "encode": enc}


def to_settings_json() -> str:
    return json.dumps(settings_vectors(), indent=1, sort_keys=False) + "\n"


SV_DEF_OTHER = -9                            # şemada olmayan id sorusunun def'i (C'de değer yoksa bu döner)


def settings_c_queries() -> list[tuple]:
    """C sorusu: (durum sırası, id, tür kodu (0: şemada yok, yalnız mod_setting), def, min, max, seçenek sayısı,
    mod_setting beklentisi, türlü yardımcının beklentisi). Şemanın her alanı, verideki şemada olmayan id'ler ve 0, 16."""
    q = []
    for c, (name, s, data, _note) in enumerate(settings_decode_cases()):
        vals = MM.decode_settings(SV_SCHEMAS[s], data)
        ids = set()
        for f in SV_SCHEMAS[s]:
            t = MM.SETTING_TYPES[f["type"]]
            d = int(f["default"])
            lo, hi = (f["min"], f["max"]) if t == 2 else (0, 0)
            n = len(f["options"]) if t == 3 else 0
            q.append((c, f["id"], t, d, lo, hi, n, MM.setting_value(data, f["id"], d), int(vals[f["id"]])))
            ids.add(f["id"])
        extra = sorted(set((MM.setting_fields(data) or {})) - ids) + [0, 16]
        for sid in extra:
            q.append((c, sid, 0, SV_DEF_OTHER, 0, 0, 0, MM.setting_value(data, sid, SV_DEF_OTHER), 0))
    return q


def to_settings_c() -> str:
    """test_modules.c için (modules/build/settings_vectors.h, git dışı): durumların baytları ve sorular."""
    cases = settings_decode_cases()
    s = "/* make modules-test üretir (ota/app_vectors.py --settings-c): ortak ayar değeri vektörleri. Elle değiştirme. */\n"
    for i, (_n, _s, data, _note) in enumerate(cases):
        s += c_bytes(f"SETV_DATA_{i}", data or b"")
    s += "typedef struct { const char *name; const uint8_t *data; int len; } SetVec;   /* len -1: anahtar yok */\n"
    s += f"#define SETV_N {len(cases)}\nstatic const SetVec SETV[SETV_N] = {{\n"
    for i, (name, _s, data, _note) in enumerate(cases):
        s += f'    {{ "{name}", SETV_DATA_{i}, {-1 if data is None else len(data)} }},\n'
    s += "};\n"
    q = settings_c_queries()
    s += "typedef struct { int vec, id, type, def, min, max, n, raw, typed; } SetQ;\n"
    s += f"#define SETQ_N {len(q)}\nstatic const SetQ SETQ[SETQ_N] = {{\n"
    s += "".join("    { " + ", ".join(str(x) for x in e) + " },\n" for e in q) + "};\n"
    return s


def main():
    modes = {"--json": to_json, "--c": to_c, "--manifest-json": to_manifest_json, "--settings-json": to_settings_json,
             "--settings-c": to_settings_c}
    if len(sys.argv) != 3 or sys.argv[1] not in modes:
        sys.exit(__doc__)
    out = Path(sys.argv[2])
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(modes[sys.argv[1]]())


if __name__ == "__main__":
    main()
