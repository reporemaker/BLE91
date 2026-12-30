"""probe.py: modules adları ('Y' 'I', dev20), 'Y' 'T' red metinleri (dev23) ve gün adı dili. Saate bağlanmaz; dizgeler
çekirdeğin cevapları gibidir (firmware/src/main.c)."""
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
import probe  # noqa: E402


class Names(unittest.TestCase):
    def test_label(self):
        self.assertEqual(probe.module_label("504c0000"), "PL")
        self.assertEqual(probe.module_label("64452000"), "dE")
        self.assertIsNone(probe.module_label("00000000"))
        self.assertIsNone(probe.module_label("2d2d0000"))
        self.assertIsNone(probe.module_label("zz"))

    def test_name(self):
        self.assertEqual(probe.module_name(9, "YI|9|64450000|0102030405060708|1200|0|y"), "*dE (yabancı)")
        self.assertEqual(probe.module_name(9, "YI|9|00000000|0102030405060708|1200|0|y"), "yabancı")
        self.assertEqual(probe.module_name(3, "YI|3|48410000|-|900|0|o"), "HA Home Assistant")
        self.assertEqual(probe.module_name(7, "YI|7|38000000|-|700|0|o"), "8 karar topu")
        self.assertEqual(probe.module_name(0, "ERR Y"), "PL telefonu bul")
        self.assertEqual(probe.module_name(12, "ERR YI"), "?")

    def test_day_lang(self):
        self.assertEqual([probe.day_lang_name(v) for v in (0, 1, 2)], ["TR", "EN", "DE"])
        self.assertEqual(probe.day_lang_name(5), "? (5)")


class Refusal(unittest.TestCase):
    def test_texts(self):
        self.assertIn("yaklaşık 42 sn", probe.ticket_refusal("ERR Y BUSY 42"))
        self.assertIn("başka bir kurulum", probe.ticket_refusal("ERR Y BUSY W"))
        self.assertIn("ERR Y BUSY", probe.ticket_refusal("ERR Y BUSY"))
        self.assertEqual(probe.ticket_refusal("ERR Y KEY"), "Saat bileti kabul etmedi: ERR Y KEY")


if __name__ == "__main__":
    unittest.main()
