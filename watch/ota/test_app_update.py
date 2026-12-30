#!/usr/bin/env python3
"""Uygulama güncellemesinin bilgi dosyası (sign.py sign-app-update). Gerçek anahtara dokunmaz.
app/test/data/app_update_vector.json aynı girdiyle üretilir; app_update_test.dart onu uygulamanın koduyla okur."""
import hashlib
import json
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
os.environ["BLE91_KEY"] = str(Path(tempfile.mkdtemp()) / "deneme.key")
sys.path.insert(0, str(HERE))
import sign as S  # noqa: E402

SECRET = bytes([7]) * 32
APK = b"PK\x03\x04" + bytes(range(256)) * 4
VECTOR = HERE.parent.parent / "app" / "test" / "data" / "app_update_vector.json"


def vector() -> str:
    return json.dumps({"public": S.public_key(SECRET).hex(), "raw": S.make_app_update(SECRET, APK, "BLE91-1.2.3.apk", "1.2.3", True)}, indent=1) + "\n"


class AppUpdate(unittest.TestCase):
    def test_fields_and_signature(self):
        o = json.loads(S.make_app_update(SECRET, APK, "BLE91-1.2.3.apk", "1.2.3"))
        p = json.loads(o["payload"])
        self.assertEqual(p, {"format": 1, "version": "1.2.3", "mac": False,
                             "android": {"file": "BLE91-1.2.3.apk", "size": len(APK), "sha256": hashlib.sha256(APK).hexdigest()}})
        pub, sig = S.public_key(SECRET), bytes.fromhex(o["signature"])
        self.assertTrue(S.verify(pub, S.UPDATE_LABEL + o["payload"].encode(), sig))
        self.assertFalse(S.verify(pub, o["payload"].encode(), sig))

    def test_refuses(self):
        for apk, name, v in ((APK, "BLE91-1.2.apk", "1.2"), (APK, "app-release.apk", "1.2.3"), (APK, "BLE91-1.2.4.apk", "1.2.3"),
                             (b"zip degil", "BLE91-1.2.3.apk", "1.2.3")):
            with self.assertRaises(ValueError):
                S.make_app_update(SECRET, apk, name, v)

    def test_command(self):
        d = Path(tempfile.mkdtemp())
        (d / "BLE91-1.2.3.apk").write_bytes(APK)
        (d / "k").write_text(SECRET.hex() + "\n")
        r = subprocess.run([sys.executable, str(HERE / "sign.py"), "sign-app-update", str(d / "BLE91-1.2.3.apk"), "--version", "1.2.3", "--mac"],
                           capture_output=True, text=True, env=dict(os.environ, BLE91_KEY=str(d / "k")))
        self.assertEqual(r.returncode, 0, r.stderr)
        self.assertEqual((d / "ble91-update.json").read_text(), json.loads(vector())["raw"])

    def test_app_vector_is_current(self):
        self.assertEqual(VECTOR.read_text(), vector(), "vektör eski: python3 ota/test_app_update.py --write")


if __name__ == "__main__":
    if "--write" in sys.argv:
        VECTOR.write_text(vector())
        print(VECTOR)
    else:
        unittest.main()
