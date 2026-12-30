#!/usr/bin/env python3
"""Ortak manifest vektörleri (app_vectors.py --manifest-json, Görev 7.3) testleri. Uygulamanın Dart ayrıştırıcısı (7.4)
aynı dosyaya bağlanır; burada dosyanın belirlenimli olduğu, okuyucu ve araç sütunlarının modmanifest'ten geldiği ve
planın saydığı durumların hepsinin içinde olduğu denetlenir. Anahtar dosyası gerekmez (yazar anahtarı sabit tohumlu A).
Çalıştırma: watch/ota/.venv/bin/python watch/ota/test_manifest_vectors.py"""
import hashlib
import json
import struct
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import app_vectors as AV  # noqa: E402
import modmanifest as MM  # noqa: E402
import sign as S  # noqa: E402
import test_modmanifest as TM  # noqa: E402

V = AV.manifest_vectors()
BY = {k: {e["name"]: e for e in V[k]} for k in ("manifests", "images")}


def strict(js: bytes) -> str:
    """Katı yolun (build.py, sign.py) kararı: "ok" ya da ManifestError kodu."""
    try:
        MM.validate(MM.loads(js))
        return "ok"
    except MM.ManifestError as e:
        return e.code


class Determinism(unittest.TestCase):
    def test_twice_same(self):
        a, b = AV.to_manifest_json(), AV.to_manifest_json()
        self.assertEqual(a, b)
        outs = []
        with tempfile.TemporaryDirectory() as tmp:            # her çalışmada silinir, geride klasör kalmaz
            for k in range(2):
                p = Path(tmp) / f"v{k}.json"
                subprocess.run([sys.executable, str(HERE / "app_vectors.py"), "--manifest-json", str(p)], check=True)
                outs.append(p.read_bytes())
        self.assertEqual(outs[0], outs[1])
        self.assertEqual(outs[0], a.encode())

    def test_ascii_only(self):
        s = AV.to_manifest_json()
        self.assertTrue(s.isascii())                  # yazarın metni \\uXXXX kaçışıyla: em dash ya da emoji yazılamaz
        self.assertTrue(s.endswith("}\n"))


class Shape(unittest.TestCase):
    def test_keys(self):
        self.assertEqual(list(V), ["about", "legend", "names", "authors", "github", "skeleton", "manifests", "images"])
        want = {"names": {"s", "ok", "clean", "read"}, "authors": {"s", "ok", "reserved", "read"},
                "github": {"s", "ok"}, "skeleton": {"a", "b", "same", "ska", "skb"},
                "manifests": {"name", "json", "result", "settings_ok", "manifest", "tool", "note"},
                "images": {"name", "file", "open", "locate", "check", "result", "settings_ok", "manifest", "reason"}}
        for k, keys in want.items():
            self.assertTrue(V[k], k)
            for e in V[k]:
                self.assertEqual(set(e), keys, (k, e))
            self.assertIn(k, V["legend"])
        for k in ("manifests", "images"):
            names = [e["name"] for e in V[k]]
            self.assertEqual(len(names), len(set(names)), k)

    def test_value_domains(self):
        for e in V["manifests"]:
            self.assertIn(e["result"], ("valid", "reserved", "invalid"), e["name"])
            self.assertEqual(e["settings_ok"] is None, e["result"] != "valid", e["name"])
            self.assertEqual(e["manifest"] is None, e["result"] != "valid", e["name"])
            self.assertTrue(e["note"], e["name"])
        for e in V["images"]:
            self.assertIn(e["result"], ("none", "valid", "reserved", "invalid"), e["name"])
            self.assertIn(e["check"], ("ok", "none", "not_found", "layout"), e["name"])
            self.assertIn(e["open"], ("ok", "size", "header"), e["name"])
            self.assertTrue(e["reason"], e["name"])


class ReaderNotValidate(unittest.TestCase):
    """Uygulama sütunları okuyucu yolundan, araç sütunları katı yoldan; ikisi karışmaz."""

    def test_manifests(self):
        for e in V["manifests"]:
            js = bytes.fromhex(e["json"])
            r = MM.read_json(js)
            self.assertEqual(e["result"], r["status"], e["name"])
            if r["status"] == "valid":
                self.assertEqual(e["settings_ok"], not r["settings_dropped"], e["name"])
                self.assertEqual(e["manifest"], r["manifest"], e["name"])
            self.assertEqual(e["tool"], strict(js), e["name"])

    def test_columns(self):
        for e in V["names"]:
            m = {**TM.minimal(), "name": {"en": e["s"]}}
            r = MM.read_json(json.dumps(m, sort_keys=True).encode())
            self.assertEqual(e["read"], r["status"], repr(e["s"]))
            self.assertEqual(e["clean"], (r["manifest"] or {}).get("name", {}).get("en"), repr(e["s"]))
            self.assertEqual(e["ok"], strict(json.dumps(m).encode()) == "ok", repr(e["s"]))
        for e in V["authors"]:
            m = {**TM.minimal(), "author": e["s"]}
            self.assertEqual(e["reserved"], MM.reserved_author(e["s"]), repr(e["s"]))
            self.assertEqual(e["read"], MM.read_json(json.dumps(m).encode())["status"], repr(e["s"]))
            self.assertEqual(e["ok"], strict(json.dumps(m).encode()) == "ok", repr(e["s"]))
        for e in V["github"]:
            self.assertEqual(e["ok"], MM.github_ok(e["s"]), repr(e["s"]))
        for e in V["skeleton"]:
            self.assertEqual((e["ska"], e["skb"]), (MM.skeleton(e["a"]), MM.skeleton(e["b"])))
            self.assertEqual(e["same"], e["ska"] == e["skb"])

    def test_tool_and_reader_differ(self):
        """Okuyucu farkları (Dart notu 10) vektörde görünür: araç ve uygulama aynı girdiye farklı karar verir."""
        for name, tool, result in (("bom", "ok", "invalid"), ("uid_hex_text", "ok", "invalid"),
                                   ("dup_author_last_wins", "json", "valid"), ("name_star", "name", "valid"),
                                   ("name_combining_not_nfc", "ok", "invalid"), ("flags_minus_zero", "ok", "invalid"),
                                   ("settings_unknown_type", "settings", "valid"),
                                   ("author_kelvin_sign", "ok", "invalid"), ("unknown_lang", "name", "valid"),
                                   ("keys_unknown_row", "keys", "valid")):
            e = BY["manifests"][name]
            self.assertEqual((e["tool"], e["result"]), (tool, result), name)

    def test_images(self):
        for e in V["images"]:
            img = bytes.fromhex(e["file"])[S.OPEN_TICKET_LEN:]
            loc = MM.locate(img)
            self.assertEqual(e["locate"], None if loc is None else list(loc), e["name"])
            r = MM.read(img)
            self.assertEqual(e["result"], "none" if r is None else r["status"], e["name"])
            if r is not None and r["status"] == "valid":
                self.assertEqual(e["manifest"], r["manifest"], e["name"])
                self.assertEqual(e["settings_ok"], not r["settings_dropped"], e["name"])
            else:
                self.assertIsNone(e["manifest"], e["name"])
                self.assertIsNone(e["settings_ok"], e["name"])
            if e["check"] == "layout":                       # okuyucu da yerleşim kuralını uygular: blok yok sayılır
                self.assertEqual(e["result"], "none", e["name"])

    def test_check_is_tool_decision(self):
        """check sütunu aracın gerçek kararı: sign.py manifest_problems (sign-module-open) ile karşılaştırılır."""
        not_found = "manifest biti kurulu ama manifest bloğu bulunamadı (BMF1, biçim, boy ya da dolgu tutmuyor)"
        for e in V["images"]:
            img = bytes.fromhex(e["file"])[S.OPEN_TICKET_LEN:]
            tool = S.manifest_problems(img)
            if e["check"] == "none":                         # araç manifeste hiç bakmaz
                self.assertEqual(tool, [], e["name"])
                self.assertIsNone(e["locate"], e["name"])
            elif e["check"] == "not_found":
                self.assertEqual(tool, [not_found], e["name"])
            elif e["check"] == "layout":
                self.assertEqual(tool, MM.layout_problems(img), e["name"])
                self.assertTrue(tool, e["name"])
                self.assertIsNotNone(e["locate"], e["name"])
            else:                                            # ok: yerleşim tamam (içerik ayrıca reddedilebilir)
                self.assertNotIn(not_found, tool, e["name"])
                self.assertEqual(MM.layout_problems(img), [], e["name"])
        for name in ("api_1", "magic_romx", "short_40", "no_rsv_bit", "plain_faz4"):
            self.assertEqual(BY["images"][name]["check"], "none", name)


class Cases(unittest.TestCase):
    """Planın (Görev 7.3) ve 7.1 incelemesinin Dart notlarının saydığı durumlar."""

    def m(self, name):
        return BY["manifests"][name]

    def test_plan_cases(self):
        good = self.m("golden_good")
        self.assertEqual((good["result"], good["settings_ok"]), ("valid", True))
        self.assertEqual(bytes.fromhex(good["json"]), MM.canonical(MM.validate(TM.good())))       # altın baytlar
        self.assertEqual(bytes.fromhex(self.m("golden_minimal")["json"]), MM.canonical(MM.validate(TM.minimal())))
        self.assertEqual(self.m("manifest_2")["result"], "invalid")
        self.assertEqual(self.m("name_en_missing")["result"], "invalid")
        e = self.m("name_bidi_escape")
        self.assertIn(b"\\u202e", bytes.fromhex(e["json"]))                                     # kaçışla yazılmış
        self.assertEqual(e["result"], "invalid")
        self.assertEqual(self.m("name_combining_not_nfc")["result"], "invalid")
        self.assertEqual(self.m("author_19")["result"], "invalid")
        self.assertEqual(self.m("author_18")["result"], "valid")
        for name in ("reserved_plain", "reserved_zwsp", "reserved_rest_broken", "dup_ok_then_reserved"):
            self.assertEqual(self.m(name)["result"], "reserved", name)
        e = self.m("dup_author_last_wins")
        self.assertEqual((e["result"], e["manifest"]["author"]), ("valid", "Ann"))
        self.assertEqual(self.m("dup_reserved_then_ok")["manifest"]["author"], "Bob2")
        e = self.m("settings_unknown_type")
        self.assertEqual((e["result"], e["settings_ok"]), ("valid", False))
        self.assertNotIn("settings", e["manifest"])
        e = self.m("name_star")
        self.assertEqual(e["manifest"]["name"], {"en": "Garaj"})
        self.assertEqual(self.m("name_star_space")["manifest"]["name"], {"en": "Garaj", "tr": "Garaj"})
        self.assertNotIn("name", self.m("name_star_only")["manifest"])

    def test_dart_notes(self):
        authors = {e["s"]: e for e in V["authors"]}
        self.assertEqual((authors["BLE9\u0130"]["reserved"], authors["BLE9\u0130"]["read"]), (False, "invalid"))  # not 3
        self.assertFalse(authors["Bob\n"]["ok"])                                                 # not 4
        self.assertEqual(self.m("min_kernel_newline")["result"], "invalid")
        self.assertEqual(self.m("bom")["result"], "invalid")                                     # not 5
        self.assertEqual(self.m("flags_minus_zero")["result"], "invalid")
        self.assertEqual(self.m("uid_over_64bit")["result"], "invalid")
        for name in ("utf8_surrogate", "utf8_overlong"):                                         # not 6
            self.assertEqual(self.m(name)["result"], "invalid", name)
            self.assertEqual(self.m(name)["tool"], "json", name)
        self.assertIn(bytes.fromhex("eda080"), bytes.fromhex(self.m("utf8_surrogate")["json"]))
        self.assertIn(bytes.fromhex("c080"), bytes.fromhex(self.m("utf8_overlong")["json"]))
        self.assertEqual(self.m("uid_hex_text")["result"], "invalid")                            # not 10
        names = {e["s"]: e for e in V["names"]}
        self.assertEqual(names["A\U0001d400"]["read"], "invalid")                                # not 2: BMP dışı
        self.assertEqual(names["*" + "A" * 16]["clean"], "A" * 16)                               # uzunluk atmadan sonra
        skel = {(e["a"], e["b"]): e for e in V["skeleton"]}
        self.assertFalse(skel[("\u0130", "i")]["same"])                                          # not 3: toLowerCase yok

    def test_minus_zero_tokens(self):
        """Görev 7.4 düzeltmesi: "-0" yalnız bütün sayı belirteci; üs işareti ve dizgi içi metin -0 sayılmaz."""
        want = {"exp_minus_zero": ("valid", True, b'"x":1e-0'),
                "exp_minus_zero_forms": ("valid", True, b"1E-0,2.5e-0,2e-05,-0e-0"),
                "exp_minus_zero_reserved": ("reserved", None, b'"x":1e-0'),
                "exp_minus_zero_settings": ("valid", True, b'"x":1e-0'),
                "flags_exp_minus_zero": ("invalid", None, b'"flags":1e-0'),
                "minus_zero_unknown_field": ("valid", True, b'"x":-0}'),
                "minus_zero_forms": ("valid", True, b"-0.5,-0e3,-0E-0,-0,"),
                "minus_zero_in_string": ("valid", True, b"Set -0 or 1e-0"),
                "minus_zero_escaped_quote": ("valid", True, b'\\"-0\\"'),
                "minus_zero_after_backslash_string": ("invalid", None, b'\\\\","author"')}
        for name, (result, settings_ok, raw) in want.items():
            e = self.m(name)
            self.assertEqual((e["result"], e["settings_ok"]), (result, settings_ok), name)
            self.assertIn(raw, bytes.fromhex(e["json"]), name)
        self.assertEqual(self.m("minus_zero_in_string")["manifest"]["about"], {"en": "Set -0 or 1e-0"})
        self.assertEqual(self.m("minus_zero_escaped_quote")["manifest"]["about"], {"en": 'Say "-0" now'})

    def test_locate_failures_each_own_image(self):
        """locate'in her ek denetimi ayrı bozuk görüntüyle (Dart notu 8, denetleyici notu)."""
        for name in ("end_bmf2", "format_2", "reserved_byte_1", "n_0", "n_2049", "n_overlaps_data",
                     "data_size_overlaps_block", "pad_nonzero", "reloc_off_past_end", "reloc_off_55", "reloc_off_0",
                     "api_1", "magic_romx", "short_40", "reloc_off_ffffffff", "data_lma_ffffffff",
                     "data_size_ffffffff", "data_lma_size_33bit", "start_below_48", "bit_no_block"):
            e = BY["images"][name]
            self.assertIsNone(e["locate"], name)
            self.assertEqual(e["result"], "none", name)
            self.assertIn(e["check"], ("not_found", "none"), name)
        for name in ("gap_after_data", "reloc_into_block", "start_48_layout"):   # okuyucu yerleşimi de denetler
            e = BY["images"][name]
            self.assertEqual((e["check"], e["result"], e["manifest"]), ("layout", "none", None), name)
            self.assertIsNotNone(e["locate"], name)
        e = BY["images"]["reloc_off_eq_len"]                 # reloc_off == len kabul (ro >= len yazan kopya kırılır)
        img = bytes.fromhex(e["file"])[144:]
        self.assertEqual(struct.unpack_from("<I", img, 40)[0], len(img))
        self.assertEqual((e["check"], e["result"], e["settings_ok"]), ("ok", "valid", True))
        self.assertIsNotNone(e["locate"])
        img = bytes.fromhex(BY["images"]["data_lma_size_33bit"]["file"])[144:]   # 32 bitte saran kopya kabul ederdi
        lma, _vma, size = struct.unpack_from("<III", img, 16)
        ro = struct.unpack_from("<I", img, 40)[0]
        n = struct.unpack_from("<H", img, ro - 8)[0]
        self.assertGreater(lma + size, 0xFFFFFFFF)
        self.assertLessEqual(max(MM.HEADER2_LEN, (lma + size) & 0xFFFFFFFF), ro - 8 - ((n + 3) & ~3))
        e = BY["images"]["n_1"]                              # n = 1 bulunur (2 <= n yazan kopya kırılır)
        self.assertEqual((e["locate"][1], e["check"], e["result"]), (1, "ok", "invalid"))
        self.assertEqual(BY["images"]["no_rsv_bit"]["check"], "none")
        self.assertEqual(BY["images"]["no_rsv_bit"]["result"], "none")
        for name in ("uid_differs", "label_differs", "slot_differs", "flags_differs"):
            self.assertEqual((BY["images"][name]["check"], BY["images"][name]["result"]), ("ok", "invalid"), name)
        pads = {MM.locate(bytes.fromhex(BY["images"][f"pad_{k}"]["file"])[144:])[1] % 4 for k in range(4)}
        self.assertEqual(pads, {0, 1, 2, 3})
        self.assertEqual(BY["images"]["max_2048"]["locate"][1], MM.MAX_JSON)
        files = [e["file"] for e in V["images"]]
        self.assertEqual(len(files), len(set(files)))

    def test_images_signed_with_key_a(self):
        pk = S.public_key(hashlib.sha256(b"app-vec-A").digest())
        ours = S.public_from_header()
        for e in V["images"]:
            f = bytes.fromhex(e["file"])
            t, rom = f[:S.OPEN_TICKET_LEN], f[S.OPEN_TICKET_LEN:]
            self.assertEqual(t[48:80], pk, e["name"])
            self.assertTrue(S.verify(pk, t[:80], t[80:]), e["name"])
            self.assertEqual(t[16:48], hashlib.sha256(rom).digest(), e["name"])
            if e["open"] == "ok":
                self.assertEqual(S.check_open_module(t, rom, ours), [], e["name"])
                self.assertEqual(len(rom) % 8, 0, e["name"])


class SettingsVectors(unittest.TestCase):
    """Faz 8 (Görev 8.3): ayar değerlerinin ortak vektörleri (app_vectors.py --settings-json ve --settings-c). Python
    (modmanifest), C (sdk/settings.h, test_modules.c) ve Dart (mod_settings.dart, 8.4) aynı sonucu vermeli."""
    SV = AV.settings_vectors()

    def test_deterministic_and_ascii(self):
        a = AV.to_settings_json()
        self.assertEqual(a, AV.to_settings_json())
        self.assertTrue(a.isascii())
        self.assertTrue(a.endswith("}\n"))
        with tempfile.TemporaryDirectory() as tmp:
            p, h = Path(tmp) / "s.json", Path(tmp) / "s.h"
            subprocess.run([sys.executable, str(HERE / "app_vectors.py"), "--settings-json", str(p)], check=True)
            subprocess.run([sys.executable, str(HERE / "app_vectors.py"), "--settings-c", str(h)], check=True)
            self.assertEqual(p.read_text(), a)
            self.assertEqual(h.read_text(), AV.to_settings_c())

    def test_shape(self):
        sv = self.SV
        self.assertEqual(list(sv), ["about", "legend", "format", "max", "types", "schemas", "decode", "encode"])
        self.assertEqual(sv["types"], {"bool": 1, "int": 2, "choice": 3})
        self.assertEqual((sv["format"], sv["max"]), (1, 60))
        for e in sv["decode"]:
            self.assertEqual(set(e), {"name", "schema", "data", "ok", "fields", "values", "note"}, e["name"])
            self.assertTrue(e["note"])
        for e in sv["encode"]:
            self.assertEqual(set(e), {"name", "schema", "values", "data", "decoded", "note"}, e["name"])
            self.assertTrue(e["note"])
        for k in ("decode", "encode"):
            names = [e["name"] for e in sv[k]]
            self.assertEqual(len(names), len(set(names)), k)
            self.assertIn(k, sv["legend"])

    def test_plan_cases_present(self):
        """Planın saydığı durumlar: geçerli, varsayılanlar, sınırda değerler, bozuk biçim baytı, eksik alan, fazla bayt."""
        names = {e["name"] for e in self.SV["decode"]}
        for n in ("valid", "absent", "empty", "format_only", "defaults_encoded", "bounds_wide", "bad_format", "missing_field",
                  "extra_byte", "extra_tag", "unknown_field", "truncated_int", "duplicate_id", "unknown_type", "id_zero",
                  "type_mismatch", "int_clamp_high", "int_clamp_low", "int_max_edge", "choice_clamp", "bool_nonzero",
                  "too_long"):
            self.assertIn(n, names)
        enames = {e["name"] for e in self.SV["encode"]}
        for n in ("defaults", "values", "clamp", "wrong_type", "unknown_id", "off_grid", "bounds_wide", "empty_schema"):
            self.assertIn(n, enames)

    def test_against_modmanifest(self):
        sch = self.SV["schemas"]
        for e in self.SV["decode"]:
            data = None if e["data"] is None else bytes.fromhex(e["data"])
            got = MM.decode_settings(sch[e["schema"]], data)
            self.assertEqual({str(k): v for k, v in got.items()}, e["values"], e["name"])
            f = MM.setting_fields(data)
            self.assertEqual(e["ok"], f is not None, e["name"])
            self.assertEqual(e["fields"], None if f is None else {str(k): list(v) for k, v in f.items()}, e["name"])
            if not e["ok"]:
                self.assertEqual(got, {s["id"]: s["default"] for s in sch[e["schema"]]}, e["name"])
        for e in self.SV["encode"]:
            vals = {int(k): v for k, v in e["values"].items()}
            b = MM.encode_settings(sch[e["schema"]], vals)
            self.assertEqual(b.hex(), e["data"], e["name"])
            self.assertLessEqual(len(b), MM.settings_worst(sch[e["schema"]]))
            self.assertEqual({str(k): v for k, v in MM.decode_settings(sch[e["schema"]], b).items()}, e["decoded"], e["name"])

    def test_schemas(self):
        sch = self.SV["schemas"]
        garaj = HERE.parent / "modules" / "test" / "fixtures" / "garaj" / "manifest.json"
        self.assertEqual(sch["garaj"], MM.validate(MM.load(garaj))["settings"])     # örnek modülün şeması aynen
        self.assertEqual(MM.settings_worst(sch["wide"]), 25)                        # en kötü: 8 alan, hepsi 3 bayt
        self.assertEqual(len(sch["wide"]), 8)
        self.assertEqual(sch["empty"], [])
        for k, v in sch.items():
            self.assertEqual(MM._settings(v, False), v, k)                         # okuyucu yolunun tek biçimi

    def test_c_header(self):
        h = AV.to_settings_c()
        q = AV.settings_c_queries()
        self.assertIn(f"#define SETV_N {len(self.SV['decode'])}", h)
        self.assertIn(f"#define SETQ_N {len(q)}", h)
        cases = {c for c, *_ in q}
        self.assertEqual(cases, set(range(len(self.SV["decode"]))))                   # her durum en az bir soru
        for c, sid, t, d, lo, hi, n, raw, typed in q:
            e = self.SV["decode"][c]
            data = None if e["data"] is None else bytes.fromhex(e["data"])
            self.assertEqual(raw, MM.setting_value(data, sid, d), (e["name"], sid))
            if t:
                self.assertEqual(typed, int(e["values"][str(sid)]), (e["name"], sid))


if __name__ == "__main__":
    unittest.main()
