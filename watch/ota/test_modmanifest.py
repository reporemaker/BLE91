#!/usr/bin/env python3
"""Ortak manifest aracı (modmanifest.py, Faz 7) testleri. Yalnız standart kütüphane; anahtar ve saat gerekmez.
Çalıştırma: watch/ota/.venv/bin/python watch/ota/test_modmanifest.py"""
import ast
import contextlib
import io
import json
import struct
import subprocess
import sys
import tempfile
import unicodedata
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import modmanifest as M  # noqa: E402
from testimg import api2_image  # noqa: E402


def good() -> dict:
    """Bütün alanları dolu, geçerli örnek manifest."""
    return {
        "manifest": 1,
        "uid": 0x47415241, "label": "GA", "slot": 15, "flags": 0,
        "name": {"en": "Garage", "tr": "Garaj", "de": "Garage"},
        "author": "Ayse K.",
        "github": "ayse-k",
        "version": "1.0.2",
        "about": {"en": "Opens the garage door.", "tr": "Garaj kapısını açar."},
        "keys": [{"key": "A", "text": {"en": "Open", "tr": "Aç"}},
                 {"key": "L_LONG", "text": {"en": "Close"}}],
        "min_kernel": "0.2.0-dev20",
        "settings": [
            {"id": 1, "type": "bool", "label": {"en": "Beep"}, "default": True},
            {"id": 2, "type": "int", "label": {"en": "Delay"}, "min": 0, "max": 60, "step": 5,
             "unit": {"en": "s"}, "default": 10},
            {"id": 3, "type": "choice", "label": {"en": "Door"},
             "options": [{"en": "Left"}, {"en": "Right", "tr": "Sağ"}], "default": 0},
        ],
    }


def minimal() -> dict:
    return {"manifest": 1, "uid": 0x12345678, "label": "TT", "slot": 5, "flags": 0,
            "name": {"en": "Test"}, "author": "Bob"}


def with_(**kw) -> dict:
    m = good()
    for k, v in kw.items():
        if v is None:
            m.pop(k, None)
        else:
            m[k] = v
    return m


def image_with(blk: bytes, *, bit: bool = True) -> bytes:
    """testimg yerleşimi (kod + .data 64 bayta kadar), sonra blok, sonra düzeltme tablosu; reloc_off blok sonu."""
    base = bytearray(api2_image()[:64])
    if bit:
        base[7] |= 1
    ro = len(base) + len(blk)
    img = base + blk + struct.pack("<HHHH", 52 // 4, 0x8000 | 60 // 4, 0xFFFF, 0xFFFF)
    struct.pack_into("<I", img, 40, ro)
    struct.pack_into("<I", img, 8, len(img))
    return bytes(img)


def image_for(m: dict, js: bytes | None = None) -> bytes:
    """Manifestin kimliği başlığa da yazılmış görüntü (okuyucu başlıkla karşılaştırır). js: ham JSON (denetimsiz)."""
    img = bytearray(image_with(M.pack(js if js is not None else M.canonical(m))))
    img[4], img[6] = m["slot"], m["flags"]
    img[36:38] = m["label"].encode("ascii")
    struct.pack_into("<I", img, 44, m["uid"])
    return bytes(img)


class Fields(unittest.TestCase):
    def code(self, m) -> str:
        with self.assertRaises(M.ManifestError) as cm:
            M.validate(m)
        return cm.exception.code

    def test_good_and_minimal(self):
        v = M.validate(good())
        self.assertEqual(v["uid"], 0x47415241)
        self.assertEqual(v["name"]["tr"], "Garaj")
        self.assertEqual(M.validate(minimal())["author"], "Bob")

    def test_manifest_version(self):
        for bad in (2, 0, "1", True, 1.0, None):
            self.assertEqual(self.code(with_(manifest=bad)), "version", bad)

    def test_identity(self):
        for k, bad in (("uid", 0), ("uid", 0x42390001), ("uid", 1 << 32), ("uid", -1), ("uid", "x"), ("uid", True),
                       ("label", "G"), ("label", "GAR"), ("label", "Gç"), ("label", 7),
                       ("slot", 4), ("slot", 16), ("slot", "15"), ("flags", 256), ("flags", -1)):
            self.assertEqual(self.code(with_(**{k: bad})), "identity", (k, bad))
        for k in ("uid", "label", "slot", "flags"):
            self.assertEqual(self.code(with_(**{k: None})), "identity", k)
        self.assertEqual(M.validate(with_(uid="0x47415241"))["uid"], 0x47415241)     # onaltılı yazı da olur
        self.assertEqual(M.validate(with_(slot=5, flags=255))["slot"], 5)
        for ok in (0xFFFFFFFF, 0x4238FFFF, 0x423A0000, 1):                          # sınırın kabul tarafı
            self.assertEqual(M.validate(with_(uid=ok))["uid"], ok, hex(ok))
        for ok in ("  ", "~~", " ~", "~ "):                                         # etiket: " " ve "~" uçları
            self.assertEqual(M.validate(with_(label=ok))["label"], ok, repr(ok))
        for bad in (" ", "~", "\x1f ", " \x7f", ""):
            self.assertEqual(self.code(with_(label=bad)), "identity", repr(bad))

    def test_name_limit_16(self):
        M.validate(with_(name={"en": "A" * 16}))
        self.assertEqual(self.code(with_(name={"en": "A" * 17})), "name")
        self.assertEqual(self.code(with_(name={"en": ""})), "name")
        self.assertEqual(self.code(with_(name={"en": "Ok", "tr": "Ş" * 17})), "name")

    def test_name_en_required(self):
        self.assertEqual(self.code(with_(name={"tr": "Garaj"})), "name")
        self.assertEqual(self.code(with_(name=None)), "name")
        self.assertEqual(self.code(with_(name="Garage")), "name")
        self.assertEqual(self.code(with_(name={"en": "Garage", "fr": "Garage"})), "name")   # bilinmeyen dil
        self.assertEqual(self.code(with_(about={"tr": "Yalnız Türkçe"})), "about")
        self.assertEqual(self.code(with_(keys=[{"key": "A", "text": {"de": "Auf"}}])), "keys")

    def test_turkish_and_german_letters(self):
        tr, de = "çğıöşüÇĞİÖŞÜ", "äÄöÖüÜß"
        self.assertTrue(M.name_ok(tr) and M.name_ok(de))
        self.assertTrue(M.name_ok("Saat 12'de. -x"))
        M.validate(with_(name={"en": "Gate", "tr": "Kapı Şıkğü", "de": "Tür Größe"}))
        self.assertTrue(M.text_ok("Kapıyı aç; (yavaş) 50% + \"hızlı\"!? a/b, c:d", 200))

    def test_name_rejects(self):
        both = ("Ga_raj", "é", "Ab\u0000", "A\u200eB", "A\u200fB", "A\u202aB", "A\u202eB", "A\u2066B", "A\u2069B",
                "A\u061cB", "A\u200bB", "A\u200dB", "A\u2060B", "A\ufeffB", "A\u00adB", "A\u0009B", "A\nB",
                "A\u001fB", "A\u007fB", "A\u0085B", "A\u009fB", "A\u0308", "Gar\u0301aj", "\U0001F600", "A*B")
        for bad in both:                                                # yön, görünmez, denetim, birleşen: iki kümede de yok
            self.assertFalse(M.name_ok(bad), repr(bad))
            self.assertFalse(M.text_ok(bad, 200), repr(bad))
        for bad in ("*Garaj", " Garaj", "Garaj ", "Ga,raj", "Garaj!", "(a)"):     # metin kümesinde olan ama adda olmayan
            self.assertFalse(M.name_ok(bad), repr(bad))
        self.assertFalse(M.text_ok(" a", 200) or M.text_ok("a ", 200) or M.text_ok("", 200))
        self.assertEqual(self.code(with_(name={"en": "*Garage"})), "name")
        self.assertEqual(self.code(with_(name={"en": "Ga\u202erage"})), "name")

    def test_name_needs_letter_no_double_space(self):
        for bad in (".", "'", "-", "- .", "'.'", "A  B", "Saat  12"):
            self.assertFalse(M.name_ok(bad), repr(bad))
            self.assertEqual(self.code(with_(name={"en": bad})), "name", repr(bad))
        for ok in ("A B", "9", "ı", "ß", "-x-", "A.B C"):
            self.assertTrue(M.name_ok(ok), repr(ok))
        self.assertTrue(M.text_ok("a  b", 200))                         # çift boşluk yalnız adda yasak
        self.assertTrue(M.text_ok(".", 200))

    def test_degree_sign(self):
        self.assertTrue(M.text_ok("°C", 6))
        self.assertFalse(M.name_ok("20°"))
        s = {"id": 1, "type": "int", "label": {"en": "Temp"}, "min": 0, "max": 40, "step": 1, "default": 20,
             "unit": {"en": "°C"}}
        self.assertEqual(M.validate(with_(settings=[s]))["settings"][0]["unit"]["en"], "°C")
        self.assertEqual(self.code(with_(name={"en": "20°"})), "name")

    def test_nfc_combining(self):
        sep = "Do" + "o\u0308" + "r"                                    # o + birleşen iki nokta
        self.assertFalse(M.name_ok(sep))
        v = M.validate(with_(name={"en": "Door", "tr": sep}))
        self.assertEqual(v["name"]["tr"], "Doör")
        self.assertEqual(len(v["name"]["tr"]), 4)
        self.assertNotIn("\u0308".encode(), M.canonical(v))
        self.assertEqual(self.code(with_(name={"en": "a\u0301"})), "name")        # NFC "á": kümede yok
        self.assertEqual(self.code(with_(about={"en": "Kx\u0307"})), "about")   # NFC "Kẋ" (U+1E8B): kümede yok, ret

    def test_author_limit_18_and_set(self):
        M.validate(with_(author="A" * 18))
        for bad in ("A" * 19, "", " Bob", "Bob ", "Bo  b", "Bo\tb", "Ayşe", "Bob!", "Bob,K", 5):
            self.assertEqual(self.code(with_(author=bad)), "author", repr(bad))
        for ok in ("a.b_c-d", "Bob K", "x-1.2_3"):
            self.assertTrue(M.author_ok(ok), ok)
        self.assertEqual(self.code(with_(author=None)), "author")

    def test_github_limit_39(self):
        M.validate(with_(github="a" * 39))
        M.validate(with_(github="a-b-c9"))
        for bad in ("a" * 40, "", "-ab", "ab-", "a--b", "a_b", "a.b", "a b", "ş"):
            self.assertFalse(M.github_ok(bad), bad)
            self.assertEqual(self.code(with_(github=bad)), "github", bad)

    def test_version_text_limit_12(self):
        M.validate(with_(version="1.2.3-rc+4AB"))
        for bad in ("1" * 13, "", "1 2", "v1_2", "1,2", 1):
            self.assertEqual(self.code(with_(version=bad)), "version_text", repr(bad))

    def test_about_limit_200(self):
        M.validate(with_(about={"en": "a" * 200, "de": "ä" * 200}))
        self.assertEqual(self.code(with_(about={"en": "a" * 201})), "about")
        self.assertEqual(self.code(with_(about={"en": "ok", "tr": "a\u200fb"})), "about")

    def test_keys_limit_24_and_rows(self):
        M.validate(with_(keys=[{"key": "A_LONG", "text": {"en": "x" * 24}}]))
        self.assertEqual(self.code(with_(keys=[{"key": "A", "text": {"en": "x" * 25}}])), "keys")
        self.assertEqual(self.code(with_(keys=[{"key": "M", "text": {"en": "x"}}])), "keys")
        self.assertEqual(self.code(with_(keys=[{"key": "a", "text": {"en": "x"}}])), "keys")
        row = {"key": "L", "text": {"en": "x"}}
        M.validate(with_(keys=[row] * 6))
        self.assertEqual(self.code(with_(keys=[row] * 7)), "keys")
        self.assertEqual(self.code(with_(keys=row)), "keys")
        self.assertEqual(self.code(with_(keys=[{"key": "L", "text": {"en": "x"}, "x": 1}])), "keys")

    def test_min_kernel(self):
        for ok in ("0.2.0-dev20", "1.0.0"):
            M.validate(with_(min_kernel=ok))
        for bad in ("0.2", "dev20", "0.2.0-beta", "0.2.0-dev", " 0.2.0", 2):
            self.assertEqual(self.code(with_(min_kernel=bad)), "min_kernel", repr(bad))

    def test_unknown_top_fields_kept_ignored(self):
        v = M.validate(with_(license="MIT", future={"x": [1, 2]}))
        self.assertEqual(v["license"], "MIT")
        self.assertIn(b'"future":{"x":[1,2]}', M.canonical(v))

    def test_size_limit(self):
        base = len(M.canonical(M.validate(with_(future=""))))
        fill = M.MAX_JSON - base
        self.assertEqual(len(M.canonical(M.validate(with_(future="x" * fill)))), M.MAX_JSON)
        self.assertEqual(self.code(with_(future="x" * (fill + 1))), "size")

    def test_not_object(self):
        for bad in ([], "x", 1, None):
            self.assertEqual(self.code(bad), "json")


class Settings(unittest.TestCase):
    def code(self, settings) -> str:
        with self.assertRaises(M.ManifestError) as cm:
            M.validate(with_(settings=settings))
        return cm.exception.code

    @staticmethod
    def b(i, **kw):
        s = {"id": i, "type": "bool", "label": {"en": f"S{i}"}, "default": False}
        s.update(kw)
        return s

    def test_text_and_unknown_type(self):
        self.assertEqual(self.code([self.b(1, type="text", default="x")]), "settings")
        self.assertEqual(self.code([self.b(1, type="secret")]), "settings")

    def test_count_and_ids(self):
        M.validate(with_(settings=[self.b(i) for i in range(1, 9)]))
        self.assertEqual(M.validate(with_(settings=[self.b(15)]))["settings"][0]["id"], 15)
        self.assertEqual(self.code([self.b(i) for i in range(1, 10)]), "settings")          # 9. alan
        self.assertEqual(self.code([self.b(1), self.b(1)]), "settings")                      # yinelenen id
        for bad in (0, 16, "1", True):
            self.assertEqual(self.code([self.b(bad)]), "settings", bad)

    def test_labels_and_defaults(self):
        M.validate(with_(settings=[self.b(1, label={"en": "x" * 24})]))
        self.assertEqual(self.code([self.b(1, label={"en": "x" * 25})]), "settings")
        self.assertEqual(self.code([self.b(1, label={"tr": "x"})]), "settings")
        self.assertEqual(self.code([self.b(1, default=1)]), "settings")
        s = self.b(1)
        del s["default"]
        self.assertEqual(self.code([s]), "settings")
        self.assertEqual(self.code([self.b(1, extra=1)]), "settings")

    def test_int(self):
        def i(**kw):
            s = {"id": 2, "type": "int", "label": {"en": "N"}, "min": -32768, "max": 32767, "step": 1, "default": 0}
            s.update(kw)
            return s
        M.validate(with_(settings=[i(unit={"en": "x" * 6})]))
        for kw in ({"min": -32769}, {"max": 32768}, {"step": 0}, {"step": -1}, {"min": 5, "max": 4, "default": 5}, {"min": 5, "max": 5, "default": 5},
                   {"default": 40000}, {"min": 0, "max": 9, "default": -1}, {"default": True}, {"default": 1.5},
                   {"unit": {"en": "x" * 7}}, {"unit": "s"}):
            self.assertEqual(self.code([i(**kw)]), "settings", kw)
        s = i()
        del s["step"]
        self.assertEqual(self.code([s]), "settings")

    def test_choice(self):
        def c(n, **kw):
            s = {"id": 3, "type": "choice", "label": {"en": "C"}, "options": [{"en": f"o{k}"} for k in range(n)],
                 "default": 0}
            s.update(kw)
            return s
        M.validate(with_(settings=[c(2)]))
        M.validate(with_(settings=[c(6, default=5)]))
        self.assertEqual(self.code([c(1)]), "settings")
        self.assertEqual(self.code([c(7)]), "settings")
        self.assertEqual(self.code([c(3, default=3)]), "settings")
        self.assertEqual(self.code([c(2, options=[{"en": "x" * 13}, {"en": "y"}])]), "settings")
        M.validate(with_(settings=[c(2, options=[{"en": "x" * 12}, {"en": "y"}])]))
        self.assertEqual(self.code([c(2, options=["a", "b"])]), "settings")

    def test_worst(self):
        self.assertEqual(M.settings_worst([]), 1)
        self.assertEqual(M.settings_worst(good()["settings"]), 1 + 2 + 3 + 2)
        ints = [{"id": k, "type": "int"} for k in range(1, 9)]
        self.assertEqual(M.settings_worst(ints), 25)


class SettingsCodec(unittest.TestCase):
    """Faz 8: ayar değerlerinin kodlaması (encode_settings, decode_settings, setting_value). good()'un şeması:
    1 bool (true), 2 int 0..60 adım 5 (10), 3 choice 2 seçenek (0)."""
    G = good()["settings"]
    D = {1: True, 2: 10, 3: 0}

    def test_type_codes(self):
        self.assertEqual(M.SETTING_TYPES, {"bool": 1, "int": 2, "choice": 3})
        self.assertEqual(M.SETTINGS_FORMAT, 1)

    def test_encode_defaults_and_values(self):
        self.assertEqual(M.encode_settings(self.G, {}), bytes([1, 0x11, 1, 0x22, 10, 0, 0x33, 0]))
        self.assertEqual(M.encode_settings(self.G, {1: False, 2: 35, 3: 1}), bytes([1, 0x11, 0, 0x22, 35, 0, 0x33, 1]))
        self.assertEqual(M.encode_settings([], {1: True}), b"\x01")                          # boş şema: yalnız biçim baytı

    def test_encode_clamps_and_ignores(self):
        enc = M.encode_settings
        self.assertEqual(enc(self.G, {2: 99})[4:6], bytes([60, 0]))                           # max'a çekilir
        self.assertEqual(enc(self.G, {2: -5})[4:6], bytes([0, 0]))                            # min'e çekilir
        self.assertEqual(enc(self.G, {2: 33})[4:6], bytes([33, 0]))                           # adım ızgarasına oturtulmaz
        self.assertEqual(enc(self.G, {3: 7})[7], 1)                                           # son seçenek
        self.assertEqual(enc(self.G, {3: -1})[7], 0)
        self.assertEqual(enc(self.G, {9: 1, 0: 1}), enc(self.G, {}))                          # şemada olmayan alan yok sayılır
        for wrong in ({1: 1}, {1: None}, {2: True}, {2: 1.5}, {2: "3"}, {3: False}, {3: 1.0}):
            self.assertEqual(enc(self.G, wrong), enc(self.G, {}), wrong)                      # yanlış tür: varsayılan

    def test_encode_negative_int(self):
        s = [{"id": 4, "type": "int", "label": {"en": "N"}, "min": -32768, "max": 32767, "step": 1, "default": -2}]
        self.assertEqual(M.encode_settings(s, {}), bytes([1, 0x42, 0xFE, 0xFF]))
        self.assertEqual(M.encode_settings(s, {4: -32768}), bytes([1, 0x42, 0x00, 0x80]))
        self.assertEqual(M.encode_settings(s, {4: 32767}), bytes([1, 0x42, 0xFF, 0x7F]))

    def test_invalid_schema(self):
        with self.assertRaises(M.ManifestError):
            M.encode_settings([{"id": 1, "type": "text", "label": {"en": "x"}, "default": ""}], {})
        with self.assertRaises(M.ManifestError):
            M.decode_settings([{"id": 1, "type": "secret", "label": {"en": "x"}, "default": 0}], None)

    def test_decode_roundtrip(self):
        for v in ({1: False, 2: 35, 3: 1}, {1: True, 2: 60, 3: 0}, self.D):
            self.assertEqual(M.decode_settings(self.G, M.encode_settings(self.G, v)), v)

    def test_decode_defaults(self):
        dec = lambda b: M.decode_settings(self.G, b if b is None else bytes(b))               # noqa: E731
        for b in (None, b"", [1], [2, 0x11, 0], [0, 0x11, 0], [0xFF]):
            self.assertEqual(dec(b), self.D, b)

    def test_decode_fields(self):
        dec = lambda b: M.decode_settings(self.G, bytes(b))                                   # noqa: E731
        self.assertEqual(dec([1, 0x11, 0]), {1: False, 2: 10, 3: 0})                          # eksik alan: varsayılan
        self.assertEqual(dec([1, 0x33, 1, 0x11, 0]), {1: False, 2: 10, 3: 1})                 # sıra serbest
        self.assertEqual(dec([1, 0x11, 0, 0xF1, 1]), {1: False, 2: 10, 3: 0})                 # bilinmeyen alan yok sayılır
        self.assertEqual(dec([1, 0x12, 0, 0, 0x33, 1]), {1: True, 2: 10, 3: 1})               # tür tutmuyor: o alan varsayılan
        self.assertEqual(dec([1, 0x22, 100, 0]), {1: True, 2: 60, 3: 0})                      # sınıra çekilir
        self.assertEqual(dec([1, 0x22, 0xFF, 0xFF]), {1: True, 2: 0, 3: 0})                   # -1 -> min
        self.assertEqual(dec([1, 0x33, 9]), {1: True, 2: 10, 3: 1})                           # son seçenek
        self.assertEqual(dec([1, 0x11, 2]), {1: True, 2: 10, 3: 0})                           # bool: sıfır değilse açık

    def test_decode_corrupt_is_all_defaults(self):
        dec = lambda b: M.decode_settings(self.G, bytes(b))                                   # noqa: E731
        good_b = [1, 0x11, 0, 0x22, 35, 0, 0x33, 1]
        for b in (good_b + [0], good_b + [0x41], [1, 0x11, 0, 0x22, 35], [1, 0x11, 0, 0x11, 1], [1, 0x14, 0],
                  [1, 0x10, 0], [1, 0x01, 0], [1, 0x1F, 0], good_b + [0xF1, 0] * 27):
            self.assertEqual(dec(b), self.D, b)

    def test_setting_value(self):
        """C (settings.h mod_setting) eşi: şemasız, id'nin değeri ya da def."""
        b = bytes([1, 0x11, 2, 0x22, 0xFE, 0xFF, 0x33, 9, 0xF1, 0])
        self.assertEqual([M.setting_value(b, i, -7) for i in (1, 2, 3, 15, 4)], [1, -2, 9, 0, -7])
        for i in (0, 16, -1):
            self.assertEqual(M.setting_value(b, i, -7), -7)
        for bad in (None, b"", b"\x01", b"\x02\x11\x01", b + b"\x00", bytes([1, 0x11, 0, 0x11, 1])):
            self.assertEqual(M.setting_value(bad, 1, 5), 5, bad)
        self.assertEqual(M.setting_fields(b), {1: (1, 1), 2: (2, -2), 3: (3, 9), 15: (1, 0)})
        self.assertIsNone(M.setting_fields(b + b"\x00"))
        self.assertEqual(M.setting_fields(None), {})
        self.assertEqual(M.setting_fields(b""), {})


class Skeleton(unittest.TestCase):
    def test_table(self):
        self.assertEqual(M.skeleton("BLE91"), "blegl")
        self.assertEqual(M.RESERVED_SKELETON, "blegl")
        self.assertEqual(M.skeleton("b.l_e-9 1"), "blegl")
        self.assertEqual(M.skeleton("1il|"), "llll")
        self.assertEqual(M.skeleton("0o3e5s8b"), "ooeessbb")
        self.assertEqual(M.skeleton("9gqG6bB8"), "ggggbbbb")
        self.assertEqual(M.skeleton("rn vv"), "mw")
        self.assertEqual(M.skeleton("Ab"), "ab")
        self.assertEqual(M.skeleton("a\u200bb\u00b7c!d"), "abcd")          # [a-z0-9|] dışı atılır
        self.assertEqual(M.skeleton("\u0130\u00e9"), "")                   # küçük harf yalnız A..Z; ASCII dışı atılır

    def test_reserved(self):
        for s in ("BLE91", "ble 91", "B1E9l", "8LE91", "ble91fan", "BLE91 Team", "b.l.e.9.1", "My-Ble91",
                  "BIE91", "8|e91", "BLEg1", "BLEq1", "6LE91", "6|eq1", "B\u200bLE91", "BLE\u00b791",
                  "B\u202eLE91", "ble\u00a091"):
            self.assertTrue(M.reserved_author(s), repr(s))
        for s in ("Blue9", "BLE9", "LE91", "ble 9 2", "Bob", "BL E9",
                  "BLE9\u0130"):                                            # Dart'ta toLowerCase olsa ayrılmış olurdu
            self.assertFalse(M.reserved_author(s), repr(s))

    def test_reserved_word_start(self):
        for s in ("B\u200bLE91", "BLE\u00b791", "ble 91", "8LE91", "BLEg1", "ble91fan", "BLE91 Team", "TheBLE91",
                  "x\u200bBLE91", "My-Ble91", "Ab9BLE91", "\u00e9ble91", "Noble BLE91", "abBLE91", "ble91ble91"):
            self.assertTrue(M.reserved_author(s), repr(s))
        for s in ("Noble Girl", "Table Glass", "Humble Giant", "Double Glazing", "Cable91", "Marble91", "Blue9",
                  "Table 91", "Bubble Girl", "Noble9i", "ABLE91", "theble91", "Cable9l"):
            self.assertFalse(M.reserved_author(s), repr(s))
        self.assertEqual(M.skeleton("Noble Girl"), "nobleglrl")             # iskelet aynı, yalnız yer kuralı
        for author in ("Noble Girl", "Table Glass", "Humble Giant", "Double Glazing"):    # iki yolda da serbest
            self.assertEqual(M.validate(with_(author=author))["author"], author)
            self.assertEqual(M.read_json(M.canonical({**minimal(), "author": author}))["status"], "valid")
        self.assertEqual(M.read_json(M.canonical({**minimal(), "author": "TheBLE91"}))["status"], "reserved")
        with self.assertRaises(M.ManifestError) as cm:
            M.validate(with_(author="TheBLE91"))
        self.assertEqual(cm.exception.code, "reserved")

    def test_skeleton_positions(self):
        self.assertEqual(M._skeleton_pos("a rn-vvB"), ("amwb", [0, 2, 5, 7]))
        self.assertEqual(M._skeleton_pos("\u200bB.L"), ("bl", [1, 3]))
        for bad in (None, 5, ["BLE91"]):
            self.assertFalse(M.reserved_author(bad))

    def test_reserved_before_other_errors(self):
        for author in ("BLE91 Team", "ble91fan"):
            with self.assertRaises(M.ManifestError) as cm:
                M.validate(with_(author=author))
            self.assertEqual(cm.exception.code, "reserved")
        m = with_(author="BLE91", manifest=7, name=None)                   # geri kalanı bozuk olsa da
        with self.assertRaises(M.ManifestError) as cm:
            M.validate(m)
        self.assertEqual(cm.exception.code, "reserved")
        self.assertEqual(cm.exception.field, "author")


class Canonical(unittest.TestCase):
    def test_stable_and_form(self):
        a, b = M.canonical(M.validate(good())), M.canonical(M.validate(good()))
        self.assertEqual(a, b)
        self.assertEqual(a, json.dumps(json.loads(a), ensure_ascii=False, sort_keys=True,
                                       separators=(",", ":")).encode())
        self.assertIn("Aç".encode(), a)                                  # ensure_ascii=False
        shuffled = dict(reversed(list(good().items())))
        self.assertEqual(M.canonical(M.validate(shuffled)), a)

    def test_golden(self):
        """Biçim istemeden değişirse bu kırılır (7.3 vektörleri de aynı baytlara dayanır)."""
        want = ('{"about":{"en":"Opens the garage door.","tr":"Garaj kapısını açar."},"author":"Ayse K.","flags":0,'
                '"github":"ayse-k","keys":[{"key":"A","text":{"en":"Open","tr":"Aç"}},{"key":"L_LONG","text":'
                '{"en":"Close"}}],"label":"GA","manifest":1,"min_kernel":"0.2.0-dev20","name":{"de":"Garage",'
                '"en":"Garage","tr":"Garaj"},"settings":[{"default":true,"id":1,"label":{"en":"Beep"},"type":"bool"},'
                '{"default":10,"id":2,"label":{"en":"Delay"},"max":60,"min":0,"step":5,"type":"int","unit":'
                '{"en":"s"}},{"default":0,"id":3,"label":{"en":"Door"},"options":[{"en":"Left"},{"en":"Right",'
                '"tr":"Sağ"}],"type":"choice"}],"slot":15,"uid":1195463233,"version":"1.0.2"}').encode("utf-8")
        self.assertEqual(M.canonical(M.validate(good())), want)
        self.assertEqual(M.canonical(M.validate(with_(uid="0x47415241"))), want)        # onaltılı yazı tam sayı olur
        self.assertEqual(M.canonical(M.validate(minimal())),
                         b'{"author":"Bob","flags":0,"label":"TT","manifest":1,"name":{"en":"Test"},"slot":5,'
                         b'"uid":305419896}')

    def test_nfc_key_collision(self):
        m = {**minimal(), "o\u0308x": 1, "\u00f6x": 2}
        with self.assertRaises(M.ManifestError) as cm:
            M.canonical(m)
        self.assertEqual(cm.exception.code, "json")
        with self.assertRaises(M.ManifestError) as cm:
            M.validate(m)
        self.assertEqual(cm.exception.code, "json")
        with self.assertRaises(M.ManifestError) as cm:                     # iç düzeyde de
            M.canonical({"a": {"o\u0308": 1, "\u00f6": 2}})
        self.assertEqual(cm.exception.code, "json")

    def test_nfc_in_canonical(self):
        out = M.canonical({"x": "o\u0308"})
        self.assertEqual(out.decode(), '{"x":"ö"}')
        self.assertTrue(unicodedata.is_normalized("NFC", out.decode()))


class Load(unittest.TestCase):
    def write(self, text: str | bytes) -> Path:
        d = Path(tempfile.mkdtemp())
        p = d / "manifest.json"
        p.write_bytes(text if isinstance(text, bytes) else text.encode())
        return p

    def test_load_ok(self):
        p = self.write(json.dumps(good(), ensure_ascii=False, indent=2))
        self.assertEqual(M.validate(M.load(p)), M.validate(good()))
        p = self.write(b"\xef\xbb\xbf" + json.dumps(minimal()).encode())      # BOM kabul
        self.assertEqual(M.load(p)["author"], "Bob")

    def test_duplicate_key(self):
        p = self.write('{"manifest":1,"author":"A","author":"B"}')
        with self.assertRaises(M.ManifestError) as cm:
            M.load(p)
        self.assertEqual(cm.exception.code, "json")
        p = self.write('{"name":{"en":"a","en":"b"}}')
        with self.assertRaises(M.ManifestError):
            M.load(p)
        self.assertEqual(M.loads(b'{"a":1,"a":2}', dup_error=False), {"a": 2})        # okuyucu: son değer

    def test_bad_json(self):
        for t in (b"{", b"[1]", b'{"a":NaN}', b"\xff\xfe", b'{"a":Infinity}'):
            with self.assertRaises(M.ManifestError) as cm:
                M.load(self.write(t))
            self.assertEqual(cm.exception.code, "json", t)
        with self.assertRaises(M.ManifestError) as cm:
            M.load(Path(tempfile.mkdtemp()) / "yok.json")
        self.assertEqual(cm.exception.code, "json")


class Block(unittest.TestCase):
    def test_layout_problems(self):
        img = image_for(minimal())
        self.assertEqual(M.layout_problems(img), [])
        start = M.locate(img)[0]
        im = bytearray(img[:start] + bytes(8) + img[start:])                    # blok .data sonundan 8 bayt sonra
        struct.pack_into("<I", im, 40, struct.unpack_from("<I", im, 40)[0] + 8)
        struct.pack_into("<I", im, 8, len(im))
        bad = M.layout_problems(bytes(im))
        self.assertEqual(len(bad), 1)
        self.assertIn("hemen ardında değil", bad[0])
        im = bytearray(img)                                                     # düzeltme girdisi bloğa düşüyor
        struct.pack_into("<H", im, struct.unpack_from("<I", im, 40)[0], start // 4)
        self.assertIn("düzeltme girdisi 0 manifest bloğuna düşüyor", "; ".join(M.layout_problems(bytes(im))))
        im = bytearray(img)                                                     # blok bulunamıyor
        im[-1] ^= 1 if False else 0
        struct.pack_into("<I", im, 40, len(im) + 8)
        self.assertIn("bulunamadı", M.layout_problems(bytes(im))[0])

    def test_layout(self):
        js = M.canonical(M.validate(minimal()))
        blk = M.block(minimal())
        n = len(js)
        self.assertEqual(blk[:n], js)
        pad = -n % 4
        self.assertEqual(blk[n:n + pad], b"\0" * pad)
        self.assertEqual(len(blk), n + pad + 8)
        self.assertEqual(len(blk) % 4, 0)
        self.assertEqual(struct.unpack_from("<H", blk, n + pad)[0], n)
        self.assertEqual(blk[-6:], b"\x01\x00BMF1")

    def test_block_validates(self):
        with self.assertRaises(M.ManifestError):
            M.block(with_(author="BLE91"))
        self.assertEqual(M.pack(b"{}"), b"{}\0\0" + struct.pack("<H", 2) + b"\x01\x00BMF1")
        for bad in (b"", b"x" * (M.MAX_JSON + 1)):
            with self.assertRaises(M.ManifestError):
                M.pack(bad)

    def test_roundtrip_all_pads(self):
        for extra in range(4):                                          # dört dolgu boyunun hepsi
            m = minimal()
            m["version"] = "1" * (1 + extra)
            blk = M.block(m)
            img = image_with(blk)
            loc = M.locate(img)
            self.assertIsNotNone(loc)
            start, n = loc
            self.assertEqual(start, 64)
            self.assertEqual(M.validate(json.loads(img[start:start + n])), M.validate(m))
        img = image_with(M.block(good()))
        start, n = M.locate(img)
        self.assertEqual(json.loads(img[start:start + n].decode())["name"]["tr"], "Garaj")

    def test_max_size_roundtrip(self):
        js = b'{"a":"' + b"x" * (M.MAX_JSON - 8) + b'"}'
        self.assertEqual(len(js), M.MAX_JSON)
        self.assertEqual(M.locate(image_with(M.pack(js))), (64, M.MAX_JSON))

    def test_locate_none(self):
        blk = M.block(minimal())
        good_img = image_with(blk)
        self.assertIsNotNone(M.locate(good_img))
        n = struct.unpack_from("<H", blk, len(blk) - 8)[0]

        def patched(at, val):
            b = bytearray(good_img)
            b[at:at + len(val)] = val
            return bytes(b)
        ro = struct.unpack_from("<I", good_img, 40)[0]
        self.assertIsNone(M.locate(image_with(blk, bit=False)))                   # rsv biti yok
        self.assertIsNone(M.locate(patched(ro - 4, b"BMF2")))                      # bozuk son
        self.assertIsNone(M.locate(patched(ro - 6, b"\x02")))                      # biçim
        self.assertIsNone(M.locate(patched(ro - 5, b"\x01")))                      # ayrılmış bayt
        self.assertIsNone(M.locate(patched(ro - 8, struct.pack("<H", 0))))        # uzunluk 0
        self.assertIsNone(M.locate(patched(ro - 8, struct.pack("<H", 2049))))     # uzunluk sınırı aşar
        self.assertIsNone(M.locate(patched(ro - 8, struct.pack("<H", n + 8))))    # blok .data'ya taşar
        if -n % 4:
            self.assertIsNone(M.locate(patched(ro - 9, b"\x20")))                 # dolgu sıfır değil
        self.assertIsNone(M.locate(patched(40, struct.pack("<I", len(good_img) + 4))))   # reloc_off görüntü dışı
        self.assertIsNone(M.locate(patched(40, struct.pack("<I", 6))))
        self.assertIsNone(M.locate(patched(5, b"\x01")))                           # API 1
        self.assertIsNone(M.locate(patched(0, b"ROMX")))                           # sihirli sayı
        self.assertIsNone(M.locate(good_img[:47]))
        self.assertIsNone(M.locate(b""))
        self.assertIsNone(M.locate(patched(24, struct.pack("<I", 8))))            # .data blokla çakışır (data_size)
        self.assertIsNone(M.locate(patched(40, struct.pack("<I", 0xFFFFFFFF))))   # reloc_off en büyük
        self.assertIsNone(M.locate(patched(16, struct.pack("<I", 0xFFFFFFFF))))   # data_lma en büyük
        self.assertIsNone(M.locate(patched(24, struct.pack("<I", 0xFFFFFFFF))))   # data_size en büyük
        both = bytearray(good_img)
        struct.pack_into("<II", both, 16, 0xFFFFFFFF, 0)
        struct.pack_into("<I", both, 24, 0xFFFFFFFF)                              # toplam 33 bit: taşma yok, ret
        self.assertIsNone(M.locate(bytes(both)))
        no_block = bytearray(api2_image())
        no_block[7] |= 1                                                          # bit var, blok yok
        self.assertIsNone(M.locate(bytes(no_block)))
        self.assertIsNone(M.locate(api2_image()))


class Reader(unittest.TestCase):
    """Okuyucu yolu (uygulama, Dart 7.4): read(img) ve read_json()."""

    def rj(self, m) -> dict:
        return M.read_json(json.dumps(m, ensure_ascii=False).encode() if isinstance(m, dict) else m)

    def status(self, m) -> str:
        return self.rj(m)["status"]

    def test_shape_and_valid(self):
        r = M.read(image_for(good()))
        self.assertEqual(set(r), {"status", "code", "field", "settings_dropped", "manifest"})
        self.assertEqual((r["status"], r["code"], r["field"], r["settings_dropped"]), ("valid", None, None, False))
        self.assertEqual(r["manifest"], M.validate(good()))
        self.assertEqual(list(r["manifest"]["name"]), ["en", "tr", "de"])
        self.assertEqual(M.read(image_for(minimal()))["manifest"], M.validate(minimal()))

    def test_no_block(self):
        self.assertIsNone(M.read(api2_image()))
        self.assertIsNone(M.read(image_with(M.block(minimal()), bit=False)))
        self.assertIsNone(M.read(b""))

    def test_layout_rule_in_reader(self):
        """Okuyucu da yerleşim kuralını uygular (tek kural: layout_problems): blok bulunsa da yerleşim yanlışsa read None,
        yani locate başarısızlığıyla aynı (manifest yok sayılır, kurulum serbest, ad etikete döner)."""
        img = image_for(minimal())
        start, n = M.locate(img)
        js = img[start:start + n]
        gap = bytearray(img[:start] + bytes(8) + img[start:])                  # blok .data sonundan 8 bayt sonra
        struct.pack_into("<I", gap, 40, struct.unpack_from("<I", gap, 40)[0] + 8)
        struct.pack_into("<I", gap, 8, len(gap))
        into = bytearray(img)                                                    # düzeltme girdisi bloğa düşüyor
        struct.pack_into("<H", into, struct.unpack_from("<I", into, 40)[0], start // 4)
        for why, im in (("boşluk", bytes(gap)), ("düzeltme", bytes(into))):
            self.assertIsNotNone(M.locate(im), why)                              # blok bulunuyor
            self.assertTrue(M.layout_problems(im), why)                          # ama yerleşim yanlış
            self.assertEqual(M.read_json(js)["status"], "valid", why)            # içerik tek başına geçerli
            self.assertIsNone(M.read(im), why)                                   # okuyucu: blok yok gibi
            self.assertIsNone(M.read(memoryview(im)), why)
        reserved = image_for(minimal(), M.canonical({**minimal(), "author": "BLE91"}))
        rs = M.locate(reserved)[0]
        self.assertEqual(M.read(reserved)["status"], "reserved")
        rgap = bytearray(reserved[:rs] + bytes(8) + reserved[rs:])               # ayrılmış ad da yerleşim yanlışsa okunmaz
        struct.pack_into("<I", rgap, 40, struct.unpack_from("<I", rgap, 40)[0] + 8)
        struct.pack_into("<I", rgap, 8, len(rgap))
        self.assertIsNone(M.read(bytes(rgap)))
        self.assertEqual(M.layout_problems(img), [])                             # doğru yerleşimde değişiklik yok
        self.assertEqual(M.read(img)["status"], "valid")

    def test_empty_reloc_table(self):
        """Düzeltme tablosu boş: reloc_off görüntü sonuna eşit (build.py image_api2 ABS32 yoksa böyle yazar); bulunur."""
        blk = M.pack(M.canonical(minimal()))
        base = bytearray(api2_image()[:64])
        base[7] |= 1
        img = bytearray(base + blk)
        img[4], img[6] = minimal()["slot"], minimal()["flags"]
        img[36:38] = minimal()["label"].encode("ascii")
        struct.pack_into("<I", img, 44, minimal()["uid"])
        struct.pack_into("<I", img, 40, len(img))
        struct.pack_into("<I", img, 8, len(img))
        self.assertEqual(M.locate(bytes(img)), (64, len(M.canonical(minimal()))))
        self.assertEqual(M.layout_problems(bytes(img)), [])
        self.assertEqual(M.read(bytes(img))["status"], "valid")

    def test_n_1_found(self):
        """n = 1 (alt sınır) bulunur; tek bayt nesne olmadığından okuyucu geçersiz der (none değil)."""
        img = image_for(minimal(), b"{")
        self.assertEqual(M.locate(img), (64, 1))
        self.assertEqual(M.read(img)["status"], "invalid")

    def test_header_mismatch(self):
        for k, v in (("uid", 0x12345679), ("label", "TU"), ("slot", 6), ("flags", 1)):
            img = bytearray(image_for(minimal()))
            other = {**minimal(), k: v}
            img2 = image_for(other, M.canonical(minimal()))              # başlık başka, JSON aynı
            r = M.read(img2)
            self.assertEqual((r["status"], r["code"], r["field"]), ("invalid", "identity", "header"), k)
            self.assertEqual(M.read(bytes(img))["status"], "valid")

    def test_bom_rejected(self):
        js = M.canonical(minimal())
        self.assertEqual(M.read_json(b"\xef\xbb\xbf" + js)["code"], "json")
        self.assertEqual(M.read(image_for(minimal(), b"\xef\xbb\xbf" + js))["status"], "invalid")
        self.assertEqual(M.validate(M.loads(b"\xef\xbb\xbf" + js)), M.validate(minimal()))   # katı yol kabul eder

    def test_strict_utf8(self):
        js = M.canonical(minimal())[:-1]
        for bad in (b"\xed\xa0\x80", b"\xc0\x80", b"\xe0\x80\x80", b"\xff", b"\xc3"):     # vekil, aşırı uzun, bozuk
            r = M.read_json(js + b',"x":"' + bad + b'"}')
            self.assertEqual((r["status"], r["code"]), ("invalid", "json"), bad)

    def test_no_nfc(self):
        m = {**minimal(), "name": {"en": "Door", "tr": "Do\u0308r"}}
        self.assertEqual(M.validate(m)["name"]["tr"], "Dör")            # katı yol NFC yapar
        r = self.rj(m)
        self.assertEqual((r["status"], r["code"], r["field"]), ("invalid", "name", "name.tr"))
        self.assertEqual(self.status({**minimal(), "about": {"en": "o\u0308"}}), "invalid")

    def test_uid_int_only(self):
        r = self.rj({**minimal(), "uid": "0x12345678"})
        self.assertEqual((r["status"], r["code"]), ("invalid", "identity"))
        for ok in (0xFFFFFFFF, 0x4238FFFF, 0x423A0000):
            self.assertEqual(self.status({**minimal(), "uid": ok}), "valid")
        for bad in (0, 0x42390000, 1 << 32, 1.0, True):
            self.assertEqual(self.status({**minimal(), "uid": bad}), "invalid", bad)

    def test_minus_zero_and_numbers(self):
        js = M.canonical(minimal()).replace(b'"flags":0', b'"flags":-0')
        self.assertEqual(M.read_json(js)["code"], "identity")           # Dart: -0.0 (double)
        js = M.canonical(minimal()).replace(b'"flags":0', b'"flags":0.0')
        self.assertEqual(M.read_json(js)["code"], "identity")
        js = M.canonical(minimal()).replace(b'"flags":0', b'"flags":0e0')
        self.assertEqual(M.read_json(js)["code"], "identity")
        js = M.canonical(minimal())[:-1] + b',"x":NaN}'
        self.assertEqual(M.read_json(js)["code"], "json")

    def test_duplicate_last_wins(self):
        base = M.canonical(minimal())[1:-1]
        r = M.read_json(b'{' + base + b',"author":"BLE91","author":"Bob2"}')
        self.assertEqual((r["status"], r["manifest"]["author"]), ("valid", "Bob2"))
        r = M.read_json(b'{' + base + b',"author":"Bob2","author":"BLE91"}')
        self.assertEqual(r["status"], "reserved")
        r = M.read_json(b'{' + base + b',"name":{"en":"A","en":"B"}}')
        self.assertEqual(r["manifest"]["name"], {"en": "B"})

    def test_size_and_not_object(self):
        self.assertEqual(M.read_json(b"")["code"], "size")
        self.assertEqual(M.read_json(b" " * (M.MAX_JSON - 2) + b"{}")["code"], "version")       # 2048 bayt okunur
        self.assertEqual(M.read_json(b" " * (M.MAX_JSON - 1) + b"{}")["code"], "size")
        for bad in (b"[]", b"1", b'"x"', b"null", b"{", b"{}x"):
            self.assertEqual(M.read_json(bad)["code"], "json", bad)

    def test_deep_nesting(self):
        js = M.canonical(minimal())[:-1]
        depth = (M.MAX_JSON - len(js) - 7) // 2
        deep = js + b',"x":' + b"[" * depth + b"]" * depth + b"}"
        self.assertLessEqual(len(deep), M.MAX_JSON)
        self.assertGreater(depth, 900)
        self.assertEqual(M.read_json(deep)["status"], "valid")

    def test_reserved_first(self):
        for m in ({"author": "BLE91"}, {"author": "ble91fan", "manifest": 7}, {**minimal(), "author": "B\u200bLE91"},
                  {**minimal(), "author": "6LEq1", "name": 5, "settings": "x"}):
            r = self.rj(m)
            self.assertEqual((r["status"], r["code"], r["field"], r["manifest"]), ("reserved", "reserved", "author", None),
                             m)
        self.assertEqual(M.read(image_for({**minimal(), "author": "BLE91"}))["status"], "reserved")
        self.assertEqual(self.status({**minimal(), "author": "BLE9\u0130"}), "invalid")      # ayrılmış değil; yazar kuralı

    def test_unknown_fields_ignored(self):
        m = {**minimal(), "license": "MIT", "x": "a\u202eb\u009bc",
             "name": {"en": "Test", "fr": "Essai", "xx": 5},
             "about": {"en": "Hi", "it": "Ciao"},
             "keys": [{"key": "A", "text": {"en": "Open", "es": "Abrir"}, "icon": "door"}],
             "settings": [{"id": 1, "type": "bool", "label": {"en": "Beep", "fr": "Bip"}, "default": True, "help": "x",
                           "min": 3}]}
        r = self.rj(m)
        self.assertEqual((r["status"], r["settings_dropped"]), ("valid", False))
        out = r["manifest"]
        self.assertNotIn("license", out)
        self.assertNotIn("x", out)
        self.assertEqual(out["name"], {"en": "Test"})
        self.assertEqual(out["about"], {"en": "Hi"})
        self.assertEqual(out["keys"], [{"key": "A", "text": {"en": "Open"}}])
        self.assertEqual(out["settings"], [{"id": 1, "type": "bool", "label": {"en": "Beep"}, "default": True}])
        with self.assertRaises(M.ManifestError):                        # katı yolda hepsi hata
            M.validate({**minimal(), "name": {"en": "Test", "fr": "Essai"}})

    def test_en_still_required(self):
        for k, v in (("name", {"fr": "Essai"}), ("about", {"tr": "Merhaba"}),
                     ("keys", [{"key": "A", "text": {"de": "Auf"}}])):
            r = self.rj({**minimal(), k: v})
            self.assertEqual((r["status"], r["code"]), ("invalid", k), k)
        r = self.rj({**minimal(), "settings": [{"id": 1, "type": "bool", "label": {"tr": "Bip"}, "default": True}]})
        self.assertEqual((r["status"], r["settings_dropped"]), ("valid", True))
        r = self.rj({**minimal(), "keys": [{"key": 5, "text": {"en": "x"}}]})            # dizgi olmayan tuş adı
        self.assertEqual(r["code"], "keys")
        r = self.rj({**minimal(), "keys": [{"text": {"en": "x"}}]})                         # tuş adı yok
        self.assertEqual(r["code"], "keys")

    def test_unknown_key_rows_dropped(self):
        a = {"key": "A", "text": {"en": "Open"}}
        m_row = {"key": "M_LONG", "text": {"en": "Future", "xx": 1}}
        r = self.rj({**minimal(), "keys": [m_row, a, {"key": "a", "text": 5}]})       # bilinmeyen satır denetlenmez
        self.assertEqual((r["status"], r["manifest"]["keys"]), ("valid", [a]))
        r = self.rj({**minimal(), "keys": [m_row, {"key": "B", "text": {"en": "x"}}]})  # hepsi bilinmiyor
        self.assertEqual((r["status"], r["manifest"]["keys"]), ("valid", []))
        r = self.rj({**minimal(), "keys": [m_row] * 7})                                  # sayı düşürmeden önce
        self.assertEqual((r["status"], r["code"]), ("invalid", "keys"))
        r = self.rj({**minimal(), "keys": [m_row, {"key": "L", "text": {"en": " x"}}]})  # bilinen satır yine katı
        self.assertEqual((r["status"], r["code"]), ("invalid", "keys"))
        for bad in ([m_row, a], [{"key": "B", "text": {"en": "x"}}]):                    # katı yol: hata
            with self.assertRaises(M.ManifestError) as cm:
                M.validate({**minimal(), "keys": bad})
            self.assertEqual(cm.exception.code, "keys")

    def test_settings_dropped(self):
        bad_sets = (
            [{"id": 1, "type": "slider", "label": {"en": "S"}, "default": 0}],
            [{"id": 1, "type": "text", "label": {"en": "S"}, "default": "x"}],
            [{"id": k, "type": "bool", "label": {"en": "S"}, "default": False} for k in range(1, 10)],
            [{"id": 1, "type": "bool", "label": {"en": "S"}, "default": False}] * 2,
            [{"id": 1, "type": "int", "label": {"en": "S"}, "min": 0, "max": 0, "step": 1, "default": 0}],
            [{"id": 1, "type": "choice", "label": {"en": "S"}, "options": ["a", "b"], "default": 0}],
            "x", {"id": 1}, [5], None)
        for bad in bad_sets:
            m = {**good(), "settings": bad}
            r = self.rj(m)
            self.assertEqual((r["status"], r["settings_dropped"]), ("valid", True), bad)
            self.assertNotIn("settings", r["manifest"])
            want = M.validate(good())
            del want["settings"]
            self.assertEqual(r["manifest"], want)
        r = self.rj({**minimal(), "settings": []})
        self.assertEqual((r["manifest"]["settings"], r["settings_dropped"]), ([], False))
        r = self.rj({**minimal(), "settings": [], "name": {"en": "Bad!"}})            # başka alan bozuksa yine geçersiz
        self.assertEqual(r["status"], "invalid")

    def test_name_star_strip(self):
        cases = (({"en": "*Garaj"}, {"en": "Garaj"}),
                 ({"en": "* *Garaj", "tr": "  Garaj"}, {"en": "Garaj", "tr": "Garaj"}),
                 ({"en": "Garage", "tr": "**"}, {"en": "Garage"}),
                 ({"en": "Garage", "tr": ""}, {"en": "Garage"}))
        for name, want in cases:
            r = self.rj({**minimal(), "name": name})
            self.assertEqual((r["status"], r["manifest"]["name"]), ("valid", want), name)
        for name in ({"en": "*"}, {"en": " * ", "tr": "Garaj"}, {"en": ""}):            # "en" boş kalır: ad yok
            r = self.rj({**minimal(), "name": name})
            self.assertEqual(r["status"], "valid", name)
            self.assertNotIn("name", r["manifest"])
        for name in ({"en": "*Garaj "}, {"en": "Ga*raj"}, {"en": "*."}, {"en": "*A  B"}, {"en": 5},
                     {"en": "Ok", "tr": 5}, "Garaj", None):
            r = self.rj({**minimal(), "name": name} if name is not None else {k: v for k, v in minimal().items()
                                                                               if k != "name"})
            self.assertEqual((r["status"], r["code"]), ("invalid", "name"), name)

    def test_other_fields_same_as_strict(self):
        for k, bad in (("manifest", 2), ("label", "G"), ("slot", 4), ("author", "Ay\u015fe"), ("github", "-x"),
                       ("version", "1 2"), ("about", {"en": " a"}), ("keys", [{}] * 7), ("min_kernel", "0.2")):
            r = self.rj({**minimal(), k: bad})
            self.assertEqual(r["status"], "invalid", k)
            with self.assertRaises(M.ManifestError) as cm:
                M.validate({**minimal(), k: bad})
            self.assertEqual(r["code"], cm.exception.code, k)

    def test_memoryview(self):
        img = image_for(good())
        self.assertEqual(M.read(memoryview(img)), M.read(img))
        self.assertEqual(M.read(bytearray(img)), M.read(img))


def deep_manifest(depth: int) -> bytes:
    """Bilinmeyen alanda çok derin iç içe dizi (2048 sınırını aşabilir; katı yolda boydan önce derinlik)."""
    return M.canonical(minimal())[:-1] + b',"x":' + b"[" * depth + b"]" * depth + b"}"


class Deep(unittest.TestCase):
    def test_strict_deep_is_json_error(self):
        for depth in (1000, 1100, 5000, 100000):
            with self.assertRaises(M.ManifestError) as cm:
                M.validate(M.loads(deep_manifest(depth)))
            self.assertEqual(cm.exception.code, "json", depth)
        x: list = []
        for _ in range(1200):                                           # sözlükten de (loads olmadan)
            x = [x]
        with self.assertRaises(M.ManifestError) as cm:
            M.validate({**minimal(), "x": x})
        self.assertEqual(cm.exception.code, "json")
        with self.assertRaises(M.ManifestError) as cm:
            M.canonical({"x": x})
        self.assertEqual(cm.exception.code, "json")
        v = M.validate(M.loads(deep_manifest(500)))                     # makul derinlik: geçer, alan aynen kalır
        self.assertEqual(M.canonical(v), deep_manifest(500))

    def test_cli_deep_no_traceback(self):
        d = Path(tempfile.mkdtemp())
        p = d / "deep.json"
        p.write_bytes(deep_manifest(1000))
        r = subprocess.run([sys.executable, str(HERE / "modmanifest.py"), str(p)], capture_output=True, text=True)
        self.assertEqual(r.returncode, 1)
        self.assertIn("manifest geçersiz (json)", r.stderr)
        self.assertNotIn("Traceback", r.stderr)

    def test_reader_deep(self):
        self.assertEqual(M.read_json(deep_manifest(1000))["status"], "invalid")      # 2048'i aşar: size
        self.assertEqual(M.read_json(deep_manifest(900))["status"], "valid")


class Cli(unittest.TestCase):
    def run_main(self, *args):
        out, err = io.StringIO(), io.StringIO()
        with contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            rc = M.main(["modmanifest.py", *args])
        return rc, out.getvalue(), err.getvalue()

    def test_main(self):
        d = Path(tempfile.mkdtemp())
        ok, bad = d / "ok.json", d / "bad.json"
        ok.write_text(json.dumps(good(), ensure_ascii=False, indent=2), encoding="utf-8")
        bad.write_text(json.dumps({**good(), "author": "BLE91"}), encoding="utf-8")
        rc, out, _ = self.run_main(str(ok))
        self.assertEqual(rc, 0)
        lines = out.splitlines()
        self.assertEqual(lines[0].encode("utf-8"), M.canonical(M.validate(good())))
        self.assertTrue(lines[1].startswith(f"geçerli: {len(lines[0].encode())} / 2048 bayt"))
        rc, out, err = self.run_main(str(bad))
        self.assertEqual((rc, out), (1, ""))
        self.assertIn("(reserved)", err)
        self.assertEqual(self.run_main()[0], 2)
        self.assertEqual(self.run_main(str(d / "yok.json"))[0], 1)
        p = subprocess.run([sys.executable, str(HERE / "modmanifest.py"), str(bad)], capture_output=True, text=True)
        self.assertEqual(p.returncode, 1)
        self.assertIn("manifest geçersiz (reserved)", p.stderr)


class StdlibOnly(unittest.TestCase):
    def test_imports(self):
        tree = ast.parse((HERE / "modmanifest.py").read_text())
        mods = set()
        for node in ast.walk(tree):
            if isinstance(node, ast.Import):
                mods |= {a.name.split(".")[0] for a in node.names}
            elif isinstance(node, ast.ImportFrom):
                mods.add((node.module or "").split(".")[0])
        stdlib = sys.stdlib_module_names
        self.assertTrue(mods <= stdlib, mods - stdlib)


if __name__ == "__main__":
    unittest.main()
