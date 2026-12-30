#!/usr/bin/env python3
"""Modül yığın derinliği (Faz 3): make modules-test. -fcallgraph-info=su çağrı grafiğinden mod_main'in en kötü yolu."""
import contextlib
import io
import sys
import tempfile
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent))
import build as B  # noqa: E402

FIX = HERE / "fixtures"
CI = '''graph: { title: "a.c"
node: { title: "mod_main" label: "mod_main\\na.c:1:5\\n40 bytes (static)" }
node: { title: "a.c:leaf" label: "leaf\\na.c:2:13\\n100 bytes (static)" }
node: { title: "__indirect_call" label: "Indirect Call Placeholder" shape : ellipse }
edge: { sourcename: "mod_main" targetname: "a.c:leaf" label: "a.c:3:5" }
edge: { sourcename: "mod_main" targetname: "__indirect_call" label: "a.c:4:5" }
edge: { sourcename: "a.c:leaf" targetname: "__aeabi_uldivmod" label: "a.c:5:5" }
}
'''


class Parse(unittest.TestCase):
    def test_worst(self):
        own, calls, dyn = B.parse_ci([CI])
        self.assertEqual(own, {"mod_main": 40, "a.c:leaf": 100})
        self.assertEqual(dyn, [])
        self.assertEqual(B.worst_path(own, calls), (40 + 100 + B.LIBGCC_STACK, ["mod_main", "leaf", "__aeabi_uldivmod"]))

    def test_indirect_and_unknown(self):
        own, calls, _ = B.parse_ci([CI.replace('"__aeabi_uldivmod"', '"strlen"')])
        with self.assertRaises(ValueError):
            B.worst_path(own, calls)
        own, calls, _ = B.parse_ci([CI.replace('targetname: "a.c:leaf"', 'targetname: "__indirect_call"')])
        self.assertEqual(B.worst_path(own, calls)[0], 40 + B.KAPI_CALL_STACK)

    def test_recursion_and_dynamic(self):
        own, calls, _ = B.parse_ci([CI + 'edge: { sourcename: "a.c:leaf" targetname: "mod_main" label: "x" }\n'])
        with self.assertRaises(ValueError):
            B.worst_path(own, calls)
        _, _, dyn = B.parse_ci([CI.replace("100 bytes (static)", "100 bytes (dynamic,bounded)")])
        self.assertEqual(dyn, ["a.c:leaf"])
        with self.assertRaises(ValueError):
            B.worst_path({}, {})


class Compile(unittest.TestCase):
    def test_fixtures(self):
        with self.assertRaises(SystemExit):
            B.stack_need([FIX / "stack_rec.c"])
        with self.assertRaises(SystemExit):
            B.stack_need([FIX / "stack_vla.c"])
        need, path = B.stack_need([FIX / "stack_deep.c"])
        self.assertGreater(need, 900)
        self.assertIn("deep", path)

    def test_modules_report(self):
        for name in ["find", "totp", "http", "ha", "ball"]:
            need, _ = B.stack_need(sorted((B.HERE / name).glob("*.c")))
            avail = B.stack_avail(bytes(B.image_api2(name)))
            print(f"  {name}: yığın en kötü {need} / {avail} bayt")
            self.assertGreater(need, 0)
            self.assertGreater(avail, 0)
            self.assertLessEqual(need, avail, f"{name}: en kötü yol telefon verisi gelirken pencereye sığmıyor")

    def test_author_fixtures(self):
        """Yazar fixture'ları (garaj: sdk/settings.h ile ayar okur; deneme) yığın denetiminden geçer."""
        for name, args in (("garaj", {}), ("deneme", {"label": "dE", "uid": 0x44454E31, "slot": 9})):
            src = sorted((FIX / name).glob("*.c"))
            need, path = B.stack_need(src)
            with tempfile.TemporaryDirectory() as d:
                buf = io.StringIO()
                with contextlib.redirect_stdout(buf):
                    rom = B.build_author(FIX / name, out=Path(d), **args)
                avail = B.stack_avail(rom.read_bytes())
            print(f"  {name}: yığın en kötü {need} / {avail} bayt ({' > '.join(path)})")
            self.assertGreater(need, 0)
            self.assertLessEqual(need, avail, name)
        need, path = B.stack_need(sorted((FIX / "garaj").glob("*.c")))
        self.assertTrue(any("mod_settings_find" in p for p in path), path)   # ayar okuyucusu en kötü yolda ölçülür


if __name__ == "__main__":
    unittest.main()
