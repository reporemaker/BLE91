#!/usr/bin/env python3
"""BLE91 protokolünün başvuru uygulaması (sürüm 1). Dış kütüphane yok: yalnız standart kitaplık (hashlib/hmac/secrets).
C (core/x25519.c, core/aead.c, core/kdf.c, core/proto.c) ve Dart (lib/kernel/ble91_proto.dart) bununla aynı vektörleri üretmeli.
C'nin reddettiği girdiyi Python da reddeder (ValueError ya da None); böylece C'nin kabul etmeyeceği vektör üretilemez.
İstemci motoru (Aşama 4): PairClient (eşleşme), Session (oturum ve şifreli çerçeve), hata türleri ProtoError altında.
Kullanım: ble91proto.py --self-test | --vectors C_BAŞLIK JSON (--vectors Aşama 2'de eklenir)"""
from __future__ import annotations
import hashlib
import hmac as _hmac
import secrets
import struct
import sys

P = 2**255 - 19
AEAD_MAX = 600   # core/aead.h ile aynı
AAD_MAX = 16     # core/aead.c ile aynı
HKDF_MAX = 64    # core/kdf.c ile aynı


def _need(v: bytes, n: int, name: str) -> None:
    if len(v) != n:
        raise ValueError(f"{name}: {n} bayt olmalı, {len(v)} geldi")


def _clamp(sk: bytes) -> int:
    b = bytearray(sk)
    b[0] &= 248
    b[31] = (b[31] & 127) | 64
    return int.from_bytes(b, "little")


def x25519(sk: bytes, pk: bytes) -> bytes:
    """RFC 7748 §5: Montgomery merdiveni (başvuru için; sabit zamanlı değil, yalnız bilgisayarda kullanılır).
    Sonuç sıfırsa ValueError: C (core/x25519.c) bu durumda 0 döner."""
    _need(sk, 32, "x25519 sk")
    _need(pk, 32, "x25519 pk")
    k = _clamp(sk)
    u = int.from_bytes(pk, "little") & ((1 << 255) - 1)
    x1, x2, z2, x3, z3, swap = u, 1, 0, u, 1, 0
    for t in range(254, -1, -1):
        kt = (k >> t) & 1
        swap ^= kt
        if swap:
            x2, x3, z2, z3 = x3, x2, z3, z2
        swap = kt
        a = (x2 + z2) % P; aa = a * a % P; b = (x2 - z2) % P; bb = b * b % P; e = (aa - bb) % P
        c = (x3 + z3) % P; d = (x3 - z3) % P; da = d * a % P; cb = c * b % P
        x3 = (da + cb) ** 2 % P; z3 = x1 * (da - cb) ** 2 % P
        x2 = aa * bb % P; z2 = e * (aa + 121665 * e) % P
    if swap:
        x2, x3, z2, z3 = x3, x2, z3, z2
    out = (x2 * pow(z2, P - 2, P) % P).to_bytes(32, "little")
    if out == bytes(32):
        raise ValueError("x25519: sıfır sonuç (düşük dereceli nokta)")
    return out


def x25519_base(sk: bytes) -> bytes:
    return x25519(sk, (9).to_bytes(32, "little"))


def _rotl(v: int, c: int) -> int:
    return ((v << c) & 0xFFFFFFFF) | (v >> (32 - c))


def chacha20_block(key: bytes, counter: int, nonce: bytes) -> bytes:
    s = [0x61707865, 0x3320646E, 0x79622D32, 0x6B206574, *struct.unpack("<8I", key), counter, *struct.unpack("<3I", nonce)]
    x = list(s)

    def qr(a, b, c, d):
        x[a] = (x[a] + x[b]) & 0xFFFFFFFF; x[d] = _rotl(x[d] ^ x[a], 16)
        x[c] = (x[c] + x[d]) & 0xFFFFFFFF; x[b] = _rotl(x[b] ^ x[c], 12)
        x[a] = (x[a] + x[b]) & 0xFFFFFFFF; x[d] = _rotl(x[d] ^ x[a], 8)
        x[c] = (x[c] + x[d]) & 0xFFFFFFFF; x[b] = _rotl(x[b] ^ x[c], 7)
    for _ in range(10):
        qr(0, 4, 8, 12); qr(1, 5, 9, 13); qr(2, 6, 10, 14); qr(3, 7, 11, 15)
        qr(0, 5, 10, 15); qr(1, 6, 11, 12); qr(2, 7, 8, 13); qr(3, 4, 9, 14)
    return struct.pack("<16I", *[(x[i] + s[i]) & 0xFFFFFFFF for i in range(16)])


def chacha20_xor(key: bytes, counter: int, nonce: bytes, data: bytes) -> bytes:
    out = bytearray()
    for i in range(0, len(data), 64):
        ks = chacha20_block(key, counter + i // 64, nonce)
        out += bytes(a ^ b for a, b in zip(data[i:i + 64], ks))
    return bytes(out)


def poly1305(key: bytes, msg: bytes) -> bytes:
    r = int.from_bytes(key[:16], "little") & 0x0FFFFFFC0FFFFFFC0FFFFFFC0FFFFFFF
    s = int.from_bytes(key[16:], "little")
    acc, p = 0, (1 << 130) - 5
    for i in range(0, len(msg), 16):
        acc = (acc + int.from_bytes(msg[i:i + 16] + b"\x01", "little")) * r % p
    return ((acc + s) & ((1 << 128) - 1)).to_bytes(16, "little")


def _macdata(aad: bytes, ct: bytes) -> bytes:
    pad = lambda b: b + bytes(-len(b) % 16)  # noqa: E731
    return pad(aad) + pad(ct) + struct.pack("<QQ", len(aad), len(ct))


def aead_seal(key: bytes, nonce: bytes, pt: bytes, aad: bytes) -> tuple[bytes, bytes]:
    _need(key, 32, "aead key")
    _need(nonce, 12, "aead nonce")
    if len(pt) > AEAD_MAX or len(aad) > AAD_MAX:
        raise ValueError("aead_seal: C sınırı aşıldı (metin ≤ 600, aad ≤ 16)")
    otk = chacha20_block(key, 0, nonce)[:32]
    ct = chacha20_xor(key, 1, nonce, pt)
    return ct, poly1305(otk, _macdata(aad, ct))


def aead_open(key: bytes, nonce: bytes, ct: bytes, tag: bytes, aad: bytes) -> bytes | None:
    """Etiket tutmazsa ya da C sınırı aşılırsa None (C 0 döner): karşıdan gelen veri reddedilir, program düşmez."""
    _need(key, 32, "aead key")
    _need(nonce, 12, "aead nonce")
    if len(ct) > AEAD_MAX or len(aad) > AAD_MAX or len(tag) != 16:
        return None
    otk = chacha20_block(key, 0, nonce)[:32]
    if not _hmac.compare_digest(poly1305(otk, _macdata(aad, ct)), tag):
        return None
    return chacha20_xor(key, 1, nonce, ct)


def hmac256(k: bytes, m: bytes) -> bytes:
    return _hmac.new(k, m, hashlib.sha256).digest()


def hkdf(salt: bytes, ikm: bytes, info: bytes, n: int) -> bytes:
    if not 0 <= n <= HKDF_MAX:
        raise ValueError("hkdf: çıktı 0..64 bayt olmalı (C sınırı)")
    prk, t, out, i = hmac256(salt, ikm), b"", b"", 1
    while len(out) < n:
        t = hmac256(prk, t + info + bytes([i]))
        out += t
        i += 1
    return out[:n]


SUN = b"Ladies and Gentlemen of the class of '99: If I could offer you only one tip for the future, sunscreen would be it."


def _check(ok: bool, what: str) -> None:
    """assert yerine: python -O ile de atlanmaz."""
    if not ok:
        sys.exit(f"ble91proto: {what} tutmadı")


def _raises(f, *a) -> bool:
    try:
        f(*a)
    except ValueError:
        return True
    return False


def _raises_proto(f, *a) -> bool:
    try:
        f(*a)
    except ProtoError:
        return True
    return False


L = {n: s.encode() for n, s in dict(ADDR="BLE91 adres v1", WID="BLE91 saat v1", COMMIT="BLE91 taahhut v1", SAS="BLE91 kod v1",
                                     PAIR="BLE91 esles v1", DEVID="BLE91 cihaz v1", CONF_A="BLE91 onay a v1", CONF_W="BLE91 onay s v1",
                                     AUTH_A="BLE91 oturum a v1", AUTH_W="BLE91 oturum s v1", SESS="BLE91 oturum anahtar v1").items()}
sha = lambda b: hashlib.sha256(b).digest()  # noqa: E731


def addr(uid: bytes) -> bytes:
    _need(uid, 8, "addr uid")
    a = bytearray(sha(L["ADDR"] + uid)[:6])
    a[5] |= 0xC0
    rest = [a[0], a[1], a[2], a[3], a[4], a[5] & 0x3F]
    if all(x == 0 for x in rest) or (all(x == 0xFF for x in rest[:5]) and rest[5] == 0x3F):
        a[0] ^= 1
    return bytes(a)


def wid(uid: bytes) -> bytes:
    _need(uid, 8, "wid uid")
    return sha(L["WID"] + uid)[:8]


def commit(nw: bytes, pw: bytes, pa: bytes) -> bytes:
    _need(nw, 16, "commit nw"); _need(pw, 32, "commit pw"); _need(pa, 32, "commit pa")
    return hmac256(nw, L["COMMIT"] + pw + pa)[:16]


def sas(w: bytes, pa: bytes, pw: bytes, na: bytes, nw: bytes) -> str:
    _need(w, 8, "sas w"); _need(pa, 32, "sas pa"); _need(pw, 32, "sas pw"); _need(na, 16, "sas na"); _need(nw, 16, "sas nw")
    v = int.from_bytes(sha(L["SAS"] + w + pa + pw + na + nw)[:4], "big") % 810000
    low, t = v % 1000, v // 1000
    d2, t = t % 9, t // 9
    s9 = "012345689"
    return f"{s9[t // 10]}{t % 10}{s9[d2]}{low:03d}"


def pair_key(w: bytes, dh: bytes, pa: bytes, pw: bytes, na: bytes, nw: bytes) -> tuple[bytes, bytes]:
    _need(w, 8, "pair_key w"); _need(dh, 32, "pair_key dh"); _need(pa, 32, "pair_key pa"); _need(pw, 32, "pair_key pw")
    _need(na, 16, "pair_key na"); _need(nw, 16, "pair_key nw")
    k = hkdf(na + nw, dh, L["PAIR"] + w + pa + pw, 32)
    return k, sha(L["DEVID"] + k)[:8]


def tag(k: bytes, label: str, d: bytes = b"") -> bytes:
    _need(k, 32, "tag k")
    return hmac256(k, L[label] + d)[:16]


_tag_fn = tag   # self_test içinde "tag" yerel değişkenle gölgelenir


def sess_keys(k: bytes, z: bytes, na: bytes, nw: bytes, ea: bytes, ew: bytes) -> tuple[bytes, bytes]:
    _need(k, 32, "sess_keys k"); _need(z, 32, "sess_keys z"); _need(na, 16, "sess_keys na"); _need(nw, 16, "sess_keys nw")
    _need(ea, 32, "sess_keys ea"); _need(ew, 32, "sess_keys ew")
    o = hkdf(na + nw, k + z, L["SESS"] + ea + ew, 64)
    return o[:32], o[32:]


def nonce(ctr: int) -> bytes:
    return bytes(4) + struct.pack("<I", ctr) + bytes(4)


def seal(key: bytes, ctr: int, pt: bytes) -> bytes:
    if len(pt) > 512:   # PROTO_PT_MAX; C proto_seal -1 döner
        raise ValueError("seal: metin en çok 512 bayt (PROTO_PT_MAX)")
    if not 1 <= ctr <= 0xFFFFFFFE:   # C yalnız bu aralığı üretir (F4)
        raise ValueError("seal: sayaç 1..0xFFFFFFFE olmalı")
    head = b"Z" + struct.pack("<I", ctr)
    ct, t = aead_seal(key, nonce(ctr), pt, head)
    return head + ct + t


def unseal(key: bytes, frame: bytes) -> tuple[int, bytes] | None:
    if len(frame) < 21 or len(frame) > 533 or frame[0:1] != b"Z":
        return None
    ctr = struct.unpack("<I", frame[1:5])[0]
    pt = aead_open(key, nonce(ctr), frame[5:-16], frame[-16:], frame[:5])
    return None if pt is None else (ctr, pt)


# ---------------------------------------------------------------------------------------------------------------------
# İstemci motoru (uygulama tarafı, Aşama 4). Bluetooth bilmez: saate gidecek baytları üretir, saatin cevaplarını alır.
# Tanım: plan "Protokol (sürüm 1)"; belirsiz yerde saatin core/proto.c davranışı esastır.
# Hata bildirimi istisnalarla; mesajlarda ve repr'de gizli değer (K, oturum anahtarları, efemer anahtarlar, kod) yok.
# Bütün karşılaştırmalar hmac.compare_digest; doğrulamada assert yok.

class ProtoError(Exception):
    """Protokol hatası (üst tür). reason: saatin hata kodu (ör. 'STATE') ya da yerel neden."""

    def __init__(self, msg: str, reason: str = ""):
        super().__init__(msg)
        self.reason = reason


class PairFailed(ProtoError):
    """Eşleşme denemesi kalıcı olarak bitti; sürdürülmez, yeniden deneme 1. adımdan (saatte pencere yeniden açılır).
    Kullanıcıya: "Saatte M'ye bas, saatteki kodu onaylama"."""


class Wait(ProtoError):
    """ERR P WAIT: saatte henüz A'ya basılmadı. Deneme sürer; P3 saniyede bir, en çok 60 sn yeniden gönderilir."""


class Busy(ProtoError):
    """ERR A BUSY: iki A1 arası 2 sn dolmadı. Hata değil: 2 sn bekle, yeni A1 (yeni NA2 ve ea) gönder (N7)."""


class Unknown(ProtoError):
    """ERR A UNKNOWN: saat bu cihazı tanımıyor. Yalnız yeniden eşleşme önerilir; yerel kayıt silinmez (F8)."""


class AuthFailed(ProtoError):
    """Oturum el sıkışması tutmadı (TW, Z, ERR A TAG/KEY/STATE ...). Oturum kapandı."""


class FrameError(ProtoError):
    """Şifreli çerçeve reddedildi (etiket, sayaç, biçim). Oturum kapandı; yeniden bağlanılır."""


class Closed(ProtoError):
    """Oturum kapalı ya da henüz kurulmadı."""


class Forbidden(ProtoError):
    """Bu düz metin mühürlenemez (F5 ya da 512 baytı aşıyor). Çerçeve üretilmedi, sayaç ilerlemedi, oturum açık kalır."""


_HEX = frozenset(b"0123456789abcdef")


def _line(v) -> bytes:
    """Saatin açık cevabı: bytes ya da str (probe.py bugün ascii str'e çeviriyor)."""
    if isinstance(v, str):
        try:
            return v.encode("ascii")
        except UnicodeEncodeError:
            return b"\xff"   # bozuk: hiçbir biçime uymaz
    return bytes(v)


def _fields(b: bytes, head: bytes, sizes: tuple) -> list | None:
    """'HEAD|hex|hex…' satırını ayrıştırır; her alan tam uzunlukta küçük harf onaltılık olmalı (saat böyle yazar)."""
    parts = b.split(b"|")
    if len(parts) != 1 + len(sizes) or parts[0] != head:
        return None
    out = []
    for p, n in zip(parts[1:], sizes):
        if len(p) != 2 * n or not set(p) <= _HEX:
            return None
        out.append(bytes.fromhex(p.decode()))
    return out


def _err(b: bytes) -> str | None:
    return b[4:].decode("ascii", "replace") if b.startswith(b"ERR ") else None


def parse_hello(line) -> dict:
    """'H|1|<sürüm>|<wid>|<pencere>|<oturum>' → {'ver', 'wid', 'window', 'session'}. Biçim tutmazsa ProtoError
    (PROBE yapısı 'ERR ?' döner: çağıran önce önekine bakıp oturumu atlayabilir)."""
    p = _line(line).split(b"|")
    if len(p) != 6 or p[0] != b"H":
        raise ProtoError("H cevabı bozuk", "FORMAT")
    if p[1] != b"1":
        raise ProtoError("desteklenmeyen protokol sürümü", "VERSION")
    if len(p[3]) != 16 or not set(p[3]) <= _HEX or p[4] not in (b"0", b"1") or p[5] not in (b"0", b"1") or len(p[2]) > 40:
        raise ProtoError("H cevabı bozuk", "FORMAT")
    return dict(ver=p[2].decode("ascii", "replace"), wid=bytes.fromhex(p[3].decode()), window=p[4] == b"1", session=p[5] == b"1")


# Sahip kartı (dev19, core/owner.h): alanlar sırayla 0 ad soyad, 1 e-posta, 2 telefon; sınırlar UTF-8 bayt.
OWNER_FIELDS = ("name", "mail", "tel")
OWNER_MAX = {"name": 40, "mail": 60, "tel": 24}
OWNER_READ = b"O?"   # açık komut: eşleşmesiz, oturumsuz da cevaplanır (şifresiz); oturumda şifreli de gönderilebilir
# denetim (C0, DEL, C1) ve yön/biçim karakterleri (core/owner.c cp_banned): okuyan tarafta uçbirimi ya da yazı yönünü bozmasın
_OWNER_BANNED = frozenset([*range(0x20), 0x7F, *range(0x80, 0xA0), 0x200E, 0x200F, *range(0x202A, 0x202F), *range(0x2066, 0x206A)])


def owner_valid(field: str, value: bytes) -> bool:
    """core/owner.c owner_valid ile aynı karar: sınır, kesin UTF-8 (fazla uzun, vekil, U+10FFFF üstü, yarım dizi yok),
    '|', denetim karakteri (0x00..0x1F, 0x7F, U+0080..009F) ve yön/biçim karakteri (U+200E, U+200F, U+202A..202E,
    U+2066..2069) yok. Boş değer geçerli (alanı siler)."""
    if field not in OWNER_MAX or len(value) > OWNER_MAX[field]:
        return False
    try:
        text = value.decode("utf-8", "strict")       # Python'un çözücüsü vekilleri ve fazla uzun kodlamayı reddeder
    except UnicodeDecodeError:
        return False
    return not any(ch == "|" or ord(ch) in _OWNER_BANNED for ch in text)


def owner_write(field: str, value: str) -> bytes:
    """'O' 'W' alan + UTF-8 değer (boş: alanı siler). Yalnız oturumda mühürlü gönderilir: saat açık yoldan gelen yazmayı
    "ERR AUTH" ile reddeder. Saatin reddedeceği değer ValueError (cevap "ERR OW" olurdu)."""
    if field not in OWNER_MAX:
        raise ValueError(f"bilinmeyen alan: {field}")
    v = value.encode("utf-8")
    if len(v) > OWNER_MAX[field]:
        raise ValueError(f"{field} en çok {OWNER_MAX[field]} bayt (UTF-8), verilen {len(v)}")
    if not owner_valid(field, v):
        raise ValueError(f"{field}: '|', denetim ya da yön/biçim karakteri olamaz")
    return b"OW" + bytes([OWNER_FIELDS.index(field)]) + v


def parse_owner(line) -> dict:
    """'O|<ad>|<e-posta>|<telefon>' (UTF-8, boş alan boş) → {'name', 'mail', 'tel'} (str). Biçim tutmazsa ProtoError
    (dev19 öncesi çekirdek: açık yolda "ERR AUTH", oturumda "ERR O")."""
    b = line.encode("utf-8") if isinstance(line, str) else bytes(line)
    p = b.split(b"|")
    if len(p) != 4 or p[0] != b"O":
        raise ProtoError("sahip kartı cevabı bozuk", "FORMAT")
    out = {}
    for f, v in zip(OWNER_FIELDS, p[1:]):
        if not owner_valid(f, v):
            raise ProtoError("sahip kartı cevabı bozuk", "FORMAT")
        out[f] = v.decode("utf-8")
    return out


def f5_forbidden(pt: bytes) -> bool:
    """F5 (uygulamadan saate): açık eşleşme/oturum komutu biçimindeki düz metin mühürlenmez. core/proto.c ile aynı."""
    return len(pt) > 0 and (pt[0] in b"HP" or (pt[0] == ord("A") and len(pt) >= 2 and pt[1] in b"12"))


class PairClient:
    """Eşleşme istemcisi (plan "Eşleşme", uygulamanın sıra kuralları F1).
    Kullanım: p1() → saate; reply(cevap) → p2() → saate; reply(cevap) → kullanıcıdan kod iste → check_code(yazılan)
    → tuttuysa "saatte A'ya bas" → p3() → saate; reply(cevap) → (wid, id, k). Wait gelirse p3() yeniden.
    Her istekten sonra tam bir cevap beklenir; fazladan, erken, sıra dışı ya da bozuk cevap ve her 'ERR P …'
    (WAIT hariç) denemeyi kalıcı olarak bitirir (PairFailed). Kod hesaplanır ama hiçbir yoldan dışarı verilmez."""

    def __init__(self, wid: bytes, rand=secrets.token_bytes):
        _need(bytes(wid), 8, "PairClient wid")
        self.wid = bytes(wid)
        self._rand = rand
        self._st = "idle"   # idle → p1 → got1 → p2 → code → ok ⇄ p3 → done; her yerden failed
        self._wipe()

    def __repr__(self) -> str:
        return f"PairClient(durum={self._st})"

    @property
    def state(self) -> str:
        return self._st

    @property
    def code_ready(self) -> bool:
        """Kod hesaplandı: kullanıcıdan saatteki 6 haneli kodu isteme zamanı."""
        return self._st == "code"

    def _wipe(self) -> None:
        self._ska = self._pa = self._pw = self._cw = self._na = self._nw = self._dh = self._code = self._k = self._id = None

    def _fail(self, msg: str, reason: str):
        self._st = "failed"
        self._wipe()
        raise PairFailed(msg, reason)

    def _fresh(self, n: int) -> bytes:
        v = bytes(self._rand(n))
        if len(v) != n:
            self._fail("rastgele sayı üretilemedi", "RAND")
        return v

    def p1(self) -> bytes:
        """'P' '1' PA (34 bayt). Taze ska her denemede (deneme nesnesi tek kullanımlık)."""
        if self._st != "idle":
            self._fail("P1 yalnız denemenin başında gönderilir", "ORDER")
        self._ska = self._fresh(32)
        self._pa = x25519_base(self._ska)
        self._st = "p1"
        return b"P1" + self._pa

    def p2(self) -> bytes:
        """'P' '2' NA (18 bayt). Ancak P1 cevabı (PW, CW) saklandıktan sonra; NA o an üretilir."""
        if self._st != "got1":
            self._fail("P2 yalnız P1 cevabından sonra gönderilir", "ORDER")
        self._na = self._fresh(16)
        self._st = "p2"
        return b"P2" + self._na

    def check_code(self, typed) -> bool:
        """Kullanıcının yazdığı kodu sabit zamanda karşılaştırır. Tek hak: yanlış kod, ikinci çağrı ya da zamansız
        çağrı denemeyi bitirir (False) ve P3 üretilemez. Baştaki/sondaki boşluk (Enter) atılır."""
        if self._st != "code":
            if self._st != "failed":
                self._st = "failed"
                self._wipe()
            return False
        if isinstance(typed, str):
            t = typed.strip().encode("utf-8")
        elif isinstance(typed, (bytes, bytearray)):
            t = bytes(typed).strip()
        else:
            t = b""                                      # tür yanlış: yine de tek hak harcanır
        ok = _hmac.compare_digest(t, self._code)
        self._code = None
        if ok:
            self._st = "ok"
        else:
            self._st = "failed"
            self._wipe()
        return ok

    def p3(self) -> bytes:
        """'P' '3' TAGA (18 bayt). Yalnız kod tuttuktan sonra; Wait'ten sonra yeniden çağrılabilir."""
        if self._st != "ok":
            self._fail("P3 yalnız doğru koddan sonra gönderilir", "ORDER")
        if self._k is None:
            self._k, self._id = pair_key(self.wid, self._dh, self._pa, self._pw, self._na, self._nw)
        self._st = "p3"
        return b"P3" + tag(self._k, "CONF_A")

    def reply(self, line):
        """Saatin açık cevabı. P1/P2 cevabından sonra None, P3 cevabından sonra (wid, id, k) döner."""
        if self._st in ("failed", "done"):
            raise PairFailed("deneme bitti", "DONE")
        b = _line(line)
        e = _err(b)
        if e is not None:
            if e == "P WAIT" and self._st == "p3":
                self._st = "ok"
                raise Wait("saatte henüz A'ya basılmadı", "WAIT")
            self._fail(f"saat reddetti: ERR {e}", e[2:] if e.startswith("P ") else e)
        if self._st == "p1":
            f = _fields(b, b"P1", (32, 16))
            if f is None:
                self._fail("P1 cevabı bozuk ya da sıra dışı", "FORMAT")
            self._pw, self._cw = f
            self._st = "got1"
            return None
        if self._st == "p2":
            f = _fields(b, b"P2", (16,))
            if f is None:
                self._fail("P2 cevabı bozuk ya da sıra dışı", "FORMAT")
            self._nw = f[0]
            if not _hmac.compare_digest(commit(self._nw, self._pw, self._pa), self._cw):   # hiçbir koşulda atlanmaz
                self._fail("taahhüt tutmadı (aradaki biri)", "COMMIT")
            try:
                self._dh = x25519(self._ska, self._pw)
            except ValueError:
                self._fail("geçersiz açık anahtar (DH sıfır)", "KEY")
            self._ska = None
            self._code = sas(self.wid, self._pa, self._pw, self._na, self._nw).encode()
            self._st = "code"
            return None
        if self._st == "p3":
            f = _fields(b, b"P3", (16,))
            if f is None:
                self._fail("P3 cevabı bozuk ya da sıra dışı", "FORMAT")
            if not _hmac.compare_digest(f[0], tag(self._k, "CONF_W")):
                self._fail("saatin onay etiketi tutmadı", "TAG")
            out = (self.wid, self._id, self._k)
            self._wipe()
            self._st = "done"
            return out
        self._fail("beklenmeyen cevap (istek yokken)", "ORDER")


class Session:
    """Oturum istemcisi (plan "Oturum" ve "Şifreli çerçeve"). Kayıtlı (id, k) ile:
    a1() → saate (58 bayt); reply(A1 cevabı) → A2 mesajı (18 bayt) → saate; reply('A2|OK') → açık.
    Sonra seal(düz metin) → çerçeve, unseal(çerçeve) → düz metin. Busy'de 2 sn bekleyip a1() yeniden (yeni NA2, ea).
    A2|OK yalnız ipucudur: `verified`, saatten gelen ilk şifreli çerçeve doğrulanınca True olur (F8)."""

    CTR_MAX = 0xFFFFFFFF

    def __init__(self, id: bytes, k: bytes, rand=secrets.token_bytes):
        _need(bytes(id), 8, "Session id")
        _need(bytes(k), 32, "Session k")
        self.id = bytes(id)
        self._k = bytes(k)
        self._rand = rand
        self._st = "idle"    # idle → a1 → a2 → open → closed (Busy: a1 → idle)
        self._ea = self._eap = self._na2 = self._kaw = self._kwa = None
        self._cout = self._cin = 0
        self.verified = False

    def __repr__(self) -> str:
        return f"Session(durum={self._st}, gönderilen={self._cout}, alınan={self._cin})"

    @property
    def state(self) -> str:
        return self._st

    @property
    def is_open(self) -> bool:
        return self._st == "open"

    def close(self) -> None:
        self._st = "closed"
        self._k = self._ea = self._eap = self._na2 = self._kaw = self._kwa = None

    def _eph_clear(self) -> None:
        self._ea = self._eap = self._na2 = None

    def _closing(self, cls, msg: str, reason: str = ""):
        self.close()
        raise cls(msg, reason)

    def a1(self) -> bytes:
        """'A' '1' ID NA2 EA (58 bayt); her çağrıda taze ea ve NA2."""
        if self._st != "idle":
            raise ProtoError("A1 yalnız oturum kurulmadan önce gönderilir", "ORDER")
        ea, na2 = bytes(self._rand(32)), bytes(self._rand(16))
        if len(ea) != 32 or len(na2) != 16:
            raise ProtoError("rastgele sayı üretilemedi", "RAND")
        self._ea, self._na2, self._eap = ea, na2, x25519_base(ea)
        self._st = "a1"
        return b"A1" + self.id + self._na2 + self._eap

    def reply(self, line):
        """El sıkışması cevabı. A1 cevabından sonra saate gidecek A2 mesajını, 'A2|OK'tan sonra None döner."""
        b = _line(line)
        if self._st not in ("a1", "a2"):
            raise ProtoError("el sıkışması cevabı beklenmiyordu", "ORDER")
        e = _err(b)
        if e is not None:
            if e == "A BUSY" and self._st == "a1":
                self._eph_clear()
                self._st = "idle"
                raise Busy("saat meşgul: 2 sn bekle, A1'i yeniden gönder", "BUSY")
            if e == "A UNKNOWN" and self._st == "a1":
                self._closing(Unknown, "saat bu cihazı tanımıyor: yeniden eşleştir", "UNKNOWN")
            if e.startswith("A "):
                self._closing(AuthFailed, f"saat reddetti: ERR {e}", e[2:])
            self._closing(ProtoError, f"saat reddetti: ERR {e}", e)
        if self._st == "a2":
            if b != b"A2|OK":
                self._closing(AuthFailed, "A2 cevabı bozuk", "FORMAT")
            self._st = "open"
            return None
        if len(b) != 133:
            self._closing(AuthFailed, "A1 cevabı yanlış uzunlukta", "FORMAT")
        f = _fields(b, b"A1", (16, 32, 16))
        if f is None:
            self._closing(AuthFailed, "A1 cevabı bozuk", "FORMAT")
        nw2, ewp, tw = f
        ad = self.id + self._na2 + nw2 + self._eap + ewp
        if not _hmac.compare_digest(tw, tag(self._k, "AUTH_W", ad)):   # saatin kimliği
            self._closing(AuthFailed, "saatin oturum etiketi tutmadı", "TAG")
        try:
            z = x25519(self._ea, ewp)
        except ValueError:
            self._closing(AuthFailed, "geçersiz geçici anahtar (Z sıfır)", "KEY")
        self._kaw, self._kwa = sess_keys(self._k, z, self._na2, nw2, self._eap, ewp)
        ta = tag(self._k, "AUTH_A", ad)
        self._k = None   # oturum anahtarları türetildi; kalıcı anahtarın bu nesnedeki kopyası gerekmez
        self._eph_clear()
        self._st = "a2"
        return b"A2" + ta

    def plain(self, line) -> str | None:
        """Oturum varken gelen şifresiz satır (N4): 'flow' (OK +, akış denetimi), 'errz' (ERR Z: saat oturumu kapattı;
        burada da kapanır), None (yok sayılır). Kayıt hiçbir şifresiz cevap yüzünden değişmez (F8)."""
        b = _line(line)
        if b == b"OK +":
            return "flow"
        if b == b"ERR Z":
            self.close()
            return "errz"
        return None

    def seal(self, pt: bytes) -> bytes:
        """Uygulamadan saate çerçeve: 'Z' ctr(4, küçük uçlu) şifreli metin etiket(16). İlk ctr 1."""
        if self._st != "open":
            raise Closed("oturum açık değil", "CLOSED")
        pt = bytes(pt)
        if len(pt) > 512:
            raise Forbidden("düz metin en çok 512 bayt", "LENGTH")
        if f5_forbidden(pt):
            raise Forbidden("açık komut biçimindeki düz metin mühürlenmez (F5)", "F5")
        if self._cout >= self.CTR_MAX - 1:   # core/proto.c: gönderilen 0xFFFFFFFE'ye varınca kapanır (F4)
            self._closing(Closed, "gönderme sayacı sınırda: oturum kapandı", "COUNTER")
        self._cout += 1
        return seal(self._kaw, self._cout, pt)

    def unseal(self, frame: bytes) -> bytes:
        """Saatten gelen çerçeve. Yalnız ctr == alınan + 1; doğrulanamayan çerçeve oturumu kapatır (FrameError).
        Çağıran yalnız 'Z' ile başlayan birleştirilmiş mesajı verir; şifresiz satırlar için plain()."""
        if self._st != "open":
            raise Closed("oturum açık değil", "CLOSED")
        if self._cin == self.CTR_MAX:
            self._closing(FrameError, "alma sayacı doldu", "COUNTER")
        r = unseal(self._kwa, bytes(frame))
        if r is None:
            self._closing(FrameError, "çerçeve doğrulanamadı", "TAG")
        ctr, pt = r
        if ctr != self._cin + 1:
            self._closing(FrameError, "çerçeve sayacı sıra dışı", "COUNTER")
        self._cin = ctr
        self.verified = True
        return pt


def vectors() -> dict:
    """Belirlenimli tam bir eşleşme ve oturum dökümü. Gizli değerler yalnız bu sabit test tohumlarından gelir."""
    d = lambda s: sha(b"BLE91 vektor " + s.encode())  # noqa: E731
    uid = d("uid")[:8]
    w = wid(uid)
    ska = d("ska")
    rand = d("skw") + d("nw")[:16] + d("nw2")[:16] + d("ew")
    skw, nw, nw2, ew = rand[:32], rand[32:48], rand[48:64], rand[64:96]
    na, na2, ea = d("na")[:16], d("na2")[:16], d("ea")
    pa, pw = x25519_base(ska), x25519_base(skw)
    dh = x25519(skw, pa)
    _check(dh == x25519(ska, pw), "eşleşme DH iki yönde")
    k, did = pair_key(w, dh, pa, pw, na, nw)
    eap, ewp = x25519_base(ea), x25519_base(ew)
    z = x25519(ew, eap)
    _check(z == x25519(ea, ewp), "oturum Z iki yönde")
    ad = did + na2 + nw2 + eap + ewp
    kaw, kwa = sess_keys(k, z, na2, nw2, eap, ewp)
    f2pt = b"S|0.2.0-dev16|2900|95|0|0|0|0|E|1797962388"
    return dict(uid=uid, addr=addr(uid), wid=w, ska=ska, rand=rand, na=na, na2=na2, ea=ea, pa=pa, pw=pw,
                cw=commit(nw, pw, pa), dh=dh, sas=sas(w, pa, pw, na, nw), k=k, id=did,
                taga=tag(k, "CONF_A"), tagw=tag(k, "CONF_W"), eap=eap, ewp=ewp, z=z,
                tw=tag(k, "AUTH_W", ad), ta=tag(k, "AUTH_A", ad), kaw=kaw, kwa=kwa,
                f1=seal(kaw, 1, b"S"), f2=seal(kwa, 1, f2pt), f2_pt=f2pt)


def write_vectors(header: str, js: str) -> None:
    import json
    from pathlib import Path
    v = vectors()
    lines = ["/* ble91proto.py --vectors ile üretilir; elle değiştirme. */\n"]
    for name, val in v.items():
        if name == "f2_pt":
            lines.append(f'static const char V_F2_PT[] = "{val.decode()}";\n')
        elif isinstance(val, str):
            lines.append(f'static const char V_{name.upper()}[] = "{val}";\n')
        else:
            lines.append(f"static const uint8_t V_{name.upper()}[{len(val)}] = {{ " + ", ".join(f"0x{x:02x}" for x in val) + " };\n")
            if name in ("f1", "f2"):
                lines.append(f"#define V_{name.upper()}_LEN {len(val)}\n")
    Path(header).parent.mkdir(parents=True, exist_ok=True)
    Path(header).write_text("".join(lines))
    Path(js).parent.mkdir(parents=True, exist_ok=True)
    Path(js).write_text(json.dumps({k: (val.decode() if k == "f2_pt" else val if isinstance(val, str) else val.hex())
                                    for k, val in v.items()}, indent=1, sort_keys=True) + "\n")


def self_test() -> None:
    h = bytes.fromhex
    _check(x25519(h("a546e36bf0527c9d3b16154b82465edd62144c0ac1fc5a18506a2244ba449ac4"),
                  h("e6db6867583030db3594c1a424b15f7c726624ec26b3353b10a903a6d0ab1c4c")) ==
        h("c3da55379de9c6908e94ea4df28d084f32eccf03491c71f754b4075577a28552"),
           "x25519 RFC 7748 §5.2")
    _check(x25519(h("4b66e9d4d1b4673c5ad22691957d6af5c11b6421e0ea01d42ca4169e7918ba0d"),
                  h("e5210f12786811d3f4b7959d0538ae2c31dbe7106fc03c3efc4cd549c715a493")) ==
           h("95cbde9476e8907d7aade45cb4b873f88b595a68799fa152e6f8f7647aac7957"),
           "x25519 RFC 7748 §5.2 ikinci vektör")
    a = h("77076d0a7318a57d3c16c17251b26645df4c2f87ebc0992ab177fba51db92c2a")
    b = h("5dab087e624a8a4b79e17f8b83800ee66f3bb1292618b6fd1c2f8b27ff88e0eb")
    _check(x25519_base(a) == h("8520f0098930a754748b7ddcb43ef75a0dbf3a0d26381af4eba4a98eaa9b4e6a"),
           "x25519 RFC 7748 §6.1 açık anahtar")
    _check(x25519(a, x25519_base(b)) == h("4a5d9d5ba4ce2de1728e3bf480350f25e07e21c947d19e3376f09b3c1e161742"),
           "x25519 RFC 7748 §6.1 ortak sır")
    _check(poly1305(h("85d6be7857556d337f4452fe42d506a80103808afb0db2fd4abff6af4149f51b"),
                    b"Cryptographic Forum Research Group") == h("a8061dc1305136c6c22b8baf0c0127a9"),
           "poly1305 RFC 8439 §2.5.2")
    key = bytes(range(0x80, 0xA0))
    ct, tag = aead_seal(key, h("070000004041424344454647"), SUN, h("50515253c0c1c2c3c4c5c6c7"))
    _check(tag == h("1ae10b594f09e26a7e902ecbd0600691"),
           "aead etiketi RFC 8439 §2.8.2")
    _check(ct == h("d31a8d34648e60db7b86afbc53ef7ec2a4aded51296e08fea9e2b5a736ee62d63dbea45e8ca9671282fafb69da92728b1a71de0a9e060b29"
             "05d6a5b67ecd3b3692ddbd7f2d778b8c9803aee328091b58fab324e4fad675945585808b4831d7bc3ff4def08e4b7a9de576d26586cec64b6116"),
           "aead şifreli metni RFC 8439 §2.8.2")
    _check(aead_open(key, h("070000004041424344454647"), ct, tag, h("50515253c0c1c2c3c4c5c6c7")) == SUN,
           "aead_open RFC 8439 §2.8.2")
    _check(hmac256(b"\x0b" * 20, b"Hi There") == h("b0344c61d8db38535ca8afceaf0bf12b881dc200c9833da726e9376c2e32cff7"),
           "hmac RFC 4231 durum 1")
    _check(hkdf(bytes(range(13)), b"\x0b" * 22, bytes(range(0xF0, 0xFA)), 42) ==
        h("3cb25f25faacd57a90434f64d0362f2a2d2d0a90cf1a5a4c5db02d56ecc4c5bf34007208d5b887185865"),
           "hkdf RFC 5869 A.1")
    _check(hkdf(b"", b"\x0b" * 22, b"", 42) ==
           h("8da4e775a563c18f715f802a063c5a31b8a11f5c5ee1879ec3454e5f3c738d2d9d201395faa4b61a96c8"),
           "hkdf RFC 5869 A.3 (boş salt)")
    k9 = (9).to_bytes(32, "little")
    _check(x25519(k9, k9) == h("422c8e7a6227d7bca1350b3e2bb7279f7897b87bb6854b783c60e80311ae3079"),
           "x25519 RFC 7748 §5.2 bir yineleme")
    # C'nin reddettiği girdiler Python'da da reddedilir
    nonce, aad = h("070000004041424344454647"), h("50515253c0c1c2c3c4c5c6c7")
    _check(aead_open(key, nonce, ct, bytes([tag[0] ^ 1]) + tag[1:], aad) is None, "bozuk etiketin reddi")
    _check(aead_open(key, nonce, bytes([ct[0] ^ 1]) + ct[1:], tag, aad) is None, "bozuk şifreli metnin reddi")
    _check(aead_open(key, nonce, ct, tag, bytes([aad[0] ^ 1]) + aad[1:]) is None, "bozuk aad'nin reddi")
    _check(aead_open(key, nonce, ct, tag[:15], aad) is None, "kısa etiketin reddi")
    _check(aead_open(key, nonce, bytes(AEAD_MAX + 1), tag, aad) is None, "600 bayttan uzun metnin reddi (open)")
    _check(_raises(aead_seal, key, nonce, bytes(AEAD_MAX + 1), aad), "600 bayttan uzun metnin reddi (seal)")
    _check(_raises(aead_seal, key, nonce, SUN, bytes(AAD_MAX + 1)), "16 bayttan uzun aad'nin reddi")
    _check(_raises(hkdf, b"s", b"k", b"i", HKDF_MAX + 1), "64 bayttan uzun hkdf çıktısının reddi")
    _check(_raises(x25519, a, bytes(32)), "x25519 sıfır sonucunun reddi")
    _check(_raises(x25519, a, bytes(31)), "x25519 kısa açık anahtarın reddi")
    # düşük dereceli ve kanonik olmayan u kodlamaları
    for u in ("01" + "00" * 31, "e0eb7a7c3b41b8ae1656e3faf19fc46ada098deb9c32b1fd866205165f49b800",
              "5f9c95bca3508c24b1d0b1559c83ef5b04445cc4581c8e86d8224eddd09f1157",
              "ec" + "ff" * 30 + "7f", "ed" + "ff" * 30 + "7f", "ee" + "ff" * 30 + "7f"):
        _check(_raises(x25519, a, h(u)), f"x25519 düşük dereceli u {u[:8]}… reddi")
    # türetmelerde yanlış uzunluk
    _check(_raises(wid, bytes(7)), "wid yanlış uzunluk")
    _check(_raises(commit, bytes(15), bytes(32), bytes(32)), "commit yanlış uzunluk")
    _check(_raises(sas, bytes(8), bytes(32), bytes(32), bytes(16), bytes(17)), "sas yanlış uzunluk")
    _check(_raises(pair_key, bytes(8), bytes(31), bytes(32), bytes(32), bytes(16), bytes(16)), "pair_key yanlış uzunluk")
    _check(_raises(_tag_fn, bytes(31), "CONF_A"), "tag yanlış uzunluk")
    _check(_raises(sess_keys, bytes(32), bytes(32), bytes(16), bytes(16), bytes(32), bytes(31)), "sess_keys yanlış uzunluk")
    # seal sayaç aralığı
    _check(_raises(seal, key, 0, b"S") and _raises(seal, key, 0xFFFFFFFF, b"S"), "seal sayaç 0 ve 0xFFFFFFFF reddi")
    _check(len(seal(key, 1, b"S")) == 22 and len(seal(key, 0xFFFFFFFE, b"S")) == 22, "seal sayaç sınır değerleri kabul")
    # istemci motoru: F5 ve H ayrıştırma (uçtan uca sınama: test_proto_client.py, saatin gerçek C motoruna karşı)
    for pt in (b"H", b"Hx", b"P", b"P1", b"P3" + bytes(16), b"A1", b"A2xx"):
        _check(f5_forbidden(pt), f"F5 {pt[:2]!r} reddi")
    for pt in (b"", b"A", b"AR", b"AW\x01\x02", b"A|", b"S", b"K X"):
        _check(not f5_forbidden(pt), f"F5 {pt[:2]!r} geçişi")
    hl = parse_hello("H|1|0.2.0-dev16|0123456789abcdef|1|0")
    _check(hl == dict(ver="0.2.0-dev16", wid=h("0123456789abcdef"), window=True, session=False), "H ayrıştırma")
    for bad in ("H|2|v|0123456789abcdef|1|0", "H|1|v|0123456789ABCDEF|1|0", "H|1|v|0123456789abcdef|2|0", "ERR ?", "H|1|v|00|1|0"):
        _check(_raises_proto(parse_hello, bad), f"bozuk H reddi {bad[:6]}")
    # sahip kartı (dev19): biçim, sınırlar, F5'ten geçiş (oturumda şifreli 'O?' ve 'OW')
    _check(parse_owner(b"O|Emek Suna|me@ab.test|+00 76 123 4567") == dict(name="Emek Suna", mail="me@ab.test", tel="+00 76 123 4567"),
           "sahip kartı ayrıştırma")
    _check(parse_owner(b"O|||") == dict(name="", mail="", tel=""), "boş sahip kartı")
    _check(parse_owner("O|G\u00fcl \u015eahin||".encode()) == dict(name="G\u00fcl \u015eahin", mail="", tel=""), "UTF-8 sahip kartı")
    for bad in (b"O||", b"O||||", b"ERR AUTH", b"ERR O", b"O|\xc3||", b"O|" + b"a" * 41 + b"||", b"X|||"):
        _check(_raises_proto(parse_owner, bad), f"bozuk sahip kartı reddi {bad[:8]!r}")
    _check(owner_write("tel", "+00 76 123 4567") == b"OW\x02+00 76 123 4567" and owner_write("name", "") == b"OW\x00", "OW biçimi")
    for f, v in (("name", "a" * 41), ("mail", "a" * 61), ("tel", "1" * 25), ("tel", "a|b"), ("name", "a\nb"), ("name", "\x7f"),
                 ("x", "a"), ("name", "\u015f" * 21)):
        _check(_raises(owner_write, f, v), f"OW reddi {f} {v[:6]!r}")
    _check(owner_valid("name", "\u015f".encode() * 20) and not owner_valid("name", b"\xed\xa0\x80") and not owner_valid("name", b"\xc0\x80"),
           "sahip kartı UTF-8 sınırları")
    for ch in ("\x80", "\x9b", "\x9f", "\u200e", "\u200f", "\u202a", "\u202e", "\u2066", "\u2069"):
        _check(not owner_valid("mail", ("a" + ch + "b").encode()), f"sahip kartı yasak U+{ord(ch):04X}")
    for ch in ("\xa0", "\u200d", "\u2029", "\u202f", "\u2065", "\u206a"):
        _check(owner_valid("mail", ("a" + ch + "b").encode()), f"sahip kartı serbest U+{ord(ch):04X}")
    for pt in (OWNER_READ, b"OW\x00", owner_write("mail", "me@ab.test")):
        _check(not f5_forbidden(pt), f"F5 {pt[:2]!r} geçişi (sahip kartı)")
    print("ble91proto: RFC vektörleri geçti")


if __name__ == "__main__":
    if sys.argv[1:] == ["--self-test"]:
        self_test()
    elif len(sys.argv) == 4 and sys.argv[1] == "--vectors":
        self_test()
        write_vectors(sys.argv[2], sys.argv[3])
    else:
        sys.exit(__doc__)
