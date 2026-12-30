#!/usr/bin/env python3
"""Ollee Watch one: BLE OTA aracı (ST STM32WB BLE_Ota bootloader).

Komutlar:
  scan                      Yakındaki Ollee saatlerini ve STM_OTA bootloader'ını listeler
  check  <dosya.bin>        İmajın OTA bootloader'ın kabul edeceği biçimde olup olmadığını kontrol eder
  update-mode <saat>        Saati güncelleme moduna alır (saat yeniden başlar, STM_OTA olarak görünür)
  flash  <dosya.bin>        İmajı yükler. Saat normal moddaysa önce güncelleme moduna alır.

<saat>: scan çıktısındaki adres. macOS'ta bu bir UUID'dir (CoreBluetooth MAC adresini vermez),
        bu yüzden STM_OTA cihazı "adres + 1" ile değil, adıyla bulunur.

Protokol kaynağı: ollee-mip projesi, docs/FLASHING.md ve docs/flash.html
"""
from __future__ import annotations

import argparse
import asyncio
import struct
import sys
import time
from pathlib import Path

from bleak import BleakClient, BleakScanner
from bleak.backends.device import BLEDevice

# Saatin normal firmware'i (resmi ve ollee-mip): Nordic UART
NUS_SERVICE = "6e400001-b5a3-f393-e0a9-e50e24dcca9e"
NUS_RX = "6e400002-b5a3-f393-e0a9-e50e24dcca9e"
# Resmi firmware'in Forge servisi
FORGE_SERVICE = "c6fb0001-a37d-40ac-89be-887d25e1f5b3"
# ST BLE_Ota bootloader
OTA_SERVICE = "0000fe20-cc7a-482a-984a-7f2ed5b3e58f"
OTA_CTRL = "0000fe22-8e22-4541-9d4c-21edae82ed19"    # FE22: başlat / bitir
OTA_CONFIRM = "0000fe23-8e22-4541-9d4c-21edae82ed19"  # FE23: "yükleme bitti" indication
OTA_DATA = "0000fe24-8e22-4541-9d4c-21edae82ed19"     # FE24: veri, yanıtsız yazma

# Resmi firmware'in çerçevesi: 00 LEN AA 55 CRC CRC 02 21  -> güncelleme modu
UPDATE_MODE = bytes([0x00, 0x06, 0xAA, 0x55, 0x4F, 0x2E, 0x02, 0x21])
APP_BASE = 0x08007000
START = bytes([0x02, 0x00, 0x70, 0x00])   # uygulama 0x7000'den başlar
FINISH = bytes([0x07, 0x00, 0x70, 0x00])
CHUNK = 20
OTA_MAGIC = 0x94448A29
OTA_NAME = "STM_OTA"


# ---------------------------------------------------------------- imaj kontrolü
def check_image(data: bytes) -> list[str]:
    """Boş liste: imaj uygun. Değilse sorunların listesi."""
    problems = []
    if len(data) < 0x150:
        return [f"çok küçük ({len(data)} bayt)"]
    if len(data) % 8:
        problems.append(f"boyut 8'in katı değil ({len(data)} bayt)")
    if len(data) > 400 * 1024:
        problems.append(f"400 KB'lık uygulama alanından büyük ({len(data)} bayt)")
    sp, reset = struct.unpack_from("<II", data, 0)
    if not 0x20000000 <= sp <= 0x20030000:
        problems.append(f"yığın işaretçisi RAM'de değil (0x{sp:08x})")
    if not APP_BASE <= (reset & ~1) < APP_BASE + len(data):
        problems.append(f"reset vektörü imajın dışında (0x{reset:08x}); imaj 0x{APP_BASE:08x} için derlenmemiş")
    ptr = struct.unpack_from("<I", data, 0x140)[0]
    off = ptr - APP_BASE
    if off != len(data) - 4:
        problems.append(f"0x140'taki işaretçi son kelimeyi göstermiyor (0x{ptr:08x})")
    elif struct.unpack_from("<I", data, off)[0] != OTA_MAGIC:
        problems.append(f"son kelime magic word değil (0x{OTA_MAGIC:08X} bekleniyordu)")
    return problems


# ---------------------------------------------------------------- tarama
def kind_of(dev: BLEDevice, adv) -> str | None:
    uuids = [u.lower() for u in (adv.service_uuids or [])]
    name = (dev.name or adv.local_name or "")
    if is_bootloader(dev, adv):
        return "bootloader (STM_OTA)"
    if FORGE_SERVICE in uuids or "ollee" in name.lower():
        return "ollee"
    if NUS_SERVICE in uuids:
        return "nordic-uart (ollee olabilir)"
    return None


def is_bootloader(dev: BLEDevice, adv) -> bool:
    # macOS bir kez bağlandıktan sonra cihazın adını önbellekten ("BLEcore") verir: yayındaki ada da bak
    return OTA_NAME in (dev.name, adv.local_name) or OTA_SERVICE in [u.lower() for u in (adv.service_uuids or [])]


def can_send(client: BleakClient):
    """macOS: yanıtsız yazma kuyruğunda yer var mı? Bilinmiyorsa None."""
    try:
        return bool(client._backend._peripheral.canSendWriteWithoutResponse())
    except Exception:
        return None


async def scan(timeout: float = 6.0):
    found = await BleakScanner.discover(timeout=timeout, return_adv=True)
    rows = []
    for dev, adv in found.values():
        k = kind_of(dev, adv)
        if k:
            rows.append((adv.rssi, dev.address, dev.name or adv.local_name or "?", k))
    return sorted(rows, reverse=True)


async def find_bootloader(timeout: float = 20.0) -> BLEDevice:
    print(f"{OTA_NAME} aranıyor ({int(timeout)} s)…")
    dev = await BleakScanner.find_device_by_filter(
        lambda d, a: is_bootloader(d, a),
        timeout=timeout,
    )
    if not dev:
        sys.exit(f"{OTA_NAME} bulunamadı. Saat güncelleme modunda mı? (Bluetooth'u aç, sonra update-mode)")
    return dev


# ---------------------------------------------------------------- komutlar
async def update_mode(address: str):
    # macOS'ta adresle doğrudan bağlanılamaz: cihaz önce aynı süreçte taranmış olmalı
    dev = await BleakScanner.find_device_by_address(address, timeout=15)
    if not dev:
        sys.exit("Saat yayın yapmıyor. Telefonun Bluetooth'unu kapat, saatte Bluetooth'u aç ve hemen tekrar dene.")
    async with BleakClient(dev, timeout=20) as c:
        if not any(s.uuid.lower() == NUS_SERVICE for s in c.services):
            sys.exit("Bu cihazda Nordic UART servisi yok: Ollee değil ya da zaten bootloader'da.")
        try:
            await c.write_gatt_char(NUS_RX, UPDATE_MODE, response=True)
        except Exception as e:  # saat yazmayı onaylamadan yeniden başlayabilir
            print(f"(yazma onayı gelmedi: {e}; bu normal olabilir)")
        await asyncio.sleep(0.3)
    print("Saat bootloader'a geçiyor. Birkaç saniye içinde STM_OTA olarak görünmeli.")


async def upload(dev: BLEDevice, data: bytes):
    confirmed = asyncio.Event()
    gone = asyncio.Event()
    client = BleakClient(dev, timeout=30, disconnected_callback=lambda _c: gone.set())
    await client.connect()
    try:
        try:
            await client.start_notify(OTA_CONFIRM, lambda _ch, _v: confirmed.set())
        except Exception:
            print("(onay kanalı açılamadı, devam ediliyor)")
        await client.write_gatt_char(OTA_CTRL, START, response=False)
        await asyncio.sleep(0.1)
        t0, last = time.time(), -1
        for off in range(0, len(data), CHUNK):
            if gone.is_set():
                sys.exit(f"Bağlantı %{off * 100 // len(data)}'de koptu. Saat güncelleme modunda bekliyor: flash'ı tekrar çalıştır.")
            part = data[off:off + CHUNK]
            # Yanıtsız yazmalar işletim sisteminin kuyruğuna girer; kuyruk doluyken yazılan paket
            # sessizce atılır (19 Aralık 2026'da ilk denemede görüntü bu yüzden eksik gitti).
            ready = can_send(client)
            if ready is None:
                await asyncio.sleep(0.02)
            else:
                waited = 0.0
                while not can_send(client):
                    await asyncio.sleep(0.002)
                    waited += 0.002
                    if waited > 10:
                        sys.exit(f"Kuyruk 10 saniyedir boşalmıyor (%{off * 100 // len(data)}). Saat güncelleme modunda bekliyor: flash'ı tekrar çalıştır.")
                await asyncio.sleep(0.004)
            for tries in range(32):
                try:
                    await client.write_gatt_char(OTA_DATA, part, response=False)
                    break
                except Exception:
                    if tries == 31:
                        raise
                    await asyncio.sleep(0.02)
            pct = (off + len(part)) * 100 // len(data)
            if pct != last and pct % 5 == 0:
                last = pct
                print(f"  %{pct}", end="\r", flush=True)
        print(f"\n{len(data)} bayt {time.time() - t0:.0f} saniyede gönderildi. Bitiriliyor…")
        await client.write_gatt_char(OTA_CTRL, FINISH, response=False)
        try:
            await asyncio.wait_for(gone.wait(), timeout=60)
        except asyncio.TimeoutError:
            sys.exit("Gönderildi ama saat 60 saniyede yeniden başlamadı. Pili çıkarıp tak, sonra tekrar flash et.")
        print("Saat " + ("onayladı ve " if confirmed.is_set() else "onay göndermeden ") + "yeniden başladı. Kabul edildi mi diye bakılıyor…")
        await asyncio.sleep(6)
        back = await BleakScanner.find_device_by_filter(is_bootloader, timeout=12)
        if back:
            sys.exit("BAŞARISIZ: saat yine güncelleme modunda (STM_OTA). Görüntü kabul edilmedi; flash'ı tekrar çalıştır.")
        print("Tamam: saat güncelleme modundan çıktı, yeni firmware çalışıyor olmalı. Ekrana bak ve saati ayarla.")
    finally:
        if client.is_connected:
            await client.disconnect()


async def flash(path: Path, watch: str | None, force: bool, yes: bool):
    data = path.read_bytes()
    problems = check_image(data)
    if problems:
        print("İmaj kontrolü başarısız:\n  - " + "\n  - ".join(problems))
        if not force:
            sys.exit("Yüklenmedi. Emin isen --force kullan.")
    if not yes:
        ans = input(f"{path.name} ({len(data)} bayt) saate yüklenecek. Resmi .bin yedeğin var mı? Devam? [e/H] ")
        if ans.strip().lower() not in ("e", "evet", "y", "yes"):
            sys.exit("İptal.")
    if watch:
        await update_mode(watch)
        await asyncio.sleep(2)
    dev = await find_bootloader()
    print(f"Bootloader bulundu: {dev.address}")
    await upload(dev, data)


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = ap.add_subparsers(dest="cmd", required=True)
    s = sub.add_parser("scan"); s.add_argument("-t", "--timeout", type=float, default=6.0)
    c = sub.add_parser("check"); c.add_argument("bin", type=Path)
    u = sub.add_parser("update-mode"); u.add_argument("watch")
    f = sub.add_parser("flash")
    f.add_argument("bin", type=Path)
    f.add_argument("--watch", help="saat normal moddaysa adresi (önce güncelleme moduna alınır)")
    f.add_argument("--force", action="store_true", help="imaj kontrolü başarısız olsa da yükle")
    f.add_argument("-y", "--yes", action="store_true", help="onay sorma")
    a = ap.parse_args()

    if a.cmd == "scan":
        rows = asyncio.run(scan(a.timeout))
        if not rows:
            print("Bulunamadı. Saatte Bluetooth açık mı? (Clock yüzünde ALARM'ı basılı tut ya da üç kez dokun)")
        for rssi, addr, name, kind in rows:
            print(f"{rssi:>4} dBm  {addr}  {name:<16} {kind}")
    elif a.cmd == "check":
        p = check_image(a.bin.read_bytes())
        print("Uygun: OTA bootloader bu imajı kabul etmeli." if not p else "Sorunlar:\n  - " + "\n  - ".join(p))
        sys.exit(1 if p else 0)
    elif a.cmd == "update-mode":
        asyncio.run(update_mode(a.watch))
    elif a.cmd == "flash":
        asyncio.run(flash(a.bin, a.watch, a.force, a.yes))


if __name__ == "__main__":
    main()
