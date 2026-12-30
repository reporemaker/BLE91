#!/usr/bin/env python3
"""probe.py yardımcıları (Faz 3): .romod ayrıştırma (112/144 baytlık bilet) ve 'Y' 'L' onay bekleme girdisi."""
import asyncio
import contextlib
import io
import sys
import tempfile
import unittest
from unittest import mock
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import probe as P  # noqa: E402
from testimg import api2_image  # noqa: E402


class Probe(unittest.TestCase):
    def test_split(self):
        rom = api2_image()
        t1 = b"ROM1" + bytes(8) + (72).to_bytes(4, "little") + bytes(96)
        t2 = b"ROM2" + bytes(8) + (72).to_bytes(4, "little") + bytes(128)
        self.assertEqual(P.split_romod(t1 + rom), (t1, rom))
        self.assertEqual(P.split_romod(t2 + rom), (t2, rom))
        with self.assertRaises(ValueError):
            P.split_romod(b"ROT1" + bytes(200))
        with self.assertRaises(ValueError):
            P.split_romod(t2 + rom[:-8])

    def test_waiting(self):
        self.assertTrue(P.waiting_approval("Y|1:1:100|9:1:5|U9W", 9))
        self.assertFalse(P.waiting_approval("Y|1:1:100|U9", 9))
        self.assertFalse(P.waiting_approval("Y|1:1:100|U11W", 1))
        self.assertFalse(P.waiting_approval("Y|9:1:5", 9))

    def test_waiting_reads_all_pages(self):
        """7 modül, üç sayfa: yükleme işareti ve W yalnız son sayfada; ilk sayfaya bakan kaçırırdı."""
        replies = {b"YL": "Y|0:1:69500000:42393101:o|1:1:69500001:42393102:o|+2",
                   b"YL\x02": "Y|2:1:69500002:42393103:o|3:1:69500003:42393104:o|+4",
                   b"YL\x04": "Y|4:1:69500004:42393105:o|9:1:5:12345678:y|10:1:6:12345679:y|U9W"}
        sent = []

        class W:
            async def cmd(self, b):
                sent.append(b)
                return replies[b]

        import asyncio
        mods, up, wait = asyncio.run(P.module_pages(W()))
        self.assertEqual(sorted(mods), [0, 1, 2, 3, 4, 9, 10])
        self.assertEqual((up, wait), (9, True))
        self.assertEqual(sent, [b"YL", b"YL\x02", b"YL\x04"])
        sent.clear()
        self.assertTrue(asyncio.run(P.approval_waiting(W(), 9)))
        self.assertFalse(asyncio.run(P.approval_waiting(W(), 1)))
        replies[b"YL\x04"] = replies[b"YL\x04"].replace("U9W", "U9")
        self.assertFalse(asyncio.run(P.approval_waiting(W(), 9)))

    def test_module_info_old_kernel(self):
        class W:
            async def cmd(self, b):
                assert b == b"YI\x05"
                return "ERR Y"

        import asyncio
        self.assertEqual(P.module_info_text(asyncio.run(P.module_info(W(), 5))), "Bu saat 'Y' 'I' bilmiyor (dev20'den eski)")
        self.assertEqual(P.module_info_text("ERR YI"), "Yuva boş ya da kayıt okunamadı")
        self.assertEqual(asyncio.run(P.module_info(type("X", (), {"cmd": lambda s, b: _r("YI|9|54540000|0102030405060708|72|00|y")})(), 9)),
                         "YI|9|54540000|0102030405060708|72|00|y")
        t = P.module_info_text("YI|9|54540000|0102030405060708|72|00|y")
        self.assertIn("yabancı", t)
        self.assertIn("0102030405060708", t)
        t = P.module_info_text("YI|1|54540000|-|100|00|o")
        self.assertIn("bizim", t)


def romod(mid=9):
    """Sınama için 144 baytlık açık biletli .romod: yalnız biçim önemli (saat sahte)."""
    ticket = b"ROM2" + bytes([mid]) + bytes(3) + (5).to_bytes(4, "little") + (72).to_bytes(4, "little") + bytes(128)
    return ticket, api2_image()


class FakeWatch:
    """module_upload'un kullandığı yüzey: long_cmd ('Y' 'T'), cmd; sess yok (eski yol), mtu 100. Gönderilenler `sent`te.
    `lists`: 'Y' 'L' cevap kuyruğu (biterse sonuncusu tekrarlanır); `replies`: komut -> cevap kuyruğu ("YT", "YD", "YF")."""

    def __init__(self, yt, lists, yf="OK YF", yd=None):
        self.sent, self.yt, self.lists, self.yf, self.yd = [], yt, list(lists), yf, yd
        self.sess = None
        self.c = type("C", (), {"mtu_size": 100})()

    async def long_cmd(self, b, timeout=0):
        self.sent.append(b[:2])
        return self.yt

    async def cmd(self, b):
        self.sent.append(b[:2])
        if b[:2] == b"YL":
            return self.lists.pop(0) if len(self.lists) > 1 else self.lists[0]
        if b[:2] == b"YD":
            return self.yd if self.yd is not None else f"OK YD {int.from_bytes(b[2:4], 'big') + len(b) - 4}"
        if b[:2] == b"YF":
            return self.yf
        raise AssertionError(b)


async def _fast_sleep(_s):
    pass


def run_upload(w, mid=9):
    """module_upload'u hızlı uykuyla çalıştırır. Döner: (SystemExit iletisi ya da None, yazılan metin)."""
    ticket, rom = romod(mid)
    out = io.StringIO()
    with tempfile.TemporaryDirectory() as d:
        f = Path(d) / "m.romod"
        f.write_bytes(ticket + rom)
        msg = None
        with mock.patch.object(P.asyncio, "sleep", _fast_sleep), contextlib.redirect_stdout(out):
            try:
                asyncio.run(P.module_upload(w, f))
            except SystemExit as e:
                msg = str(e)
    return msg, out.getvalue()


def kinds(w):
    return [c.decode() for c in w.sent]


class UploadOrder(unittest.TestCase):
    def test_dev22_approve_then_data(self):
        w = FakeWatch("OK YT ONAY", ["Y|U9W", "Y|U9W", "Y|U9", "Y|9:1:5:12345678:y"], yf="OK YF")
        msg, out = run_upload(w)
        self.assertIsNone(msg)
        k = kinds(w)
        self.assertEqual(k[0], "YT")
        first_d = k.index("YD")
        # ilk 'Y' 'D'den önceki son liste cevabı W'siz olmalı: üç 'Y' 'L' (W, W, W'siz) 'Y' 'D'den önce
        self.assertEqual(k[1:first_d], ["YL", "YL", "YL"])
        self.assertEqual(k.count("YF"), 1)
        self.assertGreater(k.index("YF"), k.index("YD"))
        self.assertIn("Yazar parmak izi", out)
        self.assertIn("Yuva 9", out)

    def test_dev22_cancel_with_L_sends_no_data(self):
        w = FakeWatch("OK YT ONAY", ["Y|U9W", "Y|U9W", "Y|1:1:100"])      # son cevapta yükleme işareti yok: kısa L
        msg, out = run_upload(w)
        self.assertIn("iptal", msg)
        self.assertIn("hiçbir şey gönderilmedi", msg)
        self.assertNotIn("YD", kinds(w))
        self.assertNotIn("YF", kinds(w))

    def test_dev22_timeout_before_approval_sends_no_data(self):
        w = FakeWatch("OK YT ONAY", ["Y|U9W", "Y|U9W", "Y|1:1:100"])      # 30 sn doldu: işaret kalkar
        msg, _ = run_upload(w)
        self.assertIn("30 sn doldu", msg)
        self.assertNotIn("YD", kinds(w))

    def test_dev22_still_waiting_after_40s(self):
        w = FakeWatch("OK YT ONAY", ["Y|U9W"])                            # hep W: 80 yoklamadan sonra çıkar
        msg, _ = run_upload(w)
        self.assertIn("40 sn", msg)
        self.assertEqual(kinds(w).count("YL"), 80)
        self.assertNotIn("YD", kinds(w))

    def test_dev22_other_slot_marker_is_cancel(self):
        w = FakeWatch("OK YT ONAY", ["Y|U9W", "Y|U4"])                    # başka yuvanın yüklemesi: bizimki yok
        msg, _ = run_upload(w)
        self.assertIn("iptal", msg)
        self.assertNotIn("YD", kinds(w))

    def test_dev22_yf_refused_exits(self):
        w = FakeWatch("OK YT ONAY", ["Y|U9W", "Y|U9"], yf="ERR Y UID 3")
        msg, _ = run_upload(w)
        self.assertIn("ERR Y UID 3", msg)
        self.assertIn("kabul etmedi", msg)
        self.assertEqual(kinds(w).count("YL"), 2)                         # reddedilince kurulum yoklaması yok

    def test_dev22_old_onay_reply_is_refused(self):
        w = FakeWatch("OK YT ONAY", ["Y|U9W", "Y|U9"], yf="OK YF ONAY")   # onaylı yolda "OK YF ONAY" artık yok
        msg, _ = run_upload(w)
        self.assertIn("OK YF ONAY", msg)

    def test_dev22_yd_refused_exits(self):
        w = FakeWatch("OK YT ONAY", ["Y|U9W", "Y|U9"], yd="ERR YD")
        msg, _ = run_upload(w)
        self.assertIn("ERR YD", msg)
        self.assertNotIn("YF", kinds(w))

    def test_old_order_unchanged(self):
        """dev21 ve bizim modül: "OK YT" -> veri -> 'Y' 'F' "OK YF ONAY" -> onay bekleme -> kurulu."""
        w = FakeWatch("OK YT", ["Y|U9W", "Y|U9", "Y|9:1:5:12345678:y"], yf="OK YF ONAY")
        msg, out = run_upload(w)
        self.assertIsNone(msg)
        k = kinds(w)
        self.assertEqual(k[:2], ["YT", "YD"])                              # veri hemen, yoklamadan önce
        self.assertLess(k.index("YF"), k.index("YL"))
        self.assertIn("Yazar parmak izi", out)

    def test_old_order_plain_ok(self):
        w = FakeWatch("OK YT", ["Y|9:1:5:12345678:y"], yf="OK YF")
        msg, _ = run_upload(w)
        self.assertIsNone(msg)

    def test_ticket_refused(self):
        w = FakeWatch("ERR Y BUSY", ["Y"])
        msg, _ = run_upload(w)
        self.assertIn("ERR Y BUSY", msg)
        self.assertEqual(kinds(w), ["YT"])


async def _r(s):
    return s


if __name__ == "__main__":
    unittest.main()
