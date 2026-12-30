"""Testlerin ortak API 2 görüntüsü: test_core.c mk_img2 ile aynı yerleşim (72 bayt; başlık, 3 kelime kod, 1 kelime .data,
2 girdilik düzeltme tablosu). Saatte çalışmaz, yalnız bilet ve ayrıştırma testleri içindir."""
import struct


def api2_image(uid: int = 0x12345678, api: int = 2, mid: int = 3) -> bytes:
    im = bytearray(72)
    struct.pack_into("<I4BI", im, 0, 0x314D4F52, mid, api, 0, 0, 72)
    struct.pack_into("<IIIIII", im, 12, 49, 60, 0, 4, 4, 8)      # giriş, .data lma/vma/boy, .bss vma/boy
    im[36:40] = b"TT\0\0"
    struct.pack_into("<II", im, 40, 64, uid)                      # reloc_off, uid
    struct.pack_into("<III", im, 48, 0x11111111, 0x30, 0x22222222)
    struct.pack_into("<I", im, 60, 0x10)
    struct.pack_into("<HHHH", im, 64, 52 // 4, 0x8000 | 60 // 4, 0xFFFF, 0xFFFF)
    return bytes(im)
