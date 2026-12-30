#!/usr/bin/env python3
"""Yazar modülü derlemesi (Faz 3, Faz 7): make modules-test. Örnek kaynaklar: fixtures/deneme (manifestsiz, saatte denenen
yabancı modül) ve fixtures/garaj (manifestli örnek). Yazar anahtarı test içinde üretilir; sign.py'nin gerçek anahtar yolu
geçici bir yola çevrilir (alt süreçler de bu ortamı alır). Hiçbir şey uygulamaya kopyalanmaz."""
import contextlib
import hashlib
import io
import json
import os
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
os.environ["BLE91_KEY"] = str(Path(tempfile.mkdtemp()) / "yok.key")
sys.path.insert(0, str(HERE.parent))
sys.path.insert(0, str(HERE.parent.parent / "ota"))
import build as B  # noqa: E402
import modmanifest as MM  # noqa: E402
import sign as S  # noqa: E402

DENEME = HERE / "fixtures" / "deneme"
GARAJ = HERE / "fixtures" / "garaj"
SIGN = HERE.parent.parent / "ota" / "sign.py"
# manifestsiz deneme görüntüsünün özeti sabit (derleme belirlenimli). dev21 (Görev 8.3): deneme 6. anahtarı dener ve cevabı
# gösterir, kaynak değişti. Eski kaynağın (dev20 denemesi) özeti 9ee27e6c...400d idi; bugünkü build.py eski kaynaktan yine onu
# üretir (manifestsiz yol değişmedi, raporda denetlendi).
DENEME_SHA256 = "6d3cd2b9d5a029346bec40b6412e7e98bd15011e332fc2520e859e30a1012a0c"
DENEME_OLD_SHA256 = "9ee27e6c5b86b98ef10cadc8280c23f376108ed14ff3cce700585a9889e9400d"


def garaj_copy(d: Path, **changes) -> Path:
    """garaj klasörünün geçici kopyası; manifest.json'da verilen alanlar değişir (None: alan silinir)."""
    dst = d / "garaj"
    dst.mkdir()
    shutil.copy(GARAJ / "garaj.c", dst / "garaj.c")
    m = json.loads((GARAJ / "manifest.json").read_text(encoding="utf-8"))
    for k, v in changes.items():
        if v is None:
            m.pop(k, None)
        else:
            m[k] = v
    (dst / "manifest.json").write_text(json.dumps(m, ensure_ascii=False), encoding="utf-8")
    return dst


def quiet(fn, *a, **kw):
    """build_author'ın çıktısını yutar; (sonuç, stdout)."""
    buf = io.StringIO()
    with contextlib.redirect_stdout(buf):
        r = fn(*a, **kw)
    return r, buf.getvalue()


def sign_cli(*args):
    return subprocess.run([sys.executable, str(SIGN), *map(str, args)], capture_output=True, text=True, env=dict(os.environ))


class Author(unittest.TestCase):
    def test_build_and_sign(self):
        with tempfile.TemporaryDirectory() as d:
            rom, _ = quiet(B.build_author, DENEME, "dE", 0x44454E31, slot=9, out=Path(d))
            img = rom.read_bytes()
            h = B.parse_header2(img)
            self.assertEqual((h["api"], h["id"], h["uid"], h["name"][:2]), (2, 9, 0x44454E31, b"dE"))
            self.assertEqual(B.check(img, 9), [])
            ticket = S.make_open_ticket(os.urandom(32), img, 2000)
            self.assertEqual(S.check_open_module(ticket, img, S.public_from_header()), [])
            self.assertFalse((B.APP_ASSETS / "deneme.romod").exists())          # uygulamaya hiç girmez

    def test_deneme_unchanged(self):
        """Manifestsiz yazar modülü: rsv biti yok, blok yok, özet sabit; yerel imzalı deneme.romod bu sürümünse onun
        görüntüsüyle cmp. dev21'den önce imzalanmış (eski kaynaklı) deneme.romod hata sayılmaz, yeniden imzalanması söylenir:
        test imzalı dosyanın üzerine yazmaz."""
        with tempfile.TemporaryDirectory() as d:
            rom, _ = quiet(B.build_author, DENEME, "dE", 0x44454E31, slot=9, out=Path(d))
            img = rom.read_bytes()
            self.assertEqual(img[7], 0)
            self.assertIsNone(MM.locate(img))
            self.assertEqual(hashlib.sha256(img).hexdigest(), DENEME_SHA256)
            signed = B.OUT / "author" / "deneme.romod"
            if signed.exists():
                ref = Path(d) / "ref.rom"
                ref.write_bytes(signed.read_bytes()[S.OPEN_TICKET_LEN:])
                old = hashlib.sha256(ref.read_bytes()).hexdigest()
                if old == DENEME_OLD_SHA256:
                    print(f"  not: {signed} dev21 öncesi deneme; saatte denemek için yeniden derle ve imzala")
                else:
                    self.assertEqual(subprocess.run(["cmp", str(ref), str(rom)]).returncode, 0)

    def test_refusals(self):
        with tempfile.TemporaryDirectory() as d:
            for uid in (0, 0x42393102, 0x42390000):
                with self.assertRaises(SystemExit):
                    B.build_author(DENEME, "dE", uid, out=Path(d))
            for label in ("d", "dEx", "d\x01"):
                with self.assertRaises(SystemExit):
                    B.build_author(DENEME, label, 0x44454E31, out=Path(d))
            with self.assertRaises(SystemExit):
                B.build_author(DENEME, "dE", 0x44454E31, slot=16, out=Path(d))
            for slot in range(5):                                                # 0–4 bizim modüllerin tercih yuvaları: yazar 5..15 seçer
                with self.assertRaises(SystemExit) as cm:
                    B.build_author(DENEME, "dE", 0x44454E31, slot=slot, out=Path(d))
                self.assertIn("tercih yuvaları", str(cm.exception))
            with self.assertRaises(SystemExit) as cm:                            # manifest yoksa --label ve --uid zorunlu
                B.build_author(DENEME, out=Path(d))
            self.assertIn("manifest.json", str(cm.exception.code))
            with self.assertRaises(SystemExit):
                B.build_author(HERE / "fixtures" / "yok", "dE", 0x44454E31, out=Path(d))
            deep = Path(d) / "derin"
            deep.mkdir()
            (deep / "m.c").write_text((HERE / "fixtures" / "stack_deep.c").read_text())
            with self.assertRaises(SystemExit):                                  # yığın denetimi yazara da zorunlu
                B.build_author(deep, "dP", 0x44454E32, out=Path(d))


class Manifest(unittest.TestCase):
    """Faz 7: klasörde manifest.json varsa kimlik oradan, mod bilgisi imzalı görüntünün içinde (tablodan hemen önce)."""

    def test_garaj(self):
        with tempfile.TemporaryDirectory() as d:
            rom, out = quiet(B.build_author, GARAJ, out=Path(d))
            img = rom.read_bytes()
            m = MM.validate(MM.load(GARAJ / "manifest.json"))
            h = B.parse_header2(img)
            self.assertEqual((h["api"], h["id"], h["uid"], h["name"][:2], h["flags"]), (2, 9, 0x47415241, b"GA", 0))
            self.assertEqual(h["rsv"] & MM.RSV_MANIFEST, 1)
            self.assertEqual(B.check(img, 9), [])
            loc = MM.locate(img)
            self.assertIsNotNone(loc)
            start, n = loc
            self.assertEqual(start, (h["data_lma"] + h["data_size"] + 3) & ~3)   # .data ilk değerlerinin hemen ardı
            self.assertGreater(h["data_size"], 0)
            self.assertEqual(img[start:h["reloc_off"]], MM.block(m))           # blok tam reloc_off'ta biter
            self.assertEqual(img[start:start + n], MM.canonical(m))
            self.assertTrue(all((e & 0x3FFF) * 4 + 4 <= start for e in B.read_relocs(img)))
            self.assertTrue(B.read_relocs(img))
            self.assertLessEqual(len(img), B.SLOT_SIZE)
            r = MM.read(img)                                                   # uygulamanın göreceği: geçerli, başlıkla aynı
            self.assertEqual(r["status"], "valid")
            self.assertEqual(r["manifest"], m)
            self.assertIn("Garaj", out)
            self.assertIn("Ornek Yazar", out)
            self.assertNotIn("about yok", out)
            rom2, _ = quiet(B.build_author, GARAJ, out=Path(d) / "iki")       # aynı manifest her derlemede aynı bayt
            self.assertEqual(rom2.read_bytes(), img)
            self.assertFalse((B.APP_ASSETS / "garaj.romod").exists())

    def test_cli_matches_manifest(self):
        with tempfile.TemporaryDirectory() as d:
            rom, _ = quiet(B.build_author, GARAJ, "GA", 0x47415241, slot=9, flags=0, out=Path(d))
            self.assertEqual(MM.read(rom.read_bytes())["status"], "valid")

    def test_cli_differs_from_manifest(self):
        with tempfile.TemporaryDirectory() as d:
            for kw in ({"label": "GB"}, {"uid": 0x47415242}, {"slot": 10}, {"flags": 1}):
                with self.assertRaises(SystemExit) as cm:
                    B.build_author(GARAJ, out=Path(d), **kw)
                self.assertIn("ayrışıyor", str(cm.exception.code), kw)
            self.assertFalse((Path(d) / "garaj.rom").exists())

    def test_reserved_author(self):
        for author in ("BLE91", "ble 91", "TheBLE91", "8LE9l"):
            with tempfile.TemporaryDirectory() as d:
                src = garaj_copy(Path(d), author=author)
                with self.assertRaises(SystemExit) as cm:
                    B.build_author(src, out=Path(d))
                self.assertIn("reserved", str(cm.exception.code), author)
                self.assertIn("BLE91 adı ayrılmış", str(cm.exception.code), author)
                self.assertFalse((Path(d) / "garaj.rom").exists())
        with tempfile.TemporaryDirectory() as d:                               # sözcük başında değil: ayrılmış sayılmaz
            src = garaj_copy(Path(d), author="Cable91")
            rom, _ = quiet(B.build_author, src, out=Path(d))
            self.assertEqual(MM.read(rom.read_bytes())["manifest"]["author"], "Cable91")

    def test_invalid_manifest(self):
        cases = ({"name": {"en": "*Garage"}}, {"name": {"tr": "Garaj"}}, {"settings": [{"id": 1, "type": "text",
                 "label": {"en": "x"}, "default": ""}]}, {"uid": "0x42391234"}, {"slot": 3}, {"author": "Örnek"},
                 {"about": {"en": "a\u202eb"}}, {"name": {"en": "Garage", "x\u202e\u0085": "y"}})
        for ch in cases:
            with tempfile.TemporaryDirectory() as d:
                src = garaj_copy(Path(d), **ch)
                with self.assertRaises(SystemExit) as cm:
                    B.build_author(src, out=Path(d))
                self.assertIn("manifest.json geçersiz", str(cm.exception.code), ch)
                self.assertNotIn("\u202e", str(cm.exception.code))          # yazarın yön ve C1 karakterleri terminale çıkmaz
                self.assertNotIn("\u0085", str(cm.exception.code))
                self.assertFalse((Path(d) / "garaj.rom").exists(), ch)
        with tempfile.TemporaryDirectory() as d:                               # bozuk JSON
            src = garaj_copy(Path(d))
            (src / "manifest.json").write_text('{"manifest": 1,', encoding="utf-8")
            with self.assertRaises(SystemExit) as cm:
                B.build_author(src, out=Path(d))
            self.assertIn("(json)", str(cm.exception.code))

    def test_about_missing_warns(self):
        with tempfile.TemporaryDirectory() as d:
            src = garaj_copy(Path(d), about=None)
            rom, out = quiet(B.build_author, src, out=Path(d))
            self.assertIn("about yok", out)
            self.assertNotIn("about", MM.read(rom.read_bytes())["manifest"])

    def test_large_manifest_fits(self):
        """2048 baytlık JSON da sığar; blok başı yine .data'nın ardı, girdiler bloğa düşmez."""
        with tempfile.TemporaryDirectory() as d:
            m = MM.validate(MM.load(GARAJ / "manifest.json"))
            pad = 2048 - len(MM.canonical(m)) - len(',"x_pad":""')
            src = garaj_copy(Path(d), x_pad="a" * pad)
            rom, _ = quiet(B.build_author, src, out=Path(d))
            img = rom.read_bytes()
            start, n = MM.locate(img)
            self.assertEqual(n, 2048)
            self.assertEqual(B.check(img, 9), [])

    def test_sign_and_verify_cli(self):
        """sign-module-open manifestli görüntüyü imzalar; verify-module ad, yazar, tuşlar ve ayarları yazar."""
        with tempfile.TemporaryDirectory() as d:
            d = Path(d)
            rom, _ = quiet(B.build_author, GARAJ, out=d)
            key = d / "yazar.key"
            self.assertEqual(sign_cli("author-keygen", key).returncode, 0)
            r = sign_cli("sign-module-open", rom, "--key", key)
            self.assertEqual(r.returncode, 0, r.stderr)
            r = sign_cli("verify-module", rom.with_suffix(".romod"))
            self.assertEqual(r.returncode, 0, r.stderr)
            for line in ("Mod adı (en): Garage", "Mod adı (tr): Garaj", "Mod adı (de): Garage", "Yazar adı: Ornek Yazar",
                         "GitHub adı: ornek-yazar", "Sürüm: 1.0.0", "En düşük çekirdek: 0.9.0", "Tam parmak izi: "):
                self.assertIn(line, r.stdout)
            self.assertIn("A uzun", r.stdout)
            self.assertIn("Sayacı sıfırla", r.stdout)
            self.assertIn("Otomatik kapanma", r.stdout)


if __name__ == "__main__":
    unittest.main()
