"""probe.py 'Y' 'L' ayrıştırıcısı: dev18 sayfalı (uid'li) ve dev17 eski biçim. Dizgeler çekirdeğin mod_list_format
çıktısı gibidir (firmware/src/test/test_core.c bölüm 7)."""
import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
import probe  # noqa: E402


class ModList(unittest.TestCase):
    def test_dev18_page_with_next(self):
        page, nxt = probe.parse_module_page("Y|0:1:69500000:00000000:o|1:2:69500001:42393102:o|+2")
        self.assertEqual(nxt, 2)
        self.assertEqual(page[0], ("1", 0x69500000, 0))
        self.assertEqual(page[1], ("2", 0x69500001, 0x42393102))

    def test_dev18_last_page_upload_marker(self):
        page, nxt = probe.parse_module_page("Y|12:1:6950000c:4239310c:y|15:1:6950000f:4239310f:y|U15W")
        self.assertIsNone(nxt)
        self.assertEqual(sorted(page), [12, 15])

    def test_dev17_format(self):
        page, nxt = probe.parse_module_page("Y|0:1:1766400000|3:2:1766400100|U3")
        self.assertIsNone(nxt)
        self.assertEqual(page[3], ("2", 1766400100, 0))

    def test_empty_and_bad(self):
        self.assertEqual(probe.parse_module_page("Y"), ({}, None))
        with self.assertRaises(ValueError):
            probe.parse_module_page("ERR Y")
        with self.assertRaises(ValueError):
            probe.parse_module_page("Y|0:1")

    def test_module_list_follows_pages(self):
        replies = {b"YL": "Y|0:1:69500000:42393101:o|+5", b"YL\x05": "Y|5:1:69500005:42393105:o|U5"}
        sent = []

        class W:
            async def cmd(self, b):
                sent.append(b)
                return replies[b]

        import asyncio
        mods = asyncio.run(probe.module_list(W()))
        self.assertEqual(sorted(mods), [0, 5])
        self.assertEqual(sent, [b"YL", b"YL\x05"])


if __name__ == "__main__":
    unittest.main()
