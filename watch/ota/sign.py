#!/usr/bin/env python3
"""BLE91 imza aracı (Ed25519, RFC 8032). Ek paket gerektirmez.

  keygen            İmza anahtarı üretir (varsa dokunmaz) ve açık anahtarı çekirdeğe yazar
  pubkey            Açık anahtarı firmware/src/core/pubkey.h dosyasına yeniden yazar
  sign BIN          BIN.ticket üretir: çekirdek, güncelleme moduna yalnız bu biletle geçer
  sign BIN --restore --hw 1.5
                    Bizim olmayan bir görüntü (resmi firmware) için geri dönüş bileti
  verify BIN        BIN.ticket bu görüntüye ve açık anahtara uyuyor mu
  sign-module ROM   ROM.ticket (modül bileti) ve ROM'un yanında .romod (bilet + görüntü) üretir
  verify-module F   .romod ya da ROM + ROM.ticket uyuyor mu; açık modülde mod bilgisini (manifest) de yazar
  author-keygen YOL       Yazar anahtarı üretir (başka bir yazar ya da biz, kendi modülü için; çekirdeğin anahtarı değil)
  sign-module-open ROM --key YOL
                    Açık modül bileti (144 bayt, yazarın anahtarıyla): saat yalnız kullanıcı parmak izini görüp A'ya basınca kurar.
                    Görüntüde manifest varsa (build.py --author, manifest.json) geçersizse ya da yazar adı BLE91 ise imzalamaz
  sign-app-update APK --version X.Y.Z [--mac] [--out YOL]
                    Uygulama güncellemesinin bilgi dosyası (ble91-update.json): sürüm, boyut, SHA-256 ve imza.
                    Yayına APK ile birlikte konur; uygulama yalnız bu imza tutarsa indirir (app/lib/app/app_update.dart)
  selftest          RFC 8032 test vektörleri

Özel anahtar: ~/.config/ble91/signing.key (BLE91_KEY ile değiştirilebilir). Proje klasörünün
dışındadır; hiçbir repoya, uygulamaya ya da sunucuya konmaz. Kaybolursa saate Bluetooth komutuyla
güncelleme yapılamaz.

Bilet (112 bayt): "ROT1" | kart sürümü (2) | bayraklar (1) | 0 | zaman u32 | boyut u32 | SHA-256 (32) | imza (64).
İmza ilk 48 baytın üstündedir. Zaman, bizim görüntülerde görüntünün derleme zamanıdır: çekirdek yalnız
kendi derleme zamanından yeni bileti kabul eder, yani bir bilet kurulduktan sonra yeniden kullanılamaz.

Modül bileti (112 bayt): "ROM1" | kimlik (1) | API (1) | bayraklar (1) | 0 | zaman u32 | boyut u32 | SHA-256 (32) |
imza (64); core/module.h. Zaman imzalama anıdır: saat kurulu sürümden eski bileti kabul etmez.
Açık modül bileti (144 bayt): "ROM2" | … | SHA-256 (32) | yazar açık anahtarı (32) | imza (64); imza ilk 80 baytın üstünde, yazarın anahtarıyla.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
import re
import struct
import sys
import time
from pathlib import Path

import modmanifest as MM   # manifest kuralları tek kaynak (aynı klasör)

HERE = Path(__file__).resolve().parent
KEY_FILE = Path(os.environ.get("BLE91_KEY", Path.home() / ".config" / "ble91" / "signing.key"))
PUB_HEADER = HERE.parent / "firmware" / "src" / "core" / "pubkey.h"
TICKET_MAGIC = b"ROT1"
BUILD_MAGIC = b"ROBT\xA5\x5A\x01\x00"      # görüntünün içinde: ardından derleme zamanı u32, kart sürümü (2 bayt)
TICKET_LEN = 112
FLAG_RESTORE = 1

# ---------------------------------------------------------------- Ed25519 (RFC 8032, bölüm 6'daki başvuru kodu)
p = 2**255 - 19
L = 2**252 + 27742317777372353535851937790883648493
d = -121665 * pow(121666, p - 2, p) % p
SQRT_M1 = pow(2, (p - 1) // 4, p)


def _sha512(b: bytes) -> bytes:
    return hashlib.sha512(b).digest()


def _add(P, Q):
    A, B = (P[1] - P[0]) * (Q[1] - Q[0]) % p, (P[1] + P[0]) * (Q[1] + Q[0]) % p
    C, D = 2 * P[3] * Q[3] * d % p, 2 * P[2] * Q[2] % p
    E, F, G, H = B - A, D - C, D + C, B + A
    return (E * F % p, G * H % p, F * G % p, E * H % p)


def _mul(s, P):
    Q = (0, 1, 1, 0)
    while s > 0:
        if s & 1:
            Q = _add(Q, P)
        P = _add(P, P)
        s >>= 1
    return Q


def _recover_x(y, sign):
    if y >= p:
        return None
    x2 = (y * y - 1) * pow(d * y * y + 1, p - 2, p) % p
    if x2 == 0:
        return None if sign else 0
    x = pow(x2, (p + 3) // 8, p)
    if (x * x - x2) % p != 0:
        x = x * SQRT_M1 % p
    if (x * x - x2) % p != 0:
        return None
    if (x & 1) != sign:
        x = p - x
    return x


_gy = 4 * pow(5, p - 2, p) % p
_gx = _recover_x(_gy, 0)
G = (_gx, _gy, 1, _gx * _gy % p)


def _compress(P):
    zinv = pow(P[2], p - 2, p)
    x, y = P[0] * zinv % p, P[1] * zinv % p
    return int.to_bytes(y | ((x & 1) << 255), 32, "little")


def _decompress(s: bytes):
    y = int.from_bytes(s, "little")
    sign = y >> 255
    y &= (1 << 255) - 1
    x = _recover_x(y, sign)
    return None if x is None else (x, y, 1, x * y % p)


def _expand(secret: bytes):
    h = _sha512(secret)
    a = int.from_bytes(h[:32], "little")
    a &= (1 << 254) - 8
    a |= 1 << 254
    return a, h[32:]


def public_key(secret: bytes) -> bytes:
    a, _ = _expand(secret)
    return _compress(_mul(a, G))


def sign(secret: bytes, msg: bytes) -> bytes:
    a, prefix = _expand(secret)
    A = _compress(_mul(a, G))
    r = int.from_bytes(_sha512(prefix + msg), "little") % L
    Rs = _compress(_mul(r, G))
    h = int.from_bytes(_sha512(Rs + A + msg), "little") % L
    return Rs + int.to_bytes((r + h * a) % L, 32, "little")


def verify(public: bytes, msg: bytes, sig: bytes) -> bool:
    if len(public) != 32 or len(sig) != 64:
        return False
    A, R = _decompress(public), _decompress(sig[:32])
    s = int.from_bytes(sig[32:], "little")
    if A is None or R is None or s >= L:
        return False
    h = int.from_bytes(_sha512(sig[:32] + public + msg), "little") % L
    left, right = _mul(s, G), _add(R, _mul(h, A))
    return (left[0] * right[2] - right[0] * left[2]) % p == 0 and (left[1] * right[2] - right[1] * left[2]) % p == 0


RFC_VECTORS = [  # (gizli, açık, mesaj, imza), RFC 8032 bölüm 7.1
    ("9d61b19deffd5a60ba844af492ec2cc44449c5697b326919703bac031cae7f60",
     "d75a980182b10ab7d54bfed3c964073a0ee172f3daa62325af021a68f707511a", "",
     "e5564300c360ac729086e2cc806e828a84877f1eb8e5d974d873e065224901555fb8821590a33bacc61e39701cf9b46bd25bf5f0595bbe24655141438e7a100b"),
    ("4ccd089b28ff96da9db6c346ec114e0f5b8a319f35aba624da8cf6ed4fb8a6fb",
     "3d4017c3e843895a92b70aa74d1b7ebc9c982ccf2ec4968cc0cd55f12af4660c", "72",
     "92a009a9f0d4cab8720e820b5f642540a2b27b5416503f8fb3762223ebdb69da085ac1e43e15996e458f3613d0f11d8c387b2eaeb4302aeeb00d291612bb0c00"),
    ("c5aa8df43f9f837bedb7442f31dcb7b166d38535076f094b85ce3a2e0b4458f7",
     "fc51cd8e6218a1a38da47ed00230f0580816ed13ba3303ac5deb911548908025", "af82",
     "6291d657deec24024827e69c3abe01a30ce548a284743a445e3680d7db5ac3ac18ff9b538d16f290ae67f760984dc6594a7c15e9716ed28dc027beceea1ec40a"),
]


def selftest() -> bool:
    ok = True
    for sk, pk, msg, sig in RFC_VECTORS:
        sk, pk, msg, sig = (bytes.fromhex(x) for x in (sk, pk, msg, sig))
        ok &= public_key(sk) == pk and sign(sk, msg) == sig and verify(pk, msg, sig)
        ok &= not verify(pk, msg + b"x", sig)
    return ok


# ---------------------------------------------------------------- anahtar ve bilet
def load_key() -> bytes:
    if not KEY_FILE.exists():
        sys.exit(f"İmza anahtarı yok: {KEY_FILE}\nÖnce: sign.py keygen")
    secret = bytes.fromhex(KEY_FILE.read_text().strip())
    if len(secret) != 32:
        sys.exit(f"Anahtar dosyası bozuk: {KEY_FILE}")
    return secret


def write_pub_header(public: bytes):
    rows = [", ".join(f"0x{b:02X}" for b in public[i:i + 8]) for i in range(0, 32, 8)]
    PUB_HEADER.write_text(
        "/* İmza açık anahtarı (Ed25519). ota/sign.py üretir; elle değiştirme.\n"
        "   Özel anahtar proje klasörünün dışındadır, hiçbir yere konmaz. */\n"
        "#ifndef CORE_PUBKEY_H\n#define CORE_PUBKEY_H\n#include <stdint.h>\n"
        "static const uint8_t SIGN_PUBKEY[32] = {\n    " + ",\n    ".join(rows) + "\n};\n#endif\n")


def build_info(image: bytes):
    """(derleme zamanı, (kart büyük, kart küçük)) ya da None: bizim görüntü değil."""
    i = image.find(BUILD_MAGIC)
    if i < 0 or image.find(BUILD_MAGIC, i + 1) >= 0 or i + 15 > len(image):
        return None
    t, a, b, op = struct.unpack_from("<IBBB", image, i + 8)
    return t, (a, b), op


def make_ticket(secret: bytes, image: bytes, hw, when: int, flags: int) -> bytes:
    body = TICKET_MAGIC + bytes([hw[0], hw[1], flags, 0]) + struct.pack("<II", when, len(image)) + hashlib.sha256(image).digest()
    return body + sign(secret, body)


def parse_ticket(t: bytes):
    if len(t) != TICKET_LEN or t[:4] != TICKET_MAGIC:
        return None
    when, size = struct.unpack_from("<II", t, 8)
    return {"hw": (t[4], t[5]), "flags": t[6], "time": when, "size": size, "sha": t[16:48], "body": t[:48], "sig": t[48:]}


def check_ticket(ticket: bytes, image: bytes, public: bytes) -> list[str]:
    """Bilet bu görüntüye uyuyor mu. Boş liste: uyuyor."""
    t = parse_ticket(ticket)
    if not t:
        return ["bilet biçimi yanlış"]
    bad = []
    if not verify(public, t["body"], t["sig"]):
        bad.append("imza tutmuyor")
    if t["size"] != len(image) or t["sha"] != hashlib.sha256(image).digest():
        bad.append("bilet başka bir görüntü için")
    info = build_info(image)
    if info and (info[0] != t["time"] or info[1] != t["hw"]):
        bad.append("bilet ile görüntünün derleme zamanı ya da kart sürümü farklı")
    if not info and not t["flags"] & FLAG_RESTORE:
        bad.append("bizim olmayan görüntü, ama bilet geri dönüş bileti değil")
    return bad


MOD_MAGIC = b"ROM1"


def make_module_ticket(secret: bytes, rom: bytes, when: int) -> bytes:
    if len(rom) < 40 or rom[:4] != MOD_MAGIC or len(rom) % 8 or len(rom) > 0x4000:
        sys.exit("Modül görüntüsü değil (modules/build.py ile derle)")
    mid, api, flags = rom[4], rom[5], rom[6]
    body = MOD_MAGIC + bytes([mid, api, flags, 0]) + struct.pack("<II", when, len(rom)) + hashlib.sha256(rom).digest()
    return body + sign(secret, body)


def check_module(ticket: bytes, rom: bytes, public: bytes) -> list[str]:
    if len(ticket) != TICKET_LEN or ticket[:4] != MOD_MAGIC:
        return ["modül bileti biçimi yanlış"]
    bad = []
    if not verify(public, ticket[:48], ticket[48:]):
        bad.append("imza tutmuyor")
    size = struct.unpack_from("<I", ticket, 12)[0]
    if size != len(rom) or ticket[16:48] != hashlib.sha256(rom).digest():
        bad.append("bilet başka bir görüntü için")
    if len(rom) >= 6 and (ticket[4] != rom[4] or ticket[5] != rom[5]):
        bad.append("kimlik ya da API görüntüdekiyle farklı")
    return bad


OPEN_MAGIC = b"ROM2"
OPEN_TICKET_LEN = 144
FP_ALPHA = "012345689CEGHhnr"      # saatin ana satırının 6 hanesinde aynı ve ayırt edilir çizilen 16 karakter (core/module.c)
UID_OURS_MASK, UID_OURS = 0xFFFF0000, 0x42390000   # bizim modüllerin uid ad alanı (core/module.h): açık bilet alamaz


def fingerprint(public: bytes) -> str:
    """Yazar parmak izi: SHA-256(açık anahtar)'ın ilk 6 baytı, yarım bayt başına bir karakter (12). Saat iki sayfada gösterir."""
    h = hashlib.sha256(public).digest()
    return "".join(FP_ALPHA[b >> 4] + FP_ALPHA[b & 15] for b in h[:6])


def fingerprint_text(public: bytes) -> str:
    f = fingerprint(public)
    return f"{f[:6]} {f[6:]}"


def fingerprint_full(public: bytes) -> str:
    """Tam parmak izi: SHA-256(açık anahtar), 64 onaltılık hane, dörderli gruplar boşlukla. Saatte yalnız ilk 12 karakter görünür;
    bu, yazarın duyurabileceği ve kullanıcının uygulamada karşılaştırabileceği tam değerdir."""
    h = hashlib.sha256(public).hexdigest()
    return " ".join(h[i:i + 4] for i in range(0, 64, 4))


def author_tag(public: bytes) -> bytes:
    """Yuva kaydındaki yazar etiketi: SHA-256(açık anahtar)'ın ilk 8 baytı (core/module.c mod_author_tag)."""
    return hashlib.sha256(public).digest()[:8]


def load_author_key(path: Path) -> bytes:
    """Yazarın özel anahtarı yalnız verilen dosyadan okunur. Çekirdeğin imza anahtarının yolu okunmadan reddedilir."""
    if path.expanduser().resolve() == KEY_FILE.expanduser().resolve():
        sys.exit("Bu çekirdeğin imza anahtarı: açık bilet yazarın kendi anahtarıyla imzalanır (sign.py author-keygen)")
    if not path.exists():
        sys.exit(f"Yazar anahtarı yok: {path}\nÖnce: sign.py author-keygen {path}")
    try:
        secret = bytes.fromhex(path.read_text().strip())
    except ValueError:
        secret = b""
    if len(secret) != 32:
        sys.exit(f"Yazar anahtarı bozuk: {path}")
    return secret


def make_open_ticket(secret: bytes, rom: bytes, when: int) -> bytes:
    """Açık modül bileti (144 bayt): "ROM2" | kimlik | API | bayraklar | 0 | zaman u32 | boyut u32 | SHA-256 (32) |
    yazar açık anahtarı (32) | imza (64). İmza ilk 80 baytın üstündedir, yazarın anahtarıyla (core/module.h)."""
    if len(rom) < 48 or rom[:4] != MOD_MAGIC or len(rom) % 8 or len(rom) > 0x4000:
        sys.exit("Modül görüntüsü değil (modules/build.py --author ile derle)")
    if rom[5] != 2:
        sys.exit("Açık bilet yalnız API 2 (konum bağımsız) görüntü içindir")
    uid = struct.unpack_from("<I", rom, 44)[0]
    if uid == 0 or uid & UID_OURS_MASK == UID_OURS:
        sys.exit(f"uid 0x{uid:08X}: 0 olamaz, 0x4239xxxx bizim modüllere ayrılmış")
    public = public_key(secret)
    if public == public_from_header():
        sys.exit("Bu çekirdeğin imza anahtarı: açık bilet yazarın kendi anahtarıyla imzalanır")
    body = (OPEN_MAGIC + bytes([rom[4], rom[5], rom[6], 0]) + struct.pack("<II", when, len(rom))
            + hashlib.sha256(rom).digest() + public)
    return body + sign(secret, body)


def pk_ok(public: bytes) -> bool:
    """Çekirdeğin ed25519_pk_ok'u (core/ed25519.c): anahtar çözülebiliyor ve küçük mertebeli değilse (8·A özdeşlik değil) True.
    Küçük mertebeli anahtarla herkes her mesaja geçerli imza üretebilir."""
    A = _decompress(public) if len(public) == 32 else None
    if A is None:
        return False
    Q = _mul(8, A)
    return not (Q[0] % p == 0 and (Q[1] - Q[2]) % p == 0)          # özdeşlik: X = 0, Y = Z


def check_open_module(ticket: bytes, rom: bytes, ours: bytes) -> list[str]:
    """Açık bilet bu görüntüye uyuyor mu (imza bilet içindeki anahtarla) ve çekirdek onu kabul eder mi (zayıf anahtar,
    uid ad alanı: core/module.c ile aynı kurallar). Boş liste: uyuyor."""
    if len(ticket) != OPEN_TICKET_LEN or ticket[:4] != OPEN_MAGIC:
        return ["açık modül bileti biçimi yanlış"]
    bad = []
    public = ticket[48:80]
    if ticket[4] >= 16:
        bad.append("kimlik 0..15 değil")
    sz = struct.unpack_from("<I", ticket, 12)[0]
    if sz < 48 or sz > 0x4000 or sz % 8:
        bad.append(f"boyut {sz}: 48..16384 arası, 8'in katı olmalı")
    if public == ours:
        bad.append("bilette çekirdeğin anahtarı var")
    if not pk_ok(public):
        bad.append("yazar anahtarı zayıf (küçük mertebeli ya da eğride değil)")
    if len(rom) >= 48:
        uid = struct.unpack_from("<I", rom, 44)[0]
        if uid == 0 or uid & UID_OURS_MASK == UID_OURS:
            bad.append(f"uid 0x{uid:08X}: 0 olamaz, 0x4239xxxx bizim modüllere ayrılmış")
    if not verify(public, ticket[:80], ticket[80:]):
        bad.append("imza tutmuyor")
    size = struct.unpack_from("<I", ticket, 12)[0]
    if size != len(rom) or ticket[16:48] != hashlib.sha256(rom).digest():
        bad.append("bilet başka bir görüntü için")
    if len(rom) >= 6 and (ticket[4] != rom[4] or ticket[5] != rom[5] or ticket[5] != 2):
        bad.append("kimlik ya da API görüntüdekiyle farklı (açık bilet API 2 ister)")
    return bad


def manifest_problems(rom: bytes) -> list[str]:
    """sign-module-open: görüntüdeki manifest (rsv biti kuruluysa) build.py'nin yazacağı gibi mi. Boş liste: blok yok ya
    da geçerli. modmanifest.locate + reserved_author + validate (katı yol) + tek biçim + read (okuyucu yolu: uygulamanın
    kararı, kimlik başlıkla aynı). Modül görüntüsü değilse boş (make_open_ticket reddeder). İletiler terminal güvenli."""
    if len(rom) < MM.HEADER2_LEN or rom[:4] != MOD_MAGIC or rom[5] != 2 or not rom[7] & MM.RSV_MANIFEST:
        return []
    loc = MM.locate(rom)
    if loc is None:
        return ["manifest biti kurulu ama manifest bloğu bulunamadı (BMF1, biçim, boy ya da dolgu tutmuyor)"]
    lay = MM.layout_problems(rom)                  # blok yerleşim kuralı build.py ile tek: modmanifest.layout_problems
    if lay:
        return lay
    start, n = loc
    js = bytes(rom[start:start + n])
    try:
        m = MM.loads(js)
    except MM.ManifestError as e:
        return [f"manifest okunamadı ({e.code}): {MM.printable(e)}"]
    if MM.reserved_author(m.get("author")):
        return ["yazar adı BLE91 ayrılmış (benzer yazımlar dahil); başka bir yazar adı seç"]
    try:
        v = MM.validate(m)
    except MM.ManifestError as e:
        return [f"manifest geçersiz ({e.code}): {MM.printable(e)}"]
    bad = []
    if MM.canonical(v) != js:
        bad.append("manifest tek biçimde değil (build.py --author ile yeniden derle)")
    r = MM.read(rom)
    if r["status"] != "valid":
        bad.append(f"uygulama manifesti okuyamaz ({r['code']}, {MM.printable(r['field'])}): kimlik başlıkla aynı olmalı")
    return bad


KEY_NAMES = {"A": "A", "L": "L", "A_LONG": "A uzun", "L_LONG": "L uzun"}


def _langs(d: dict) -> str:
    """Dil nesnesi: "en metni (tr: ...; de: ...)"."""
    rest = "; ".join(f"{k}: {MM.printable(v)}" for k, v in d.items() if k != "en")
    return MM.printable(d["en"]) + (f" ({rest})" if rest else "")


def manifest_lines(rom: bytes) -> tuple[list[str], bool]:
    """verify-module dökümü: uygulamanın göreceği (okuyucu yolu, modmanifest.read). Yalnız bilinen alanlar, terminal
    güvenli (bilinmeyen üst alanlar hiç yazılmaz). (satırlar, uygulama kurmaz mı: yazar adı ayrılmış)."""
    r = MM.read(rom)
    if r is None:
        if len(rom) >= 8 and rom[7] & MM.RSV_MANIFEST:
            return ["Mod bilgisi: manifest biti kurulu ama blok okunamadı; uygulama yok sayar"], False
        return [], False
    if r["status"] == "reserved":
        start, n = MM.locate(rom)                  # ayrılmış sonuç manifest taşımaz: reddedilen ham adı bloktan oku
        raw = MM.loads(bytes(rom[start:start + n])).get("author")
        return ["Mod bilgisi: yazar adı BLE91 ayrılmış; uygulama bu dosyayı kurmaz",
                f"  Yazar adı: {MM.printable(raw)}"], True
    if r["status"] != "valid":
        return [f"Mod bilgisi okunamadı ({r['code']}, {MM.printable(r['field'])}); uygulama yok sayar, kurulum serbest"], False
    m, P = r["manifest"], MM.printable
    out = ["Mod bilgisi (manifest):"]
    if "name" in m:
        out += [f"  Mod adı ({k}): {P(v)}" for k, v in m["name"].items()]
    else:
        out.append("  Mod adı: yok (uygulama saatteki iki harfi gösterir)")
    out.append(f"  Yazar adı: {P(m['author'])}")
    if "github" in m:
        out.append(f"  GitHub adı: {P(m['github'])}")
    if "version" in m:
        out.append(f"  Sürüm: {P(m['version'])}")
    out.append(f"  Kimlik: uid 0x{m['uid']:08X}, saatteki ad \"{P(m['label'])}\", tercih yuvası {m['slot']}, bayrak {m['flags']}")
    if "min_kernel" in m:
        out.append(f"  En düşük çekirdek: {P(m['min_kernel'])}")
    out += [f"  Açıklama ({k}): {P(v)}" for k, v in m.get("about", {}).items()]
    if "keys" in m:
        out.append("  Saatte ne yapar:")
        out += [f"    {KEY_NAMES[row['key']]}: {_langs(row['text'])}" for row in m["keys"]]
    if r["settings_dropped"]:
        out.append("  Ayarlar: bozuk; uygulama ayar bölümünü yok sayar")
    elif m.get("settings"):
        out.append("  Ayarlar:")
        for s in m["settings"]:
            d = s["default"]
            if s["type"] == "bool":
                what = f"açık / kapalı, varsayılan {'açık' if d else 'kapalı'}"
            elif s["type"] == "int":
                unit = f" {_langs(s['unit'])}" if "unit" in s else ""
                what = f"{s['min']}..{s['max']}, adım {s['step']}{unit}, varsayılan {d}"
            else:
                opts = s["options"]
                what = f"seçenekler {' | '.join(_langs(o) for o in opts)}, varsayılan {d} ({P(opts[d]['en'])})"
            out.append(f"    {s['id']}. {_langs(s['label'])}: {what}")
    return out, False


UPDATE_LABEL = b"BLE91 app update 1\n"      # imzayı bilet imzalarından ayırır; app_update.dart kUpdateLabel ile aynı


def make_app_update(secret: bytes, apk: bytes, name: str, version: str, mac: bool = False) -> str:
    """Uygulama güncellemesinin bilgi dosyası. Kurallar app_update.dart AppRelease.parse ile aynı."""
    if not re.fullmatch(r"\d{1,4}\.\d{1,4}\.\d{1,4}", version):
        raise ValueError(f"sürüm X.Y.Z olmalı: {version}")
    if name != f"BLE91-{version}.apk":
        raise ValueError(f"dosyanın adı BLE91-{version}.apk olmalı: {name}")
    if apk[:4] != b"PK\x03\x04" or len(apk) > 200 * 1024 * 1024:
        raise ValueError("dosya APK değil ya da 200 MB'tan büyük")
    payload = json.dumps({"format": 1, "version": version, "android": {"file": name, "size": len(apk), "sha256": hashlib.sha256(apk).hexdigest()},
                          "mac": mac}, separators=(",", ":"))
    return json.dumps({"payload": payload, "signature": sign(secret, UPDATE_LABEL + payload.encode()).hex()}, indent=1) + "\n"


def public_from_header() -> bytes:
    import re
    return bytes(int(x, 16) for x in re.findall(r"0x([0-9A-Fa-f]{2})", PUB_HEADER.read_text().split("{", 1)[1]))


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="cmd", required=True)
    for n in ("keygen", "pubkey", "selftest"):
        sub.add_parser(n)
    s = sub.add_parser("sign"); s.add_argument("bin", type=Path)
    s.add_argument("--restore", action="store_true"); s.add_argument("--hw")
    s.add_argument("--dev", action="store_true", help="doğrulamasız komut içeren test yapısını da imzala")
    v = sub.add_parser("verify"); v.add_argument("bin", type=Path)
    sm = sub.add_parser("sign-module"); sm.add_argument("rom", type=Path)
    vm = sub.add_parser("verify-module"); vm.add_argument("file", type=Path)
    so = sub.add_parser("sign-module-open"); so.add_argument("rom", type=Path); so.add_argument("--key", type=Path, required=True)
    au = sub.add_parser("sign-app-update"); au.add_argument("apk", type=Path); au.add_argument("--version", required=True)
    au.add_argument("--mac", action="store_true", help="yayında Mac sürümü de var"); au.add_argument("--out", type=Path)
    ak = sub.add_parser("author-keygen"); ak.add_argument("path", type=Path)
    a = ap.parse_args()

    if a.cmd == "selftest":
        ok = selftest()
        print("RFC 8032 vektörleri:", "tamam" if ok else "HATA")
        sys.exit(0 if ok else 1)
    if a.cmd == "keygen":
        if KEY_FILE.exists():
            print(f"Anahtar zaten var, dokunulmadı: {KEY_FILE}")
        else:
            KEY_FILE.parent.mkdir(parents=True, exist_ok=True)
            os.chmod(KEY_FILE.parent, 0o700)
            fd = os.open(KEY_FILE, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
            with os.fdopen(fd, "w") as f:
                f.write(os.urandom(32).hex() + "\n")
            print(f"Anahtar üretildi: {KEY_FILE} (yalnız sen okuyabilirsin). Yedeğini al.")
        write_pub_header(public_key(load_key()))
        print(f"Açık anahtar yazıldı: {PUB_HEADER}")
    elif a.cmd == "pubkey":
        write_pub_header(public_key(load_key()))
        print(f"Açık anahtar yazıldı: {PUB_HEADER}")
    elif a.cmd == "sign":
        image = a.bin.read_bytes()
        info = build_info(image)
        if info and info[2] and not a.dev:
            sys.exit("Bu bir test yapısı (doğrulamasız komut açık): imzalanmadı. Bilerek imzalamak için --dev")
        if info and not a.restore:
            when, hw, flags = info[0], info[1], 0
        elif a.restore and a.hw:
            hw = tuple(int(x) for x in a.hw.split("."))[:2]
            when, flags = int(time.time()), FLAG_RESTORE
        else:
            sys.exit("Bu görüntüde derleme bilgisi yok. Resmi görüntü ise: --restore --hw 1.5")
        secret = load_key()
        ticket = make_ticket(secret, image, hw, when, flags)
        bad = check_ticket(ticket, image, public_key(secret))
        if bad:
            sys.exit("Üretilen bilet doğrulanamadı: " + "; ".join(bad))
        out = a.bin.with_name(a.bin.name + ".ticket")
        out.write_bytes(ticket)
        kind = "geri dönüş bileti" if flags else "bilet"
        print(f"{out.name}: {kind}, kart {hw[0]:02d}.{hw[1]:02d}, zaman {when}, {len(image)} bayt")
    elif a.cmd == "verify":
        ticket = a.bin.with_name(a.bin.name + ".ticket")
        if not ticket.exists():
            sys.exit(f"Bilet yok: {ticket.name}")
        bad = check_ticket(ticket.read_bytes(), a.bin.read_bytes(), public_from_header())
        if bad:
            sys.exit("Uymuyor: " + "; ".join(bad))
        print("Bilet bu görüntüye ve çekirdekteki açık anahtara uyuyor.")
    elif a.cmd == "sign-module":
        rom = a.rom.read_bytes()
        secret = load_key()
        ticket = make_module_ticket(secret, rom, int(time.time()))
        bad = check_module(ticket, rom, public_key(secret))
        if bad:
            sys.exit("Üretilen bilet doğrulanamadı: " + "; ".join(bad))
        a.rom.with_name(a.rom.name + ".ticket").write_bytes(ticket)
        bundle = a.rom.with_suffix(".romod")
        bundle.write_bytes(ticket + rom)
        print(f"{bundle.name}: modül {rom[4]}, {len(rom)} bayt, zaman {struct.unpack_from('<I', ticket, 8)[0]}")
    elif a.cmd == "sign-app-update":
        secret = load_key()
        try:
            text = make_app_update(secret, a.apk.read_bytes(), a.apk.name, a.version, a.mac)
        except ValueError as e:
            sys.exit(f"İmzalanmadı: {e}")
        out = a.out or a.apk.with_name("ble91-update.json")
        out.write_text(text)
        print(f"{out}: BLE91 {a.version}, {a.apk.name}")
    elif a.cmd == "author-keygen":
        path = a.path.expanduser()
        if path.resolve() == KEY_FILE.expanduser().resolve():
            sys.exit("Bu yol çekirdeğin imza anahtarına ayrılmış: yazar anahtarı başka bir yere")
        if path.exists():
            sys.exit(f"Dosya zaten var, dokunulmadı: {path}")
        path.parent.mkdir(parents=True, exist_ok=True)
        fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
        with os.fdopen(fd, "w") as f:
            f.write(os.urandom(32).hex() + "\n")
        print(f"Yazar anahtarı üretildi: {path} (yalnız sen okuyabilirsin; yedeğini al)")
        pub = public_key(load_author_key(path))
        print(f"Parmak izi: {fingerprint_text(pub)}")
        print(f"Tam parmak izi: {fingerprint_full(pub)}")
    elif a.cmd == "sign-module-open":
        rom = a.rom.read_bytes()
        bad = manifest_problems(rom)
        if bad:
            sys.exit("Manifest geçersiz, imzalanmadı: " + "; ".join(bad))
        secret = load_author_key(a.key)
        ticket = make_open_ticket(secret, rom, int(time.time()))
        bad = check_open_module(ticket, rom, public_from_header())
        if bad:
            sys.exit("Üretilen bilet doğrulanamadı: " + "; ".join(bad))
        a.rom.with_name(a.rom.name + ".ticket").write_bytes(ticket)
        bundle = a.rom.with_suffix(".romod")
        bundle.write_bytes(ticket + rom)
        uid = struct.unpack_from("<I", rom, 44)[0]
        print(f"{bundle.name}: açık modül, tercih yuvası {rom[4]}, {len(rom)} bayt, uid 0x{uid:08X}")
        print(f"Yazar parmak izi: {fingerprint_text(ticket[48:80])} (saatte aynısını gör, sonra kısa A)")
        print(f"Tam parmak izi: {fingerprint_full(ticket[48:80])}")
        lines, _ = manifest_lines(rom)
        if lines:
            print("\n".join(lines))
    elif a.cmd == "verify-module":
        data = a.file.read_bytes()
        if a.file.suffix == ".romod":
            tl = OPEN_TICKET_LEN if data[:4] == OPEN_MAGIC else TICKET_LEN
            ticket, rom = data[:tl], data[tl:]
        else:
            ticket, rom = a.file.with_name(a.file.name + ".ticket").read_bytes(), data
        if ticket[:4] == OPEN_MAGIC:
            bad = check_open_module(ticket, rom, public_from_header())
            if bad:
                sys.exit("Uymuyor: " + "; ".join(bad))
            print(f"Açık modül bileti bu görüntüye uyuyor. Yazar parmak izi: {fingerprint_text(ticket[48:80])}")
            print(f"Tam parmak izi: {fingerprint_full(ticket[48:80])}")
            lines, refuse = manifest_lines(rom)
            if lines:
                print("\n".join(lines))
            if refuse:
                sys.exit("Uygulama bu dosyayı kurmaz: yazar adı BLE91 ayrılmış")
        else:
            bad = check_module(ticket, rom, public_from_header())
            if bad:
                sys.exit("Uymuyor: " + "; ".join(bad))
            print("Modül bileti bu görüntüye ve çekirdekteki açık anahtara uyuyor.")
            if MM.locate(rom) is not None:
                print("Not: bizim modülde (ROM1) manifest bloğu var; uygulama bizim modüllerde manifesti yok sayar")


if __name__ == "__main__":
    main()
