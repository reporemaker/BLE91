#!/usr/bin/env python3
"""Saatle (çekirdek ya da test firmware'i: make firmware-probe) konuşur. Saat "BLE91" adıyla yayın yapar.

Her bağlantıda önce 'H' gönderilir (Aşama 4, "Yol 1": Bluetooth eşleşmesi yok, güvenlik uygulama katmanında):
  - Cevap "H|1|…" ise (çekirdek 0.2.0-dev16 ve sonrası) bu saat için kayıt varsa A1/A2 ile şifreli oturum kurulur;
    bütün komutlar mühürlü gider, cevaplar açılır. Kayıt yoksa önce: probe.py pair.
  - Başka bir cevap ('ERR ?': dev15 ya da test firmware'i) ya da cevap yoksa ('H' bir kez yeniden gönderilir) eski açık
    yol: komutlar bugünkü gibi şifresiz. Kayıt dosyasında en az bir kayıt varsa eski yola yalnız --open ile geçilir
    (aradaki biri aracı şifresiz yola düşüremesin).
  Kayıtlar: ~/.config/ble91/probe-peer.json (izin 0600); yol --peers ya da BLE91_PEER_FILE ile değişir.
Bağlantı günlüğü (dev17): macOS'ta ~/Library/Logs/ble91/probe.log, başka sistemde ~/.cache/ble91/probe.log (yol
BLE91_PROBE_LOG ile değişir, boş değer günlüğü kapatır). Tarama, bağlanma, kopma, H cevabı (wid açık bilgidir), oturum ve
eşleşme aşamaları yazılır; kod, anahtar, NA/NW ve çerçeve içeriği asla yazılmaz. 256 KB'yi aşınca probe.log.1'e döner.

Komutlar:
  info            Çipin koruma ve flash sınırı ayarları, ekran durumu
  i2c             I2C taraması ve 0x18'deki çipin kimliği (WHO_AM_I)
  read ADR YZM [N]  I2C'den N bayt oku (onaltılık adres ve yazmaç)
  seg COM SEG     Yalnız o segmenti yak (COM 0..2, SEG 0..31)
  all | none      Bütün segmentler açık / kapalı
  text "MO19123456"  Haneleri yaz: 2 gün adı + 2 gün + 6 ana satır (boşluk için tırnak kullan)
  extra K         Tabloda olmayan K. ek parçayı yak (0..7); sağ altta K+1 görünür
  beep [HZ]       Buzzer denemesi (varsayılan 4000 Hz)
  map [DOSYA]     Segment haritası: her segmenti sırayla yakar, camda gördüğünü yazarsın.
                  Varsayılan dosya: firmware/segment_map.json. Yarıda bırakılırsa kaldığı yerden sürer.
  pair            Çekirdekle eşleş (dev16+): saatte 00 yüzünde L'ye uzun bas (bL OPEn), saatin gösterdiği 6 haneli
                  kodu buraya yaz (tek hak), "Doğru" görünce saatte A'ya bas. Kayıt yalnız eşleşme bitince yazılır.
                  Pencere beklenirken saat oturumsuz bağlantıyı keserse (90 sn; dev17'de pencere açık ama deneme yokken 20 sn)
                  sessizce yeniden bağlanılır; toplam bekleme 120 sn. Eski yolda (dev15) bugünkü gibi: kodu macOS'un açtığı
                  pencereye girersin.
  forget [--local] [--wid HEX]   Saat bu bilgisayarın kaydını siler ('K' 'X'), "OK KX" gelince yerel kayıt da silinir.
                  --local: saat silemezse ya da tanımazsa yerel kaydı yine sil (yalnız açıkça istenince);
                  --local --wid HEX: saate bağlanmadan o wid'in yerel kaydını sil
  lostnum "+00 76 123 45 67"   Kayıp ekranında görünecek numara (6'şar karakterlik parçalar halinde döner)
  settings        Saatteki ayarlar ve menü yerleşimi (çekirdek 0.2, komut 'G')
  settings-echo   Okunan ayarları ve menüyü aynen geri yazar, yeniden okuyup karşılaştırır ('E', 'O')
  menu "00 03 01" "02"   Menü yerleşimi yazar: ana menü öğeleri, ikinci menü öğeleri (onaltılık;
                  00 Saat, 01 AL, 02 ST, 03 00, 10.. modüller). Saat ilk, 00 bir menüde olmalı
  modules         Saatteki modüller (çekirdek 0.2, 'Y' 'L'); dev20'den beri ad 'Y' 'I'den, yabancı mod *etiket
  module-upload F.romod [--slot N]   İmzalı modülü yükler (bizim: 112 baytlık bilet; yabancı: 144 baytlık açık bilet; dev22'de saatte onay veriden önce, eski saatte sonra); --slot: hedef yuva 0..15 (yalnız API 2)
  module-delete ID / module-enable ID   Modülü ve verisini siler / çöktüğü için kapanmışı açar
  module-info YUVA        Yuvanın kaydı ve başlığı ('Y' 'I'; çekirdek dev20 ve sonrası)
  module-send ID HEX      Modüle veri gönderir ('J'); modülün cevabını 5 sn dinler
  module-settings YUVA [ONALTILIK|-]   Yabancı modülün ayar değerleri (dev21, 6. depo anahtarı): yalnız YUVA ile okur ('Y' 'G');
                  ONALTILIK ile yazar ('Y' 'S', en çok 60 bayt; boşluk serbest), "-" anahtarı siler (modül varsayılanlara
                  döner). Önce okunur: dev20 'Y' 'G'yi tanımazsa ("ERR Y") 'Y' 'S' hiç gönderilmez. Kodlama
                  (ota/modmanifest.py): [1] + her alan için [id << 4 | tür] + değer; tür 1 bool, 2 int (2 bayt LE), 3 choice.
                  Değer çekirdekçe yorumlanmaz: bozuk değer de yazılır (modül varsayılanları kullanır, uyarı yazılır)
  raw 1/28 [0/29 …] [--secs N]   Ham segment ('Q'): ekranda N sn (varsayılan 20) yalnız bu teller (COM/SEG) yanar
  raw-off         Ham segmenti hemen bitirir
  texts           Ekran yazılarının düzeltmeleri ('V' 'L', 'V' 'R')
  text-set YER HEX / text-del YER   Düzeltme yazar / siler (kayıt biçimi: firmware/src/core/texts.h)
  losttest        Kayıp modunu dener: bağlantı kesildikten 20 sn sonra saat WA ekranına geçer
  owner [--plain] Sahip kartı (dev19, 'O' '?'): ad soyad, e-posta, telefon. Eşleşme gerekmez: kayıt dosyası yoksa (ya da
                  --plain ile) oturumsuz açık komut, cevap şifresiz (saati bulan birinin uygulaması gibi); kayıt varsa şifreli oturumda
  owner-set [--name AD] [--mail E-POSTA] [--tel TELEFON]   Sahip kartını yazar ('O' 'W', yalnız eşleşmiş oturumda). Verilmeyen
                  alan değişmez, boş değer ("") o alanı siler. Sınırlar UTF-8 bayt: ad 40, e-posta 60, telefon 24; '|' ve denetim
                  karakteri olamaz. Ardından kart yeniden okunur
  steps [on|off|foreign on|foreign off]   Adım sayar (dev21, 'A' 'S'): bugünün ve çekirdeğin toplam adımı, ayarlar. on/off adım
                  sayarı açar/kapatır (ivmeölçer yeniden kurulur, vuruş ayarı aynı); foreign on/off başka yazarların modlarının adımı
                  okumasını açar/kapatır. Ayar saatin kalıcı deposuna yazılır; ardından durum yeniden okunur
  light [SN RENK] Saatin ışığı (dev22, 'G' 'L' / 'E' 'L'): argümansız mevcut ayarı okur; SN (1, 2, 3, 5 sn) ve RENK (yesil, mavi,
                  kirmizi, sari, turkuaz, mor, beyaz) ile yazar, ardından yeniden okur. Yanlış kullanım saate bağlanmadan reddedilir
  store | compact | flashmap   Kalıcı depo durumu, zorla sıkıştırma, flash doluluk haritası
  status          Durum satırı ve Bluetooth tanısı ('B', dev17: son kopma nedeni, oturumsuz kesmeler, yayın onarımları)
  time            Saati bu bilgisayarın saatine ayarla (çekirdekte de çalışır)
  update BIN      İmzalı güncelleme: BIN.ticket'i saate gönderir, saat kabul ederse görüntüyü yükler
  ticket DOSYA    Yalnız bileti gönderir ve saatin cevabını yazar (reddedilme denemeleri için)
  update-mode     Doğrulamasız güncelleme komutu: yalnız test firmware'i kabul eder, çekirdek yok sayar

Komutların çoğu saatte kalıcı bir şey değiştirmez; değiştirenler: pair, forget, update, module-*, text-set/-del,
menu, settings-echo, owner-set, steps on/off/foreign, light SN RENK, update-mode (o, saatteki yazılımı siler).
"""
from __future__ import annotations

import argparse
import asyncio
import datetime
import json
import os
import re
import sys
import tempfile
from pathlib import Path

from bleak import BleakClient, BleakScanner
from bleak.exc import BleakError

import ble91proto as BP
import modmanifest as MM

NUS_RX = "6e400002-b5a3-f393-e0a9-e50e24dcca9e"
NUS_TX = "6e400003-b5a3-f393-e0a9-e50e24dcca9e"
NAME = "BLE91"
UPDATE_MODE = bytes([0x00, 0x06, 0xAA, 0x55, 0x4F, 0x2E, 0x02, 0x21])
HERE = Path(__file__).resolve().parent
MAP_FILE = HERE.parent / "firmware" / "segment_map.json"
I2C_IDS = {0x33: "LIS2DH12 / LIS3DH / LIS2DE12", 0x44: "LIS2DW12", 0x47: "LIS2DUX12 / LIS2DUXS12 (ST veri sayfasından doğrulanmalı)", 0x41: "LIS2DS12", 0x43: "LIS2DU12 / LIS2DTW12"}


# Eşleşme ve oturum (Aşama 4). Süreler modül düzeyinde: testler kısaltır.
PEER_FILE = Path.home() / ".config" / "ble91" / "probe-peer.json"
PEER_ENV = "BLE91_PEER_FILE"          # kayıt dosyasının yolu (--peers verilmezse)
RX_MAX = 200                          # saatin NUS RX tamponu (ble_app.c rxBuf): tek yazma en çok 200 bayt
FRAME_MAX = 533                       # en uzun şifreli çerçeve (512 + 21); birleşik mesaj bunu aşarsa oturum kapanır
HELLO_TIMEOUT = 3.0                   # 'H' cevabı için; gelmezse 'H' bir kez yeniden (toplam ≥ 6 sn), sonra eski açık yol
HELLO_TRIES = 2
TICKET_TIMEOUT = 20.0                 # biletin son parçasının cevabı (imza doğrulaması birkaç sn)
BOOT_WAIT = 3.0                       # bilet kabul edildikten sonra bootloader aranmadan önce
FLOW_TIMEOUT = 5.0                    # ara parçadan sonra "OK +" için
BUSY_WAIT = 2.0                       # ERR A BUSY: iki A1 arası (N7)
BUSY_TRIES = 3                        # A1 en çok bu kadar gönderilir
P_WAIT_POLL = 0.5                     # ERR P WAIT: P3 yeniden (proto.c: WAIT durumu değiştirmez)
P_WAIT_MAX = 60.0
WINDOW_POLL = 1.0                     # eşleşme penceresi kapalıyken 'H' yoklaması
WINDOW_MAX = 120.0
ASK = input                           # kullanıcıdan kod alan işlev (testte değişir)
_OVERFLOW = object()                  # kuyrukta: parçalı mesaj 533 baytı aştı
OPEN_REFUSED = "Saat H'ye şifreli protokolle cevap vermedi. Eski çekirdekli (dev15 ya da test yapısı) saatse --open ekle."
SCAN_TIMEOUT = 15.0                   # ilk tarama
CONNECT_TIMEOUT = 20.0
RELINK_PAUSE = 1.0                    # yeniden bağlanma denemeleri arası
_LOST = object()                      # kuyrukta: bağlantı koptu (disconnected_callback)
LOG_ENV = "BLE91_PROBE_LOG"           # günlüğün yolu; boş değer günlüğü kapatır
LOG_MAX = 256 * 1024                  # bunu aşınca probe.log -> probe.log.1 (bir eski tutulur)


class ProbeError(Exception):
    """Kullanıcıya gösterilip çıkılan hata. Mesajda gizli değer (k, oturum anahtarları, kod) olmaz."""


class LinkError(ProbeError):
    """Bağlantı koptu ya da Bluetooth işlemi başarısız (BleakError): izleme yerine anlaşılır ileti."""


def default_log_path() -> Path:
    """~/.config/ble91/ anahtarların yeri: günlük oraya yazılmaz."""
    if sys.platform == "darwin":
        return Path.home() / "Library" / "Logs" / "ble91" / "probe.log"
    base = os.environ.get("XDG_CACHE_HOME") or str(Path.home() / ".cache")
    return Path(base) / "ble91" / "probe.log"


class ConnLog:
    """Bağlantı günlüğü: her satır yerel zaman damgasıyla. Yalnız sabit metinler ve açık bilgiler (adres, wid, sürüm,
    bleak'in hata metni) yazılır: kod, anahtar, NA/NW, çerçeve içeriği asla. Yazma hatası aracı hiçbir zaman bozmaz."""

    def __init__(self, path: Path | str | None = None):
        self._path = path

    def path(self) -> Path | None:
        if self._path is not None:
            return Path(self._path).expanduser()
        env = os.environ.get(LOG_ENV)
        if env is not None:
            return Path(env).expanduser() if env.strip() else None
        return default_log_path()

    def __call__(self, msg: str) -> None:
        p = self.path()
        if p is None:
            return
        try:
            import datetime
            p.parent.mkdir(parents=True, exist_ok=True)
            if p.exists() and p.stat().st_size > LOG_MAX:
                os.replace(p, p.with_name(p.name + ".1"))
            fd = os.open(p, os.O_WRONLY | os.O_APPEND | os.O_CREAT, 0o600)   # yeni dosya 0600 doğar (umask'tan bağımsız: dar izin)
            with os.fdopen(fd, "a", encoding="utf-8") as f:
                if os.name == "posix" and os.fstat(fd).st_mode & 0o077:
                    os.fchmod(fd, 0o600)                     # eski sürümün geniş izinli dosyası
                f.write(f"{datetime.datetime.now():%Y-%m-%d %H:%M:%S} [{os.getpid()}] {msg}\n")
        except OSError:
            pass


LOG = ConnLog()


class PeerStore:
    """Eşleşme kayıtları: { "<wid hex>": { "id": "<hex>", "k": "<hex>" } }, dosya izni 0600.
    Kayıt yalnız eşleşme başarıyla bitince yazılır, yalnız "OK KX" (şifreli) ya da açık istekle (forget --local) silinir;
    şifresiz hiçbir cevap kaydı değiştirmez (F8)."""

    def __init__(self, path: Path | str | None = None):
        self.path = Path(path or os.environ.get(PEER_ENV) or PEER_FILE).expanduser()

    def _load(self) -> dict:
        try:
            text = self.path.read_text()
        except FileNotFoundError:
            return {}
        except OSError as e:
            raise ProbeError(f"Kayıt dosyası okunamadı: {self.path} ({e.strerror})") from None
        if not text.strip():
            return {}
        try:
            data = json.loads(text)
        except ValueError:
            data = None
        if not isinstance(data, dict):
            raise ProbeError(f"Kayıt dosyası bozuk: {self.path} (elle düzelt ya da sil)") from None
        if os.name == "posix" and self.path.stat().st_mode & 0o077:
            print(f"Uyarı: {self.path} başkalarınca okunabilir; izni 0600 olmalı (chmod 600).", file=sys.stderr)
        return data

    def any(self) -> bool:
        """En az bir kayıt var mı (düşürme koruması: varsa eski açık yol yalnız --open ile)."""
        return bool(self._load())

    def check_writable(self) -> None:
        """Eşleşmeye başlamadan: dosya okunabilir ve bozuk değil, dizine geçici dosya yazılabiliyor (os.replace için)."""
        self._load()
        try:
            self.path.parent.mkdir(mode=0o700, parents=True, exist_ok=True)
            fd, tmp = tempfile.mkstemp(prefix=".probe-peer-", suffix=".tmp", dir=self.path.parent)
            os.close(fd)
            os.unlink(tmp)
        except OSError as e:
            raise ProbeError(f"Kayıt dosyasına yazılamıyor: {self.path} ({e.strerror}); eşleşmeye başlanmadı.") from None

    def get(self, wid: bytes) -> tuple[bytes, bytes] | None:
        e = self._load().get(wid.hex())
        if e is None:
            return None
        try:
            pid, k = bytes.fromhex(e["id"]), bytes.fromhex(e["k"])
        except (KeyError, TypeError, ValueError):
            pid = k = b""
        if len(pid) != 8 or len(k) != 32:
            raise ProbeError(f"Kayıt dosyasında {wid.hex()} kaydı bozuk: {self.path}") from None
        return pid, k

    def put(self, wid: bytes, pid: bytes, k: bytes) -> None:
        data = self._load()
        data[wid.hex()] = {"id": pid.hex(), "k": k.hex()}
        self._write(data)

    def remove(self, wid: bytes) -> bool:
        data = self._load()
        if data.pop(wid.hex(), None) is None:
            return False
        self._write(data)
        return True

    def _write(self, data: dict) -> None:
        """Önce aynı dizinde 0600 geçici dosya (mkstemp), sonra os.replace: yarım dosya ya da geniş izin hiç oluşmaz."""
        d = self.path.parent
        d.mkdir(mode=0o700, parents=True, exist_ok=True)
        fd, tmp = tempfile.mkstemp(prefix=".probe-peer-", suffix=".tmp", dir=d)
        try:
            os.chmod(tmp, 0o600)
            with os.fdopen(fd, "w") as f:
                json.dump(data, f, indent=1)
                f.write("\n")
                f.flush()
                os.fsync(f.fileno())
            os.replace(tmp, self.path)
        except BaseException:
            try:
                os.unlink(tmp)
            except OSError:
                pass
            raise


class Watch:
    """Bağlantı katmanı. Bildirimler ham bayt olarak kuyruğa girer. Oturum varken saatin '+'/'=' parçaları birleştirilir
    ve 'Z' çerçeveleri kuyruktan geliş sırasıyla açılır (sayaç kuralı): bekleyen çerçeveler atılmadan önce de açılır.
    Oturumda şifresiz satırlar yok sayılır; yalnız "OK +" (akış denetimi) ve "ERR Z" (oturum kapandı) istisnadır (N4).
    Oturum yoksa (eski açık yol) her şey bugünkü gibi: parça birleştirme yok, cevaplar şifresiz satır."""

    def __init__(self, client: BleakClient, store: PeerStore | None = None, ask=None, allow_open: bool = False, log=None):
        self.c = client
        self.log = log or LOG
        self.connector = None                  # async (end) -> bağlı yeni istemci ya da None; pair yeniden bağlanırken (main_async)
        self.lost = False                      # bu bağlantı koptu (disconnected_callback)
        self._closing = False                  # kopmayı araç istedi
        self._hlog = ""                        # günlüğe en son yazılan selam satırı
        self.allow_open = allow_open           # --open: kayıt varken de eski açık yola geçilebilir
        self.q: asyncio.Queue = asyncio.Queue()
        self.store = store or PeerStore()
        self.ask = ask or ASK
        self.sess: BP.Session | None = None    # el sıkışması sürerken de dolu; eski yolda None
        self.hello: dict | None = None
        self.hello_reply: bytes | None = None
        self.wid: bytes | None = None
        self._want_hello = False               # 'H|' satırları yalnız selam beklenirken cevaptır
        self._rx = bytearray()

    async def start(self):
        try:
            await self.c.start_notify(NUS_TX, self._on_notify)
        except BleakError as e:
            raise self._link_error("bildirimler açılamadı", e) from None

    def _link_error(self, what: str, e: BaseException) -> LinkError:
        self.log(f"Bluetooth hatası ({what}): {type(e).__name__}: {e}")
        return LinkError(f"Saatle bağlantı koptu ya da Bluetooth işlemi başarısız ({what}: {e}). Saat yakında ve "
                         "Bluetooth açık mı? Yeniden dene.")

    def on_disconnect(self, client) -> None:
        """BleakClient'ın disconnected_callback'i. Yalnız bu bağlantınınki sayılır (eski istemcinin geç gelen haberi değil).
        bleak (CoreBluetooth) kopmanın nedenini bildirmez: günlüğe kimin kapattığı yazılır."""
        if client is not self.c or self.lost:
            return
        self.lost = True
        self.log("bağlantı kapatıldı (araç)" if self._closing else
                 "bağlantı koptu (saat ya da sistem kesti; bleak nedeni bildirmiyor, saatte: probe.py status -> son kopma)")
        self.q.put_nowait(_LOST)

    def _on_notify(self, _ch, v) -> None:
        b = bytes(v)
        if self.sess is None or not b or b[0] not in b"+=":
            self._rx.clear()                      # saat de parça olmayan mesajda arabelleği boşaltır (ble_app.c)
            self.q.put_nowait(b)
            return
        if len(self._rx) + len(b) - 1 > FRAME_MAX:
            self._rx.clear()
            self.q.put_nowait(_OVERFLOW)
            return
        self._rx += b[1:]
        if b[0] == ord("="):
            m = bytes(self._rx)
            self._rx.clear()
            self.q.put_nowait(m)

    def _handle(self, m) -> tuple[str, bytes] | None:
        """Kuyruktan çıkan mesaj → ("msg", düz metin ya da ham satır), ("flow", b"") ya da None (yok say)."""
        if m is _LOST:
            raise LinkError("Saatle bağlantı koptu.")
        s = self.sess
        if m is not _OVERFLOW and m[:2] == b"H|" and not self._want_hello:
            return None                                   # geç gelen selam cevabı: hiçbir komutun cevabı değil
        if s is None or s.state in ("idle", "a1", "a2"):  # eski yol ya da el sıkışması: şifresiz satırlar
            return None if m is _OVERFLOW else ("msg", m)
        if s.state != "open":
            raise ProbeError("Oturum kapandı: yeniden bağlan.")
        if m is _OVERFLOW:
            s.close()
            raise ProbeError("Saatten gelen parçalı mesaj 533 baytı aştı; oturum kapandı: yeniden bağlan.")
        if m[:1] == b"Z":
            try:
                return "msg", s.unseal(m)
            except BP.ProtoError:
                raise ProbeError("Saatten gelen şifreli çerçeve doğrulanamadı; oturum kapandı: yeniden bağlan.") from None
        kind = s.plain(m)
        if kind == "errz":
            raise ProbeError("Saat oturumu kapattı (ERR Z): yeniden bağlan.")
        return ("flow", b"") if kind == "flow" else None

    def _drain(self) -> None:
        """Bekleyen mesajları atar; oturumda 'Z' çerçeveleri önce açılır (sayaç ilerler, sonraki cevap kabul edilir)."""
        while not self.q.empty():
            self._handle(self.q.get_nowait())

    async def _next(self, timeout: float, want: str = "msg", skip_events: bool = False) -> bytes | None:
        loop = asyncio.get_running_loop()
        end = loop.time() + timeout
        while True:
            left = end - loop.time()
            if left <= 0:
                return None
            try:
                m = await asyncio.wait_for(self.q.get(), left)
            except asyncio.TimeoutError:
                return None
            r = self._handle(m)
            if r is not None and r[0] == want and not (skip_events and r[1][:1] == b"!"):
                return r[1]

    async def _write(self, data: bytes) -> None:
        if self.lost:
            raise LinkError("Saatle bağlantı koptu.")
        try:
            await self.c.write_gatt_char(NUS_RX, data, response=True)
        except BleakError as e:
            raise self._link_error("yazma", e) from None

    def piece_size(self) -> int:
        """Tek yazmanın boyu: MTU - 3, en az 20, saatin RX tamponundan (200) büyük değil."""
        return max(20, min(int(self.c.mtu_size) - 3, RX_MAX))

    async def _send_frame(self, frame: bytes) -> None:
        n = self.piece_size()
        if len(frame) <= n:
            await self._write(frame)
            return
        parts = [frame[i:i + n - 1] for i in range(0, len(frame), n - 1)]
        for part in parts[:-1]:
            await self._write(b"+" + part)
            if await self._next(FLOW_TIMEOUT, "flow") is None:
                raise ProbeError("Saat parçayı onaylamadı (OK + gelmedi).")
        await self._write(b"=" + parts[-1])

    def _seal(self, data: bytes) -> bytes:
        try:
            return self.sess.seal(data)
        except BP.Forbidden as e:
            raise ProbeError(f"Bu komut oturumda gönderilemez ({e.reason}).") from None
        except BP.ProtoError:
            raise ProbeError("Oturum kapandı: yeniden bağlan.") from None

    async def cmd(self, data: bytes, timeout: float = 5.0, must: bool = True) -> str:
        """Komut gönderir, cevabı döner. Oturumda mühürlü (çerçeve gerekirse '+'/'=' ile bölünür), yoksa şifresiz."""
        return (await self.cmd_bytes(data, timeout, must)).decode("ascii", "replace")

    async def cmd_bytes(self, data: bytes, timeout: float = 5.0, must: bool = True) -> bytes:
        """cmd gibi, cevap ham bayt (UTF-8 taşıyan cevaplar için: sahip kartı). Cevap yoksa must=False ile b""."""
        self._drain()
        if self.sess is not None:
            await self._send_frame(self._seal(data))
        else:
            await self._write(data)
        r = await self._next(timeout, skip_events=True)     # '!' olay satırları cevap sayılmaz
        if r is None:
            if must:
                sys.exit("Saat cevap vermedi.")
            return b""
        return r

    async def long_cmd(self, data: bytes, timeout: float = 20.0, must: bool = True) -> str:
        """Tek yazmaya sığmayan komut ('U' + bilet, 'Y' 'T' + bilet). Oturumda tek düz metin olarak mühürlenir (≤ 512 bayt),
        bölme çerçeve düzeyinde. Eski yolda bugünkü gibi 18 baytlık parçalar; ara parça "OK +" almazsa o cevap döner."""
        if self.sess is not None:
            return await self.cmd(data, timeout, must)
        parts = [data[i:i + 18] for i in range(0, len(data), 18)]
        for part in parts[:-1]:
            r = await self.cmd(b"+" + part)
            if r != "OK +":
                return r
        return await self.cmd(b"=" + parts[-1], timeout=timeout, must=must)

    async def recv(self, timeout: float) -> str | None:
        """İstenmemiş bir sonraki mesaj (ör. modülün cevabı); oturumda açılmış."""
        r = await self._next(timeout)
        return None if r is None else r.decode("ascii", "replace")

    async def _plain(self, data: bytes, timeout: float = 5.0) -> bytes | None:
        """Açık komut (H, P1-P3, A1-A2): şifresiz gider, cevabı ham satır."""
        self._drain()
        await self._write(data)
        return await self._next(timeout)

    async def disconnect(self) -> None:
        self._closing = True
        try:
            await self.c.disconnect()
        except Exception:
            pass

    async def relink(self, end: float) -> bool:
        """Kopan (ya da cevap vermeyen) bağlantının yerine aynı saate yeniden bağlanır: sessizce tarar, bağlanır, bildirimleri
        açar. end'e (döngü zamanı) kadar dener; True: bağlandı (selam henüz gönderilmedi). Oturum ve yarım parça taşınmaz."""
        if self.connector is None:
            return False
        await self.disconnect()
        loop = asyncio.get_running_loop()
        self.log("yeniden bağlanılıyor")
        while loop.time() < end:
            try:
                c = await self.connector(end)          # tarama ve bağlanma end'de biter
            except (BleakError, asyncio.TimeoutError, OSError) as e:
                self.log(f"yeniden bağlanılamadı: {type(e).__name__}: {e}")
                c = None
            if c is not None:
                self.c, self.q, self.lost, self._closing, self._hlog = c, asyncio.Queue(), False, False, ""
                self._rx.clear()
                self.sess = None
                try:
                    await self.start()
                    return True
                except LinkError:
                    await self.disconnect()
            await asyncio.sleep(min(RELINK_PAUSE, max(0.0, end - loop.time())))
        self.log("yeniden bağlanma süresi doldu")
        return False

    async def say_hello(self) -> dict | None:
        """'H'. Protokol 1 ise {ver, wid, window, session}; cevap yoksa ya da 'H|' ile başlamıyorsa None (eski yol)."""
        self._want_hello = True
        try:
            for _ in range(HELLO_TRIES):                  # cevap gelmezse bir kez yeniden
                r = await self._plain(b"H", HELLO_TIMEOUT)
                if r is not None and (r.startswith(b"H|") or r.startswith(b"ERR")):
                    break
                r = None                                  # araya giren satır ('!' olayı, bayat cevap) selam sayılmaz
        finally:
            self._want_hello = False
        self.hello_reply = r
        if r is None or not r.startswith(b"H|"):
            self.log("H: cevap yok" if r is None else f"H: protokol yok ({r[:20].decode('ascii', 'replace')}): eski açık yol")
            return None
        try:
            h = BP.parse_hello(r)
        except BP.ProtoError as e:
            # Protokolü bilinmeyen bir saate şifresiz komut gönderilmez.
            self.log(f"H: tanınmadı ({e.reason})")
            raise ProbeError(f"Saatin selam cevabı tanınmadı ({e.reason}): {r.decode('ascii', 'replace')}") from None
        if self.wid is not None and h["wid"] != self.wid:          # yeniden bağlanınca başka saat
            self.log(f"H: başka saat (wid {h['wid'].hex()}, beklenen {self.wid.hex()})")
            raise ProbeError("Yeniden bağlanınca başka bir saat cevap verdi; eşleşme durduruldu.")
        line = f"H: sürüm {h['ver']}, wid {h['wid'].hex()}, pencere {int(h['window'])}, oturum {int(h['session'])}"
        if line != self._hlog:                                     # pencere yoklaması her saniye: yalnız değişince
            self.log(line)
            self._hlog = line
        self.hello, self.wid = h, h["wid"]
        return h

    async def secure(self, pid: bytes, k: bytes) -> None:
        """A1/A2 ile oturum (her bağlantıda yeni Session). BUSY: bekle, yeni NA2 ve ea ile yeniden (N7).
        Oturum, saatin ilk şifreli çerçevesi doğrulanınca kurulmuş sayılır (Session.verified; A2|OK yalnız ipucu, F8)."""
        s = BP.Session(pid, k)
        self.sess = s
        self._rx.clear()                                      # birleştirme arabelleği oturum başında boş
        try:
            for i in range(BUSY_TRIES):
                r = await self._plain(s.a1())
                if r is None:
                    raise ProbeError("Saat oturum isteğine (A1) cevap vermedi.")
                try:
                    a2 = s.reply(r)
                    break
                except BP.Busy:
                    if i == BUSY_TRIES - 1:
                        raise ProbeError("Saat meşgul (ERR A BUSY), oturum kurulamadı: biraz sonra yeniden dene.") from None
                    await asyncio.sleep(BUSY_WAIT)
            r = await self._plain(a2)
            if r is None:
                raise ProbeError("Saat oturum isteğine (A2) cevap vermedi.")
            s.reply(r)
            self.log("oturum kuruldu")
        except BP.Unknown:
            s.close()
            self.sess = None
            self.log("oturum kurulamadı: saat bu bilgisayarı tanımıyor")
            raise ProbeError("Saat bu bilgisayarı tanımıyor: probe.py pair") from None
        except BP.ProtoError as e:
            s.close()
            self.sess = None
            self.log(f"oturum kurulamadı: {e.reason}")
            raise ProbeError(f"Oturum kurulamadı ({e.reason}): saatin kimliği doğrulanamadı ya da sıra bozuldu. "
                             "Yeniden bağlan; sürerse probe.py pair.") from None
        except BaseException as e:
            s.close()
            self.sess = None
            self.log(f"oturum kurulamadı: {e if isinstance(e, ProbeError) else type(e).__name__}")
            raise

    async def begin(self, cmd: str, plain: bool = False) -> None:
        """Her bağlantıda: 'H'; protokol 1 ise kayıtla oturum. pair ve update-mode oturum istemez; owner (sahip kartı okuma)
        kayıt yoksa ya da plain ile oturumsuz kalır (açık komut)."""
        h = await self.say_hello()
        if h is None:
            # Düşürme koruması: bu bilgisayar bir saatle eşleşmişse şifresiz yola yalnız açık istekle (--open) geçilir.
            if not self.allow_open and self.store.any():
                raise ProbeError(OPEN_REFUSED)
            why = "cevap yok" if self.hello_reply is None else self.hello_reply.decode("ascii", "replace")
            print(f"Saat oturum protokolünü bilmiyor (H: {why}): eski açık yol, komutlar şifresiz gider.")
            return
        if cmd in ("pair", "update-mode"):
            return
        peer = self.store.get(self.wid)
        if cmd == "owner" and (plain or peer is None):
            return                                        # sahip kartı eşleşmesiz okunur: oturum kurulmaz
        if peer is None:
            raise ProbeError("Bu saat için kayıt yok: önce probe.py pair")
        await self.secure(*peer)


async def pair(w: Watch) -> None:
    """Uygulama katmanında eşleşme (plan "Eşleşme"): pencere → P1 → P2 → kullanıcı kodu yazar (tek hak) → A → P3 → kayıt.
    Kod hiçbir yere yazılmaz. Ardından aynı bağlantıda oturum kurulup 'S' gösterilir."""
    w.store.check_writable()                                    # bozuk ya da yazılamıyorsa P1'den önce dur
    if not w.hello["window"]:
        print("Saatte 00 yüzünde L'ye uzun bas (ekranda bL OPEn).")
        w.log("eşleşme: pencere bekleniyor")
        await wait_window(w)
    # Pencere açık: P1 hemen (saat pencere açıkken denemesiz bağlantıyı 20 sn'de keser; yoklama 1 sn).
    w.log("eşleşme: pencere açık, P1")
    pc = BP.PairClient(w.wid)
    retry = "Saatte M'ye bas, saatteki kodu onaylama; yeniden denemek için saatte L'ye uzun bas."
    lost = ("Saatle bağlantı koptu; saat kopmada denemeyi bitirir (kayıt yazılmadı). "
            "Yeniden denemek için saatte L'ye uzun bas ve probe.py pair'i yeniden çalıştır.")
    try:
        for step in (pc.p1, pc.p2):
            r = await w._plain(step())
            if r is None:
                await w.disconnect()
                w.log("eşleşme: saat cevap vermedi")
                raise ProbeError(f"Saat cevap vermedi; eşleşme bitti. {retry}")
            pc.reply(r)
    except BP.PairFailed as e:
        await w.disconnect()
        w.log(f"eşleşme başarısız: {e.reason}")
        raise ProbeError(f"Eşleşme başarısız ({e.reason}). {retry}") from None
    except LinkError:
        w.log("eşleşme: bağlantı koptu (P1/P2)")
        raise ProbeError(lost) from None
    w.log("eşleşme: P2 tamam, kod saatte; kullanıcı yazıyor")
    try:
        typed = await asyncio.to_thread(w.ask, "Saatteki 6 haneli kodu yaz: ")
    except (EOFError, KeyboardInterrupt):
        typed = None
    if w.lost:                                                   # kullanıcı yazarken koptu: P3 gönderilmez
        w.log("eşleşme: kod yazılırken bağlantı koptu")
        raise ProbeError(lost)
    if typed is None or not pc.check_code(typed):              # tek hak: tutmazsa P3 gönderilmez
        await w.disconnect()                                     # saat kopmada denemeyi bitirir (N5)
        w.log("eşleşme: kod tutmadı")
        raise ProbeError("Kod tutmadı, deneme bitti. Yeniden denemek için saatte L'ye uzun bas.")
    print("Doğru. Şimdi saatte A'ya bas.")
    w.log("eşleşme: kod doğru, saatte A bekleniyor (P3)")
    loop = asyncio.get_running_loop()
    end = loop.time() + P_WAIT_MAX
    while True:
        try:
            r = await w._plain(pc.p3())
        except LinkError:
            w.log("eşleşme: bağlantı koptu (P3)")
            raise ProbeError(lost) from None
        if r is None:
            await w.disconnect()
            w.log("eşleşme: saat P3'e cevap vermedi")
            raise ProbeError(f"Saat onaya (P3) cevap vermedi; eşleşme bitmedi. {retry}")
        try:
            wid, pid, k = pc.reply(r)
            break
        except BP.Wait:
            if loop.time() >= end:
                await w.disconnect()
                w.log("eşleşme: 60 sn içinde A'ya basılmadı")
                raise ProbeError("60 sn içinde saatte A'ya basılmadı; deneme bitti. "
                                 "Yeniden denemek için saatte L'ye uzun bas.") from None
            await asyncio.sleep(P_WAIT_POLL)
        except BP.PairFailed as e:
            await w.disconnect()
            w.log(f"eşleşme başarısız: {e.reason}")
            raise ProbeError(f"Eşleşme başarısız ({e.reason}). {retry}") from None
    w.store.put(wid, pid, k)
    w.log("eşleşme: eşleşti, kayıt yazıldı")
    print(f"Eşleşti. Kayıt: {w.store.path}")
    await w.secure(pid, k)
    print("Şifreli oturumda durum:", await w.cmd(b"S"))


OWNER_LABELS = {"name": "Ad soyad", "mail": "E-posta", "tel": "Telefon"}


async def owner_read(w: Watch) -> dict:
    """'O' '?': oturum varsa şifreli, yoksa açık komut (eşleşmesiz). dev19 öncesi çekirdek tanımaz: anlaşılır ProbeError."""
    r = await w.cmd_bytes(BP.OWNER_READ)
    try:
        return BP.parse_owner(r)
    except BP.ProtoError:
        raise ProbeError("Saat sahip kartını bilmiyor (dev19 öncesi çekirdek?): "
                         + r[:40].decode("utf-8", "replace")) from None


def owner_print(card: dict, sealed: bool) -> None:
    how = "şifreli oturumda" if sealed else "eşleşmesiz, şifresiz"
    if not any(card.values()):
        print(f"Saatte sahip kartı yok ({how} okundu).")
        return
    print(f"Sahip kartı ({how} okundu):")
    for f in BP.OWNER_FIELDS:
        if card[f]:
            print(f"  {OWNER_LABELS[f]}: {card[f]}")


async def owner_set(w: Watch, values: dict) -> None:
    """Verilen alanlar ('' siler) önce hepsi denetlenir, sonra sırayla 'O' 'W' (yalnız oturumda); ardından kart okunur."""
    if w.sess is None:
        raise ProbeError("owner-set yalnız eşleşmiş, şifreli oturumda çalışır (saat açık yoldan yazmayı reddeder): önce probe.py pair")
    cmds = []
    for f in BP.OWNER_FIELDS:
        if values.get(f) is not None:
            try:
                cmds.append((f, BP.owner_write(f, values[f])))
            except ValueError as e:
                raise ProbeError(f"Sahip kartı yazılmadı: {e}") from None
    if not cmds:
        raise ProbeError("owner-set: en az biri gerekli: --name, --mail, --tel (boş değer siler)")
    for f, c in cmds:
        r = await w.cmd(c)
        if r != "OK OW":
            raise ProbeError(f"Saat {OWNER_LABELS[f].lower()} alanını yazmadı: {r}"
                             + (" (depo dolu ya da yazılamadı)" if r == "ERR OW STORE" else ""))
    owner_print(await owner_read(w), True)


async def wait_window(w: Watch) -> None:
    """Saatte pencere açılana kadar 'H' yoklaması (WINDOW_POLL). Saat bu sırada oturumsuz bağlantıyı keser (pencere kapalıyken
    90 sn) ya da 'H' cevapsız kalırsa sessizce yeniden bağlanılır (main_async'in connector'ı varsa) ve beklemeye devam edilir;
    toplam bekleme WINDOW_MAX. Yeniden bağlanınca selam aynı saatten olmalı (say_hello wid'i karşılaştırır)."""
    loop = asyncio.get_running_loop()
    end = loop.time() + WINDOW_MAX
    while True:
        if loop.time() >= end:
            w.log("eşleşme: pencere 120 sn içinde açılmadı")
            raise ProbeError("Eşleşme penceresi 120 sn içinde açılmadı.")
        if not w.lost:
            await asyncio.sleep(max(0.0, min(WINDOW_POLL, end - loop.time())))
        h = None
        if not w.lost:
            try:
                h = await w.say_hello()
            except LinkError:
                h = None
        if h is not None and h["window"]:
            return
        if h is None:                                            # koptu ya da cevap yok
            if w.connector is None:
                if w.lost:
                    raise ProbeError("Saatle bağlantı koptu; pencere beklenirken yeniden bağlanılamadı.")
                raise ProbeError("Saat 'H'ye cevap vermedi.")
            if not await w.relink(end):
                w.log("eşleşme: pencere beklenirken yeniden bağlanılamadı")
                raise ProbeError("Eşleşme penceresi 120 sn içinde açılmadı (saate yeniden bağlanılamadı).")


async def forget(w: Watch, local: bool) -> None:
    """Oturumda 'K' 'X': saat yalnız bu oturumun kaydını siler; şifreli "OK KX" gelince yerel kayıt da silinir.
    Saat silemezse yerel kayıt ancak --local ile silinir."""
    if w.sess is None:
        raise ProbeError("Bu saat oturum protokolünü bilmiyor (dev16 öncesi): forget kullanılamaz.")
    r = await w.cmd(b"KX")
    if r == "OK KX":
        w.store.remove(w.wid)
        print(f"Saat bu bilgisayarı unuttu; yerel kayıt silindi ({w.wid.hex()}).")
        return
    if local:
        w.store.remove(w.wid)
        print(f"Saat kaydı silmedi ({r}); yerel kayıt yine silindi (--local).")
        return
    print(f"Saatin cevabı: {r}")                         # ekrana; açılmış cevap ProbeError'a (ve günlüğe) girmez
    raise ProbeError("Saat kaydı silmedi (cevap yukarıda). Yerel kaydı yine silmek için: probe.py forget --local")


def decode_info(reply: str) -> list[str]:
    f = reply.split("|")
    if len(f) < 9 or f[0] != "I":
        return [f"beklenmeyen cevap: {reply}"]
    optr, sfr, srrvr, pkg = (int(x, 16) for x in f[1:5])
    rdp = optr & 0xFF
    level = "0 (açık: pedlerden okunabilir)" if rdp == 0xAA else "2 (kalıcı kapalı)" if rdp == 0xCC else "1 (debug bağlanır, flash okunmaz)"
    sfsa = sfr & 0xFF
    top = 0x08000000 + sfsa * 4096
    lcd_sr = int(f[7], 16)
    return [
        f"Okuma koruması (RDP): 0x{rdp:02X} -> seviye {level}",
        f"Kablosuz yığın başlangıcı (SFSA): sayfa {sfsa} = 0x{top:08X}",
        f"Bize kalan flash: 0x08007000..0x{top - 1:08X} = {(top - 0x08007000) // 1024} KB",
        f"FLASH_OPTR 0x{optr:08X}  FLASH_SFR 0x{sfr:08X}  FLASH_SRRVR 0x{srrvr:08X}",
        f"Paket kodu 0x{pkg & 0x1F:02X}, flash {f[5]} KB, IDCODE 0x{f[6]}",
        f"Ekran: {'hazır' if f[8] == '1' else 'AÇILMADI'} (LCD_SR 0x{lcd_sr:02X}: açık={lcd_sr & 1}, gerilim hazır={(lcd_sr >> 4) & 1})",
    ]


HCI_REASONS = {0x00: "kopma yok (açılıştan beri)", 0x02: "kopma olayı kaçmıştı (denetleyici bağlantıyı tanımıyor), saat kendisi kapattı", 0x05: "kimlik doğrulama başarısız (karşı taraf kesti)",
               0x08: "denetim süresi doldu (uzaklaştı ya da sinyal kesildi)", 0x13: "karşı taraf kapattı",
               0x16: "saat kesti (oturumsuz kesme, Bluetooth eşleşmesi isteği, Bluetooth kapatma ya da unutma)", 0x22: "bağlantı katmanı zaman aşımı",
               0x3B: "bağlantı parametreleri kabul edilmedi", 0x3D: "MIC hatası", 0x3E: "bağlantı kurulamadı"}
LINK_CUTS = {"0": "yok", "1": "pencere kapalıyken 90 sn kuralı", "2": "pencere açıkken 20 sn kuralı (deneme yoktu)"}
LINK_RULES = {"0": "yok", "1": "90 sn", "2": "pencere açık, 20 sn", "3": "eşleşme denemesi sürüyor, tutuluyor"}


def decode_link(reply: str) -> list[str]:
    """'B' cevabı (dev17, core/linkguard.h lg_format) → okunur satırlar. Alanlar yalnız sona eklenir: 15. alan (yabancı) varsa
    yazılır, daha fazlası yok sayılır. Son kopma bağlanmada sıfırlanmaz: önceki bağlantının nasıl bittiğini gösterir."""
    f = reply.split("|")
    if reply in ("ERR ?", ""):
        return ["Bluetooth tanısı yok: saatteki çekirdek 'B'yi bilmiyor (0.2.0-dev17'den eski)."]
    if len(f) < 14 or f[0] != "B" or f[1] != "1":
        return [f"beklenmeyen tanı cevabı: {reply}"]
    try:
        drop, nd, sd = int(f[2], 16), int(f[7], 16), int(f[8], 16)
        cuts, repairs, odd, secs = int(f[4]), int(f[5]), int(f[6]), int(f[10])
    except ValueError:
        return [f"beklenmeyen tanı cevabı: {reply}"]
    conn = {"0": "bağlı değil", "1": "bağlı, oturum yok", "2": "bağlı, oturumlu"}.get(f[9], f[9])
    lines = [
        f"Önceki bağlantının kopma nedeni: 0x{drop:02X} ({HCI_REASONS.get(drop, 'bilinmeyen HCI nedeni')})",
        f"Oturumsuz kesme: açılıştan beri {cuts}; sonuncusu: {LINK_CUTS.get(f[3], f[3])}",
        f"Yayın onarımı (120 sn'de bir, bağlı değilken): {repairs}; denetleyiciden farklı sonuç: {odd}"
        + (f" (son onarım: kapatma 0x{nd:02X}, açma 0x{sd:02X})" if repairs else ""),
        f"Şu an: {conn}" + (f", kural: {LINK_RULES.get(f[11], f[11])}, sayaç {secs} sn" if f[9] == "1" else ""),
        f"Yayın: {'açık' if f[12] == '1' else 'kapalı'}, kademe {({'0': 'hızlı (80-100 ms)', '1': '~1 sn', '2': '~2,5 sn'}).get(f[13], f[13])}",
    ]
    if len(f) > 14:
        lines.append(f"Kesilen yabancı bağlantı (kaçmış bağlanma olayı ya da ikinci merkez): {f[14]}")
    if len(f) > 15 and re.fullmatch(r"[0-9a-f]{12}", f[15]):     # dev18: rastgele-statik adres, en anlamlı bayt önce
        a = f[15]
        lines.append(f"Bluetooth adresi: {':'.join(a[i:i + 2] for i in range(0, 12, 2)).upper()} (betikler için: {a})")
    return lines


async def run_map(w: Watch, path: Path):
    data = json.loads(path.read_text()) if path.exists() else {}
    print("Her adımda camda yanan parçayı yaz. Örnek adlar: 'saat-onlar a', 'iki nokta', 'LAP', 'PM'.")
    print("Boş Enter: hiçbir şey yanmıyor.  g: geri al.  q: kaydet ve çık.\n")
    keys = [(c, s) for c in range(3) for s in range(32)]
    i = next((k for k, (c, s) in enumerate(keys) if f"{c}/{s}" not in data), len(keys))
    while i < len(keys):
        c, s = keys[i]
        await w.cmd(bytes([ord("L"), c, s]))
        ans = (await asyncio.to_thread(input, f"COM{c} SEG{s:<2} ({i + 1}/{len(keys)}) > ")).strip()
        if ans == "q":
            break
        if ans == "g":
            i = max(i - 1, 0)
            data.pop(f"{keys[i][0]}/{keys[i][1]}", None)
            continue
        data[f"{c}/{s}"] = ans
        path.write_text(json.dumps(data, ensure_ascii=False, indent=1) + "\n")
        i += 1
    await w.cmd(bytes([ord("L"), 0xFF]))
    lit = sum(1 for v in data.values() if v)
    print(f"\n{len(data)}/{len(keys)} çift yazıldı, {lit} tanesi bir parça yakıyor. Dosya: {path}")


async def send_ticket(w: Watch, ticket: bytes) -> str:
    """'U' + bilet. Eski yolda 18 baytlık parçalarla ('+' ara parça, '=' son parça); oturumda tek mühürlü düz metin.
    İmza doğrulaması birkaç saniye sürer. Cevap kaybolabilir: saat bileti kabul edip güncelleme moduna geçmiş
    olabilir, bu yüzden burada durulmaz ("" döner)."""
    return await w.long_cmd(b"U" + ticket, timeout=TICKET_TIMEOUT, must=False)


MOD_STATE = {"1": "çalışıyor", "2": "çöktüğü için kapalı", "3": "bozuk (flash kayıtla uyuşmuyor)"}
MOD_NAMES = {0: "PL telefonu bul", 1: "2F iki adımlı kod", 2: "Ht istek", 3: "HA Home Assistant", 4: "8 karar topu"}


def parse_module_page(r: str) -> tuple[dict[int, tuple[str, int, int]], int | None]:
    """Bir 'Y' 'L' sayfası -> ({yuva: (durum, zaman, uid)}, sonraki yuva ya da None).
    dev18: "Y|yuva:durum:zaman8hex:uid8hex:o|y|…" ve kesilince sonda "|+N"; dev17 ve öncesi: "Y|yuva:durum:zaman" (onluk,
    uid yok, sayfa yok). "U<yuva>[W]" yükleme işareti atlanır."""
    if not r.startswith("Y"):
        raise ValueError(f"beklenmeyen cevap (çekirdek 0.2 değil mi?): {r}")
    out, nxt = {}, None
    for e in r.split("|")[1:]:
        if not e or e.startswith("U"):
            continue
        if e.startswith("+"):
            nxt = int(e[1:])
            continue
        f = e.split(":")
        if len(f) == 3:
            out[int(f[0])] = (f[1], int(f[2]), 0)
        elif len(f) == 5:
            out[int(f[0])] = (f[1], int(f[2], 16), int(f[3], 16))
        else:
            raise ValueError(f"bozuk modül girdisi: {e}")
    return out, nxt


def parse_module_marker(r: str) -> tuple[int | None, bool]:
    """'Y' 'L' sayfasındaki yükleme işareti: ("U<yuva>" -> yuva, sonunda "W" varsa onay bekleniyor). Yoksa (None, False)."""
    for e in r.split("|")[1:]:
        if e.startswith("U") and e[1:].rstrip("W").isdigit():
            return int(e[1:].rstrip("W")), e.endswith("W")
    return None, False


async def module_pages(w: Watch) -> tuple[dict[int, tuple[str, int, int]], int | None, bool]:
    """Bütün sayfalar (en çok 16 yuva; sonsuz döngüye karşı en çok 4 sayfa). Döner: (yuvalar, yükleme işareti yuvası, onay bekleniyor).
    Yuva değeri: (durum, imza zamanı, uid; eski biçimde 0). Yükleme işareti ve W yalnız son sayfadadır: ilk sayfaya bakmak kaçırır."""
    out, start, up, wait = {}, None, None, False
    for _ in range(4):
        r = await w.cmd(b"YL" if start is None else b"YL" + bytes([start]))
        try:
            page, nxt = parse_module_page(r)
        except ValueError as e:
            sys.exit(str(e))
        out.update(page)
        u, wt = parse_module_marker(r)
        if u is not None:
            up, wait = u, wt
        if nxt is None or not (0 < nxt < 16) or (start is not None and nxt <= start):
            return out, up, wait
        start = nxt
    return out, up, wait


async def module_list(w: Watch) -> dict[int, tuple[str, int, int]]:
    return (await module_pages(w))[0]


async def approval_waiting(w: Watch, slot: int) -> bool:
    """Saat bu yuvaya kurulum için onay bekliyor mu (bütün sayfalar okunur)."""
    _, up, wait = await module_pages(w)
    return up == slot and wait


async def module_info(w: Watch, slot: int) -> str:
    """'Y' 'I' (dev20): yuvanın kaydı ve başlığı. Ham cevabı döner."""
    return await w.cmd(bytes([ord("Y"), ord("I"), slot]))


def module_info_text(r: str) -> str:
    if not r.startswith("YI|"):
        if r == "ERR YI":
            return "Yuva boş ya da kayıt okunamadı"
        return "Bu saat 'Y' 'I' bilmiyor (dev20'den eski)" if r.startswith("ERR Y") else f"Beklenmeyen cevap: {r}"
    f = r.split("|")
    if len(f) != 7:
        return f"Bozuk cevap: {r}"
    _, slot, name, tag, size, flags, who = f
    return (f"Yuva {slot}: {'bizim imzalı' if who == 'o' else 'yabancı'} modül, {size} bayt\n"
            f"  başlık adı (36..39. bayt): {name}\n  bayraklar: {flags}\n  yazar etiketi: {'yok (bizim)' if tag == '-' else tag}")


BUSY_COOL = "Saatte L'ye basıldığı için saat 1 dakika yeni mod kabul etmez"


def module_label(name_hex: str) -> str | None:
    """'Y' 'I' başlık adı (8 onaltılık) -> etiket: baştan [0-9A-Za-z], 0 bayta ya da boşluğa kadar. Bozuksa None."""
    try:
        raw = bytes.fromhex(name_hex)
    except ValueError:
        return None
    out = ""
    for b in raw:
        if b in (0, 0x20):
            break
        c = chr(b)
        if not (c.isascii() and c.isalnum()):
            return None
        out += c
    return out or None


def module_name(slot: int, info: str) -> str:
    """'modules' satırındaki ad: yabancı mod "*etiket (yabancı)"; bizim mod MOD_NAMES'ten (etiketin ilk sözcüğüyle, bulunmazsa
    yuvadan). 'Y' 'I' bilinmiyorsa (dev20'den eski) ya da cevap bozuksa yuvadan."""
    f = info.split("|")
    if len(f) != 7 or f[0] != "YI":
        return MOD_NAMES.get(slot, "?")
    label = module_label(f[2])
    if f[6] == "y":
        return f"*{label} (yabancı)" if label else "yabancı"
    for name in MOD_NAMES.values():
        if label and name.split()[0] == label:
            return name
    return MOD_NAMES.get(slot, "?")


def ticket_refusal(r: str) -> str:
    """'Y' 'T' reddinin okunur metni. dev23: "ERR Y BUSY <sn>" kısa L'den sonraki engel (kalan saniye), "ERR Y BUSY W" başka bir
    kurulum onay ya da kurulum bekliyor; yalın "ERR Y BUSY" (dev22 ve öncesi) ikisinden biri."""
    if r.startswith("ERR Y BUSY "):
        rest = r[len("ERR Y BUSY "):]
        if rest == "W":
            return f"Saat bileti kabul etmedi ({r}): saatte başka bir kurulum onay bekliyor ya da sürüyor; o bitince yeniden dene"
        if rest.isdigit():
            return f"Saat bileti kabul etmedi ({r}): {BUSY_COOL}; yaklaşık {int(rest)} sn sonra yeniden dene"
    if r == "ERR Y BUSY":
        return f"Saat bileti kabul etmedi ({r}): {BUSY_COOL} ya da başka bir kurulum bekliyor; biraz sonra yeniden dene"
    return f"Saat bileti kabul etmedi: {r}"


def day_lang_name(v: int) -> str:
    """'G' cevabındaki gün adı dili (0 TR, 1 EN, 2 DE)."""
    return ("TR", "EN", "DE")[v] if 0 <= v < 3 else f"? ({v})"


LIGHT_SECS = (1, 2, 3, 5)
LIGHT_COLORS = ("yeşil", "mavi", "kırmızı", "sarı", "turkuaz", "mor", "beyaz")          # çekirdek sırası (core/light.h)
_LIGHT_ASCII = {"yesil": 0, "mavi": 1, "kirmizi": 2, "sari": 3, "turkuaz": 4, "mor": 5, "beyaz": 6}
LIGHT_OLD = "Saat ışık ayarını bilmiyor (dev22'den eski)"


def light_args(args: list[str]) -> tuple[int, int]:
    """probe.py light SN RENK -> (süre indeksi 0..3, renk indeksi 0..6). SN 1, 2, 3 ya da 5; renk adı Türkçe harfli ya da harfsiz."""
    usage = "kullanım: light [SN RENK]  (SN: 1, 2, 3, 5; RENK: yesil, mavi, kirmizi, sari, turkuaz, mor, beyaz)"
    if len(args) != 2:
        raise ValueError(usage)
    if args[0] not in ("1", "2", "3", "5"):
        raise ValueError(f"süre 1, 2, 3 ya da 5 sn olabilir: {args[0]}\n{usage}")
    name = args[1].replace("İ", "i").lower().replace("ş", "s").replace("ı", "i").replace("ü", "u").replace("ö", "o").replace("ç", "c").replace("ğ", "g")
    if name not in _LIGHT_ASCII:
        raise ValueError(f"bilinmeyen renk: {args[1]}\n{usage}")
    return LIGHT_SECS.index(int(args[0])), _LIGHT_ASCII[name]


def light_text(reply: str) -> str:
    """'G' 'L' cevabı: "GL|<süre 0..3>|<renk 0..6>" -> okunur satır. Eski saat bugünkü "G|..." ayar satırını döner."""
    if reply.startswith("G|"):
        return LIGHT_OLD
    f = reply.split("|")
    if len(f) != 3 or f[0] != "GL" or not (f[1].isascii() and f[1].isdigit() and f[2].isascii() and f[2].isdigit()):
        raise ValueError(f"Bozuk cevap: {reply}")
    d, c = int(f[1]), int(f[2])
    if d >= len(LIGHT_SECS) or c >= len(LIGHT_COLORS):
        raise ValueError(f"Bozuk cevap: {reply}")
    return f"Işık: {LIGHT_SECS[d]} sn, {LIGHT_COLORS[c]}"


async def light_command(w, args: list[str], out=print) -> None:
    """light: argümansız okur ('G' 'L'); SN RENK ile önce yazar ('E' 'L'), "OK EL" değilse çıkar, sonra okuyup yazar."""
    want = light_args(args) if args else None
    if want is not None:
        r = await w.cmd(b"EL" + bytes(want))
        if r != "OK EL":
            sys.exit(f"Saat ışık ayarını kabul etmedi: {r}" + (" (dev22'den eski saat 'E' 'L' bilmez)" if r.startswith("ERR E") and r != "ERR EL" else ""))
        out(r)
    out(light_text(await w.cmd(b"GL")))


STEPS_OLD = "Bu saat adım sayarı bilmiyor (dev21 gerekir)"


def parse_steps(r: str) -> dict | None:
    """'A' 'S' cevabı (dev21): "AS|açık|yabancı|bugün|toplam|ham|gün|çip". dev20 'A' 'S'yi tanımaz, ivmeölçer durum satırını
    ("A|…") döner: None. Başka her biçim ValueError."""
    if r.startswith("A|"):
        return None
    f = r.split("|")
    if len(f) != 8 or f[0] != "AS" or not all(x.isdigit() for x in f[1:]):
        raise ValueError(f"beklenmeyen cevap: {r}")
    on, foreign, today, total, raw, day, chip = (int(x) for x in f[1:])
    if on > 1 or foreign > 1 or chip > 1 or raw > 0xFFFF or day > 0xFFFF:
        raise ValueError(f"beklenmeyen cevap: {r}")
    return {"on": on == 1, "foreign": foreign == 1, "today": today, "total": total, "raw": raw, "day": day, "chip": chip == 1}


def steps_date(day: int) -> str | None:
    """Çekirdeğin günü (2000'den gün + 1, core/steps.h steps_day); 0 bilinmiyor."""
    if not day:
        return None
    import datetime
    return (datetime.date(2000, 1, 1) + datetime.timedelta(days=day - 1)).strftime("%d.%m.%Y")


def steps_text(st: dict | None) -> str:
    if st is None:
        return STEPS_OLD
    lines = [f"Adım sayar: {'açık' if st['on'] else 'KAPALI'}; "
             f"{'başka yazarların modları okuyabilir' if st['foreign'] else 'başka yazarların modları okuyamaz'}; "
             f"çip: {'çalışıyor' if st['chip'] else 'çalışmıyor (ivmeölçer yok ya da adım sayar kapalı)'}",
             f"Bugün: {st['today']} adım (gün: {steps_date(st['day']) or 'bilinmiyor, saat kurulu değil'})",
             f"Çekirdeğin toplamı: {st['total']} adım; çipin sayacı (son okuma): {st['raw']}"]
    return "\n".join(lines)


def steps_args(args: list[str]) -> tuple[str | None, bool | None]:
    """probe.py steps [on|off|foreign on|foreign off] -> (None, None) okuma, ("on"|"foreign", değer)."""
    vals = {"on": True, "off": False}
    if not args:
        return None, None
    if len(args) == 1 and args[0] in vals:
        return "on", vals[args[0]]
    if len(args) == 2 and args[0] == "foreign" and args[1] in vals:
        return "foreign", vals[args[1]]
    raise ValueError("kullanım: steps [on|off|foreign on|foreign off]")


def steps_flag_byte(cur: dict, what: str, value: bool) -> int:
    """'A' 'S' bayrak baytı: bit 0 açık, bit 1 yabancı okuyabilir; öbür bit olduğu gibi kalır."""
    on, foreign = cur["on"], cur["foreign"]
    if what == "on":
        on = value
    else:
        foreign = value
    return (1 if on else 0) | (2 if foreign else 0)


async def steps_command(w, args: list[str], out=print) -> None:
    """Okur; ayar istenmişse önce bugünkü bayrakları okuyup yalnız istenen biti değiştirir, sonra yeniden okur."""
    what, value = steps_args(args)
    st = parse_steps(await w.cmd(b"AS"))
    if st is None or what is None:
        out(steps_text(st))
        return
    r = await w.cmd(b"AS" + bytes([steps_flag_byte(st, what, value)]))
    out(f"Saatin cevabı: {r}")
    if r != "OK AS":
        out("Ayar değişmedi (bilinmeyen bit ya da depo yazılamadı).")
        return
    out(steps_text(parse_steps(await w.cmd(b"AS"))))


SETTINGS_OLD_G = "Bu saat 'Y' 'G' bilmiyor (dev21 gerekir)"
SETTINGS_OLD_S = "Bu saat 'Y' 'S' bilmiyor (dev21 gerekir)"
SETTINGS_USAGE = "kullanım: module-settings YUVA [ONALTILIK|-] (ONALTILIK en çok 60 bayt; - anahtarı siler)"
SETTINGS_REPLIES = {
    "OK YS": "yazıldı; modül çalışıyorsa MOD_EV_CONFIG alır (ana döngüde, bir kez)",
    "OK YS =": "aynı değer zaten saatte; yazılmadı, hak harcanmadı",
    "ERR YS BUSY": "yuvanın ayar yazma hakkı bitti (art arda 8, sonra 10 dakikada bir); birazdan yeniden dene",
    "ERR YS FULL": "modülün depo kotası (256 bayt) ya da yabancı modüllerin ortak payı dolu",
    "ERR YS": "yazılmadı: yuva boş, bizim modül, bozuk yuva, değer 60 bayttan uzun ya da saat modül onayı/yüklemesi bekliyor",
    "ERR Y STORE": "saatin kalıcı deposu açılamadı ya da yazılamadı",
}


class SettingsOld(Exception):
    """Saat 'Y' 'G' / 'Y' 'S' bilmiyor (dev20 ve öncesi: "ERR Y")."""


class SettingsRefused(Exception):
    """Saat okumayı reddetti ("ERR YG", "ERR Y STORE")."""


def settings_hex(h: str | None) -> bytes | None:
    """Komut satırındaki değer: None okuma, "-" ya da "" silme (b""), yoksa onaltılık (boşluk serbest, en çok 60 bayt)."""
    if h is None:
        return None
    h = h.replace(" ", "")
    if h in ("", "-"):
        return b""
    if len(h) % 2 or not re.fullmatch(r"[0-9A-Fa-f]+", h) or len(h) // 2 > MM.SETTINGS_STORE_MAX:
        raise ValueError(SETTINGS_USAGE)
    return bytes.fromhex(h)


def settings_get_cmd(slot: int) -> bytes:
    return bytes([ord("Y"), ord("G"), slot])


def settings_set_cmd(slot: int, data: bytes) -> bytes:
    return bytes([ord("Y"), ord("S"), slot]) + data


def parse_settings_get(r: str, slot: int) -> bytes | None:
    """'Y' 'G' cevabı (dev21): "YG|<yuva>|<onaltılık>" ya da "YG|<yuva>|-" (anahtar yok: None). "ERR Y" (dev20) SettingsOld;
    "ERR YG" ve "ERR Y STORE" SettingsRefused; başka her biçim ValueError."""
    if r == "ERR Y":
        raise SettingsOld(SETTINGS_OLD_G)
    if r == "ERR YG":
        raise SettingsRefused("Saat okumadı: yuva boş, bizim modül ya da bozuk yuva (ayarlar yalnız yabancı modülde)")
    if r == "ERR Y STORE":
        raise SettingsRefused("Saat okumadı: kalıcı depo açılamadı")
    f = r.split("|")
    if len(f) != 3 or f[0] != "YG" or f[1] != str(slot):
        raise ValueError(f"beklenmeyen cevap: {r}")
    if f[2] == "-":
        return None
    v = f[2]
    if not v or len(v) % 2 or not re.fullmatch(r"[0-9A-Fa-f]+", v) or len(v) // 2 > MM.SETTINGS_STORE_MAX:
        raise ValueError(f"beklenmeyen cevap: {r}")
    return bytes.fromhex(v)


def settings_reply_text(r: str) -> str:
    return SETTINGS_REPLIES.get(r, f"Beklenmeyen cevap: {r}")


_SET_TYPE_NAMES = {v: k for k, v in MM.SETTING_TYPES.items()}


def settings_text(slot: int, data: bytes | None) -> str:
    """Okunan değerin şemasız çözümü (modmanifest.setting_fields; modülün sdk/settings.h'si de aynısını okur)."""
    if data is None:
        return f"Yuva {slot}: ayar yok (modül varsayılanlarını kullanır)"
    lines = [f"Yuva {slot}: {data.hex()} ({len(data)} bayt)"]
    f = MM.setting_fields(data)
    if f is None:
        lines.append("  BOZUK: ayar kodlamasına uymuyor; modül bütün alanlarda varsayılanı kullanır")
    elif not f:
        lines.append("  alan yok (modül varsayılanlarını kullanır)")
    else:
        lines += [f"  alan {sid} ({_SET_TYPE_NAMES[t]}): {v}" for sid, (t, v) in sorted(f.items())]
    return "\n".join(lines)


async def settings_command(w, slot: int, data: bytes | None, out=print) -> None:
    """Okur ('Y' 'G'); data verilmişse (b"": sil) 'Y' 'S' gönderir ve başarıda yeniden okur. dev20'ye 'Y' 'S' gitmez."""
    try:
        cur = parse_settings_get(await w.cmd(settings_get_cmd(slot)), slot)
        known = True
    except SettingsOld:
        out(SETTINGS_OLD_G if data is None else SETTINGS_OLD_S)
        return
    except SettingsRefused as e:
        if data is None:
            out(str(e))
            return
        known = False                                     # yazmayı yine dene: kararı (ve cevabı) çekirdek verir
    if data is None:
        out(settings_text(slot, cur))
        return
    if known:
        out("Önce: " + settings_text(slot, cur))
    if data and MM.setting_fields(data) is None:
        out("Uyarı: değer ayar kodlamasına uymuyor; yazılırsa modül bütün alanlarda varsayılanı kullanır.")
    r = await w.cmd(settings_set_cmd(slot, data))
    out(f"Saatin cevabı: {r} ({settings_reply_text(r)})")
    if r.startswith("OK YS"):
        try:
            out("Şimdi: " + settings_text(slot, parse_settings_get(await w.cmd(settings_get_cmd(slot)), slot)))
        except (SettingsOld, SettingsRefused, ValueError) as e:
            out(f"Yeniden okunamadı: {e}")


def split_romod(data: bytes) -> tuple[bytes, bytes]:
    """.romod = bilet + görüntü. Bilet 112 bayt (ROM1, bizim) ya da 144 bayt (ROM2, açık: yazar anahtarı içinde)."""
    tl = 144 if data[:4] == b"ROM2" else 112
    ticket, rom = data[:tl], data[tl:]
    if ticket[:4] not in (b"ROM1", b"ROM2") or len(ticket) != tl or len(rom) != int.from_bytes(ticket[12:16], "little"):
        raise ValueError(".romod değil")
    return ticket, rom


def waiting_approval(reply: str, slot: int) -> bool:
    """'Y' 'L' cevabında "U<yuva>W": saat bu yuvaya kurulum için kısa A'yı bekliyor."""
    return f"U{slot}W" in reply.split("|")[1:]


def print_fingerprint(ticket: bytes, first: bool = False) -> None:
    """Açık bilette yazar anahtarının parmak izi ve saatteki onay yönergesi. first: dev22 sırası (önce onay, veri sonra)."""
    import sign
    print(f"Yabancı modül. Yazar parmak izi: {sign.fingerprint_text(ticket[48:80])}")
    if first:
        print("Saatte aynısını gör (iki yarı 2 sn'de bir değişir): kısa A gönderimi başlatır, kısa L iptal eder, 30 sn sonra "
              "kendiliğinden iptal; iptalde saate hiçbir şey gönderilmez.")
    else:
        print("Saatte aynısını gör (iki yarı 2 sn'de bir değişir): kısa A kurar, kısa L iptal eder, 30 sn sonra kendiliğinden iptal.")


async def approve_first(w: Watch, ticket: bytes, target: int) -> None:
    """dev22 sırası: 'Y' 'T' "OK YT ONAY" sonrası, veri göndermeden önce saatte onayı bekler. Liste işareti: "U<yuva>W" saat A'yı
    bekliyor (sürer), "U<yuva>" onaylandı (döner), başka (işaret yok: kısa L ya da süre) saate hiçbir şey gönderilmeden çıkar.
    En çok 40 sn, 0,5 sn'de bir (saat 30 sn'de kendisi iptal eder)."""
    print_fingerprint(ticket, first=True)
    for _ in range(80):
        await asyncio.sleep(0.5)
        _, up, wait = await module_pages(w)
        if up == target and wait:
            continue
        if up == target:
            return
        sys.exit("Saatte iptal edildi ya da 30 sn doldu: saate hiçbir şey gönderilmedi")
    sys.exit("Saat 40 sn sonra hâlâ onay bekliyor (30 sn'de iptal etmeliydi): saate hiçbir şey gönderilmedi")


async def module_upload(w: Watch, path: Path, slot: int | None = None):
    try:
        ticket, rom = split_romod(path.read_bytes())
    except ValueError:
        sys.exit(f"{path.name}: .romod değil")
    mid, when = ticket[4], int.from_bytes(ticket[8:12], "little") & 0x7FFFFFFF
    # --slot verilirse bilet + hedef yuva (yalnız API 2); verilmezse yalnız bilet (yuva = bilet kimliği).
    cmd = b"YT" + ticket + (bytes([slot]) if slot is not None else b"")
    target = mid if slot is None else slot
    r = await w.long_cmd(cmd, timeout=20)                # eski yolda 18 baytlık parçalar, oturumda tek mühürlü komut
    approved = r == "OK YT ONAY"                         # dev22 açık bilet: önce saatte onay, veri sonra
    if r != "OK YT" and not approved:
        sys.exit(ticket_refusal(r))
    if approved:
        await approve_first(w, ticket, target)
    # Oturumda her 'Y' 'D' çerçevesi (21 bayt ek) mümkünse tek yazmaya sığsın; MTU çok küçükse çerçeve yine bölünür.
    step = max(16, min(176, (w.piece_size() - 21 if w.sess is not None else w.c.mtu_size - 3) - 4))
    for off in range(0, len(rom), step):
        chunk = rom[off:off + step]
        r = await w.cmd(b"YD" + off.to_bytes(2, "big") + chunk)
        if r != f"OK YD {off + len(chunk)}":
            sys.exit(f"{off}. baytta durdu: {r}")
        print(f"  {off + len(chunk)} / {len(rom)} bayt", end="\r", flush=True)
    r = await w.cmd(b"YF")
    print()
    if approved:
        if r != "OK YF":                                 # onaylı yolda yalnız "OK YF" (görüntü denetimleri 'Y' 'F'de)
            sys.exit(f"Saat görüntüyü kabul etmedi, hiçbir şey kurulmadı: {r}")
    elif r == "OK YF ONAY":                              # dev21 ve öncesi: onay veriden sonra
        print_fingerprint(ticket)
        for _ in range(80):                              # en çok 40 sn
            await asyncio.sleep(0.5)
            if not await approval_waiting(w, target):
                break
        else:
            sys.exit("Saat 40 sn sonra hâlâ onay bekliyor (30 sn'de iptal etmeliydi)")
    elif r != "OK YF":
        sys.exit(f"Saat görüntüyü kabul etmedi: {r}")
    for _ in range(20):
        mods = await module_list(w)
        if target in mods and mods[target][1] == when:
            st = mods[target][0]
            print(f"Yuva {target}, modül {mid} ({MOD_NAMES.get(mid, '?') if ticket[:4] == b'ROM1' else 'yabancı'}): {MOD_STATE.get(st, st)}")
            return
        await asyncio.sleep(0.5)
    if approved:
        sys.exit("Saat görüntüyü aldı ama liste 10 sn içinde kurulu göstermedi: yazma başarısız olmuş olabilir ('modules' ile bak)")
    sys.exit("Kurulmadı: saatte iptal edildi, 30 sn doldu ya da yazma başarısız ('modules' ile bak)")


async def main_async(a):
    if a.cmd == "update":
        import ollee_ota
        import sign
        image = a.bin.read_bytes()
        problems = ollee_ota.check_image(image)
        if problems:
            sys.exit("İmaj kontrolü başarısız:\n  - " + "\n  - ".join(problems))
        tpath = a.bin.with_name(a.bin.name + ".ticket")
        if not tpath.exists():
            sys.exit(f"Bilet yok: {tpath.name}. Önce: sign.py sign {a.bin}")
        a.ticket = tpath.read_bytes()
        bad = sign.check_ticket(a.ticket, image, sign.public_from_header())
        if bad:
            sys.exit("Bilet bu görüntüye uymuyor, gönderilmedi: " + "; ".join(bad))
    elif a.cmd == "ticket":
        a.ticket = a.file.read_bytes()
    elif a.cmd == "steps":
        try:
            steps_args(a.args)                             # yanlış kullanım saate bağlanmadan
        except ValueError as e:
            sys.exit(str(e))
    elif a.cmd == "light":
        try:
            if a.args:
                light_args(a.args)                         # yanlış kullanım saate bağlanmadan
        except ValueError as e:
            sys.exit(str(e))
    elif a.cmd == "module-settings":
        try:
            a.settings = settings_hex(a.hex)               # yanlış değer saate bağlanmadan
        except ValueError as e:
            sys.exit(str(e))
    store = PeerStore(a.peers)
    if a.cmd == "forget" and a.wid is not None:
        if not a.local:
            sys.exit("--wid yalnız --local ile kullanılır (saate bağlanmadan yerel kaydı siler).")
        try:
            wid = bytes.fromhex(a.wid)
        except ValueError:
            wid = b""
        if len(wid) != 8:
            sys.exit("--wid 16 onaltılık hane olmalı.")
        print(f"Yerel kayıt {'silindi' if store.remove(wid) else 'zaten yok'} ({wid.hex()}).")
        return
    print(f"{NAME} aranıyor…")
    log = LOG
    log(f"komut {a.cmd}: tarama")
    # macOS eski adı önbellekten verebilir: yayındaki ada da bak
    dev = await BleakScanner.find_device_by_filter(lambda d, adv: bool({NAME} & {d.name, adv.local_name}), timeout=SCAN_TIMEOUT)
    if not dev:
        log("bulunamadı")
        sys.exit(f"{NAME} bulunamadı. Test firmware'i yüklü ve saat yakında mı?")
    addr = getattr(dev, "address", str(dev))
    holder: list[Watch] = []

    def lost_cb(client) -> None:                       # bleak'in disconnected_callback'i
        if holder:
            holder[0].on_disconnect(client)

    async def connector(end: float):
        """Yeniden bağlanma (pair'in pencere beklemesi): aynı adresi tarar, bağlanır. Tarama ve bağlanma süresi end'e
        (döngü zamanı) kadar: toplam bekleme WINDOW_MAX'ı aşmaz."""
        loop = asyncio.get_running_loop()
        left = min(SCAN_TIMEOUT, end - loop.time())
        if left <= 0.1:
            return None
        d = await BleakScanner.find_device_by_filter(lambda d_, _adv: getattr(d_, "address", None) == addr, timeout=left)
        if d is None:
            log("yeniden tarama: bulunamadı")
            return None
        left = min(CONNECT_TIMEOUT, end - loop.time())
        if left <= 0.1:
            return None
        nc = BleakClient(d, timeout=left, disconnected_callback=lost_cb)
        log(f"bağlanıyor {addr}")
        await nc.connect()
        log(f"bağlandı {addr} (MTU {getattr(nc, 'mtu_size', '?')})")
        return nc

    log(f"bulundu {addr}; bağlanıyor")
    try:
        c = BleakClient(dev, timeout=CONNECT_TIMEOUT, disconnected_callback=lost_cb)
        await c.connect()
    except (BleakError, asyncio.TimeoutError) as e:
        log(f"bağlanılamadı: {type(e).__name__}: {e}")
        raise LinkError(f"Saate bağlanılamadı ({type(e).__name__}: {e or 'süre doldu'}). Saat yakında, Bluetooth'u açık "
                        "(LAP yanıp sönüyorsa başka bir cihaz bağlı) mı?") from None
    log(f"bağlandı {addr} (MTU {getattr(c, 'mtu_size', '?')})")
    w = Watch(c, store, allow_open=a.open, log=log)
    w.connector = connector
    holder.append(w)
    try:
        await w.start()
        if a.cmd == "pair":                                # eski çekirdekte ilk yazma macOS eşleşmesini başlatır
            print("Eski çekirdekte (dev15) saat 'bL' ve 6 haneli kod gösterir: macOS'un açtığı pencereye o kodu gir (60 sn).\n"
                  "dev16 ve sonrasında kod burada sorulur.")
        try:
            await w.begin(a.cmd, plain=getattr(a, "plain", False))
        except ProbeError as e:
            if a.cmd == "forget" and a.local and w.wid is not None:   # yalnız açık istekle
                print(e)
                print(f"Yerel kayıt {'silindi' if store.remove(w.wid) else 'zaten yok'} (--local, {w.wid.hex()}).")
                return
            raise
        if a.cmd == "info":
            print(await w.cmd(b"S"))
            print("\n".join(decode_info(await w.cmd(b"I"))))
        elif a.cmd == "i2c":
            r = await w.cmd(b"C", 20)
            print("Cevap veren adresler:", r[2:] or "yok")
            r = await w.cmd(bytes([ord("R"), 0x18, 0x0F, 1]))
            if r.startswith("R|"):
                v = int(r.split("|")[3], 16)
                print(f"0x18 WHO_AM_I (0x0F) = 0x{v:02X} -> {I2C_IDS.get(v, 'bilinmeyen çip')}")
            else:
                print("0x18 okunamadı:", r)
        elif a.cmd == "read":
            print(await w.cmd(bytes([ord("R"), int(a.addr, 16), int(a.reg, 16), a.n])))
        elif a.cmd == "seg":
            print(await w.cmd(bytes([ord("L"), a.com, a.seg])))
        elif a.cmd in ("all", "none"):
            print(await w.cmd(bytes([ord("L"), 0xFF if a.cmd == "all" else 0xFE])))
        elif a.cmd == "text":
            print(await w.cmd(b"T" + a.text[:10].ljust(10).encode("ascii")))
        elif a.cmd == "extra":
            print(await w.cmd(bytes([ord("X"), a.k])))
        elif a.cmd == "pair" and w.hello is not None:
            await pair(w)
        elif a.cmd == "pair":                              # eski yol (dev15): Bluetooth eşleşmesi (yönerge yukarıda)
            print("Cevap:", await w.cmd(b"S", timeout=90))
        elif a.cmd == "forget":
            await forget(w, a.local)
        elif a.cmd == "flashmap":
            first, pages = 0x27, ""
            while True:
                f = (await w.cmd(bytes([ord("F"), first + len(pages)]), timeout=15)).split("|")
                if len(f) != 3 or f[0] != "F" or not f[2]:
                    break
                pages += f[2]
            print(f"Sayfa 0x{first:02X}..0x{first + len(pages) - 1:02X}, '#' dolu, '.' boş:")
            for i in range(0, len(pages), 32):
                print(f"  0x{0x08000000 + (first + i) * 4096:08X}  {pages[i:i + 32]}")
            print("Dolu sayfalar:", ", ".join(f"0x{0x08000000 + (first + i) * 4096:08X}" for i, c in enumerate(pages) if c == "#") or "yok")
        elif a.cmd in ("store", "compact"):
            r = (await w.cmd(b"KC" if a.cmd == "compact" else b"K")).split("|")
            if a.cmd == "compact":
                await asyncio.sleep(2)
                r = (await w.cmd(b"K")).split("|")
            if len(r) == 5 and r[0] == "K":
                print(f"Kalıcı depo: {'çalışıyor' if r[1] == '1' else 'AÇILMADI'}, {r[2]} / 4096 bayt dolu, {r[3]} sıkıştırma, {r[4]} hata")
            else:
                print("beklenmeyen cevap:", "|".join(r))
        elif a.cmd == "lostnum":
            print(await w.cmd(b"N" + a.number.encode("ascii")))
        elif a.cmd == "accel":
            r = (await w.cmd(b"A")).split("|")
            if len(r) == 7 and r[0] == "A":
                pins = int(r[2]); dead = int(r[3])
                print(f"İvmeölçer: {'çalışıyor' if r[1] == '1' else 'KAPALI'}; PA5={pins & 1} PA12={pins >> 1 & 1}; yok sayılan hat: {dead or 'yok'}")
                print(f"Sayılan vuruş: {r[4]}; son tanınan dizi: {r[5] if r[5] != '0' else 'yok'}; Bluetooth anahtarı: {'açık' if r[6] == '1' else 'kapalı'}")
            else:
                print("beklenmeyen cevap:", "|".join(r))
        elif a.cmd == "steps":
            try:
                await steps_command(w, a.args)
            except ValueError as e:
                sys.exit(str(e))
        elif a.cmd == "light":
            try:
                await light_command(w, a.args)
            except ValueError as e:
                sys.exit(str(e))
        elif a.cmd == "accel-read":
            r = (await w.cmd(bytes([ord("A"), ord("R"), int(a.reg, 16), a.n]))).split("|")
            print(" ".join(f"{int(v):02X}" for v in r[1:]) if r[0] == "AR" else "|".join(r))
        elif a.cmd == "accel-write":
            print(await w.cmd(bytes([ord("A"), ord("W"), int(a.reg, 16), int(a.val, 16)])))
        elif a.cmd == "battery":
            r = (await w.cmd(b"D")).split("|")
            st = (await w.cmd(b"S")).split("|")
            if len(r) == 8 and r[0] == "D":
                secs = int(r[6])
                print(f"Kalan gün: {r[1] if r[1] != '-1' else 'bilinmiyor'}; yüzde: %{r[2]}; dinlenmiş gerilim: {st[2]} mV")
                print(f"Defter: {int(r[3]) / 100:.2f} mAh kullanıldı ({int(r[4]) / 100:.2f} mAh takıldığında eksikti), kapasite {int(r[5]) / 100:.0f} mAh")
                print(f"Defterin yaşı: {secs // 86400} gün {secs % 86400 // 3600} sa {secs % 3600 // 60} dk; ortalama akım: {r[7]} µA (tahmin, ölçüm değil)")
            else:
                print("beklenmeyen cevap:", "|".join(r))
        elif a.cmd in ("settings", "settings-echo"):
            g = await w.cmd(b"G")
            f = g.split("|")
            if len(f) != 14 or f[0] != "G":
                sys.exit(f"beklenmeyen cevap (çekirdek 0.2 değil mi?): {g}")
            v = [int(x) for x in f[1:12]]
            names = {0: "Saat", 1: "AL", 2: "ST", 3: "00"}
            items = lambda h: [int(h[i:i + 2], 16) for i in range(0, len(h), 2)]
            show = lambda xs: " ".join(names.get(x, f"modül {x:02X}") for x in xs) or "boş"
            print(f"Alarm {v[0]:02d}:{v[1]:02d} {'açık' if v[2] else 'kapalı'}, çan {'açık' if v[3] else 'kapalı'}")
            print(f"Uyku: {['nO SLEP', '23-7', 'ALL'][v[4]]}, {[30, 60, 90, 120][v[5]]} sn; gün adı {day_lang_name(v[6])}; {'12' if v[7] else '24'} saat")
            print(f"Geri sayım {v[8]}:{v[9]:02d}:{v[10]:02d}")
            print(f"Ana menü: {show(items(f[12]))}; ikinci menü: {show(items(f[13]))}")
            if a.cmd == "settings-echo":
                m1, m2 = items(f[12]), items(f[13])
                print("E:", await w.cmd(bytes([ord("E"), *v])))
                print("O:", await w.cmd(bytes([ord("O"), len(m1), *m1, len(m2), *m2])))
                await asyncio.sleep(1.5)
                g2 = await w.cmd(b"G")
                print("Yeniden okunan aynı mı:", "evet" if g2 == g else f"HAYIR: {g2}")
        elif a.cmd == "menu":
            m1 = [int(x, 16) for x in a.main.split()]
            m2 = [int(x, 16) for x in a.second.split()]
            print(await w.cmd(bytes([ord("O"), len(m1), *m1, len(m2), *m2])))
        elif a.cmd == "modules":
            mods = await module_list(w)
            for i, (st, t, uid) in sorted(mods.items()):
                name = module_name(i, await module_info(w, i))       # dev20: 'Y' 'I' ad; eskisinde yuvadan
                u = f", uid {uid:08x}" if uid else ""
                print(f"{i}  {name:20s} {MOD_STATE.get(st, st)}, imza {datetime.datetime.fromtimestamp(t):%d.%m.%Y %H:%M}{u}")
            if not mods:
                print("Saatte modül yok.")
        elif a.cmd == "module-info":
            print(module_info_text(await module_info(w, a.id)))
        elif a.cmd == "module-upload":
            await module_upload(w, a.file, a.slot)
        elif a.cmd == "module-delete":
            print(await w.cmd(bytes([ord("Y"), ord("X"), a.id])))
        elif a.cmd == "module-enable":
            print(await w.cmd(bytes([ord("Y"), ord("E"), a.id])))
        elif a.cmd == "module-settings":
            try:
                await settings_command(w, a.id, a.settings)
            except ValueError as e:
                sys.exit(str(e))
        elif a.cmd == "module-send":
            print(await w.cmd(bytes([ord("J"), a.id]) + bytes.fromhex(a.hex)))
            r = await w.recv(5)
            print(f"Modülün cevabı: {r}" if r is not None else "Modül cevap göndermedi.")
        elif a.cmd == "raw":
            bits = bytearray(12)
            for w_ in a.wires:
                c_, s_ = (int(x) for x in w_.split("/"))
                if not (0 <= c_ < 3 and 0 <= s_ < 32):
                    sys.exit(f"geçersiz tel: {w_} (COM 0..2 / SEG 0..31)")
                i_ = c_ << 5 | s_
                bits[i_ >> 3] |= 1 << (i_ & 7)
            print(await w.cmd(bytes([ord("Q"), a.secs]) + bytes(bits)), f"- {a.secs} sn yalnız {' '.join(a.wires)} yanar.")
        elif a.cmd == "raw-off":
            print(await w.cmd(bytes([ord("Q"), 0])))
        elif a.cmd == "texts":
            r = await w.cmd(b"VL")
            f_ = r.split("|")
            if len(f_) != 2 or f_[0] != "V":
                sys.exit(f"beklenmeyen cevap: {r} (çekirdek 'V' bilmiyor olabilir: 0.2.0-dev4 ve üstü)")
            used = int(f_[1], 16)
            if not used:
                print("Saatte düzeltilmiş yazı yok.")
            for k in range(32):
                if used >> k & 1:
                    r = await w.cmd(bytes([ord("V"), ord("R"), k]))
                    f_ = r.split("|")
                    if len(f_) != 3 or not f_[2]:
                        print(f"{k:2d}  okunamadı: {r}")
                        continue
                    rec = bytes.fromhex(f_[2])
                    n_ = rec[2]
                    masks = [rec[3 + n_ + 2 * i] | rec[4 + n_ + 2 * i] << 8 for i in range(n_)]
                    print(f"{k:2d}  yer {rec[0]:02x}  hane {rec[1]}..{rec[1] + n_ - 1}  asıl {rec[3:3 + n_].decode()!r}  çizgiler {' '.join(f'{m:03x}' for m in masks)}")
        elif a.cmd == "text-set":
            print(await w.cmd(bytes([ord("V"), ord("W"), a.slot]) + bytes.fromhex(a.hex)))
        elif a.cmd == "text-del":
            print(await w.cmd(bytes([ord("V"), ord("X"), a.slot])))
        elif a.cmd == "owner":
            owner_print(await owner_read(w), w.sess is not None)
        elif a.cmd == "owner-set":
            await owner_set(w, {"name": a.name, "mail": a.mail, "tel": a.tel})
        elif a.cmd == "losttest":
            print(await w.cmd(b"W"), "- bağlantı kesildi; yaklaşık 20 sn sonra saat kayıp ekranına geçmeli.")
        elif a.cmd == "status":
            print(await w.cmd(b"S"))
            print("\n".join(decode_link(await w.cmd(b"B", must=False))))
        elif a.cmd == "time":
            n = datetime.datetime.now() + datetime.timedelta(seconds=1)
            print(await w.cmd(bytes([ord("T"), n.year % 100, n.month, n.day, n.hour, n.minute, n.second])), n.strftime("%d.%m.%Y %H:%M:%S"))
        elif a.cmd in ("update", "ticket"):
            reply = await send_ticket(w, a.ticket)
            print("Saatin cevabı:", reply)
            if a.cmd == "update" and reply == "":
                print("Bilete cevap gelmedi. Saat bileti kabul edip güncelleme moduna geçmiş olabilir: bootloader aranıyor.")
            elif a.cmd == "update" and reply != "OK U":
                sys.exit("Saat bileti kabul etmedi; yükleme yapılmadı.")
        elif a.cmd == "beep":
            print(await w.cmd(bytes([ord("Z"), a.hz >> 8, a.hz & 0xFF])))
        elif a.cmd == "map":
            await run_map(w, a.file)
        elif a.cmd == "update-mode":
            try:
                await w.c.write_gatt_char(NUS_RX, UPDATE_MODE, response=True)
            except Exception as e:
                print(f"(yazma onayı gelmedi: {e}; bu normal olabilir)")
            print("Doğrulamasız komut gönderildi. Yalnız test firmware'i ve resmi firmware kabul eder (STM_OTA görünür,\n"
                  "saatteki yazılım silinir); çekirdek yok sayar. Çekirdek için: probe.py update BIN")
    except ProbeError as e:
        log(f"hata: {e}")
        raise
    except SystemExit:
        log("komut hata ile bitti")                        # ileti yazılmaz: şifreli cevabın içeriğini taşıyabilir
        raise
    finally:
        await w.disconnect()                               # yeniden bağlanıldıysa yeni istemci de kapanır

    if a.cmd == "update":                                  # saat bileti kabul etti: şimdi bootloader'da
        await asyncio.sleep(BOOT_WAIT)
        dev = await ollee_ota.find_bootloader()
        print(f"Bootloader bulundu: {dev.address}")
        await ollee_ota.upload(dev, image)



def build_parser() -> argparse.ArgumentParser:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--peers", type=Path, default=None, metavar="DOSYA",
                    help=f"eşleşme kayıtları (varsayılan: ${PEER_ENV} ya da {PEER_FILE})")
    ap.add_argument("--open", action="store_true",
                    help="kayıt varken de saat H'ye şifreli protokolle cevap vermezse eski açık yola geç (dev15, test yapısı)")
    sub = ap.add_subparsers(dest="cmd", required=True)
    for n in ("info", "i2c", "all", "none", "update-mode", "status", "time", "pair", "flashmap", "store", "compact"):
        sub.add_parser(n)
    fg = sub.add_parser("forget"); fg.add_argument("--local", action="store_true"); fg.add_argument("--wid", default=None, metavar="HEX")
    r = sub.add_parser("read"); r.add_argument("addr"); r.add_argument("reg"); r.add_argument("n", type=int, nargs="?", default=1)
    s = sub.add_parser("seg"); s.add_argument("com", type=int, choices=range(3)); s.add_argument("seg", type=int, choices=range(32), metavar="SEG")
    t = sub.add_parser("text"); t.add_argument("text")
    x = sub.add_parser("extra"); x.add_argument("k", type=int, choices=range(8))
    u = sub.add_parser("update"); u.add_argument("bin", type=Path)
    k = sub.add_parser("ticket"); k.add_argument("file", type=Path)
    ln = sub.add_parser("lostnum"); ln.add_argument("number")
    sub.add_parser("losttest")
    sub.add_parser("owner").add_argument("--plain", action="store_true", help="kayıt varken de oturumsuz (açık komutla) oku")
    os_ = sub.add_parser("owner-set")
    os_.add_argument("--name", default=None, metavar="AD"); os_.add_argument("--mail", default=None, metavar="E-POSTA")
    os_.add_argument("--tel", default=None, metavar="TELEFON")
    sub.add_parser("settings")
    sub.add_parser("modules")
    mu = sub.add_parser("module-upload"); mu.add_argument("file", type=Path); mu.add_argument("--slot", type=int, choices=range(16), metavar="N", default=None)
    for n in ("module-delete", "module-enable", "module-info"):
        sub.add_parser(n).add_argument("id", type=int, choices=range(16))
    rw = sub.add_parser("raw"); rw.add_argument("wires", nargs="+", metavar="COM/SEG"); rw.add_argument("--secs", type=int, default=20, choices=range(1, 61), metavar="N")
    sub.add_parser("raw-off"); sub.add_parser("texts")
    ts = sub.add_parser("text-set"); ts.add_argument("slot", type=int, choices=range(32)); ts.add_argument("hex")
    sub.add_parser("text-del").add_argument("slot", type=int, choices=range(32))
    ms = sub.add_parser("module-send"); ms.add_argument("id", type=int, choices=range(16)); ms.add_argument("hex")
    mst = sub.add_parser("module-settings"); mst.add_argument("id", type=int, choices=range(16), metavar="YUVA")
    mst.add_argument("hex", nargs="?", default=None, metavar="ONALTILIK|-")
    sub.add_parser("settings-echo")
    mn = sub.add_parser("menu"); mn.add_argument("main"); mn.add_argument("second", nargs="?", default="")
    sub.add_parser("accel")
    sub.add_parser("steps").add_argument("args", nargs="*", metavar="on|off|foreign on|foreign off")
    sub.add_parser("light").add_argument("args", nargs="*", metavar="SN RENK")
    sub.add_parser("battery")
    ar = sub.add_parser("accel-read"); ar.add_argument("reg"); ar.add_argument("n", type=int, nargs="?", default=1)
    aw = sub.add_parser("accel-write"); aw.add_argument("reg"); aw.add_argument("val")
    b = sub.add_parser("beep"); b.add_argument("hz", type=int, nargs="?", default=4000)
    m = sub.add_parser("map"); m.add_argument("file", type=Path, nargs="?", default=MAP_FILE)
    return ap


def main(argv=None):
    try:
        asyncio.run(main_async(build_parser().parse_args(argv)))
    except ProbeError as e:
        sys.exit(str(e))
    except BleakError as e:                                # yakalanmamış Bluetooth hatası: izleme yerine anlaşılır ileti
        LOG(f"Bluetooth hatası: {type(e).__name__}: {e}")
        sys.exit(f"Bluetooth hatası: {e}. Saat yakında ve Bluetooth açık mı? Yeniden dene (sürerse: probe.py status ile "
                 f"saatin son kopma nedenine bak; günlük: {LOG.path() or 'kapalı'}).")


if __name__ == "__main__":
    main()
