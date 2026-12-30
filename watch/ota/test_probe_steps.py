"""probe.py steps (dev21, 'A' 'S'): cevap ayrıştırma, dev20'nin "A|…" cevabı, bayrak baytı, komut satırı. Saate bağlanmaz;
dizgeler çekirdeğin 'A' 'S' satırı gibidir (firmware/src/main.c)."""
import asyncio
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
import probe  # noqa: E402


class Parse(unittest.TestCase):
    def test_full_line(self):
        st = probe.parse_steps("AS|1|1|4321|987654|4321|9854|1")
        self.assertEqual(st, {"on": True, "foreign": True, "today": 4321, "total": 987654, "raw": 4321, "day": 9854, "chip": True})
        self.assertEqual(probe.steps_date(9854), "23.12.2026")
        self.assertEqual(probe.steps_date(1), "01.01.2000")
        self.assertIsNone(probe.steps_date(0))

    def test_off_and_unknown_day(self):
        st = probe.parse_steps("AS|0|0|0|0|0|0|0")
        self.assertFalse(st["on"] or st["foreign"] or st["chip"])
        txt = probe.steps_text(st)
        self.assertIn("KAPALI", txt)
        self.assertIn("bilinmiyor", txt)

    def test_text_lines(self):
        txt = probe.steps_text(probe.parse_steps("AS|1|0|120|3000|55|9855|1"))
        self.assertIn("açık", txt)
        self.assertIn("başka yazarların modları okuyamaz", txt)
        self.assertIn("120", txt)
        self.assertIn("3000", txt)
        self.assertIn("24.12.2026", txt)
        txt = probe.steps_text(probe.parse_steps("AS|1|1|0|0|0|9855|0"))
        self.assertIn("çalışmıyor", txt)

    def test_dev20_status_line(self):
        # dev20 'A' 'S'yi tanımaz, ivmeölçer durum satırını döner
        self.assertIsNone(probe.parse_steps("A|1|0|0|12|3|1"))
        self.assertEqual(probe.steps_text(None), "Bu saat adım sayarı bilmiyor (dev21 gerekir)")

    def test_bad(self):
        for r in ("AS|1|1|2|3|4|5", "AS|1|1|2|3|4|5|6|7", "ERR AS", "AS|2|1|2|3|4|5|1", "AS|1|1|x|3|4|5|1", "AS|1|1|-1|3|4|5|1", ""):
            with self.assertRaises(ValueError, msg=r):
                probe.parse_steps(r)


class Flags(unittest.TestCase):
    def test_flag_byte(self):
        cur = {"on": True, "foreign": True}
        self.assertEqual(probe.steps_flag_byte(cur, "on", False), 0x02)
        self.assertEqual(probe.steps_flag_byte(cur, "foreign", False), 0x01)
        self.assertEqual(probe.steps_flag_byte({"on": False, "foreign": False}, "on", True), 0x01)
        self.assertEqual(probe.steps_flag_byte({"on": False, "foreign": False}, "foreign", True), 0x02)
        self.assertEqual(probe.steps_flag_byte(cur, "on", True), 0x03)

    def test_args(self):
        self.assertEqual(probe.steps_args([]), (None, None))
        self.assertEqual(probe.steps_args(["on"]), ("on", True))
        self.assertEqual(probe.steps_args(["off"]), ("on", False))
        self.assertEqual(probe.steps_args(["foreign", "on"]), ("foreign", True))
        self.assertEqual(probe.steps_args(["foreign", "off"]), ("foreign", False))
        for bad in (["foreign"], ["maybe"], ["foreign", "x"], ["on", "off"], ["foreign", "on", "on"]):
            with self.assertRaises(ValueError, msg=bad):
                probe.steps_args(bad)


class Command(unittest.TestCase):
    def run_cmd(self, replies, args):
        sent, out = [], []

        class W:
            async def cmd(self, b):
                sent.append(b)
                return replies[len(sent) - 1]

        asyncio.run(probe.steps_command(W(), args, out.append))
        return sent, out

    def test_read(self):
        sent, out = self.run_cmd(["AS|1|1|10|20|10|9854|1"], [])
        self.assertEqual(sent, [b"AS"])
        self.assertIn("10", "\n".join(out))

    def test_set_off_keeps_foreign(self):
        sent, out = self.run_cmd(["AS|1|1|10|20|10|9854|1", "OK AS", "AS|0|1|10|20|10|9854|0"], ["off"])
        self.assertEqual(sent, [b"AS", b"AS\x02", b"AS"])
        self.assertIn("OK AS", "\n".join(out))

    def test_set_foreign_off(self):
        sent, _ = self.run_cmd(["AS|1|1|10|20|10|9854|1", "OK AS", "AS|1|0|10|20|10|9854|1"], ["foreign", "off"])
        self.assertEqual(sent[1], b"AS\x01")

    def test_set_refused(self):
        sent, out = self.run_cmd(["AS|1|1|10|20|10|9854|1", "ERR AS"], ["off"])
        self.assertEqual(sent, [b"AS", b"AS\x02"])
        self.assertIn("ERR AS", "\n".join(out))

    def test_dev20_never_sends_flags(self):
        sent, out = self.run_cmd(["A|1|0|0|12|3|1"], ["off"])
        self.assertEqual(sent, [b"AS"])                     # dev20'ye bayrak baytı gönderilmez
        self.assertEqual(out, ["Bu saat adım sayarı bilmiyor (dev21 gerekir)"])


if __name__ == "__main__":
    unittest.main()
