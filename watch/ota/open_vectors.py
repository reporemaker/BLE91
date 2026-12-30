#!/usr/bin/env python3
"""firmware-test için açık bilet vektörleri. Her çalıştırmada iki yeni yazar anahtarı üretir; gizli anahtarlar yalnız
bellekte kalır, başlığa yalnız açık veriler (bilet, açık anahtar, etiket, parmak izi, görüntü) yazılır.
Kullanım: open_vectors.py ÇIKTI.h (Makefile: firmware/build/open_vectors.h, git dışı)."""
import hashlib
import os
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import sign as S  # noqa: E402
from testimg import api2_image  # noqa: E402


def c_bytes(name: str, b: bytes) -> str:
    return f"static const uint8_t {name}[{len(b)}] = {{ " + ", ".join(f"0x{x:02x}" for x in b) + " };\n"


def pk_edge_vectors():
    """(anahtar, beklenen pk_ok) listesi; sign.py'nin kendi matematiğiyle, imzalama anahtarına dokunmadan, belirlenimli üretilir."""
    P_, L_ = S.p, S.L
    ident = S._compress((0, 1, 1, 0))
    tors = {}                                                  # burulma altgrubu: L·(rastgele nokta) kümesi
    for i in range(1, 400):
        y = int.from_bytes(hashlib.sha256(b"tors-%d" % i).digest(), "little") & ((1 << 255) - 1)
        A = S._decompress(int.to_bytes(y, 32, "little"))
        if A is not None:
            T = S._mul(L_, A)
            tors[S._compress(T)] = T
    assert len(tors) == 8, len(tors)
    out, seen = [], set()

    def add(k, note):
        k = bytes(k)
        if k not in seen:
            seen.add(k)
            out.append((k, S.pk_ok(k), note))

    add(ident, "özdeşlik")
    for enc in sorted(tors):
        for flip in (0, 0x80):
            e = bytearray(enc); e[31] ^= flip
            add(e, "küçük mertebeli")
    for k in range(0, 19):                                     # y = p + k, iki işaret
        for sg in (0, 0x80):
            e = bytearray(int.to_bytes(P_ + k, 32, "little")); e[31] |= sg
            add(e, f"kanonik değil y=p+{k}")
    add(bytes([1] + [0] * 30 + [0x80]), "x=0 işaret 1")
    add(int.to_bytes(P_ - 1, 32, "little")[:31] + bytes([0x80 | int.to_bytes(P_ - 1, 32, "little")[31]]), "y=-1 işaret 1")
    for y in (2, 3, 4, 5, 6, 7):                               # çözülemeyen y
        if S._decompress(int.to_bytes(y, 32, "little")) is None:
            add(int.to_bytes(y, 32, "little"), "çözülemez y")
    for i in range(6):                                         # karışık mertebe: geçerli anahtar + burulma bileşeni
        A = S._decompress(S.public_key(hashlib.sha256(b"mixed-%d" % i).digest()))
        add(S._compress(S._add(A, tors[sorted(tors)[i + 1]])), "karışık mertebe")
    for i in range(16):                                        # sabit tohumlu geçerli anahtarlar
        add(S.public_key(hashlib.sha256(b"edge-seed-%d" % i).digest()), "geçerli")
    # beklenti bütünlüğü: küçük mertebeli ve kanonik olmayanlar False, geçerliler True
    for k, ok, note in out:
        if note in ("özdeşlik", "küçük mertebeli", "çözülemez y", "x=0 işaret 1", "y=-1 işaret 1") or note.startswith("kanonik değil"):
            assert not ok, note
        if note == "geçerli":
            assert ok
    return [(k, ok) for k, ok, _ in out]


def pk_edge_header() -> str:
    v = pk_edge_vectors()
    s = f"#define PK_EDGE_N {len(v)}\nstatic const uint8_t PK_EDGE[PK_EDGE_N][32] = {{\n"
    s += "".join("    { " + ", ".join(f"0x{x:02x}" for x in k) + " },\n" for k, _ in v) + "};\n"
    s += "static const uint8_t PK_EDGE_OK[PK_EDGE_N] = { " + ", ".join("1" if ok else "0" for _, ok in v) + " };\n"
    return s


def main():
    out = Path(sys.argv[1])
    img = api2_image()
    parts = ["/* make firmware-test üretir (ota/open_vectors.py): her çalıştırmada yeni yazar anahtarları. Elle değiştirme. */\n"]
    for tag in ("A", "B"):
        secret = os.urandom(32)
        pk = S.public_key(secret)
        parts += [c_bytes(f"OPEN_TICKET_{tag}", S.make_open_ticket(secret, img, 2000)), c_bytes(f"OPEN_PK_{tag}", pk),
                  c_bytes(f"OPEN_TAG_{tag}", S.author_tag(pk)), f'static const char OPEN_FP_{tag}[] = "{S.fingerprint(pk)}";\n']
    parts.append(c_bytes("OPEN_IMG", img))
    parts.append(pk_edge_header())
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text("".join(parts))


if __name__ == "__main__":
    main()
