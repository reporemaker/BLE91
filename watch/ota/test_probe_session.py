#!/usr/bin/env python3
"""Aşama 4.2: probe.py'nin eşleşme ve şifreli oturum yolu, Bluetooth olmadan.
Sahte BleakClient (FakeClient) yazmaları sahte saate (FakeWatch) verir. FakeWatch, ble_app.c'nin bağlantı katmanını
taklit eder (gelen '+'/'=' parçaları, "OK +", 533 sınırı, 'Z' çerçeveleri, N4 cevap yolu, 150 baytı aşan şifreli
cevabın 149 baytlık parçaları); protokolün kendisi saatin gerçek C motorudur (4.1 shim'i, test_proto_client.Watch).
Kayıt dosyası her testte geçici dizinde; gerçek ~/.config/ble91/probe-peer.json'a dokunulmaz."""
import asyncio
import contextlib
import io
import json
import os
import secrets
import stat
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

from bleak.exc import BleakError

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import probe as P  # noqa: E402
import test_proto_client as T  # noqa: E402  (shim'i yükler)

S_LINE = b"S|1|2950|0.2.0-dev16|test"


def _ok(c, what: str) -> None:
    """Açık kontrol (python -O ile de atlanmaz)."""
    if not c:
        raise AssertionError(what)


class FakeWatch:
    """ble_app.c'nin rxLen yolu + main.c'den küçük bir komut işleyici. legacy=True: oturumsuz eski çekirdek / PROBE
    (her yazma açık komut, 'H' → 'ERR ?')."""

    def __init__(self, legacy: bool = False):
        self.legacy = legacy
        self.core = None if legacy else T.Watch()
        self.client = None
        self.msg = bytearray()
        self.received: list[bytes] = []     # işleyiciye ulaşan düz metin komutlar (açılmış)
        self.events: list[int] = []
        self.hooks = []                     # her yazmada: hook(data) -> data ya da None (yazma yutulur)
        self.busy_next = 0                  # bu kadar A1'de saat saati ilerletilmez (2 sn dolmamış: ERR A BUSY)
        self.plain_before_reply: list[bytes] = []   # cevaptan önce gönderilecek şifresiz satırlar
        self.sealed_before_reply: list[bytes] = []  # oturumda cevaptan önce gönderilecek şifreli olaylar
        self.no_flow = False                # True: "OK +" gönderilmez

    # --- bağlantı
    def connect(self, client) -> None:
        if self.core:
            self.core.drop()
            self._events()
        self.client = client
        self.msg.clear()

    def disconnect(self) -> None:
        if self.core:
            self.core.drop()                # proto_drop: oturum, el sıkışması, yarım deneme silinir
            self._events()
        self.client = None

    def _events(self) -> None:
        e = self.core.event()
        if e != T.PE_NONE:
            self.events.append(e)

    def notify(self, b: bytes) -> None:
        _ok(len(b) <= 150, "bildirim 150 baytı aşamaz")
        if self.client:
            self.client.deliver(b)

    def notify_sealed(self, pt: bytes) -> None:
        """send_sealed: çerçeve 150 baytı aşarsa '+'/'=' önekli en çok 149 baytlık parçalar."""
        f = self.core.seal(pt)
        _ok(f is not None, "saat mühürleyemedi")
        if len(f) <= 150:
            self.notify(f)
            return
        for o in range(0, len(f), 149):
            k = min(149, len(f) - o)
            self.notify((b"+" if o + k < len(f) else b"=") + f[o:o + k])

    # --- gelen yazma
    def write(self, data: bytes) -> None:
        for h in self.hooks:
            data = h(data)
            if data is None:
                return
        _ok(len(data) <= P.RX_MAX, "yazma saatin RX tamponundan (200) uzun")
        b = data
        if b[:1] in (b"+", b"="):
            if len(self.msg) + len(b) - 1 > (512 if self.legacy else 533):
                self.msg.clear()
                if self.core and self.core.session():
                    self.core.drop()
                    self.notify(b"ERR Z")
                    return
                self.notify(b"ERR LONG")
                return
            self.msg += b[1:]
            if b[:1] == b"+":
                if not self.no_flow:
                    self.notify(b"OK +")
                return
            b = bytes(self.msg)
            self.msg.clear()
        else:
            self.msg.clear()
        if self.legacy:
            self.run(b, False)
            return
        if b[:1] == b"Z":
            if not self.core.session():
                self.notify(b"ERR AUTH")
                return
            pt = self.core.unseal(b)
            if pt is None:
                self.notify(b"ERR Z")
            else:
                self.run(pt, True)
            return
        if b[:2] == b"A1":
            if self.busy_next > 0:
                self.busy_next -= 1
            else:
                self.core.advance(2000)
        r = self.core.send(b)
        self._events()
        if r is None:
            self.notify(b"ERR AUTH")
        elif r:
            self.notify(r)

    def run(self, pt: bytes, sealed: bool) -> None:
        if sealed and not pt:
            return                           # şifreli boş komut yok sayılır
        self.received.append(pt)
        r = self.handle(pt)
        for line in self.plain_before_reply:
            self.notify(line)
        if sealed:
            for ev in self.sealed_before_reply:
                self.notify_sealed(ev)
            self.notify_sealed(r)
        else:
            self.notify(r)

    def handle(self, b: bytes) -> bytes:
        if b == b"S":
            return S_LINE if not self.legacy else b"S|eski"
        if b == b"B" and getattr(self, "diag", None):
            return self.diag
        if b == b"KX" and self.core:
            return b"OK KX" if T.LIB.shim_forget(self.core.session_id()) else b"ERR KX"
        if b == b"BIG":
            return b"B|" + bytes(range(48, 58)) * 30          # 302 bayt: çerçeve 323, üç parça
        if b[:1] == b"U":
            return b"OK U" if len(b) == 113 else b"ERR U"
        if b[:1] == b"J":
            return f"OK J {len(b)}".encode()
        return b"ERR ?"


class FakeClient:
    """BleakClient'ın probe.py'nin kullandığı kadarı."""

    def __init__(self, watch: FakeWatch, mtu: int = 185, disconnected_callback=None):
        self.w = watch
        self.mtu_size = mtu
        self.cb = None
        self.lost_cb = disconnected_callback
        self.writes: list[bytes] = []
        self.connected = True
        watch.connect(self)

    async def connect(self):
        pass

    def drop(self) -> None:
        """Saat (ya da sistem) bağlantıyı kesti: bleak disconnected_callback'i çağırır."""
        if self.connected:
            self.connected = False
            self.w.disconnect()
            if self.lost_cb:
                self.lost_cb(self)

    async def start_notify(self, uuid, cb):
        _ok(uuid == P.NUS_TX, "bildirim NUS TX'ten")
        self.cb = cb

    async def write_gatt_char(self, uuid, data, response=True):
        _ok(uuid == P.NUS_RX, "yazma NUS RX'e")
        if not self.connected:
            raise BleakError("Service Discovery has not been performed yet")   # bleak'in kopuk bağlantıdaki hatası
        data = bytes(data)
        self.writes.append(data)
        self.w.write(data)

    async def disconnect(self):
        if self.connected:
            self.connected = False
            self.w.disconnect()
            if self.lost_cb:
                self.lost_cb(self)

    def deliver(self, b: bytes) -> None:
        if self.cb and self.connected:
            self.cb(None, bytearray(b))

    async def __aenter__(self):
        return self

    async def __aexit__(self, *exc):
        await self.disconnect()


def wrong(code: str) -> str:
    return code[:5] + str((int(code[5]) + 1) % 10)


class Base(unittest.IsolatedAsyncioTestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.path = Path(self.tmp.name) / "alt" / "dizin" / "probe-peer.json"
        self.store = P.PeerStore(self.path)
        self.out = io.StringIO()
        self.log = Path(self.tmp.name) / "logs" / "probe.log"          # gerçek ~/Library/Logs'a yazılmaz
        fast = dict(BUSY_WAIT=0.01, P_WAIT_POLL=0.0, WINDOW_POLL=0.0, FLOW_TIMEOUT=0.2, HELLO_TIMEOUT=0.3, RELINK_PAUSE=0.0)
        self.patches = [mock.patch.object(P, k, v) for k, v in fast.items()]
        self.patches.append(mock.patch.dict(os.environ, {P.LOG_ENV: str(self.log)}))
        for p in self.patches:
            p.start()

    def tearDown(self):
        for p in self.patches:
            p.stop()
        self.tmp.cleanup()

    def pre_pair(self, fw: FakeWatch) -> tuple[bytes, bytes, bytes]:
        """Saatte ve kayıtta eşleşme (motor doğrudan, 4.1 yardımcısı)."""
        wid, pid, k = T.pair(fw.core)
        self.store.put(wid, pid, k)
        return wid, pid, k

    async def connect(self, fw: FakeWatch, cmd: str = "status", mtu: int = 185, ask=None, allow_open=False):
        c = FakeClient(fw, mtu)
        w = P.Watch(c, self.store, ask=ask, allow_open=allow_open)
        c.lost_cb = w.on_disconnect                       # main_async'teki disconnected_callback gibi
        await w.start()
        with contextlib.redirect_stdout(self.out):
            await w.begin(cmd)
        return c, w


class Pairing(Base):
    async def test_pair_ok(self):
        """1. Doğru kod → kayıt yazılır (0600, wid/id/k); P WAIT beklenir; ardından oturumda S; çıktıda k ve kod yok."""
        fw = FakeWatch()
        prompts, codes = [], []

        def ask(prompt):
            prompts.append(prompt)
            codes.append(fw.core.code())
            return codes[-1] + "\n"

        p3 = []

        def press_a_late(d):                      # ilk P3'te A'ya basılmamış (ERR P WAIT), ikinci P3'ten önce basılır
            if d[:2] == b"P3":
                p3.append(d)
                if len(p3) == 2:
                    fw.core.advance(1000)
                    _ok(fw.core.confirm() == 1, "A kabul edilmedi")
            return d

        fw.hooks.append(press_a_late)
        fw.core.open_window()
        c, w = await self.connect(fw, "pair", ask=ask)
        err = io.StringIO()
        with contextlib.redirect_stdout(self.out), contextlib.redirect_stderr(err):
            await P.pair(w)
        out = self.out.getvalue() + err.getvalue()
        self.assertEqual(prompts, ["Saatteki 6 haneli kodu yaz: "])
        self.assertEqual(len(p3), 2)
        self.assertEqual(fw.events, [T.PE_PAIRED])
        st = os.stat(self.path)
        self.assertEqual(stat.S_IMODE(st.st_mode), 0o600)
        data = json.loads(self.path.read_text())
        self.assertEqual(list(data), [T.WID.hex()])
        pid, k = bytes.fromhex(data[T.WID.hex()]["id"]), bytes.fromhex(data[T.WID.hex()]["k"])
        self.assertEqual(fw.core.peer_key(pid), k)
        self.assertNotIn(k.hex(), out)
        self.assertNotIn(codes[0], out)
        self.assertIn("Doğru. Şimdi saatte A'ya bas.", out)
        self.assertIn("Eşleşti", out)
        self.assertIn(S_LINE.decode(), out)       # eşleşmenin kanıtı: şifreli oturumda S
        self.assertTrue(w.sess.verified)
        self.assertNotIn(b"S", c.writes)           # S şifresiz gitmedi
        self.assertEqual([f for f in os.listdir(self.path.parent) if f.endswith(".tmp")], [])

    async def test_wrong_code(self):
        """2. Yanlış kod → P3 gönderilmez, kayıt yazılmaz (var olan değişmez), bağlantı kesilir, saatte deneme biter."""
        fw = FakeWatch()
        other = bytes.fromhex("1122334455667788")
        self.store.put(other, bytes(8), bytes(32))
        self.store.put(T.WID, b"\x01" * 8, b"\x02" * 32)       # aynı wid için eski kayıt: yerinde kalmalı
        before = self.path.read_bytes()
        fw.core.open_window()
        c, w = await self.connect(fw, "pair", ask=lambda _p: wrong(fw.core.code()))
        with contextlib.redirect_stdout(self.out), self.assertRaises(P.ProbeError) as cm:
            await P.pair(w)
        self.assertIn("Kod tutmadı, deneme bitti. Yeniden denemek için saatte L'ye uzun bas", str(cm.exception))
        self.assertFalse(any(x[:2] == b"P3" for x in c.writes))
        self.assertFalse(c.connected)
        self.assertEqual(fw.events, [T.PE_FAILED])
        self.assertEqual(self.path.read_bytes(), before)

    async def test_store_checked_before_p1(self):
        """Kayıt dosyası bozuksa ya da dizine yazılamıyorsa P1 gönderilmeden anlaşılır hata."""
        fw = FakeWatch()
        fw.core.open_window()
        self.path.parent.mkdir(parents=True)
        self.path.write_text("{bozuk")
        c, w = await self.connect(fw, "pair", ask=lambda _p: fw.core.code())
        with self.assertRaises(P.ProbeError) as cm:
            await P.pair(w)
        self.assertIn("bozuk", str(cm.exception))
        self.assertFalse(any(x[:2] == b"P1" for x in c.writes))
        self.path.unlink()
        os.chmod(self.path.parent, 0o500)
        try:
            c, w = await self.connect(fw, "pair", ask=lambda _p: fw.core.code())
            with self.assertRaises(P.ProbeError) as cm:
                await P.pair(w)
        finally:
            os.chmod(self.path.parent, 0o700)
        self.assertIn("yazılamıyor", str(cm.exception))
        self.assertFalse(any(x[:2] == b"P1" for x in c.writes))
        self.assertEqual(fw.events, [])

    async def test_window_poll(self):
        """Pencere kapalı: talimat yazılır, H yoklanır; açılınca eşleşme sürer."""
        fw = FakeWatch()
        hs = []

        def open_on_third_h(d):
            if d == b"H":
                hs.append(d)
                if len(hs) == 3:
                    fw.core.open_window()
            return d

        def press_a(d):
            if d[:2] == b"P3" and fw.core.code():
                fw.core.advance(1000)
                fw.core.confirm()
            return d

        fw.hooks += [open_on_third_h, press_a]
        c, w = await self.connect(fw, "pair", ask=lambda _p: fw.core.code())
        with contextlib.redirect_stdout(self.out):
            await P.pair(w)
        self.assertIn("Saatte 00 yüzünde L'ye uzun bas (ekranda bL OPEn)", self.out.getvalue())
        self.assertEqual(len(hs), 3)
        self.assertIsNotNone(self.store.get(T.WID))

    async def test_window_timeout(self):
        fw = FakeWatch()
        c, w = await self.connect(fw, "pair", ask=lambda _p: "")
        with mock.patch.object(P, "WINDOW_MAX", 0.05), mock.patch.object(P, "WINDOW_POLL", 0.01), \
                contextlib.redirect_stdout(self.out), self.assertRaises(P.ProbeError) as cm:
            await P.pair(w)
        self.assertIn("120 sn", str(cm.exception))
        self.assertFalse(self.path.exists())

    async def test_a_never_pressed(self):
        """P WAIT 60 sn (testte kısaltılmış) sürerse deneme biter, kayıt yazılmaz."""
        fw = FakeWatch()
        fw.core.open_window()
        c, w = await self.connect(fw, "pair", ask=lambda _p: fw.core.code())
        with mock.patch.object(P, "P_WAIT_MAX", 0.05), mock.patch.object(P, "P_WAIT_POLL", 0.01), \
                contextlib.redirect_stdout(self.out), self.assertRaises(P.ProbeError) as cm:
            await P.pair(w)
        self.assertIn("A'ya basılmadı", str(cm.exception))
        self.assertGreater(sum(x[:2] == b"P3" for x in c.writes), 1)
        self.assertFalse(c.connected)
        self.assertFalse(self.path.exists())


class SessionPath(Base):
    async def test_session_commands(self):
        """3. S şifreli gider, cevap açılır; 150 baytı aşan cevap parçalı gelir ve birleşir; 300+ baytlık komut çerçeve
        düzeyinde bölünür ve her ara parçadan sonra "OK +" beklenir."""
        fw = FakeWatch()
        self.pre_pair(fw)
        c, w = await self.connect(fw, mtu=100)     # parça 97 bayt
        self.assertIsNotNone(w.sess)
        self.assertFalse(w.sess.verified)          # A2|OK yalnız ipucu
        self.assertEqual(await w.cmd(b"S"), S_LINE.decode())
        self.assertTrue(w.sess.verified)
        self.assertEqual(fw.received, [b"S"])
        self.assertNotIn(b"S", c.writes)
        big = await w.cmd(b"BIG")
        self.assertEqual(len(big), 302)
        n0 = len(c.writes)
        r = await w.cmd(b"J" + bytes(range(256)) + bytes(50))
        self.assertEqual(r, "OK J 307")
        self.assertEqual(fw.received[-1], b"J" + bytes(range(256)) + bytes(50))
        sent = c.writes[n0:]
        self.assertEqual([x[:1] for x in sent], [b"+", b"+", b"+", b"="])      # 328 baytlık çerçeve, 96'şar
        self.assertTrue(all(len(x) <= 97 for x in sent))
        self.assertEqual(sum(len(x) - 1 for x in sent), 307 + 21)

    async def test_big_mtu_capped(self):
        """MTU 517 olsa da tek yazma saatin RX tamponunu (200) aşmaz."""
        fw = FakeWatch()
        self.pre_pair(fw)
        c, w = await self.connect(fw, mtu=517)
        n0 = len(c.writes)
        self.assertEqual(await w.cmd(b"J" + bytes(300)), "OK J 301")
        self.assertEqual([len(x) for x in c.writes[n0:]], [200, 124])         # 322 baytlık çerçeve: 199 + 123

    async def test_waits_for_flow(self):
        """"OK +" gelmezse sonraki parça gönderilmez, anlaşılır hata."""
        fw = FakeWatch()
        self.pre_pair(fw)
        c, w = await self.connect(fw, mtu=100)
        fw.no_flow = True
        n0 = len(c.writes)
        with self.assertRaises(P.ProbeError) as cm:
            await w.cmd(b"J" + bytes(300))
        self.assertIn("OK +", str(cm.exception))
        self.assertEqual([x[:1] for x in c.writes[n0:]], [b"+"])

    async def test_long_cmd_sealed_whole(self):
        """'U' + 112 baytlık bilet oturumda tek düz metin olarak mühürlenir; uygulama düzeyinde 18 baytlık parça yok."""
        fw = FakeWatch()
        self.pre_pair(fw)
        c, w = await self.connect(fw)
        n0 = len(c.writes)
        ticket = secrets.token_bytes(112)
        self.assertEqual(await P.send_ticket(w, ticket), "OK U")
        self.assertEqual(fw.received[-1], b"U" + ticket)
        self.assertEqual(len(c.writes) - n0, 1)
        self.assertEqual(c.writes[-1][:1], b"Z")

    async def test_pending_frame_opened_first(self):
        """4. Kuyrukta istenmemiş şifreli çerçeveler (biri parçalı) varken yeni komut: önce açılırlar, cevap kabul edilir."""
        fw = FakeWatch()
        self.pre_pair(fw)
        c, w = await self.connect(fw)
        self.assertEqual(await w.cmd(b"S"), S_LINE.decode())
        fw.notify_sealed(b"!E|olay")
        fw.notify_sealed(b"!E|" + b"u" * 200)
        self.assertEqual(w.q.qsize(), 2)
        self.assertEqual(await w.cmd(b"S"), S_LINE.decode())
        self.assertEqual(w.sess._cin, 4)

    async def test_events_skipped(self):
        """Oturumda cevaptan önce gelen şifreli '!' olayları (açıldıktan sonra) ve geç 'H|…' cevap sayılmaz."""
        fw = FakeWatch()
        self.pre_pair(fw)
        c, w = await self.connect(fw)
        fw.sealed_before_reply = [b"!E|olay", b"!M|" + b"m" * 200]
        fw.plain_before_reply = [b"H|1|0.2.0-test|0123456789abcdef|0|1"]
        self.assertEqual(await w.cmd(b"S"), S_LINE.decode())
        self.assertEqual(w.sess._cin, 3)

    async def test_hello_retry(self):
        """İlk 'H' cevapsız, ikincisine 'H|1|…' → oturum yolu."""
        fw = FakeWatch()
        self.pre_pair(fw)
        hs = []

        def swallow_first_h(d):
            if d == b"H":
                hs.append(d)
                if len(hs) == 1:
                    return None
            return d

        fw.hooks.append(swallow_first_h)
        c, w = await self.connect(fw)
        self.assertEqual(len(hs), 2)
        self.assertIsNotNone(w.sess)
        self.assertEqual(await w.cmd(b"S"), S_LINE.decode())

    async def test_unknown(self):
        """5. ERR A UNKNOWN → anlaşılır çıkış; kayıt dosyası değişmez."""
        fw = FakeWatch()
        self.store.put(T.WID, secrets.token_bytes(8), secrets.token_bytes(32))
        before, st = self.path.read_bytes(), os.stat(self.path)
        with self.assertRaises(P.ProbeError) as cm:
            await self.connect(fw)
        self.assertEqual(str(cm.exception), "Saat bu bilgisayarı tanımıyor: probe.py pair")
        self.assertEqual(self.path.read_bytes(), before)
        self.assertEqual(os.stat(self.path).st_mtime_ns, st.st_mtime_ns)

    async def test_no_record(self):
        fw = FakeWatch()
        with self.assertRaises(P.ProbeError) as cm:
            await self.connect(fw)
        self.assertEqual(str(cm.exception), "Bu saat için kayıt yok: önce probe.py pair")
        self.assertFalse(self.path.exists())

    async def test_busy(self):
        """6. ERR A BUSY → bekleyip yeni NA2/ea ile yeniden dener; 3 denemede de meşgulse anlaşılır çıkış."""
        fw = FakeWatch()
        self.pre_pair(fw)
        await self.connect(fw)                      # son A1 şimdi
        fw.busy_next = 1
        c, w = await self.connect(fw)
        a1 = [x for x in c.writes if x[:2] == b"A1"]
        self.assertEqual(len(a1), 2)
        self.assertNotEqual(a1[0], a1[1])
        self.assertEqual(await w.cmd(b"S"), S_LINE.decode())
        fw.busy_next = 3
        with self.assertRaises(P.ProbeError) as cm:
            await self.connect(fw)
        self.assertIn("ERR A BUSY", str(cm.exception))
        self.assertIsNotNone(self.store.get(T.WID))

    async def test_plain_lines_and_errz(self):
        """8. Oturumda şifresiz satırlar (sahte S|…, OK +) yok sayılır; ERR Z anlaşılır çıkış verir."""
        fw = FakeWatch()
        self.pre_pair(fw)
        c, w = await self.connect(fw)
        fw.notify(b"S|sahte")
        fw.notify(b"OK +")
        fw.plain_before_reply = [b"S|sahte", b"ERR AUTH"]
        self.assertEqual(await w.cmd(b"S"), S_LINE.decode())
        fw.plain_before_reply = []

        def corrupt(d):
            return d[:-1] + bytes([d[-1] ^ 1]) if d[:1] == b"Z" else d

        fw.hooks.append(corrupt)
        with self.assertRaises(P.ProbeError) as cm:
            await w.cmd(b"S")
        self.assertIn("ERR Z", str(cm.exception))
        self.assertIn("yeniden bağlan", str(cm.exception))
        self.assertEqual(fw.core.session(), 0)
        with self.assertRaises(P.ProbeError):
            await w.cmd(b"S")
        self.assertIsNotNone(self.store.get(T.WID))   # şifresiz cevap kaydı değiştirmez

    async def test_overflow(self):
        """Saatten gelen parça dizisi 533 baytı aşarsa atılır ve oturum kapanır."""
        fw = FakeWatch()
        self.pre_pair(fw)
        c, w = await self.connect(fw)
        for _ in range(4):
            fw.notify(b"+" + bytes(140))
        with self.assertRaises(P.ProbeError) as cm:
            await w.cmd(b"S")
        self.assertIn("533", str(cm.exception))
        self.assertEqual(w.sess.state, "closed")

    async def test_bad_frame_from_watch(self):
        fw = FakeWatch()
        self.pre_pair(fw)
        c, w = await self.connect(fw)
        fw.notify(b"Z" + bytes(30))
        with self.assertRaises(P.ProbeError) as cm:
            await w.cmd(b"S")
        self.assertIn("doğrulanamadı", str(cm.exception))

    async def test_forget(self):
        """9. forget: OK KX → yerel kayıt silinir, saatte de silinmiş."""
        fw = FakeWatch()
        other = bytes.fromhex("1122334455667788")
        self.store.put(other, bytes(8), bytes(32))
        wid, pid, k = self.pre_pair(fw)
        c, w = await self.connect(fw, "forget")
        with contextlib.redirect_stdout(self.out):
            await P.forget(w, local=False)
        self.assertIsNone(self.store.get(T.WID))
        self.assertIsNotNone(self.store.get(other))
        self.assertIsNone(fw.core.peer_key(pid))
        self.assertEqual(stat.S_IMODE(os.stat(self.path).st_mode), 0o600)

    async def test_forget_err_kx(self):
        """ERR KX: yerel kayıt silinmez; yalnız --local ile silinir."""
        fw = FakeWatch()
        self.pre_pair(fw)
        orig = fw.handle
        fw.handle = lambda b: b"ERR KX" if b == b"KX" else orig(b)
        c, w = await self.connect(fw, "forget")
        with contextlib.redirect_stdout(self.out), self.assertRaises(P.ProbeError) as cm:
            await P.forget(w, local=False)
        self.assertIn("forget --local", str(cm.exception))
        self.assertNotIn("ERR KX", str(cm.exception))             # açılmış cevap ileti/günlüğe girmez, yalnız ekrana
        self.assertIn("Saatin cevabı: ERR KX", self.out.getvalue())
        self.assertIsNotNone(self.store.get(T.WID))
        with contextlib.redirect_stdout(self.out):
            await P.forget(w, local=True)
        self.assertIsNone(self.store.get(T.WID))


class Legacy(Base):
    async def test_legacy(self):
        """7. H → ERR ? → oturumsuz, komut şifresiz gider; uzun komut bugünkü gibi 18 baytlık parçalarla."""
        fw = FakeWatch(legacy=True)
        c, w = await self.connect(fw)
        self.assertIsNone(w.sess)
        self.assertIn("eski açık yol", self.out.getvalue())
        self.assertEqual(await w.cmd(b"S"), "S|eski")
        self.assertEqual(c.writes, [b"H", b"S"])
        ticket = bytes(112)
        self.assertEqual(await P.send_ticket(w, ticket), "OK U")
        pieces = c.writes[2:]
        self.assertEqual(len(pieces), 7)
        self.assertTrue(all(len(x) == 19 for x in pieces[:-1]) and pieces[0][:2] == b"+U" and pieces[-1][:1] == b"=")
        self.assertFalse(self.path.exists())

    async def test_downgrade_guard(self):
        """Kayıt varken 'ERR ?' ya da cevapsız 'H' → --open olmadan çıkış (komut gönderilmez); --open ile eski yol."""
        self.store.put(bytes.fromhex("1122334455667788"), bytes(8), bytes(32))
        fw = FakeWatch(legacy=True)
        with self.assertRaises(P.ProbeError) as cm:
            await self.connect(fw)
        self.assertEqual(str(cm.exception), P.OPEN_REFUSED)
        self.assertEqual(fw.client.writes, [b"H"])
        fw2 = FakeWatch(legacy=True)
        fw2.hooks.append(lambda d: None if d == b"H" else d)
        with self.assertRaises(P.ProbeError) as cm:
            await self.connect(fw2)
        self.assertEqual(str(cm.exception), P.OPEN_REFUSED)
        self.assertEqual(fw2.client.writes, [b"H", b"H"])
        c, w = await self.connect(FakeWatch(legacy=True), allow_open=True)
        self.assertIsNone(w.sess)
        self.assertEqual(await w.cmd(b"S"), "S|eski")
        self.path.write_text("{}\n")                         # boş kayıt dosyası: kendiliğinden eski yol
        c, w = await self.connect(FakeWatch(legacy=True))
        self.assertEqual(await w.cmd(b"S"), "S|eski")
        self.path.write_text("")                              # 0 baytlık dosya da boş sayılır
        c, w = await self.connect(FakeWatch(legacy=True))
        self.assertEqual(await w.cmd(b"S"), "S|eski")

    async def test_legacy_events_and_late_hello(self):
        """Eski yolda '!' olay satırı ve geç gelen 'H|1|…' bir komutun cevabı sayılmaz."""
        fw = FakeWatch(legacy=True)
        c, w = await self.connect(fw)
        fw.plain_before_reply = [b"!E|olay", b"H|1|0.2.0-test|0123456789abcdef|0|0"]
        self.assertEqual(await w.cmd(b"S"), "S|eski")

    async def test_legacy_silent_hello(self):
        """H'ye hiç cevap gelmezse de eski yol (eski yapılar)."""
        fw = FakeWatch(legacy=True)
        fw.hooks.append(lambda d: None if d == b"H" else d)
        c, w = await self.connect(fw)
        self.assertIsNone(w.sess)
        self.assertIn("cevap yok", self.out.getvalue())
        self.assertEqual(c.writes, [b"H", b"H"])                # bir kez yeniden
        self.assertEqual(await w.cmd(b"S"), "S|eski")

    async def test_unknown_protocol_refused(self):
        """'H|2|…' (bilinmeyen sürüm): şifresiz komut gönderilmez."""
        fw = FakeWatch(legacy=True)
        fw.handle = lambda b: b"H|2|x|0123456789abcdef|0|0" if b == b"H" else b"S|eski"
        c = FakeClient(fw)
        w = P.Watch(c, self.store)
        await w.start()
        with self.assertRaises(P.ProbeError):
            await w.begin("status")
        self.assertEqual(c.writes, [b"H"])


class Main(Base):
    """main_async uçtan uca (tarama ve BleakClient sahte)."""

    async def run_main(self, fw: FakeWatch, argv: list[str], find=None):
        clients = []

        def client(_dev, timeout=20, disconnected_callback=None):
            clients.append(FakeClient(fw, disconnected_callback=disconnected_callback))
            return clients[-1]

        async def found(*_a, **_k):
            return "saat"

        with mock.patch.object(P, "BleakClient", client), mock.patch.object(P.BleakScanner, "find_device_by_filter", find or found), \
                contextlib.redirect_stdout(self.out):
            await P.main_async(P.build_parser().parse_args(["--peers", str(self.path), *argv]))
        return clients

    async def test_status(self):
        fw = FakeWatch()
        self.pre_pair(fw)
        clients = await self.run_main(fw, ["status"])
        self.assertIn(S_LINE.decode(), self.out.getvalue())
        self.assertEqual(clients[0].writes[0], b"H")
        self.assertTrue(all(x[:1] == b"Z" for x in clients[0].writes[3:]))

    async def test_pair_main(self):
        fw = FakeWatch()
        fw.core.open_window()

        def press_a(d):
            if d[:2] == b"P3":
                fw.core.advance(1000)
                fw.core.confirm()
            return d

        fw.hooks.append(press_a)
        with mock.patch.object(P, "ASK", lambda _p: fw.core.code()):
            await self.run_main(fw, ["pair"])
        self.assertIn("Eşleşti", self.out.getvalue())
        self.assertIsNotNone(self.store.get(T.WID))

    async def run_update(self, fw: FakeWatch, argv_extra=()):
        import ollee_ota
        import sign
        image = Path(self.tmp.name) / "core.bin"
        image.write_bytes(b"\x00" * 64)
        Path(str(image) + ".ticket").write_bytes(secrets.token_bytes(112))
        boot = mock.AsyncMock(return_value=mock.Mock(address="BOOT"))
        up = mock.AsyncMock()
        with mock.patch.object(ollee_ota, "check_image", lambda _d: []), mock.patch.object(ollee_ota, "find_bootloader", boot), \
                mock.patch.object(ollee_ota, "upload", up), mock.patch.object(sign, "check_ticket", lambda *_a: []), \
                mock.patch.object(sign, "public_from_header", lambda: b""), mock.patch.object(P, "BOOT_WAIT", 0.0), \
                mock.patch.object(P, "TICKET_TIMEOUT", 0.2):
            try:
                await self.run_main(fw, [*argv_extra, "update", str(image)])
            except SystemExit as e:
                return boot, up, e
        return boot, up, None

    async def test_update_legacy(self):
        """Eski yolda (sahte dev15) update: OK U → bootloader aranır; son parçanın cevabı kaybolur → yine aranır;
        ERR U SIG → çıkış, bootloader aranmaz."""
        boot, up, ex = await self.run_update(FakeWatch(legacy=True))
        self.assertIsNone(ex)
        boot.assert_awaited_once()
        up.assert_awaited_once()
        self.assertIn("Bootloader bulundu: BOOT", self.out.getvalue())

        fw = FakeWatch(legacy=True)
        fw.hooks.append(lambda d: None if d[:1] == b"=" else d)        # son parça gider, cevap gelmez
        boot, up, ex = await self.run_update(fw)
        self.assertIsNone(ex)
        boot.assert_awaited_once()
        self.assertIn("Bilete cevap gelmedi", self.out.getvalue())

        fw = FakeWatch(legacy=True)
        orig = fw.handle
        fw.handle = lambda b: b"ERR U SIG" if b[:1] == b"U" else orig(b)
        boot, up, ex = await self.run_update(fw)
        self.assertIsNotNone(ex)
        self.assertIn("kabul etmedi", str(ex.code))
        boot.assert_not_awaited()
        up.assert_not_awaited()

    async def test_open_flag_main(self):
        self.store.put(bytes.fromhex("1122334455667788"), bytes(8), bytes(32))
        with self.assertRaises(P.ProbeError):
            await self.run_main(FakeWatch(legacy=True), ["status"])
        await self.run_main(FakeWatch(legacy=True), ["--open", "status"])
        self.assertIn("S|eski", self.out.getvalue())

    async def test_forget_local(self):
        """Saat tanımıyor (ERR A UNKNOWN): forget kaydı silmez; forget --local siler."""
        fw = FakeWatch()
        self.store.put(T.WID, secrets.token_bytes(8), secrets.token_bytes(32))
        with self.assertRaises(P.ProbeError):
            await self.run_main(fw, ["forget"])
        self.assertIsNotNone(self.store.get(T.WID))
        await self.run_main(fw, ["forget", "--local"])
        self.assertIsNone(self.store.get(T.WID))
        self.assertIn("tanımıyor", self.out.getvalue())

    async def test_forget_local_offline(self):
        self.store.put(T.WID, bytes(8), bytes(32))
        with contextlib.redirect_stdout(self.out):
            await P.main_async(P.build_parser().parse_args(["--peers", str(self.path), "forget", "--local", "--wid", T.WID.hex()]))
        self.assertIsNone(self.store.get(T.WID))

    async def test_env_path(self):
        alt = Path(self.tmp.name) / "env.json"
        with mock.patch.dict(os.environ, {P.PEER_ENV: str(alt)}):
            self.assertEqual(P.PeerStore().path, alt)
        self.assertEqual(P.PeerStore(self.path).path, self.path)


class Dev17(Main):
    """dev17: pencere beklenirken kopunca yeniden bağlanma, anlaşılır kopma iletileri, bağlantı günlüğü, 'B' tanısı."""

    def press_a(self, fw):
        def h(d):
            if d[:2] == b"P3" and fw.core.code():
                fw.core.advance(1000)
                fw.core.confirm()
            return d
        return h

    def cut_after_h(self, fw, cuts: int, open_at: int, log: list):
        """Saatin oturumsuz kesmesi (90 sn / pencere 20 sn): ilk `cuts` bağlantı ikinci 'H'de (yoklamada) kesilir;
        toplam `open_at`. 'H'de pencere açılır. log: yazmaların sırası."""
        state = dict(h=0, conn_h=0, cuts=0)

        def h(d):
            log.append(d)
            if d == b"H":
                state["h"] += 1
                state["conn_h"] += 1
                if state["h"] == open_at:
                    fw.core.open_window()
                if state["cuts"] < cuts and state["conn_h"] == 2:
                    state["cuts"] += 1
                    state["conn_h"] = 0
                    fw.client.drop()
                    return None                       # yazma saate ulaşmadı, cevap yok
            return d
        return h

    def logtext(self) -> str:
        return self.log.read_text(encoding="utf-8") if self.log.exists() else ""

    async def test_pair_relinks_while_waiting(self):
        """Pencere beklenirken saat iki kez keser: sessizce yeniden bağlanılır, pencere açılınca hemen P1, eşleşme biter."""
        fw = FakeWatch()
        writes = []
        fw.hooks += [self.cut_after_h(fw, 2, 6, writes), self.press_a(fw)]
        err = io.StringIO()
        with mock.patch.object(P, "ASK", lambda _p: fw.core.code()), contextlib.redirect_stderr(err):
            clients = await self.run_main(fw, ["pair"])
        out = self.out.getvalue() + err.getvalue()
        self.assertEqual(len(clients), 3)                                  # ilk bağlantı + iki yeniden bağlanma
        self.assertIn("Eşleşti", out)
        self.assertNotIn("Traceback", out)
        self.assertNotIn("Service Discovery", out)
        self.assertIsNotNone(self.store.get(T.WID))
        i = max(k for k, d in enumerate(writes) if d == b"H")             # pencereyi açık gösteren son 'H'
        self.assertEqual(writes[i + 1][:2], b"P1")                         # arada bekleme ya da başka yazma yok
        log = self.logtext()
        for want in ("bağlantı koptu", "yeniden bağlanılıyor", "pencere 1", "eşleşti", "oturum kuruldu", "bağlantı kapatıldı (araç)"):
            self.assertIn(want, log)

    async def test_pair_relink_gives_up_at_window_max(self):
        fw = FakeWatch()
        fw.hooks.append(self.cut_after_h(fw, 1, 99, []))
        calls = []

        async def find(*_a, **_k):                    # ilk tarama bulur, yeniden taramalar bulamaz
            calls.append(1)
            return "saat" if len(calls) == 1 else None

        with mock.patch.object(P, "WINDOW_MAX", 0.3), self.assertRaises(P.ProbeError) as cm:
            await self.run_main(fw, ["pair"], find=find)
        self.assertIn("120 sn", str(cm.exception))
        self.assertGreater(len(calls), 1)
        self.assertIn("yeniden tarama: bulunamadı", self.logtext())

    async def test_relink_bounded_by_window_max(self):
        """Yeniden bağlanmanın tarama ve bağlanma süreleri pencere beklemesinin kalanını aşmaz (inceleme Küçük-4)."""
        fw = FakeWatch()
        fw.hooks.append(self.cut_after_h(fw, 99, 999, []))
        scans, conns = [], []

        async def find(*_a, timeout=None, **_k):
            scans.append(timeout)
            if len(scans) == 1:
                return "saat"
            await asyncio.sleep(timeout)                  # bulunamadı: tarama süresi kadar sürer
            return None

        loop = asyncio.get_running_loop()
        t0 = loop.time()
        with mock.patch.object(P, "WINDOW_MAX", 0.4), self.assertRaises(P.ProbeError):
            await self.run_main(fw, ["pair"], find=find)
        self.assertLess(loop.time() - t0, 0.4 + 0.5)       # ilk tarama/bağlanma ve H dahil küçük pay
        self.assertTrue(all(t <= 0.4 for t in scans[1:]), scans)
        self.assertGreater(len(scans), 1)

    async def test_pair_relink_other_watch(self):
        """Yeniden bağlanınca başka bir saat (başka wid) cevap verirse durulur."""
        fw = FakeWatch()
        n = []

        def other_after_cut(d):
            if d == b"H":
                n.append(1)
                if len(n) == 2:
                    fw.client.drop()
                    return None
                if len(n) >= 3:
                    fw.notify(b"H|1|0.2.0-dev17|1122334455667788|1|0")
                    return None
            return d

        fw.hooks.append(other_after_cut)
        with self.assertRaises(P.ProbeError) as cm:
            await self.run_main(fw, ["pair"])
        self.assertIn("başka bir saat", str(cm.exception))
        self.assertIsNone(self.store.get(T.WID))

    async def test_lost_while_typing(self):
        """Kod yazılırken bağlantı koparsa: anlaşılır ileti, P3 gönderilmez, izleme yok."""
        fw = FakeWatch()
        fw.core.open_window()
        c, w = await self.connect(fw, "pair", ask=lambda _p: (fw.client.drop(), fw.core.code() if fw.core else "")[1])
        with contextlib.redirect_stdout(self.out), self.assertRaises(P.ProbeError) as cm:
            await P.pair(w)
        self.assertIn("bağlantı koptu", str(cm.exception))
        self.assertIn("L'ye uzun bas", str(cm.exception))
        self.assertFalse(any(x[:2] == b"P3" for x in c.writes))
        self.assertEqual(fw.events, [T.PE_FAILED])                          # saat kopmada denemeyi bitirdi

    async def test_lost_at_p3(self):
        fw = FakeWatch()
        fw.core.open_window()

        def drop_on_p3(d):
            if d[:2] == b"P3":
                fw.client.drop()
                return None
            return d

        fw.hooks.append(drop_on_p3)
        c, w = await self.connect(fw, "pair", ask=lambda _p: fw.core.code())
        with contextlib.redirect_stdout(self.out), self.assertRaises(P.ProbeError) as cm:
            await P.pair(w)
        self.assertIn("bağlantı koptu", str(cm.exception))
        self.assertIsNone(self.store.get(T.WID))

    async def test_lost_during_command(self):
        """Oturumda komut beklerken kopma: LinkError (ProbeError), BleakError izlemesi değil; sonraki yazma da anlaşılır."""
        fw = FakeWatch()
        self.pre_pair(fw)
        c, w = await self.connect(fw)
        fw.hooks.append(lambda d: (fw.client.drop(), None)[1])
        with self.assertRaises(P.LinkError) as cm:
            await w.cmd(b"S")
        self.assertIn("koptu", str(cm.exception))
        with self.assertRaises(P.LinkError):
            await w.cmd(b"S")

    def test_bleak_error_message(self):
        """main(): yakalanmamış BleakError anlaşılır iletiyle çıkar."""
        async def boom(_a):
            raise BleakError("Service Discovery has not been performed yet")
        with mock.patch.object(P, "main_async", boom), self.assertRaises(SystemExit) as cm:
            P.main(["status"])
        self.assertIn("Bluetooth hatası", str(cm.exception.code))
        self.assertIn(str(self.log), str(cm.exception.code))
        self.assertIn("Bluetooth hatası", self.logtext())

    async def test_connect_failure_message(self):
        async def find(*_a, **_k):
            return "saat"

        class Refuse(FakeClient):
            async def connect(self):
                raise asyncio.TimeoutError()

        fw = FakeWatch()
        with mock.patch.object(P, "BleakClient", lambda d, timeout=20, disconnected_callback=None: Refuse(fw)), \
                mock.patch.object(P.BleakScanner, "find_device_by_filter", find), contextlib.redirect_stdout(self.out), \
                self.assertRaises(P.LinkError) as cm:
            await P.main_async(P.build_parser().parse_args(["--peers", str(self.path), "status"]))
        self.assertIn("bağlanılamadı", str(cm.exception))
        self.assertIn("bağlanılamadı", self.logtext())

    async def test_log_has_no_secrets(self):
        """Eşleşme + oturum + komut: günlükte kod, k, oturum anahtarları, NA/NW, P/A cevapları ve çerçeve yok."""
        fw = FakeWatch()
        fw.core.open_window()
        fw.hooks.append(self.press_a(fw))
        codes, frames = [], []
        def ask(_p):
            codes.append(fw.core.code())
            return codes[-1]
        orig_notify = fw.notify
        def spy(b):
            frames.append(bytes(b))
            orig_notify(b)
        fw.notify = spy
        with mock.patch.object(P, "ASK", ask):
            clients = await self.run_main(fw, ["pair"])
        log = self.logtext()
        self.assertTrue(log)
        data = json.loads(self.path.read_text())[T.WID.hex()]
        for secret in (codes[0], data["k"], data["id"]):
            self.assertNotIn(secret, log)
        for x in clients[0].writes + frames:                               # P1..P3, A1, A2 ve şifreli çerçeveler
            if x[:1] in (b"P", b"A", b"Z") and len(x) > 4:
                self.assertNotIn(x[2:].hex(), log)
                self.assertNotIn(x.decode("ascii", "replace")[3:], log)
        self.assertIn(f"wid {T.WID.hex()}", log)                           # wid açık bilgidir
        mode = stat.S_IMODE(os.stat(self.log).st_mode)
        self.assertEqual(mode, 0o600)                                      # yalnız kullanıcı (inceleme Küçük-5)

    def test_log_rotation_and_failure(self):
        lg = P.ConnLog(self.log)
        self.log.parent.mkdir(parents=True)
        self.log.write_text("x" * (P.LOG_MAX + 1))
        lg("yeni satır")
        old = self.log.with_name("probe.log.1")
        self.assertTrue(old.exists() and old.stat().st_size == P.LOG_MAX + 1)
        self.assertLess(self.log.stat().st_size, 200)
        self.assertIn("yeni satır", self.log.read_text(encoding="utf-8"))
        self.log.write_text("y" * (P.LOG_MAX + 1))
        lg("üçüncü")                                                       # yalnız bir eski tutulur
        self.assertTrue(old.read_text().startswith("y"))
        self.assertFalse(self.log.with_name("probe.log.2").exists())
        os.chmod(self.log, 0o644); lg("izin")                              # eski geniş izinli dosya daraltılır
        self.assertEqual(stat.S_IMODE(os.stat(self.log).st_mode), 0o600)
        bad = P.ConnLog(Path(self.tmp.name) / "dosya" / "probe.log")
        (Path(self.tmp.name) / "dosya").write_text("dizin değil")
        bad("yazılamaz ama araç bozulmaz")                                 # hata yutulur
        with mock.patch.dict(os.environ, {P.LOG_ENV: ""}):
            self.assertIsNone(P.ConnLog().path())
            P.ConnLog()("kapalı")

    def test_default_log_path(self):
        with mock.patch.object(P.sys, "platform", "darwin"):
            self.assertEqual(P.default_log_path(), Path.home() / "Library" / "Logs" / "ble91" / "probe.log")
        with mock.patch.object(P.sys, "platform", "linux"), mock.patch.dict(os.environ, {"XDG_CACHE_HOME": "/tmp/xc"}):
            self.assertEqual(P.default_log_path(), Path("/tmp/xc/ble91/probe.log"))
        self.assertNotIn(".config", str(P.default_log_path()))

    def test_decode_link(self):
        lines = P.decode_link("B|1|16|2|3|5|1|0C|00|1|7|2|0|1|4")
        text = "\n".join(lines)
        self.assertIn("Kesilen yabancı bağlantı (kaçmış bağlanma olayı ya da ikinci merkez): 4", text)
        self.assertNotIn("yabancı", "\n".join(P.decode_link("B|1|16|2|3|5|1|0C|00|1|7|2|0|1")))
        self.assertIn("0x16 (saat kesti", text)
        self.assertIn("kopma olayı kaçmıştı", P.decode_link("B|1|02|0|0|0|0|00|00|2|0|0|0|0|0")[0])
        self.assertIn("açılıştan beri 3; sonuncusu: pencere açıkken 20 sn kuralı", text)
        self.assertIn("Yayın onarımı (120 sn'de bir, bağlı değilken): 5; denetleyiciden farklı sonuç: 1 (son onarım: kapatma 0x0C, açma 0x00)", text)
        self.assertIn("Şu an: bağlı, oturum yok, kural: pencere açık, 20 sn, sayaç 7 sn", text)
        self.assertIn("Yayın: kapalı, kademe ~1 sn", text)
        self.assertIn("Şu an: bağlı, oturumlu", "\n".join(P.decode_link("B|1|00|0|0|0|0|00|00|2|0|0|0|0|ilerideki|alanlar")))
        addr = "\n".join(P.decode_link("B|1|16|2|3|5|1|0C|00|1|7|2|0|1|4|c3a10f5e7b02"))   # dev18: 16. alan adres
        self.assertIn("Bluetooth adresi: C3:A1:0F:5E:7B:02 (betikler için: c3a10f5e7b02)", addr)
        self.assertNotIn("Bluetooth adresi", "\n".join(P.decode_link("B|1|00|0|0|0|0|00|00|2|0|0|0|0|ilerideki|alanlar")))
        self.assertIn("eski", P.decode_link("ERR ?")[0])
        self.assertIn("beklenmeyen", P.decode_link("B|1|zz|0|0|0|0|00|00|0|0|0|0|0")[0])
        self.assertIn("beklenmeyen", P.decode_link("B|2|00")[0])

    async def test_status_shows_diag(self):
        fw = FakeWatch()
        fw.diag = b"B|1|08|1|1|0|0|00|00|2|0|0|0|0"
        self.pre_pair(fw)
        await self.run_main(fw, ["status"])
        out = self.out.getvalue()
        self.assertIn(S_LINE.decode(), out)
        self.assertIn("Önceki bağlantının kopma nedeni: 0x08 (denetim süresi doldu", out)
        fw2 = FakeWatch()                                                  # eski çekirdek: ERR ?
        self.pre_pair(fw2)
        await self.run_main(fw2, ["status"])
        self.assertIn("dev17'den eski", self.out.getvalue())


if __name__ == "__main__":
    unittest.main()
