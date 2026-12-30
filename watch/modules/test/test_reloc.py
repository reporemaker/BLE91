#!/usr/bin/env python3
"""API 2 düzeltme tablosu testi (make modules-test).

1. Eşdeğerlik: her modül API 2 olarak derlenir, Python aynasıyla yuva 0 ve 9'a düzeltilir; aynı kaynak o yuvaya
   doğrudan (API 1 yolu gibi, mutlak adreslere) bağlanır. Başlık, manifest bloğu ve tablo hariç kod+veri baytları
   ([48, blok başı); manifestsizde blok başı = reloc_off) birebir aynı olmalı.
2. Olumsuz: izin verilmeyen düzeltme türü (MOVW/MOVT) derlemeyi durdurmalı.
3. Değişmezlik: manifestsiz bizim beş modülün görüntüsü uygulamadaki imzalı .romod'un görüntüsüyle bayt bayt aynı (cmp).
"""
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE.parent))
sys.path.insert(0, str(HERE.parent.parent / "ota"))
import build as B   # noqa: E402
import modmanifest as MM   # noqa: E402

NAMES = ["find", "totp", "http", "ha", "ball"]
FIXTURES = HERE / "fixtures"
TICKET_LEN = 112                                     # ROM1 bileti (sign.py TICKET_LEN)


def code_end(img: bytes) -> int:
    """Kod ve .data ilk değerlerinin sonu: manifest bloğunun başı, blok yoksa reloc_off."""
    loc = MM.locate(img)
    return loc[0] if loc else B.parse_header2(img)["reloc_off"]


class Equivalence(unittest.TestCase):
    def test_modules(self):
        for name in NAMES:
            img = bytes(B.image_api2(name))
            hdr = B.parse_header2(img)
            self.assertEqual(hdr["api"], 2, name)
            self.assertEqual(B.check(img, hdr["id"]), [], name)
            ro = hdr["reloc_off"]
            self.assertEqual((hdr["rsv"], code_end(img)), (0, ro), name)     # bizim modüllerde manifest yok
            for slot in (0, 9):
                rel = bytearray(img)
                self.assertEqual(B.relocate(rel, slot), [], f"{name} yuva {slot}")
                direct = B.rom_at_slot(name, slot)
                self.assertEqual(bytes(rel[B.HEADER2:ro]), direct[B.HEADER2:ro], f"{name} yuva {slot}: kod+veri farklı")
            print(f"  {name}: {B.count_relocs(img)} düzeltme, yuva 0 ve 9 doğrudan bağlamayla aynı")

    def test_fixture_data_pointers(self):
        """.data içinde flash ve RAM hedefli işaretçiler (yalnız test modülü; MODULES'ta yok, imzalanmaz)."""
        src = [FIXTURES / "ptrs.c"]
        with tempfile.TemporaryDirectory() as d:
            out = Path(d)
            img = bytes(B.image_api2("ptrs", srcs=src, outdir=out))
            hdr = B.parse_header2(img)
            self.assertEqual(B.check(img, hdr["id"]), [])
            ro, dl, dn = hdr["reloc_off"], hdr["data_lma"], hdr["data_size"]
            ents = B.read_relocs(img)
            in_data = [e for e in ents if dl <= (e & 0x3FFF) * 4 < dl + dn]
            self.assertTrue(in_data, ".data içinde düzeltme girdisi yok")
            self.assertTrue(any(e & B.REL_RAM for e in in_data), ".data içinde RAM hedefli girdi yok")
            self.assertTrue(any(not e & B.REL_RAM for e in in_data), ".data içinde flash hedefli girdi yok")
            self.assertEqual(ents, sorted(ents, key=lambda e: e & 0x3FFF))
            for slot in (0, 9):
                rel = bytearray(img)
                self.assertEqual(B.relocate(rel, slot), [], f"ptrs yuva {slot}")
                direct = B.rom_at_slot("ptrs", slot, srcs=src, outdir=out)
                self.assertEqual(bytes(rel[B.HEADER2:ro]), direct[B.HEADER2:ro], f"ptrs yuva {slot}: kod+veri farklı")


    def test_fixture_manifest(self):
        """garaj (manifestli yazar modülü): yuva 0 ve 9'da [48, blok başı) doğrudan bağlamayla aynı; doğrudan bağlanan
        görüntü tam blok başında biter (blok ELF'te yok, yalnız görüntüye eklenir)."""
        src = sorted((FIXTURES / "garaj").glob("*.c"))
        m = MM.load(FIXTURES / "garaj" / "manifest.json")
        with tempfile.TemporaryDirectory() as d:
            out = Path(d)
            img = bytes(B.image_api2("garaj", srcs=src, mid=9, label="GA", flags=0, uid=0x47415241, outdir=out, manifest=m))
            self.assertEqual(B.check(img, 9), [])
            start = code_end(img)
            self.assertLess(start, B.parse_header2(img)["reloc_off"])
            for slot in (0, 9):
                rel = bytearray(img)
                self.assertEqual(B.relocate(rel, slot), [], f"garaj yuva {slot}")
                direct = B.rom_at_slot("garaj", slot, srcs=src, outdir=out)
                self.assertEqual(len(direct), start)
                self.assertEqual(bytes(rel[B.HEADER2:start]), direct[B.HEADER2:start], f"garaj yuva {slot}: kod+veri farklı")
            print(f"  garaj: {B.count_relocs(img)} düzeltme, manifest {MM.locate(img)[1]} bayt, yuva 0 ve 9 doğrudan bağlamayla aynı")

    def test_manifest_identity_must_match_header(self):
        src = sorted((FIXTURES / "garaj").glob("*.c"))
        m = MM.load(FIXTURES / "garaj" / "manifest.json")
        with tempfile.TemporaryDirectory() as d:
            for kw in ({"mid": 10}, {"label": "GB"}, {"flags": 1}, {"uid": 0x47415242}):
                args = {"mid": 9, "label": "GA", "flags": 0, "uid": 0x47415241, "outdir": Path(d), **kw}
                with self.assertRaises(SystemExit) as cm:
                    B.image_api2("garaj", srcs=src, manifest=m, **args)
                self.assertIn("başlık", str(cm.exception.code), kw)


class Unchanged(unittest.TestCase):
    def test_assets_cmp(self):
        """Manifestsiz görüntüler değişmez: yeniden derlenen görüntü uygulamadaki imzalı .romod'un görüntüsüyle cmp."""
        with tempfile.TemporaryDirectory() as d:
            for name in NAMES:
                img = bytes(B.image_api2(name))
                self.assertEqual(img[7], 0, name)
                self.assertIsNone(MM.locate(img), name)
                a, b = Path(d) / f"{name}.uygulama.rom", Path(d) / f"{name}.yeni.rom"
                a.write_bytes((B.APP_ASSETS / f"{name}.romod").read_bytes()[TICKET_LEN:])
                b.write_bytes(img)
                r = subprocess.run(["cmp", str(a), str(b)], capture_output=True, text=True)
                self.assertEqual(r.returncode, 0, f"{name}: {r.stdout}{r.stderr}")
            print(f"  {', '.join(NAMES)}: uygulamadaki .romod görüntüsüyle cmp aynı")


class Negative(unittest.TestCase):
    def test_movw_movt_rejected(self):
        with tempfile.TemporaryDirectory() as d:
            c = Path(d) / "neg.c"
            c.write_text('#include "modapi.h"\nint g;\n__attribute__((section(".text.mod_main")))\n'
                         'int mod_main(const KApi *k, int ev, void *a) { (void) k; (void) a; g = ev; return g; }\n')
            with self.assertRaises(SystemExit) as cm:
                B.image_api2("neg", srcs=[c], extra_cflags=["-mslow-flash-data"], outdir=Path(d))
            self.assertNotEqual(cm.exception.code, 0)
            self.assertIn("düzeltme türü", str(cm.exception.code))

    def _neg(self, body, needle, flags=()):
        with tempfile.TemporaryDirectory() as d:
            c = Path(d) / "neg2.c"
            c.write_text('#include "modapi.h"\n' + body)
            with self.assertRaises(SystemExit) as cm:
                B.image_api2("neg2", srcs=[c], extra_cflags=list(flags), outdir=Path(d))
            self.assertIn(needle, str(cm.exception.code))

    def test_rel32_rejected(self):
        self._neg('int g;\n__attribute__((section(".text.mod_main")))\n'
                  'int mod_main(const KApi *k, int ev, void *a) { (void) k; (void) a; g = ev;\n'
                  '  __asm__ volatile (".word g - .\\n"); return g; }\n', "düzeltme türü 3")

    def test_unaligned_abs32_rejected(self):
        self._neg('static int x;\nstruct __attribute__((packed)) T { char c; int *p; };\n'
                  'const struct T t = { 1, &x };\n__attribute__((section(".text.mod_main")))\n'
                  'int mod_main(const KApi *k, int ev, void *a) { (void) k; (void) a; const volatile struct T *v = &t; return ev + (int) (intptr_t) v->p + v->c; }\n',
                  "hizasız ABS32")


class Check(unittest.TestCase):
    """build.check ve relocate: çekirdeğin mod_header_check / mod_relocate kurallarının aynası."""
    @staticmethod
    def img():
        im = bytearray(72)
        struct = B.struct
        struct.pack_into("<I4BIIIIIII", im, 0, B.MAGIC, 3, 2, 0, 0, 72, 49, 60, 0, 4, 4, 8)
        struct.pack_into("<II", im, 40, 64, 0x42393199)
        struct.pack_into("<IIII", im, 48, 0x11111111, 0x30, 0x22222222, 0x10)
        struct.pack_into("<HHHH", im, 64, 52 // 4, B.REL_RAM | 60 // 4, 0xFFFF, 0xFFFF)
        return im

    def test_valid(self):
        self.assertEqual(B.check(bytes(self.img()), 3), [])

    def test_duplicate_and_descending(self):
        for e in ((13, 13), (B.REL_RAM | 15, 13), (13, B.REL_RAM | 13)):
            im = self.img()
            B.struct.pack_into("<HH", im, 64, *e)
            self.assertNotEqual(B.check(bytes(im), 3), [], e)
            before = bytes(im)
            self.assertNotEqual(B.relocate(im, 3), [], e)
            self.assertEqual(bytes(im), before)

    @staticmethod
    def img_manifest(js=b"{}"):
        """img() yerleşimi + .data'nın hemen ardında manifest bloğu (rsv biti kurulu), sonra tablo."""
        im = Check.img()[:64]
        im += MM.pack(js)
        ro = len(im)
        im += B.struct.pack("<HHHH", 52 // 4, B.REL_RAM | 60 // 4, 0xFFFF, 0xFFFF)
        im += b"\xFF" * (-len(im) % 8)
        im[7] |= MM.RSV_MANIFEST
        B.struct.pack_into("<I", im, 8, len(im))
        B.struct.pack_into("<I", im, 40, ro)
        return im

    def test_manifest_block(self):
        im = self.img_manifest()
        self.assertEqual(MM.locate(bytes(im)), (64, 2))
        self.assertEqual(B.check(bytes(im), 3), [])
        im = self.img()                                       # bit var, blok yok
        im[7] |= MM.RSV_MANIFEST
        self.assertTrue(any("manifest bloğu" in b for b in B.check(bytes(im), 3)))
        im = self.img_manifest()                              # blok .data'nın ardında değil (arada boşluk)
        B.struct.pack_into("<I", im, 24, 0)                   # data_size 0: .data sonu 60, blok 64'te
        self.assertTrue(any("hemen ardında değil" in b for b in B.check(bytes(im), 3)))
        im = self.img_manifest()                              # düzeltme girdisi bloğa düşüyor
        ro = B.struct.unpack_from("<I", im, 40)[0]
        B.struct.pack_into("<H", im, ro + 2, 64 // 4)
        self.assertTrue(any("bloğuna düşüyor" in b for b in B.check(bytes(im), 3)))
        im = self.img_manifest()                              # bozuk blok (sonu "BMF2"): locate yok sayar
        im[B.struct.unpack_from("<I", im, 40)[0] - 1] ^= 3
        self.assertTrue(any("manifest bloğu" in b for b in B.check(bytes(im), 3)))

    def test_entry_and_data_bounded_by_table(self):
        for off, val in ((12, 65), (16, 64)):       # giriş tabloda; .data ilk değerleri tabloda
            im = self.img()
            B.struct.pack_into("<I", im, off, val)
            self.assertNotEqual(B.check(bytes(im), 3), [], (off, val))
        im = self.img()
        B.struct.pack_into("<I", im, 12, 63)         # tam sınır geçerli
        self.assertEqual(B.check(bytes(im), 3), [])


if __name__ == "__main__":
    unittest.main(verbosity=1)
