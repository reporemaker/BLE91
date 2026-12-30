"""probe.py light (dev22, 'G' 'L' / 'E' 'L'): argüman ayrıştırma, cevap metni, komut sırası. Saate bağlanmaz;
dizgeler çekirdeğin 'G' 'L' / 'E' 'L' satırı gibidir (firmware/src/main.c, core/light.h)."""
import asyncio
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
import probe  # noqa: E402


class Args(unittest.TestCase):
    def test_good(self):
        self.assertEqual(probe.light_args(["2", "yesil"]), (1, 0))
        self.assertEqual(probe.light_args(["5", "beyaz"]), (3, 6))
        self.assertEqual(probe.light_args(["1", "turkuaz"]), (0, 4))

    def test_all_colors_in_core_order(self):
        for i, n in enumerate(("yesil", "mavi", "kirmizi", "sari", "turkuaz", "mor", "beyaz")):
            self.assertEqual(probe.light_args(["3", n]), (2, i))

    def test_turkish_spelling_and_case(self):
        self.assertEqual(probe.light_args(["2", "yeşil"]), (1, 0))
        self.assertEqual(probe.light_args(["2", "kırmızı"]), (1, 2))
        self.assertEqual(probe.light_args(["2", "sarı"]), (1, 3))
        self.assertEqual(probe.light_args(["2", "MAVİ"]), (1, 1))          # büyük İ: lower() 'i̇' üretir, önce değiştirilir
        self.assertEqual(probe.light_args(["2", "KIRMIZI"]), (1, 2))
        self.assertEqual(probe.light_args(["2", "Beyaz"]), (1, 6))

    def test_bad(self):
        for bad in (["4", "mavi"], ["2", "pembe"], ["2"], [], ["0", "mavi"], ["2", "mavi", "x"], ["x", "mavi"], ["-1", "mavi"]):
            with self.assertRaises(ValueError, msg=bad):
                probe.light_args(bad)


class Text(unittest.TestCase):
    def test_ok(self):
        self.assertEqual(probe.light_text("GL|1|0"), "Işık: 2 sn, yeşil")
        self.assertEqual(probe.light_text("GL|3|6"), "Işık: 5 sn, beyaz")
        self.assertEqual(probe.light_text("GL|0|2"), "Işık: 1 sn, kırmızı")

    def test_old_watch(self):
        self.assertEqual(probe.light_text("G|7|0|1|2|3"), "Saat ışık ayarını bilmiyor (dev22'den eski)")

    def test_bad(self):
        for r in ("GL|4|0", "GL|0|7", "GL|1", "GL|1|0|0", "GL|x|0", "ERR GL", "", "GL|-1|0"):
            with self.assertRaises(ValueError, msg=r):
                probe.light_text(r)


class Command(unittest.TestCase):
    def run_cmd(self, replies, args):
        sent, out = [], []

        class W:
            async def cmd(self, b):
                sent.append(b)
                return replies[len(sent) - 1]

        asyncio.run(probe.light_command(W(), args, out.append))
        return sent, out

    def test_read(self):
        sent, out = self.run_cmd(["GL|1|6"], [])
        self.assertEqual(sent, [b"GL"])
        self.assertEqual(out, ["Işık: 2 sn, beyaz"])

    def test_read_old_watch(self):
        sent, out = self.run_cmd(["G|7|0|1"], [])
        self.assertEqual(sent, [b"GL"])
        self.assertIn("dev22'den eski", out[0])

    def test_write_then_read(self):
        sent, out = self.run_cmd(["OK EL", "GL|3|4"], ["5", "turkuaz"])
        self.assertEqual(sent, [b"EL\x03\x04", b"GL"])
        self.assertEqual(out, ["OK EL", "Işık: 5 sn, turkuaz"])

    def test_write_refused_exits_without_read(self):
        sent = []

        class W:
            async def cmd(self, b):
                sent.append(b)
                return "ERR EL"

        with self.assertRaises(SystemExit) as cm:
            asyncio.run(probe.light_command(W(), ["2", "mavi"], lambda s: None))
        self.assertIn("ERR EL", str(cm.exception))
        self.assertEqual(sent, [b"EL\x01\x01"])

    def test_bad_args_send_nothing(self):
        sent = []

        class W:
            async def cmd(self, b):
                sent.append(b)
                return ""

        with self.assertRaises(ValueError):
            asyncio.run(probe.light_command(W(), ["4", "mavi"], lambda s: None))
        self.assertEqual(sent, [])


class Parser(unittest.TestCase):
    def test_subcommand(self):
        ns = probe.build_parser().parse_args(["light", "2", "mavi"])
        self.assertEqual((ns.cmd, ns.args), ("light", ["2", "mavi"]))
        self.assertEqual(probe.build_parser().parse_args(["light"]).args, [])

    def test_bad_usage_exits_before_connect(self):
        with self.assertRaises(SystemExit):
            asyncio.run(probe.main_async(probe.build_parser().parse_args(["light", "4", "mavi"])))


if __name__ == "__main__":
    unittest.main()
