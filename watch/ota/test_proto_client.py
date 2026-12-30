#!/usr/bin/env python3
"""Aşama 4.1: ble91proto.py istemci motoru (PairClient, Session) saatin gerçek C motoruna (core/proto.c) karşı.
Saat tarafı Python'da yeniden yazılmaz: make proto-shim, core/proto.c'yi firmware/build/libproto_shim.{dylib,so}
olarak derler; burada ctypes ile sürülür. ms sayacı Python'dan ayarlanır, gerçek bekleme yok."""
import ctypes
import struct
import sys
import unittest
from pathlib import Path

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import ble91proto as B  # noqa: E402


def _load():
    build = HERE.parent / "firmware" / "build"
    for ext in ("dylib", "so"):
        f = build / f"libproto_shim.{ext}"
        if f.exists():
            return ctypes.CDLL(str(f))
    sys.exit("test_proto_client: libproto_shim bulunamadı; önce: make proto-shim")


LIB = _load()
u8p, cint, u32 = ctypes.c_char_p, ctypes.c_int, ctypes.c_uint32
for name, args, res in (
        ("shim_init", [u8p, u8p], None), ("shim_seed", [u8p, cint], None), ("shim_rand_fail", [cint], None),
        ("shim_set_ms", [u32], None), ("shim_get_ms", [], u32), ("shim_window_open", [], None),
        ("shim_open", [u8p, cint, cint, ctypes.c_void_p, cint], cint), ("shim_unseal", [u8p, cint, ctypes.c_void_p], cint),
        ("shim_seal", [u8p, cint, ctypes.c_void_p], cint), ("shim_code", [ctypes.c_void_p], cint),
        ("shim_confirm", [], cint), ("shim_cancel", [], None), ("shim_drop", [], None), ("shim_take_event", [], cint),
        ("shim_session", [], cint), ("shim_session_id", [ctypes.c_void_p], None), ("shim_set_ctr", [u32, u32], None),
        ("shim_peer_count", [], cint), ("shim_peer_key", [u8p, ctypes.c_void_p], cint), ("shim_forget", [u8p], cint),
        ("shim_forget_all", [], None)):
    fn = getattr(LIB, name)
    fn.argtypes, fn.restype = args, res

PE_NONE, PE_PAIRED, PE_FAILED = 0, 1, 2
WID = bytes.fromhex("0123456789abcdef")


class Watch:
    """Saatin gerçek motoru; main.c'nin yaptığı pencere işini (aç/kapat) burada test yürütür."""

    def __init__(self, wid: bytes = WID, ver: str = "0.2.0-test"):
        LIB.shim_init(wid, ver.encode())
        LIB.shim_forget_all()
        LIB.shim_seed(b"test_proto_client tohum", 23)
        self.ms = 100000
        LIB.shim_set_ms(self.ms)
        self.window = 0

    def advance(self, ms: int) -> None:
        self.ms += ms
        LIB.shim_set_ms(self.ms)

    def open_window(self) -> None:
        LIB.shim_window_open()
        self.window = 1

    def send(self, b: bytes) -> bytes | None:
        r = ctypes.create_string_buffer(256)
        n = LIB.shim_open(b, len(b), self.window, r, 256)
        return None if n < 0 else r.raw[:n]

    def unseal(self, frame: bytes) -> bytes | None:
        pt = ctypes.create_string_buffer(600)
        n = LIB.shim_unseal(frame, len(frame), pt)
        return None if n < 0 else pt.raw[:n]

    def seal(self, pt: bytes) -> bytes | None:
        out = ctypes.create_string_buffer(600)
        n = LIB.shim_seal(pt, len(pt), out)
        return None if n < 0 else out.raw[:n]

    def code(self) -> str | None:
        o = ctypes.create_string_buffer(7)
        return o.raw[:6].decode() if LIB.shim_code(o) else None

    def confirm(self) -> int:
        return LIB.shim_confirm()

    def event(self) -> int:
        e = LIB.shim_take_event()
        if e != PE_NONE:
            self.window = 0          # main pencereyi kapatır
        return e

    def drop(self) -> None:
        LIB.shim_drop()

    def session(self) -> int:
        return LIB.shim_session()

    def session_id(self) -> bytes:
        o = ctypes.create_string_buffer(8)
        LIB.shim_session_id(o)
        return o.raw

    def peer_key(self, pid: bytes) -> bytes | None:
        o = ctypes.create_string_buffer(32)
        return o.raw if LIB.shim_peer_key(pid, o) else None


def _ok(c, what: str) -> None:
    """Açık kontrol (python -O ile de atlanmaz)."""
    if not c:
        raise AssertionError(what)


def pair_until_code(w: Watch, wid: bytes | None = None) -> B.PairClient:
    """Pencere aç → H → P1 → P2; kod iki tarafta hazır."""
    w.open_window()
    hello = B.parse_hello(w.send(b"H"))
    _ok(hello["window"] and hello["wid"] == WID, "H cevabı")
    c = B.PairClient(hello["wid"] if wid is None else wid)
    m = c.p1()
    _ok(len(m) == 34 and c.reply(w.send(m)) is None, "P1")
    m = c.p2()
    _ok(len(m) == 18 and c.reply(w.send(m)) is None, "P2")
    return c


def pair(w: Watch):
    c = pair_until_code(w)
    _ok(c.check_code(w.code()), "kod tutmadı")
    w.advance(1000)
    _ok(w.confirm() == 1, "A kabul edilmedi")
    res = c.reply(w.send(c.p3()))
    _ok(w.event() == PE_PAIRED, "saat PE_PAIRED vermedi")
    return res


def open_session(w: Watch, pid: bytes, k: bytes) -> B.Session:
    w.advance(2000)            # iki A1 arası
    s = B.Session(pid, k)
    m = s.a1()
    _ok(len(m) == 58, "A1 58 bayt")
    a2 = s.reply(w.send(m))
    _ok(len(a2) == 18 and s.reply(w.send(a2)) is None and s.is_open and w.session() == 1, "oturum kurulumu")
    return s


class Pairing(unittest.TestCase):
    def test_full_pairing(self):
        """1. Tam eşleşme; ERR P WAIT → Wait ve yeniden P3; kod 1 sn dolmadan A yok (6)."""
        w = Watch()
        c = pair_until_code(w)
        self.assertTrue(c.code_ready)
        code = w.code()
        self.assertRegex(code, r"^[0-9]{6}$")
        self.assertNotIn("7", code[0] + code[2])
        self.assertNotIn(code, repr(c))
        self.assertTrue(c.check_code(" " + code + "\n"))     # Enter ve boşluk atılır
        with self.assertRaises(B.Wait):                      # A'ya henüz basılmadı
            c.reply(w.send(c.p3()))
        self.assertEqual(c.state, "ok")
        w.advance(999)
        self.assertEqual(w.confirm(), 0)                     # kod 1 sn'den kısa süredir ekranda
        w.advance(1)
        self.assertEqual(w.confirm(), 1)
        wid, pid, k = c.reply(w.send(c.p3()))
        self.assertEqual(w.event(), PE_PAIRED)
        self.assertEqual((wid, len(pid), len(k)), (WID, 8, 32))
        self.assertEqual(w.peer_key(pid), k)                 # saatin kaydındaki K ile aynı
        self.assertEqual(LIB.shim_peer_count(), 1)
        self.assertEqual(c.state, "done")
        with self.assertRaises(B.PairFailed):               # bitmiş deneme sürdürülmez
            c.reply(b"P3|" + b"00" * 16)
        self.assertNotIn(k.hex(), repr(c))

    def test_wrong_code(self):
        """5. Yanlış kod: P3 üretilemez; ikinci check_code da reddedilir (tek hak)."""
        w = Watch()
        c = pair_until_code(w)
        code = w.code()
        wrong = code[:5] + str((int(code[5]) + 1) % 10)
        self.assertFalse(c.check_code(wrong))
        self.assertEqual(c.state, "failed")
        with self.assertRaises(B.PairFailed):
            c.p3()
        self.assertFalse(c.check_code(code))                 # doğru kod da artık geçmez
        w.drop()                                             # uygulama bağlantıyı keser: saat denemeyi siler (N5)
        self.assertEqual(w.event(), PE_FAILED)
        self.assertIsNone(w.code())
        # doğru koddan sonra ikinci çağrı da denemeyi bitirir
        w2 = Watch()
        c2 = pair_until_code(w2)
        self.assertTrue(c2.check_code(w2.code()))
        self.assertFalse(c2.check_code(w2.code()))
        with self.assertRaises(B.PairFailed):
            c2.p3()
        # zamansız check_code (kod hesaplanmadan) denemeyi bitirir
        c3 = B.PairClient(WID)
        self.assertFalse(c3.check_code("000000"))
        with self.assertRaises(B.PairFailed):
            c3.p1()

    def test_wid_bound_to_code(self):
        """F7: H'deki wid değiştirilirse iki taraftaki kodlar farklı çıkar."""
        w = Watch()
        c = pair_until_code(w, wid=bytes(8))
        self.assertFalse(c.check_code(w.code()))

    def test_out_of_order(self):
        """7. Sıra dışı, fazladan, bozuk cevap ve saatin hataları denemeyi bitirir."""
        w = Watch()
        w.open_window()
        c = B.PairClient(WID)
        w.send(c.p1())
        with self.assertRaises(B.PairFailed) as e:          # P1 cevabı yerine P2 cevabı
            c.reply(b"P2|" + b"ab" * 16)
        self.assertEqual(e.exception.reason, "FORMAT")
        self.assertEqual(c.state, "failed")
        with self.assertRaises(B.PairFailed):
            c.p2()
        # fazladan P1 cevabı (istek yokken)
        w = Watch()
        w.open_window()
        c = B.PairClient(WID)
        r1 = w.send(c.p1())
        c.reply(r1)
        with self.assertRaises(B.PairFailed) as e:
            c.reply(r1)
        self.assertEqual(e.exception.reason, "ORDER")
        # P1 ve P2 art arda, cevap beklenmeden gönderilmez
        c = B.PairClient(WID)
        c.p1()
        with self.assertRaises(B.PairFailed):
            c.p2()
        # bozuk P1 cevapları: büyük harf, kısa alan, fazla alan
        for bad in (r1.upper(), r1[:-2], r1 + b"|00", r1.decode() + "é"):
            c = B.PairClient(WID)
            c.p1()
            with self.assertRaises(B.PairFailed):
                c.reply(bad)
        # pencere kapalı: ERR P CLOSED
        w = Watch()
        c = B.PairClient(WID)
        with self.assertRaises(B.PairFailed) as e:
            c.reply(w.send(c.p1()))
        self.assertEqual(e.exception.reason, "CLOSED")
        # aynı pencerede ikinci P1: ERR P STATE (N1)
        w = Watch()
        w.open_window()
        w.send(B.PairClient(WID).p1())
        c = B.PairClient(WID)
        with self.assertRaises(B.PairFailed) as e:
            c.reply(w.send(c.p1()))
        self.assertEqual(e.exception.reason, "STATE")
        # aradaki biri NW'yi değiştirir: taahhüt tutmaz
        w = Watch()
        w.open_window()
        c = B.PairClient(WID)
        c.reply(w.send(c.p1()))
        r2 = w.send(c.p2())
        nw = bytearray(bytes.fromhex(r2[3:].decode()))
        nw[0] ^= 1
        with self.assertRaises(B.PairFailed) as e:
            c.reply(b"P2|" + nw.hex().encode())
        self.assertEqual(e.exception.reason, "COMMIT")
        self.assertFalse(c.check_code(w.code()))
        # saatin onay etiketi (TAGW) bozuk
        w = Watch()
        c = pair_until_code(w)
        c.check_code(w.code())
        w.advance(1000)
        w.confirm()
        r3 = bytearray(w.send(c.p3()))
        r3[-1] = ord("0") if r3[-1] != ord("0") else ord("1")
        with self.assertRaises(B.PairFailed) as e:
            c.reply(bytes(r3))
        self.assertEqual(e.exception.reason, "TAG")


class Sessions(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.w = Watch()
        _, cls.pid, cls.k = pair(cls.w)

    def setUp(self):
        self.w.drop()           # her test yeni bağlantı

    def test_session(self):
        """2. Oturum: A1 → A2 → mühürlü komut ve cevap; ilk saat çerçevesi oturumu doğrular (F8)."""
        s = open_session(self.w, self.pid, self.k)
        self.assertEqual(self.w.session_id(), self.pid)
        self.assertFalse(s.verified)
        f = s.seal(b"S")
        self.assertEqual(len(f), 22)
        self.assertEqual(f[:5], b"Z\x01\x00\x00\x00")
        self.assertEqual(self.w.unseal(f), b"S")
        ans = b"S|0.2.0-test|2900|95|0|0|0|0|E|1797962388"
        self.assertEqual(s.unseal(self.w.seal(ans)), ans)
        self.assertTrue(s.verified)
        for i in range(2, 6):                                # sayaçlar iki yönde ilerler
            f = s.seal(b"K X" if i == 5 else b"I")
            self.assertEqual(struct.unpack("<I", f[1:5])[0], i)
            self.assertIsNotNone(self.w.unseal(f))
            self.assertEqual(s.unseal(self.w.seal(b"ok%d" % i)), b"ok%d" % i)
        big = bytes(range(256)) * 2                          # 512 bayt: sınır
        self.assertEqual(self.w.unseal(s.seal(big)), big)
        self.assertEqual(s.unseal(self.w.seal(big)), big)
        self.assertNotIn(self.k.hex(), repr(s))

    def test_empty_frame(self):
        """8. Boş düz metinli 21 baytlık çerçeve iki yönde açılır."""
        s = open_session(self.w, self.pid, self.k)
        f = s.seal(b"")
        self.assertEqual(len(f), 21)
        self.assertEqual(self.w.unseal(f), b"")
        g = self.w.seal(b"")
        self.assertEqual(len(g), 21)
        self.assertEqual(s.unseal(g), b"")
        self.assertEqual(self.w.session(), 1)
        self.assertTrue(s.is_open)

    def test_watch_rejects(self):
        """3. Uygulamadan saate: tekrar, atlama, değiştirilmiş bayt (ct, etiket, başlık) saatte reddedilir."""
        def flip(f, i):
            b = bytearray(f)
            b[i] ^= 1
            return bytes(b)
        cases = {
            "tekrar": lambda s: [s.seal(b"S")] * 2,
            "atlama": lambda s: [s.seal(b"S"), (s.seal(b"S"), s.seal(b"S"))[1]],
            "şifreli metin": lambda s: [s.seal(b"S"), flip(s.seal(b"ST"), 6)],
            "etiket": lambda s: [s.seal(b"S"), flip(s.seal(b"S"), -1)],
            "başlık sayaç": lambda s: [s.seal(b"S"), flip(s.seal(b"S"), 4)],
            "başlık Z": lambda s: [s.seal(b"S"), flip(s.seal(b"S"), 0)],
            "kısa": lambda s: [s.seal(b"S"), s.seal(b"S")[:20]],
            "yansıtma": lambda s: [s.seal(b"S"), None],
        }
        for name, make in cases.items():
            with self.subTest(name):
                self.w.drop()
                s = open_session(self.w, self.pid, self.k)
                first, bad = make(s)
                self.assertEqual(self.w.unseal(first), b"S")
                if bad is None:                              # saatin kendi yönündeki çerçeve geri yansıtılır
                    bad = self.w.seal(b"S")
                self.assertIsNone(self.w.unseal(bad))
                self.assertEqual(self.w.session(), 0)        # oturum kapandı

    def test_client_rejects(self):
        """3. Saatten uygulamaya: tekrar, atlama, değiştirilmiş bayt, yansıtma istemcide FrameError; oturum kapanır."""
        def flip(f, i):
            b = bytearray(f)
            b[i] ^= 1
            return bytes(b)
        w = self.w
        cases = {
            "tekrar": lambda s: (lambda f: [f, f])(w.seal(b"x")),
            "atlama": lambda s: [w.seal(b"x"), (w.seal(b"x"), w.seal(b"x"))[1]],
            "şifreli metin": lambda s: [w.seal(b"x"), flip(w.seal(b"xy"), 6)],
            "etiket": lambda s: [w.seal(b"x"), flip(w.seal(b"x"), -1)],
            "başlık sayaç": lambda s: [w.seal(b"x"), flip(w.seal(b"x"), 4)],
            "başlık Z": lambda s: [w.seal(b"x"), flip(w.seal(b"x"), 0)],
            "kısa": lambda s: [w.seal(b"x"), w.seal(b"x")[:20]],
            "uzun": lambda s: [w.seal(b"x"), w.seal(b"x") + bytes(513)],
            "yansıtma": lambda s: [w.seal(b"x"), s.seal(b"x")],   # uygulamanın kendi çerçevesi (kAW) geri gelir
        }
        for name, make in cases.items():
            with self.subTest(name):
                w.drop()
                s = open_session(w, self.pid, self.k)
                first, bad = make(s)
                self.assertEqual(s.unseal(first), b"x")
                with self.assertRaises(B.FrameError):
                    s.unseal(bad)
                self.assertFalse(s.is_open)
                with self.assertRaises(B.Closed):
                    s.seal(b"S")
                with self.assertRaises(B.Closed):
                    s.unseal(w.seal(b"x"))

    def test_counter_limits(self):
        """F4 sınırları: gönderen 0xFFFFFFFE'den sonra kapatır; alıcı 0xFFFFFFFF'ten sonra kabul etmez."""
        s = open_session(self.w, self.pid, self.k)
        LIB.shim_set_ctr(0xFFFFFFFD, 0xFFFFFFFD)
        s._cout = s._cin = 0xFFFFFFFD
        f = s.seal(b"S")
        self.assertEqual(struct.unpack("<I", f[1:5])[0], 0xFFFFFFFE)
        self.assertEqual(self.w.unseal(f), b"S")             # saat son sayacı kabul eder
        self.assertEqual(s.unseal(self.w.seal(b"x")), b"x")  # saatin son çerçevesi (0xFFFFFFFE)
        self.assertIsNone(self.w.seal(b"x"))                 # saat de gönderen sınırında durur
        with self.assertRaises(B.Closed):
            s.seal(b"S")
        self.assertFalse(s.is_open)
        # alıcı: 0xFFFFFFFF bir kez kabul edilir, sonra hiçbir şey
        self.w.drop()
        s = open_session(self.w, self.pid, self.k)
        s._cin = 0xFFFFFFFE
        head = b"Z" + struct.pack("<I", 0xFFFFFFFF)
        ct, t = B.aead_seal(s._kwa, B.nonce(0xFFFFFFFF), b"son", head)
        self.assertEqual(s.unseal(head + ct + t), b"son")
        with self.assertRaises(B.FrameError):
            s.unseal(head + ct + t)

    def test_f5(self):
        """4. F5: istemci H, P…, A1…, A2… mühürlemez (sayaç ilerlemez); A, AR…, AW… geçer ve saat kabul eder."""
        s = open_session(self.w, self.pid, self.k)
        for pt in (b"H", b"Hx", b"P", b"P1" + bytes(32), b"P3" + bytes(16), b"A1", b"A1" + bytes(56), b"A2" + bytes(16)):
            with self.assertRaises(B.Forbidden):
                s.seal(pt)
        with self.assertRaises(B.Forbidden):
            s.seal(bytes(513))
        self.assertTrue(s.is_open)
        for pt in (b"A", b"AR\x01\x02", b"AW\x10\x00", b"A|"):
            self.assertEqual(self.w.unseal(s.seal(pt)), pt)  # reddedilenler sayacı tüketmedi
        self.assertEqual(self.w.session(), 1)
        # saatin cevabı A ile başlayabilir (F5 yalnız uygulamadan saate)
        self.assertEqual(s.unseal(self.w.seal(b"A1|x")), b"A1|x")

    def test_busy_unknown(self):
        """6. 2 sn içinde ikinci A1 → Busy (yeniden denenebilir); bilinmeyen ID → Unknown; bozuk TW → AuthFailed."""
        w = self.w
        w.advance(2000)
        s1 = B.Session(self.pid, self.k)
        self.assertTrue(w.send(s1.a1()).startswith(b"A1|"))
        s2 = B.Session(self.pid, self.k)
        m1 = s2.a1()
        with self.assertRaises(B.Busy):
            s2.reply(w.send(m1))
        self.assertEqual(s2.state, "idle")
        w.advance(2000)
        m2 = s2.a1()
        self.assertNotEqual(m1[10:26], m2[10:26])            # yeni NA2
        self.assertNotEqual(m1[26:], m2[26:])                # yeni EA
        a2 = s2.reply(w.send(m2))                            # 2 sn sonra yeni A1 el sıkışmasını baştan başlatır (N8)
        self.assertIsNone(s2.reply(w.send(a2)))
        self.assertTrue(s2.is_open)
        self.assertEqual(s2.unseal(w.seal(b"x")), b"x")
        # bilinmeyen ID
        w.drop()
        w.advance(2000)
        s = B.Session(bytes(8), self.k)
        with self.assertRaises(B.Unknown) as e:
            s.reply(w.send(s.a1()))
        self.assertEqual(e.exception.reason, "UNKNOWN")
        self.assertEqual(s.state, "closed")
        # 2 sn sayacı bilinmeyen ID'de de işler
        s = B.Session(self.pid, self.k)
        with self.assertRaises(B.Busy):
            s.reply(w.send(s.a1()))
        # bozuk TW: saatin kimliği doğrulanmadı
        w.advance(2000)
        s = B.Session(self.pid, self.k)
        r = bytearray(w.send(s.a1()))
        r[-1] = ord("0") if r[-1] != ord("0") else ord("1")
        with self.assertRaises(B.AuthFailed) as e:
            s.reply(bytes(r))
        self.assertEqual(e.exception.reason, "TAG")
        # yanlış anahtarla TW tutmaz; saatin ERR A TAG cevabı AuthFailed
        w.drop()
        w.advance(2000)
        s = B.Session(self.pid, bytes(32))
        with self.assertRaises(B.AuthFailed):
            s.reply(w.send(s.a1()))
        w.drop()
        w.advance(2000)
        s = B.Session(self.pid, self.k)
        a2 = bytearray(s.reply(w.send(s.a1())))
        a2[-1] ^= 1
        r = w.send(bytes(a2))
        self.assertEqual(r, b"ERR A TAG")
        with self.assertRaises(B.AuthFailed) as e:
            s.reply(r)
        self.assertEqual(e.exception.reason, "TAG")
        self.assertEqual(w.session(), 0)
        # oturum varken A1: ERR A STATE → AuthFailed
        s = open_session(w, self.pid, self.k)
        w.advance(2000)
        s3 = B.Session(self.pid, self.k)
        with self.assertRaises(B.AuthFailed) as e:
            s3.reply(w.send(s3.a1()))
        self.assertEqual(e.exception.reason, "STATE")
        self.assertEqual(w.session(), 1)                     # saatin oturumu bozulmadı

    def test_plain_lines(self):
        """N4: oturumdayken şifresiz satırlar: OK + akış, ERR Z kapatır, gerisi yok sayılır; araya sokulan H oturumu kapatmaz."""
        s = open_session(self.w, self.pid, self.k)
        h = self.w.send(b"H")                                # saat açık komuta şifresiz cevap verir
        self.assertTrue(h.endswith(b"|1"))                   # oturum 1
        self.assertIsNone(s.plain(h))
        self.assertEqual(s.plain(b"OK +"), "flow")
        self.assertTrue(s.is_open)
        self.assertEqual(self.w.unseal(s.seal(b"S")), b"S")
        self.assertEqual(s.plain("ERR Z"), "errz")
        self.assertFalse(s.is_open)


if __name__ == "__main__":
    unittest.main(verbosity=1)
