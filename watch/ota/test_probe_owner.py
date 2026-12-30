#!/usr/bin/env python3
"""Sahip kartı (dev19): ble91proto.py yardımcıları ve probe.py 'owner' / 'owner-set', Bluetooth olmadan.
Saat tarafı gerçek C kodudur: açık 'O' '?' saatin protokol motorundan (core/proto.c proto_open), oturumdaki 'O' '?' / 'O' 'W'
core/owner.c'den geçer (proto shim'i, test_proto_client yükler). Bağlantı katmanı test_probe_session.FakeWatch.
Kayıt dosyası her testte geçici dizinde."""
import ctypes
import contextlib
import io
import sys
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import ble91proto as B  # noqa: E402
import probe as P  # noqa: E402
import test_proto_client as T  # noqa: E402  (shim'i yükler)
import test_probe_session as S  # noqa: E402

LIB = T.LIB
for name, args, res in (("shim_owner_cmd", [ctypes.c_char_p, ctypes.c_int, ctypes.c_void_p, ctypes.c_int], ctypes.c_int),
                        ("shim_owner_clear", [], None), ("shim_owner_full", [ctypes.c_int], None),
                        ("shim_owner_changes", [], ctypes.c_int)):
    fn = getattr(LIB, name)
    fn.argtypes, fn.restype = args, res

CARD = dict(name="Emek Suna", mail="me@ab.test", tel="+00 76 123 4567")
LINE = b"O|Emek Suna|me@ab.test|+00 76 123 4567"


def owner_cmd(b: bytes) -> bytes | None:
    """main.c ble_on_cmd'in oturumdaki sahip kartı yolu (gerçek core/owner.c)."""
    r = ctypes.create_string_buffer(200)
    n = LIB.shim_owner_cmd(b, len(b), r, 200)
    return None if n < 0 else r.raw[:n]


class OwnerWatch(S.FakeWatch):
    """FakeWatch + main.c'nin oturumdaki 'O' komutları. Açık yol FakeWatch.write -> gerçek proto_open (shim'in owner'ı)."""

    def handle(self, b: bytes) -> bytes:
        if not self.legacy and b[:1] == b"O":
            r = owner_cmd(b)
            if r is not None:
                return r
        return super().handle(b)


def fill_card():
    LIB.shim_owner_clear()
    for f, v in CARD.items():
        assert owner_cmd(B.owner_write(f, v)) == b"OK OW"


class Helpers(unittest.TestCase):
    def setUp(self):
        LIB.shim_owner_clear()

    def test_parse_and_build(self):
        self.assertEqual(B.parse_owner(LINE), CARD)
        self.assertEqual(B.parse_owner(b"O|||"), dict(name="", mail="", tel=""))
        self.assertEqual(B.parse_owner(b"O|||+00 76 123 4567")["tel"], "+00 76 123 4567")
        self.assertEqual(B.owner_write("name", "Emek Suna"), b"OW\x00Emek Suna")
        self.assertEqual(B.owner_write("mail", ""), b"OW\x01")
        for bad in (b"ERR AUTH", b"ERR O", b"O||", b"O|a|b|c|d", b"O|a\x01||", b"O|\xff||"):
            with self.assertRaises(B.ProtoError):
                B.parse_owner(bad)
        for f, v in (("name", "x" * 41), ("mail", "x" * 61), ("tel", "1" * 25), ("tel", "1|2"), ("name", "a\tb"), ("adres", "x")):
            with self.assertRaises(ValueError):
                B.owner_write(f, v)

    def test_python_matches_c(self):
        """Python'un owner_valid kararı saatinkiyle (core/owner.c) aynı: sınırlar, UTF-8 kenarları, yasak karakterler."""
        samples = [b"", b"a", b"Emek Suna", b"G\xc3\xbcl \xc5\x9eahin", b"a|b", b"\x00", b"\x1f", b"\x7f", b" ", b"~",
                   b"\xc0\x80", b"\xc1\xbf", b"\xc2\x80", b"\xdf\xbf", b"\xe0\x9f\xbf", b"\xe0\xa0\x80", b"\xed\x9f\xbf",
                   b"\xed\xa0\x80", b"\xee\x80\x80", b"\xef\xbf\xbf", b"\xf0\x8f\xbf\xbf", b"\xf0\x90\x80\x80",
                   b"\xf4\x8f\xbf\xbf", b"\xf4\x90\x80\x80", b"\xf5\x80\x80\x80", b"\xff", b"\x80", b"\xc3", b"\xe2\x82",
                   b"\xf0\x9f\x98\x80", b"\xc3\x28", b"\xc5\x9f" * 20, b"\xc5\x9f" * 20 + b"a", b"x" * 24, b"x" * 25,
                   b"x" * 40, b"x" * 41, b"x" * 60]
        # C1 denetimleri ve yön/biçim karakterleri ile komşuları
        samples += [b"a" + chr(c).encode() + b"b" for c in (*range(0x7E, 0xA2), 0x200C, 0x200D, 0x200E, 0x200F, 0x2010,
                                                             *range(0x2028, 0x2031), *range(0x2064, 0x206B), 0xFEFF)]
        samples += [bytes([a, b_]) for a in range(0xC0, 0x100, 3) for b_ in (0x00, 0x7F, 0x80, 0x9F, 0xA0, 0xBF, 0xC0)]
        diff = []
        for i, f in enumerate(B.OWNER_FIELDS):
            for v in samples:
                c = owner_cmd(b"OW" + bytes([i]) + v)
                if c == b"ERR OW STORE":
                    self.fail("beklenmeyen depo hatası")
                if (c == b"OK OW") != B.owner_valid(f, v):
                    diff.append((f, v))
        self.assertEqual(diff, [])

    def test_banned_and_compaction_request(self):
        """C1 ve yön karakterleri "ERR OW"; var olan kayıt silinince/değişince saat sıkıştırma ister (yeni ve aynı değerde istemez)."""
        for v in ("Emek\u009b", "\u202email", "\u2066+00\u2069", "a\u200eb"):
            with self.assertRaises(ValueError):
                B.owner_write("mail", v)
            self.assertEqual(owner_cmd(b"OW\x01" + v.encode()), b"ERR OW")
        steps = [("name", "Emek Suna", 0), ("name", "Emek Suna", 0), ("name", "Emek Suno", 1), ("name", "", 2), ("name", "", 2),
                 ("tel", "+00", 2), ("tel", "+42", 3)]
        for f, v, want in steps:
            self.assertEqual(owner_cmd(B.owner_write(f, v)), b"OK OW")
            self.assertEqual(LIB.shim_owner_changes(), want, (f, v))

    def test_open_path(self):
        """Açık yol (gerçek proto_open): 'O' '?' oturumsuz ve pencere kapalıyken cevaplanır, deneme hakkını yakmaz;
        'O' 'W' açık yoldan reddedilir (-1 -> "ERR AUTH"), kart değişmez."""
        w = T.Watch()
        fill_card()
        self.assertEqual(w.send(b"O?"), LINE)
        w.open_window()
        self.assertEqual(w.send(b"O?"), LINE)
        self.assertIsNone(w.send(B.owner_write("name", "Mallory")))
        self.assertIsNone(w.send(b"OW\x00"))                             # açık silme de yok
        self.assertIsNone(w.send(b"O?x"))
        self.assertEqual(w.send(b"O?"), LINE)
        T.pair(w)                                                        # pencerenin tek hakkı yanmamıştı: eşleşme yapılır
        LIB.shim_owner_clear()
        self.assertEqual(w.send(b"O?"), b"O|||")


class ProbeOwner(S.Base):
    def setUp(self):
        super().setUp()
        LIB.shim_owner_clear()

    async def test_owner_without_record(self):
        """Kayıt dosyası yokken: H, sonra şifresiz 'O?'; oturum kurulmaz, kayıt dosyası yazılmaz."""
        fw = OwnerWatch()
        fill_card()
        c, w = await self.connect(fw, "owner")
        self.assertIsNone(w.sess)
        with contextlib.redirect_stdout(self.out):
            P.owner_print(await P.owner_read(w), w.sess is not None)
        out = self.out.getvalue()
        self.assertIn("eşleşmesiz, şifresiz", out)
        for v in CARD.values():
            self.assertIn(v, out)
        self.assertEqual(c.writes, [b"H", b"O?"])
        self.assertEqual(fw.received, [])                                # main.c'ye (oturum yoluna) hiçbir şey gitmedi
        self.assertFalse(self.path.exists())

    async def test_owner_empty(self):
        fw = OwnerWatch()
        c, w = await self.connect(fw, "owner")
        with contextlib.redirect_stdout(self.out):
            P.owner_print(await P.owner_read(w), False)
        self.assertIn("Saatte sahip kartı yok", self.out.getvalue())

    async def test_owner_with_record_sealed_and_plain(self):
        """Kayıt varken okuma şifreli oturumda ('O?' açık gitmez); --plain ile oturumsuz."""
        fw = OwnerWatch()
        self.pre_pair(fw)
        fill_card()
        c, w = await self.connect(fw, "owner")
        self.assertIsNotNone(w.sess)
        self.assertEqual(await P.owner_read(w), CARD)
        self.assertEqual(fw.received, [b"O?"])
        self.assertNotIn(b"O?", c.writes)
        c3 = S.FakeClient(fw)                                            # yeni bağlantı: saat eski oturumu düşürür
        w3 = P.Watch(c3, self.store)
        await w3.start()
        with contextlib.redirect_stdout(self.out):
            await w3.begin("owner", plain=True)
        self.assertIsNone(w3.sess)
        self.assertEqual(await P.owner_read(w3), CARD)
        self.assertEqual(c3.writes, [b"H", b"O?"])

    async def test_owner_set(self):
        """Oturumda yazar, verilmeyen alan değişmez, boş değer siler; UTF-8 bozulmadan döner; yazmalar şifreli."""
        fw = OwnerWatch()
        self.pre_pair(fw)
        c, w = await self.connect(fw, "owner-set")
        with contextlib.redirect_stdout(self.out):
            await P.owner_set(w, dict(name="Emek Suna", mail="me@ab.test", tel="+00 76 123 4567"))
        self.assertEqual(owner_cmd(b"O?"), LINE)
        self.assertIn("Telefon: +00 76 123 4567", self.out.getvalue())
        self.assertFalse(any(x[:2] == b"OW" for x in c.writes))           # hiçbiri açık gitmedi
        with contextlib.redirect_stdout(self.out):
            await P.owner_set(w, dict(name="G\u00fcl \u015eahin", mail="", tel=None))
        self.assertEqual(await P.owner_read(w), dict(name="G\u00fcl \u015eahin", mail="", tel="+00 76 123 4567"))
        self.assertIn("Ad soyad: G\u00fcl \u015eahin", self.out.getvalue())

    async def test_owner_set_refused(self):
        """Kayıtsız (oturumsuz) owner-set çıkar; geçersiz değer hiçbir şey göndermeden reddedilir; depo dolu anlaşılır."""
        fw = OwnerWatch()
        c, w = await self.connect(fw, "owner")                          # kayıt yok: oturumsuz bağlantı
        with self.assertRaises(P.ProbeError) as cm:
            await P.owner_set(w, dict(name="X", mail=None, tel=None))
        self.assertIn("yalnız eşleşmiş", str(cm.exception))
        self.assertEqual(c.writes, [b"H"])
        self.pre_pair(fw)
        c, w = await self.connect(fw, "owner-set")
        n0 = len(fw.received)
        for vals in (dict(name="a" * 41), dict(name="ok", tel="1|2"), dict(mail="a\nb"), {}):
            with self.assertRaises(P.ProbeError):
                await P.owner_set(w, vals)
        self.assertEqual(len(fw.received), n0)                          # ilk alan geçerli olsa da hiçbiri gönderilmedi
        LIB.shim_owner_full(1)
        with self.assertRaises(P.ProbeError) as cm:
            await P.owner_set(w, dict(name="Emek Suna"))
        self.assertIn("depo dolu", str(cm.exception))
        with contextlib.redirect_stdout(self.out):
            await P.owner_set(w, dict(name=""))                         # silme dolu depoda da olur
        LIB.shim_owner_full(0)

    async def test_open_write_refused_by_watch(self):
        """Saate açık yoldan 'O' 'W' gelirse "ERR AUTH": kart değişmez (gerçek proto_open)."""
        fw = OwnerWatch()
        fill_card()
        c, w = await self.connect(fw, "owner")
        r = await w.cmd(B.owner_write("name", "Mallory"))
        self.assertEqual(r, "ERR AUTH")
        self.assertEqual(owner_cmd(b"O?"), LINE)


class MainOwner(S.Base):
    run_main = S.Main.run_main                                           # S.Main'in testleri burada yeniden koşmasın

    def setUp(self):
        super().setUp()
        LIB.shim_owner_clear()

    async def test_main_owner_no_record(self):
        fw = OwnerWatch()
        fill_card()
        clients = await self.run_main(fw, ["owner"])
        self.assertIn("Ad soyad: Emek Suna", self.out.getvalue())
        self.assertEqual(clients[0].writes, [b"H", b"O?"])
        self.assertFalse(self.path.exists())

    async def test_main_owner_set_and_read(self):
        fw = OwnerWatch()
        self.pre_pair(fw)
        await self.run_main(fw, ["owner-set", "--name", "Emek Suna", "--tel", "+00 76 123 4567"])
        self.assertEqual(owner_cmd(b"O?"), b"O|Emek Suna||+00 76 123 4567")
        clients = await self.run_main(fw, ["owner", "--plain"])
        self.assertEqual(clients[0].writes, [b"H", b"O?"])
        await self.run_main(fw, ["owner-set", "--tel", ""])
        self.assertEqual(owner_cmd(b"O?"), b"O|Emek Suna||")

    async def test_main_owner_old_kernel(self):
        """dev19 öncesi (eski açık yol, 'ERR ?'): anlaşılır hata."""
        with self.assertRaises(P.ProbeError) as cm:
            await self.run_main(S.FakeWatch(legacy=True), ["owner"])
        self.assertIn("sahip kartını bilmiyor", str(cm.exception))


if __name__ == "__main__":
    unittest.main()
