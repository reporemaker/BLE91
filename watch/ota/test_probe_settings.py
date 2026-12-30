"""probe.py module-settings (dev21, 'Y' 'G' ve 'Y' 'S'): değer ayrıştırma, cevap dizgeleri, dev20'nin "ERR Y" cevabı,
komut satırı. Saate bağlanmaz; dizgeler çekirdeğin cevapları gibidir (firmware/src/main.c, core/module.c mod_settings_format,
core/modlimit.c mod_ys_reply)."""
import asyncio
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
import probe  # noqa: E402

GOOD = bytes([1, 0x11, 0, 0x22, 0x5A, 0x00, 0x33, 1])


class Args(unittest.TestCase):
    def test_hex(self):
        self.assertIsNone(probe.settings_hex(None))                          # yalnız okuma
        self.assertEqual(probe.settings_hex("01112200"), bytes([1, 0x11, 0x22, 0]))
        self.assertEqual(probe.settings_hex("01 11 22 00"), bytes([1, 0x11, 0x22, 0]))
        self.assertEqual(probe.settings_hex("0A0b"), bytes([10, 11]))
        self.assertEqual(probe.settings_hex("-"), b"")                       # anahtarı sil (varsayılanlara dönüş)
        self.assertEqual(probe.settings_hex(""), b"")
        self.assertEqual(len(probe.settings_hex("00" * 60)), 60)
        for bad in ("00" * 61, "0", "zz", "0x01", "01-02"):
            with self.assertRaises(ValueError, msg=bad):
                probe.settings_hex(bad)

    def test_commands(self):
        self.assertEqual(probe.settings_get_cmd(9), b"YG\x09")
        self.assertEqual(probe.settings_set_cmd(9, GOOD), b"YS\x09" + GOOD)
        self.assertEqual(probe.settings_set_cmd(15, b""), b"YS\x0f")


class Parse(unittest.TestCase):
    def test_get(self):
        self.assertEqual(probe.parse_settings_get("YG|9|" + GOOD.hex(), 9), GOOD)
        self.assertEqual(probe.parse_settings_get("YG|9|" + GOOD.hex().upper(), 9), GOOD)
        self.assertIsNone(probe.parse_settings_get("YG|15|-", 15))          # anahtar yok
        self.assertEqual(probe.parse_settings_get("YG|0|" + "ab" * 60, 0), bytes([0xAB]) * 60)

    def test_get_errors(self):
        with self.assertRaises(probe.SettingsOld):
            probe.parse_settings_get("ERR Y", 9)                             # dev20: 'Y' 'G'yi tanımaz
        with self.assertRaises(probe.SettingsRefused) as cm:
            probe.parse_settings_get("ERR YG", 9)
        self.assertIn("yabancı", str(cm.exception))
        with self.assertRaises(probe.SettingsRefused) as cm:
            probe.parse_settings_get("ERR Y STORE", 9)
        self.assertIn("depo", str(cm.exception))
        for bad in ("YG|8|00", "YG|9|0", "YG|9|zz", "YG|9", "YG|9|00|00", "YG|9|" + "00" * 61, "YG|9|", "", "OK YS"):
            with self.assertRaises(ValueError, msg=bad):
                probe.parse_settings_get(bad, 9)

    def test_set_replies(self):
        for r in ("OK YS", "OK YS =", "ERR YS BUSY", "ERR YS FULL", "ERR YS", "ERR Y STORE"):
            self.assertTrue(probe.settings_reply_text(r), r)
        self.assertIn("aynı", probe.settings_reply_text("OK YS ="))
        self.assertIn("10 dakika", probe.settings_reply_text("ERR YS BUSY"))
        self.assertIn("kota", probe.settings_reply_text("ERR YS FULL"))
        self.assertIn("Beklenmeyen", probe.settings_reply_text("YS?"))

    def test_text(self):
        t = probe.settings_text(9, GOOD)
        self.assertIn("Yuva 9", t)
        self.assertIn(GOOD.hex(), t)
        self.assertIn("alan 1 (bool): 0", t)
        self.assertIn("alan 2 (int): 90", t)
        self.assertIn("alan 3 (choice): 1", t)
        self.assertIn("ayar yok", probe.settings_text(9, None))
        self.assertIn("BOZUK", probe.settings_text(9, bytes([2]) + GOOD[1:]))
        self.assertIn("alan yok", probe.settings_text(9, b"\x01"))
        self.assertIn("alan 4 (int): -2", probe.settings_text(4, bytes([1, 0x42, 0xFE, 0xFF])))


class Command(unittest.TestCase):
    def run_cmd(self, replies, slot, hexv):
        sent, out = [], []

        class W:
            async def cmd(self, b):
                sent.append(b)
                return replies[len(sent) - 1]

        asyncio.run(probe.settings_command(W(), slot, probe.settings_hex(hexv), out.append))
        return sent, "\n".join(out)

    def test_read(self):
        sent, out = self.run_cmd(["YG|9|" + GOOD.hex()], 9, None)
        self.assertEqual(sent, [b"YG\x09"])
        self.assertIn("alan 2 (int): 90", out)

    def test_read_old(self):
        sent, out = self.run_cmd(["ERR Y"], 9, None)
        self.assertEqual(sent, [b"YG\x09"])
        self.assertIn("Bu saat 'Y' 'G' bilmiyor (dev21 gerekir)", out)

    def test_write(self):
        sent, out = self.run_cmd(["YG|9|-", "OK YS", "YG|9|" + GOOD.hex()], 9, GOOD.hex())
        self.assertEqual(sent, [b"YG\x09", b"YS\x09" + GOOD, b"YG\x09"])
        self.assertIn("OK YS", out)
        self.assertIn("alan 2 (int): 90", out)

    def test_write_same_and_delete(self):
        sent, out = self.run_cmd(["YG|9|" + GOOD.hex(), "OK YS =", "YG|9|" + GOOD.hex()], 9, GOOD.hex())
        self.assertEqual(sent[1], b"YS\x09" + GOOD)
        self.assertIn("aynı", out)
        sent, out = self.run_cmd(["YG|9|" + GOOD.hex(), "OK YS", "YG|9|-"], 9, "-")
        self.assertEqual(sent, [b"YG\x09", b"YS\x09", b"YG\x09"])
        self.assertIn("ayar yok", out)

    def test_write_refused_no_reread(self):
        for r in ("ERR YS BUSY", "ERR YS FULL", "ERR YS", "ERR Y STORE"):
            sent, out = self.run_cmd(["YG|9|-", r], 9, GOOD.hex())
            self.assertEqual(sent, [b"YG\x09", b"YS\x09" + GOOD], r)
            self.assertIn(r, out)

    def test_write_old_never_sends_ys(self):
        sent, out = self.run_cmd(["ERR Y"], 9, GOOD.hex())
        self.assertEqual(sent, [b"YG\x09"])                                 # dev20'ye 'Y' 'S' gönderilmez
        self.assertIn("Bu saat 'Y' 'S' bilmiyor (dev21 gerekir)", out)

    def test_write_not_foreign_still_asks_kernel(self):
        sent, out = self.run_cmd(["ERR YG", "ERR YS"], 3, "01")
        self.assertEqual(sent, [b"YG\x03", b"YS\x03\x01"])                  # kararı çekirdek verir
        self.assertIn("ERR YS", out)

    def test_write_corrupt_warns(self):
        sent, out = self.run_cmd(["YG|9|-", "OK YS", "YG|9|02"], 9, "02")
        self.assertEqual(sent[1], b"YS\x09\x02")
        self.assertIn("Uyarı", out)
        self.assertIn("varsayılan", out)


class Cli(unittest.TestCase):
    def test_parser(self):
        a = probe.build_parser().parse_args(["module-settings", "9"])
        self.assertEqual((a.cmd, a.id, a.hex), ("module-settings", 9, None))
        a = probe.build_parser().parse_args(["module-settings", "15", "0111"])
        self.assertEqual((a.id, a.hex), (15, "0111"))
        with self.assertRaises(SystemExit):
            probe.build_parser().parse_args(["module-settings", "16"])

    def test_bad_hex_before_connecting(self):
        a = probe.build_parser().parse_args(["module-settings", "9", "zz"])
        with self.assertRaises(SystemExit) as cm:
            asyncio.run(probe.main_async(a))                                # tarama başlamadan durur
        self.assertIn("ONALTILIK", str(cm.exception.code))

    def test_doc(self):
        self.assertIn("module-settings YUVA [ONALTILIK|-]", probe.__doc__)


if __name__ == "__main__":
    unittest.main()
