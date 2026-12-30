#!/usr/bin/env python3
"""Açık modül bileti (Faz 3) testleri: make firmware-test. Gerçek imza anahtarına dokunmaz: BLE91_KEY, sign.py
içe aktarılmadan önce ve her alt süreçte geçici bir yola çevrilir. Yazar anahtarları test içinde üretilir, depoya yazılmaz."""
import hashlib
import json
import os
import struct
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
TMP_KEY = Path(tempfile.mkdtemp()) / "yok.key"
os.environ["BLE91_KEY"] = str(TMP_KEY)
sys.path.insert(0, str(HERE))
import modmanifest as MM  # noqa: E402
import sign as S  # noqa: E402
from testimg import api2_image  # noqa: E402

V0_PK = bytes.fromhex("d75a980182b10ab7d54bfed3c964073a0ee172f3daa62325af021a68f707511a")   # RFC 8032 1. anahtar


def run(*args):
    env = dict(os.environ, BLE91_KEY=str(TMP_KEY))
    return subprocess.run([sys.executable, str(HERE / "sign.py"), *map(str, args)], capture_output=True, text=True, env=env)


class PkEdge(unittest.TestCase):
    """C ed25519_pk_ok ile Python pk_ok aynı ortak tabloyla sınanır: tablo open_vectors.py'den (belirlenimli) gelir,
    C testi (test_core.c) aynı girdileri firmware/build/open_vectors.h'den okur."""

    def test_table_and_header_agree(self):
        import open_vectors as OV
        v = OV.pk_edge_vectors()
        self.assertGreaterEqual(len(v), 60)
        for k, ok in v:
            self.assertEqual(S.pk_ok(k), ok, k.hex())
        self.assertTrue(any(ok for _, ok in v) and not all(ok for _, ok in v))
        hdr = HERE.parent / "firmware" / "build" / "open_vectors.h"
        if hdr.exists():                                                             # üretilmiş başlık üreticiyle aynı mı
            self.assertIn(OV.pk_edge_header(), hdr.read_text())
        print(f"pk_edge: Python {len(v)} vektör denetledi")


class Fingerprint(unittest.TestCase):
    def test_known_vector(self):
        self.assertEqual(S.FP_ALPHA, "012345689CEGHhnr")
        self.assertEqual(S.fingerprint(V0_PK), "21rn31hrE154")
        self.assertEqual(S.fingerprint_text(V0_PK), "21rn31 hrE154")
        full = S.fingerprint_full(V0_PK)                                          # tam SHA-256, 16 dörtlü grup
        self.assertEqual(full, " ".join(hashlib.sha256(V0_PK).hexdigest()[i:i + 4] for i in range(0, 64, 4)))
        self.assertRegex(full, r"^([0-9a-f]{4} ){15}[0-9a-f]{4}$")
        self.assertEqual(len(full.replace(" ", "")), 64)
        self.assertEqual(S.author_tag(V0_PK).hex(), "21fe31dfa154a261")

    def test_alphabet_only(self):
        for _ in range(20):
            f = S.fingerprint(os.urandom(32))
            self.assertEqual(len(f), 12)
            self.assertTrue(set(f) <= set(S.FP_ALPHA))


class OpenTicket(unittest.TestCase):
    def setUp(self):
        self.secret = os.urandom(32)
        self.pk = S.public_key(self.secret)
        self.rom = api2_image()

    def test_layout_and_signature(self):
        t = S.make_open_ticket(self.secret, self.rom, 2000)
        self.assertEqual(len(t), S.OPEN_TICKET_LEN)
        self.assertEqual(t[:4], b"ROM2")
        self.assertEqual((t[4], t[5], t[6], t[7]), (3, 2, 0, 0))
        self.assertEqual(struct.unpack_from("<II", t, 8), (2000, 72))
        self.assertEqual(t[16:48], hashlib.sha256(self.rom).digest())
        self.assertEqual(t[48:80], self.pk)
        self.assertTrue(S.verify(self.pk, t[:80], t[80:]))
        self.assertEqual(S.check_open_module(t, self.rom, V0_PK), [])

    def test_tamper(self):
        t = bytearray(S.make_open_ticket(self.secret, self.rom, 2000))
        t[4] = 5                                                   # başka yuvaya taşınamaz
        self.assertIn("imza tutmuyor", S.check_open_module(bytes(t), self.rom, V0_PK))
        t = bytearray(S.make_open_ticket(self.secret, self.rom, 2000))
        t[48:80] = S.public_key(os.urandom(32))                    # anahtar değiştirilemez
        self.assertIn("imza tutmuyor", S.check_open_module(bytes(t), self.rom, V0_PK))
        t = S.make_open_ticket(self.secret, self.rom, 2000)
        self.assertIn("bilette çekirdeğin anahtarı var", S.check_open_module(t, self.rom, self.pk))
        self.assertIn("bilet başka bir görüntü için", S.check_open_module(t, api2_image(uid=0x12345679), V0_PK))

    def test_refusals(self):
        for rom in (api2_image(api=1), api2_image(uid=0), api2_image(uid=0x42393102), api2_image(uid=0x4239FFFF)):
            with self.assertRaises(SystemExit):
                S.make_open_ticket(self.secret, rom, 2000)
        S.make_open_ticket(self.secret, api2_image(uid=0x42380000), 2000)        # ad alanının dışı geçer
        saved = S.public_from_header
        try:
            S.public_from_header = lambda: self.pk                                # yazar anahtarı = çekirdeğin anahtarı
            with self.assertRaises(SystemExit):
                S.make_open_ticket(self.secret, self.rom, 2000)
        finally:
            S.public_from_header = saved

    def test_weak_key_and_uid(self):
        """check_open_module çekirdekle aynı kuralları uygular (zayıf anahtar, uid ad alanı): verify-module saatin
        "ERR Y KEY" / "ERR Y UID" diyeceği bileti "uyuyor" diye geçirmez."""
        pk_id, pk_zero, pk_y2 = bytes([1]) + bytes(31), bytes(32), bytes([2]) + bytes(31)
        neg1 = bytes([0xEC]) + b"\xff" * 30 + bytes([0x7F])                        # y = -1 (mertebe 2)
        for pk in (pk_id, pk_zero, pk_y2, neg1):
            self.assertFalse(S.pk_ok(pk))
        self.assertTrue(S.pk_ok(V0_PK) and S.pk_ok(self.pk))
        t = bytearray(S.make_open_ticket(self.secret, self.rom, 2000))
        t[48:80] = pk_id                                                           # küçük mertebeli anahtar
        self.assertIn("yazar anahtarı zayıf (küçük mertebeli ya da eğride değil)", S.check_open_module(bytes(t), self.rom, V0_PK))
        for uid in (0, 0x42393102):                                                # make_open_ticket'i atlayarak elle imzalanmış
            rom = api2_image(uid=uid)
            body = (b"ROM2" + bytes([3, 2, 0, 0]) + struct.pack("<II", 2000, 72) + hashlib.sha256(rom).digest() + self.pk)
            bad = S.check_open_module(body + S.sign(self.secret, body), rom, V0_PK)
            self.assertIn(f"uid 0x{uid:08X}: 0 olamaz, 0x4239xxxx bizim modüllere ayrılmış", bad)
            self.assertNotIn("imza tutmuyor", bad)


class Cli(unittest.TestCase):
    def test_keygen_sign_verify(self):
        with tempfile.TemporaryDirectory() as d:
            d = Path(d)
            key = d / "yazar.key"
            r = run("author-keygen", key)
            self.assertEqual(r.returncode, 0, r.stderr)
            self.assertEqual(os.stat(key).st_mode & 0o777, 0o600)
            self.assertEqual(len(key.read_text().strip()), 64)
            pk = S.public_key(bytes.fromhex(key.read_text().strip()))
            self.assertIn(S.fingerprint_text(pk), r.stdout)
            self.assertIn("Tam parmak izi: " + S.fingerprint_full(pk), r.stdout)
            self.assertNotEqual(run("author-keygen", key).returncode, 0)          # üstüne yazmaz
            rom = d / "dn.rom"
            rom.write_bytes(api2_image())
            r = run("sign-module-open", rom, "--key", key)
            self.assertEqual(r.returncode, 0, r.stderr)
            self.assertIn(S.fingerprint_text(pk), r.stdout)
            self.assertIn("Tam parmak izi: " + S.fingerprint_full(pk), r.stdout)
            bundle = (d / "dn.romod").read_bytes()
            self.assertEqual(len(bundle), 144 + 72)
            self.assertEqual(bundle[48:80], pk)
            r = run("verify-module", d / "dn.romod")
            self.assertEqual(r.returncode, 0, r.stderr)
            self.assertIn("Tam parmak izi: " + S.fingerprint_full(pk), r.stdout)
            self.assertIn("Açık modül bileti", r.stdout)
            (d / "dn.romod").write_bytes(bundle[:100] + bytes([bundle[100] ^ 1]) + bundle[101:])
            self.assertNotEqual(run("verify-module", d / "dn.romod").returncode, 0)

    def test_key_required_and_ours_refused(self):
        with tempfile.TemporaryDirectory() as d:
            rom = Path(d) / "dn.rom"
            rom.write_bytes(api2_image())
            self.assertEqual(run("sign-module-open", rom).returncode, 2)          # --key zorunlu (argparse)
            TMP_KEY.write_text(os.urandom(32).hex() + "\n")                       # BLE91_KEY: geçici "bizim" anahtar
            try:
                r = run("sign-module-open", rom, "--key", TMP_KEY)
                self.assertNotEqual(r.returncode, 0)
                self.assertIn("çekirdeğin imza anahtarı", r.stderr)
                self.assertNotEqual(run("author-keygen", TMP_KEY).returncode, 0)
            finally:
                TMP_KEY.unlink()
            self.assertFalse((Path(d) / "dn.romod").exists())


def man(**changes) -> dict:
    """api2_image(mid=9) başlığıyla aynı kimlikte geçerli manifest (None: alan silinir)."""
    m = {"manifest": 1, "uid": 0x12345678, "label": "TT", "slot": 9, "flags": 0,
         "name": {"en": "Test", "tr": "Deneme Ğ"}, "author": "Yazar Bir", "github": "yazar-bir", "version": "0.3",
         "about": {"en": "Test module.", "tr": "Deneme modülü."}, "min_kernel": "0.2.0-dev20",
         "keys": [{"key": "A", "text": {"en": "Count", "tr": "Say"}}, {"key": "L_LONG", "text": {"en": "Reset"}}],
         "settings": [{"id": 1, "type": "bool", "label": {"en": "Beep"}, "default": False},
                      {"id": 2, "type": "int", "label": {"en": "Step"}, "min": 1, "max": 9, "step": 2,
                       "unit": {"en": "s", "tr": "sn"}, "default": 3},
                      {"id": 3, "type": "choice", "label": {"en": "Side", "tr": "Yön"},
                       "options": [{"en": "Left", "tr": "Sol"}, {"en": "Right"}], "default": 1}]}
    for k, v in changes.items():
        if v is None:
            m.pop(k, None)
        else:
            m[k] = v
    return m


def man_image(js: bytes | None = None, m: dict | None = None, bit: bool = True) -> bytes:
    """api2_image (yuva 9) + .data'nın hemen ardında manifest bloğu (ham JSON baytları; denetlenmez) + tablo."""
    if js is None:
        js = MM.canonical(m if m is not None else man())
    im = bytearray(api2_image(mid=9)[:64])
    im += MM.pack(js)
    ro = len(im)
    im += struct.pack("<HHHH", 52 // 4, 0x8000 | 60 // 4, 0xFFFF, 0xFFFF)
    im += b"\xFF" * (-len(im) % 8)
    if bit:
        im[7] |= MM.RSV_MANIFEST
    struct.pack_into("<I", im, 8, len(im))
    struct.pack_into("<I", im, 40, ro)
    return bytes(im)


class Manifest(unittest.TestCase):
    """Faz 7: sign-module-open geçersiz manifesti imzalamaz; verify-module mod bilgisini terminal güvenli yazar."""

    def test_valid_and_absent(self):
        self.assertEqual(S.manifest_problems(man_image()), [])
        self.assertEqual(S.manifest_problems(api2_image()), [])                # manifestsiz: denetlenecek bir şey yok
        self.assertEqual(S.manifest_problems(man_image(bit=False)), [])        # bitsiz blok: uygulama da okumaz
        self.assertEqual(S.manifest_problems(b"\xff" * 64), [])                 # modül değil: make_open_ticket reddeder

    def test_problems(self):
        cases = {
            "BLE91": MM.canonical(man(author="BLE91")),
            "ayrılmış": MM.canonical(man(author="ble 91", name="bozuk")),       # ayrılmış ad önce gelir
            "(name)": MM.canonical(man(name={"en": "*Test"})),
            "(settings)": MM.canonical(man(settings=[{"id": 1, "type": "text", "label": {"en": "x"}, "default": ""}])),
            "(json)": b'{"manifest": 1,',
            "tek biçim": json.dumps(man(), ensure_ascii=False).encode("utf-8"),  # boşluklu: build.py yazmamış
            "başlık": MM.canonical(man(slot=10)),                               # kimlik başlıkla aynı değil
        }
        for needle, js in cases.items():
            bad = S.manifest_problems(man_image(js))
            self.assertTrue(bad, needle)
            self.assertIn(needle, "; ".join(bad), needle)
        im = bytearray(api2_image(mid=9))                                       # bit var, blok yok
        im[7] |= MM.RSV_MANIFEST
        self.assertIn("bulunamadı", "; ".join(S.manifest_problems(bytes(im))))

    def test_layout_refused(self):
        """Elle hazırlanmış görüntü: blok .data'nın ardında değil ya da düzeltme girdisi blokta; build.py ile aynı kural."""
        base = man_image()
        start = MM.locate(base)[0]
        self.assertEqual(S.manifest_problems(base), [])
        im = bytearray(base[:start] + bytes(8) + base[start:])                  # blok .data sonundan 8 bayt sonra
        struct.pack_into("<I", im, 40, struct.unpack_from("<I", im, 40)[0] + 8)
        struct.pack_into("<I", im, 8, len(im))
        self.assertEqual(MM.locate(bytes(im))[0], start + 8)
        msg = "; ".join(S.manifest_problems(bytes(im)))
        self.assertIn(f"başı {start + 8}, beklenen {start}", msg)
        im = bytearray(base)                                                    # ilk düzeltme girdisi bloğa çevrilir
        ro = struct.unpack_from("<I", im, 40)[0]
        struct.pack_into("<H", im, ro, start // 4)
        msg = "; ".join(S.manifest_problems(bytes(im)))
        self.assertIn("manifest bloğuna düşüyor", msg)

    def test_problem_text_terminal_safe(self):
        js = MM.canonical(man(name={"en": "Test", "x\u202e\u0085\u200b": "y"}))
        msg = "; ".join(S.manifest_problems(man_image(js)))
        self.assertIn("\\u202e", msg)
        for c in ("\u202e", "\u0085", "\u200b"):
            self.assertNotIn(c, msg)

    def test_printable(self):
        self.assertEqual(MM.printable("Garaj ğüş ö °"), "Garaj ğüş ö °")
        self.assertEqual(MM.printable("a\u202eb\u0085c\x1bd\u200be\u00a0f\u0308g\U000e0001"),
                         "a\\u202eb\\u0085c\\u001bd\\u200be\\u00a0f\\u0308g\\U000e0001")

    def test_dump(self):
        lines, refuse = S.manifest_lines(man_image())
        text = "\n".join(lines)
        self.assertFalse(refuse)
        for want in ("Mod adı (en): Test", "Mod adı (tr): Deneme Ğ", "Yazar adı: Yazar Bir", "GitHub adı: yazar-bir",
                     "Sürüm: 0.3", "En düşük çekirdek: 0.2.0-dev20", "Açıklama (tr): Deneme modülü.",
                     "A: Count (tr: Say)", "L uzun: Reset", "Beep", "varsayılan kapalı", "1..9, adım 2 s (tr: sn), varsayılan 3",
                     "Left (tr: Sol) | Right, varsayılan 1 (Right)", 'uid 0x12345678, saatteki ad "TT", tercih yuvası 9, bayrak 0'):
            self.assertIn(want, text)
        self.assertNotIn("Mod adı (de)", text)
        self.assertEqual(S.manifest_lines(api2_image()), ([], False))

    def test_dump_unknown_fields_not_printed(self):
        """Bilinmeyen üst alanlar katı yolda denetlenmeden gömülür: döküm yalnız bilinen alanları yazar."""
        lines, _ = S.manifest_lines(man_image(m=man(x_extra="\u202e\u0085gizli", github=None, settings=None)))
        text = "\n".join(lines)
        self.assertNotIn("gizli", text)
        self.assertNotIn("x_extra", text)
        self.assertNotIn("GitHub", text)
        self.assertNotIn("Ayarlar", text)
        for c in text:
            self.assertTrue(c == "\n" or MM.printable(c) == c, repr(c))

    def test_dump_states(self):
        lines, refuse = S.manifest_lines(man_image(MM.canonical(man(author="BLE91"))))
        self.assertTrue(refuse)
        self.assertIn("BLE91", "\n".join(lines))
        lines, refuse = S.manifest_lines(man_image(MM.canonical(man(slot=10))))
        self.assertFalse(refuse)
        self.assertIn("yok sayar", "\n".join(lines))
        lines, _ = S.manifest_lines(man_image(MM.canonical(man(settings=[{"id": 1, "type": "text"}]))))
        self.assertIn("Ayarlar: bozuk", "\n".join(lines))
        lines, _ = S.manifest_lines(man_image(MM.canonical(man(name={"en": "* "}))))
        self.assertIn("Mod adı: yok", "\n".join(lines))


class ManifestCli(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.d = Path(self.tmp.name)
        self.key = self.d / "yazar.key"
        self.assertEqual(run("author-keygen", self.key).returncode, 0)

    def tearDown(self):
        self.tmp.cleanup()

    def signed(self, js: bytes) -> Path:
        """sign-module-open'u atlayarak (elle) imzalanmış .romod: verify-module'un dökümü için."""
        rom = man_image(js)
        t = S.make_open_ticket(bytes.fromhex(self.key.read_text().strip()), rom, 2000)
        p = self.d / "elle.romod"
        p.write_bytes(t + rom)
        return p

    def test_sign_refuses_invalid(self):
        for js in (MM.canonical(man(author="BLE91")), MM.canonical(man(name={"en": "*Test"})),
                   MM.canonical(man(slot=10)), json.dumps(man()).encode()):
            rom = self.d / "kt.rom"
            rom.write_bytes(man_image(js))
            r = run("sign-module-open", rom, "--key", self.key)
            self.assertNotEqual(r.returncode, 0, js)
            self.assertIn("imzalanmadı", r.stderr)
            self.assertFalse((self.d / "kt.romod").exists())
            self.assertFalse((self.d / "kt.rom.ticket").exists())

    def test_sign_and_verify(self):
        rom = self.d / "kt.rom"
        rom.write_bytes(man_image())
        r = run("sign-module-open", rom, "--key", self.key)
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertIn("Mod adı (en): Test", r.stdout)
        r = run("verify-module", self.d / "kt.romod")
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertIn("Tam parmak izi: ", r.stdout)
        self.assertIn("Mod adı (tr): Deneme Ğ", r.stdout)
        self.assertIn("Yazar adı: Yazar Bir", r.stdout)
        self.assertLess(r.stdout.index("Tam parmak izi"), r.stdout.index("Yazar adı"))

    def test_verify_reserved_and_invalid(self):
        r = run("verify-module", self.signed(MM.canonical(man(author="BLE91"))))
        self.assertNotEqual(r.returncode, 0)
        self.assertIn("kurmaz", r.stdout + r.stderr)
        self.assertIn("Yazar adı: BLE91", r.stdout)                              # hangi ad reddedildi görünür
        r = run("verify-module", self.signed(MM.canonical(man(author="The\u202eBLE91"))))
        self.assertIn("Yazar adı: The\\u202eBLE91", r.stdout)
        self.assertNotIn("\u202e", r.stdout + r.stderr)
        r = run("verify-module", self.signed(MM.canonical(man(name={"en": "Te\u202est"}))))
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertIn("okunamadı", r.stdout)
        self.assertNotIn("\u202e", r.stdout + r.stderr)

    def test_verify_terminal_safe(self):
        r = run("verify-module", self.signed(MM.canonical(man(x="\u202e\u0085\x1b[31m"))))
        self.assertEqual(r.returncode, 0, r.stderr)
        for c in ("\u202e", "\u0085", "\x1b"):
            self.assertNotIn(c, r.stdout + r.stderr)


if __name__ == "__main__":
    unittest.main()
