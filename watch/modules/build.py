#!/usr/bin/env python3
"""BLE91 modül derleyicisi.

  build.py ball            modules/build/ball.rom (görüntü)
  build.py ball --sign     + ball.rom.ticket ve ball.romod (bilet + görüntü: uygulama ve probe.py bunu yükler);
                           .romod app/assets/modules/ altına da kopyalanır
  build.py all [--sign]    hepsi
  build.py --author KLASÖR --label XY --uid 0x… [--slot N]   yazar modülü (imzasız; sign.py sign-module-open ile yazarın anahtarı)
  build.py --author KLASÖR     klasörde manifest.json varsa kimlik (uid, ad, yuva, bayrak) oradan; mod bilgisi (ad,
                               yazar, açıklama, tuşlar, ayarlar) imzalı görüntünün içine, düzeltme tablosundan hemen önce
                               gömülür (ota/modmanifest.py). Komut satırı bayrakları verilirse manifestle aynı olmalı.

Her modülün sabit bir kimliği vardır (MODULES); kimlik yuvayı ve RAM penceresini belirler (core/modapi.h),
menü öğesi 0x10 + kimliktir. API 2 modüller (uid'li) konum bağımsızdır: FLASH 0'a bağlanır, düzeltme tablosu eklenir, kurulumda çekirdek düzeltir;
uid'siz (API 1) modül kendi yuvasının adresine bağlanır. İmza ota/sign.py sign-module ile:
özel anahtar bu araçtan geçmez.
"""
from __future__ import annotations

import argparse
import os
import re
import shutil
import struct
import subprocess
import sys
import tempfile
from pathlib import Path

HERE = Path(__file__).resolve().parent
HW = HERE.parent
CORE = HW / "firmware" / "src" / "core"
OUT = HERE / "build"
APP_ASSETS = HW.parent / "app" / "assets" / "modules"   # imzalı .romod uygulamanın içine gider
SIGN = HW / "ota" / "sign.py"
sys.path.insert(0, str(HW / "ota"))
import modmanifest as MM  # noqa: E402  manifest kuralları tek kaynak: watch/ota/modmanifest.py

# ad: (kimlik, saatteki iki harf, bayraklar, uid). Kimlik = tercih edilen yuva; değişirse eski yuvadaki modül yetim kalır: değiştirme.
# uid None ise API 1 (yuvaya bağlı görüntü), değilse API 2 (konum bağımsız, düzeltme tablolu); uid sabittir, asla değişmez.
MODULES = {
    "find": (0, "PL", 3, 0x42393101),   # 1 MOD_F_BACKGROUND (geride kaldı saniyeyi sayar) + 2 MOD_F_PRESS (A basıldığı an)
    "totp": (1, "2F", 0, 0x42393102),
    "http": (2, "Ht", 0, 0x42393103),
    "ha":   (3, "HA", 0, 0x42393104),
    "ball": (4, "8 ", 0, 0x42393105),
}
TEST_ONLY: set[str] = set()          # deneme modülleri: "all" bunları derlemez/imzalamaz; yalnız adıyla istenir, imzalansa da uygulamaya kopyalanmaz
SLOT_BASE, SLOT_SIZE, RAM_BASE, RAM_SIZE, HEADER = 0x08028000, 0x4000, 0x20013000, 0x400, 40
HEADER2 = 48                         # core/modapi.h MOD_HEADER2_LEN
REL_RAM = 0x8000                     # düzeltme girdisi: bit 15 = hedef RAM
RAM2_ORG = 0x10000000                # API 2 bağlama RAM kökü (flash kökü 0); bağlayıcı VMA çakışmasına izin vermez, o yüzden ayrık
MAGIC = 0x314D4F52
FRAME, STACK_MIN = 32, 256   # core/modptr.h MOD_FRAME, MOD_STACK_MIN: .data/.bss'in üstünde yığına en az bu kadar kalmalı
KAPI_CALL_STACK = 36   # KApi saplaması svc atar: istisna çerçevesi 32 bayt + en çok 4 bayt hizalama (CCR.STKALIGN)
PHONE_COPY = 8 + 160   # en büyük olay kopyası: sizeof(ModPhone) + SVC_PHONE_MAX (core/svc.h); pencerenin tepesine konur
LIBGCC_STACK = 96      # derlenmemiş libgcc yardımcıları (__aeabi_*, __gnu_*): üst sınır (Adım 6'da doğrulanır)
CI_NODE = re.compile(r'node: \{ title: "([^"]+)" label: "([^"]*)"')
CI_EDGE = re.compile(r'edge: \{ sourcename: "([^"]+)" targetname: "([^"]+)"')
CI_SU = re.compile(r'\\n(\d+) bytes \(([a-z,]+)\)')
CFLAGS = ["-mcpu=cortex-m4", "-mthumb", "-Os", "-ffreestanding", "-fno-builtin", "-nostdlib", "-fno-pic",
          "-ffunction-sections", "-fdata-sections", "-Wall", "-Wextra", "-Werror", f"-I{HERE / 'sdk'}", f"-I{CORE}"]
# sdk önce: yazarın #include "steps.h"'i SDK'nın mod_steps'ini bulur, çekirdeğin core/steps.h'ını değil (dev21)


def gcc() -> str:
    for c in (os.environ.get("ARM_GCC"), shutil.which("arm-none-eabi-gcc")):
        if c:
            return c
    tc = sorted((HW / "toolchain").glob("**/bin/arm-none-eabi-gcc"))
    if tc:
        return str(tc[-1])
    sys.exit("arm-none-eabi-gcc bulunamadı (make setup)")


def check(img: bytes, mid: int) -> list[str]:
    """Çekirdeğin mod_header_check kurallarının aynısı (core/module.c). API 1 yuvaya bağlı mutlak adres, API 2 ofset."""
    bad = []
    api = img[5] if len(img) > 5 else 0
    hlen = HEADER2 if api == 2 else HEADER
    if len(img) < hlen or len(img) > SLOT_SIZE or len(img) % 8:
        return [f"boyut {len(img)}: {hlen}..16384 ve 8'in katı olmalı"]
    magic, i, api, _flags, _r, size, entry, dl, dv, dn, bv, bn = struct.unpack_from("<I4BIIIIIII", img)
    if api not in (1, 2):
        return ["başlık (api)"]
    code_end = len(img)                              # kod ve .data ilk değerleri bunun öncesinde olmalı (API 2: tablodan önce)
    if api == 1:
        base, r0 = SLOT_BASE + mid * SLOT_SIZE, RAM_BASE + mid * RAM_SIZE
        id_ok = i == mid
    else:
        base, r0 = 0, 0
        id_ok = i < 16
        ro = struct.unpack_from("<I", img, 40)[0]
        if ro & 3 or ro < HEADER2 or ro > len(img):
            bad.append(f"düzeltme tablosu ofseti {ro}")
        else:
            code_end = ro
    r1 = r0 + RAM_SIZE
    inside = lambda a, n, lo, hi: lo <= a <= hi and n <= hi - a
    if magic != MAGIC or not id_ok or size != len(img):
        bad.append("başlık")
    if not entry & 1 or not inside(entry & ~1, 2, base + hlen, base + code_end):
        bad.append(f"giriş noktası 0x{entry:08X}")
    if dn and (not inside(dl, dn, base + hlen, base + code_end) or not inside(dv, dn, r0, r1) or (dl | dv | dn) & 3):
        bad.append(f".data {dn} bayt (RAM penceresi 1 KB)")
    if bn and (not inside(bv, bn, r0, r1) or (bv | bn) & 3):
        bad.append(f".bss {bn} bayt (RAM penceresi 1 KB)")
    if dn and bn and dv < bv + bn and bv < dv + dn:
        bad.append(".data ile .bss üst üste")
    used = max([r0] + ([dv + dn] if dn else []) + ([bv + bn] if bn else []))
    if not bad and r1 - used < FRAME + STACK_MIN:
        bad.append(f".data+.bss {used - r0} bayt: yığına {FRAME + STACK_MIN} bayt kalmıyor")
    if not bad and api == 2:
        bad += relocate(bytearray(img), mid)      # tablo girdileri: çekirdeğin mod_relocate denetimi
    if api == 2 and _r & MM.RSV_MANIFEST:          # diğer hatalardan bağımsız (locate sınırları kendi denetler)
        bad += check_manifest(img)
    return bad


def check_manifest(img: bytes) -> list[str]:
    """rsv biti kurulu API 2 görüntüde manifest bloğu (çekirdek bakmaz; uygulama okur): yerleşim kuralı tek yerde,
    modmanifest.layout_problems."""
    return MM.layout_problems(img)


def parse_ci(texts: list[str]) -> tuple[dict[str, int], dict[str, list[str]], list[str]]:
    """-fcallgraph-info=su çıktıları: (işlev -> kendi yığını, işlev -> çağırdıkları, değişken yığınlı işlevler).
    Statik işlevin adı "dosya:ad", dışa açık işlevin "ad"; başka dosyadaki işlev çağıranın dosyasında yığınsız (elips) görünür."""
    own: dict[str, int] = {}
    calls: dict[str, list[str]] = {}
    dyn: list[str] = []
    for t in texts:
        for title, label in CI_NODE.findall(t):
            m = CI_SU.search(label)
            if m:
                own[title] = int(m.group(1))
                if "dynamic" in m.group(2):
                    dyn.append(title)
        for a, b in CI_EDGE.findall(t):
            calls.setdefault(a, []).append(b)
    return own, calls, dyn


def worst_path(own: dict[str, int], calls: dict[str, list[str]], root: str = "mod_main") -> tuple[int, list[str]]:
    """root'tan en kötü yığın yolu (bayt, işlev adları). KApi (dolaylı) çağrı KAPI_CALL_STACK, libgcc LIBGCC_STACK sayılır.
    Özyineleme ya da yığını bilinmeyen işlev: ValueError."""
    memo: dict[str, tuple[int, list[str]]] = {}

    def cost(n: str, stack: list[str]) -> tuple[int, list[str]]:
        if n == "__indirect_call":
            return KAPI_CALL_STACK, ["KApi"]
        if n in stack:
            raise ValueError(f"özyineleme: {' > '.join(stack + [n])}; yığın sınırlanamaz")
        if n not in own:
            if n.startswith(("__aeabi_", "__gnu_")):
                return LIBGCC_STACK, [n]
            raise ValueError(f"{n}: yığını bilinmeyen işlev (modülün kaynaklarında yok)")
        if n not in memo:
            best, path = 0, []
            for c in calls.get(n, []):
                v, p = cost(c, stack + [n])
                if v > best:
                    best, path = v, p
            memo[n] = (own[n] + best, [n.split(":")[-1]] + path)
        return memo[n]

    if root not in own:
        raise ValueError(f"{root} bulunamadı")
    return cost(root, [])


def stack_need(srcs, extra_cflags=()) -> tuple[int, list[str]]:
    """Modülün mod_main'den en kötü yığın yolu (bayt, yol). Kaynaklar (+ sdk/lib.c) ayrı ayrı -c -fcallgraph-info=su ile
    derlenir: bağlama değişmez. Değişken boyutlu yığın (VLA, alloca), özyineleme, bilinmeyen işlev derlemeyi durdurur."""
    cc = gcc()
    texts = []
    with tempfile.TemporaryDirectory() as d:
        for i, s in enumerate([*map(Path, srcs), HERE / "sdk" / "lib.c"]):
            o = Path(d) / f"{i}_{s.stem}.o"
            subprocess.run([cc, *CFLAGS, *extra_cflags, "-c", "-fcallgraph-info=su", str(s), "-o", str(o)], check=True)
            texts.append(o.with_suffix(".ci").read_text())
    own, calls, dyn = parse_ci(texts)
    if dyn:
        sys.exit(f"değişken boyutlu yığın (VLA/alloca): {', '.join(dyn)}; yığın sınırlanamaz")
    try:
        return worst_path(own, calls)
    except ValueError as e:
        sys.exit(f"yığın denetimi: {e}")


def stack_avail(img: bytes) -> int:
    """En büyük olay kopyası (telefon verisi) pencerenin tepesindeyken modülün yığınına kalan (svc.c mod_run, modptr.c
    mod_psp_plan): kopya 8'e hizalı tepede, yığın onun altından .data/.bss sonuna kadar. Yalnız API 2 (ofsetli başlık)."""
    h = parse_header2(img)
    ends = [0] + ([h["data_vma"] + h["data_size"]] if h["data_size"] else []) + ([h["bss_vma"] + h["bss_size"]] if h["bss_size"] else [])
    return ((RAM_SIZE - PHONE_COPY) & ~7) - max(ends)


def enforce_stack(name: str, srcs, img: bytes) -> tuple[int, list[str], int]:
    """Yığın denetimi derlemenin parçasıdır (bizim modüller ve yazar modülleri): sığmazsa görüntü yazılmaz."""
    need, path = stack_need(srcs)
    avail = stack_avail(img)
    if need > avail:
        sys.exit(f"{name}: yığın en kötü yolda {need} bayt, telefon verisi geldiğinde kalan {avail} bayt: {' > '.join(path)}")
    return need, path, avail


def parse_header2(img: bytes) -> dict:
    f = struct.unpack_from("<I4BIIIIIII4sII", img)
    keys = "magic id api flags rsv size entry data_lma data_vma data_size bss_vma bss_size name reloc_off uid".split()
    return dict(zip(keys, f))


def relocate(img: bytearray, slot: int) -> list[str]:
    """core/module.c mod_relocate'in Python aynası: önce hepsi denetlenir, sonra uygulanır. Hata listesi (boşsa uygulandı)."""
    if img[5] != 2:
        return []
    ro = struct.unpack_from("<I", img, 40)[0]
    cnt = (len(img) - ro) // 2
    while cnt and img[ro + 2 * cnt - 2] == 0xFF and img[ro + 2 * cnt - 1] == 0xFF:
        cnt -= 1
    ents, bad, prev = [], [], 0
    for k in range(cnt):
        e = struct.unpack_from("<H", img, ro + 2 * k)[0]
        w = (e & 0x3FFF) * 4
        if k and w <= prev:
            bad.append(f"düzeltme girdisi {k}: kelime ofseti {w} kesin artan değil (yinelenen ya da azalan)")
            continue
        prev = w
        if e & 0x4000 or w < HEADER2 or w > ro or ro - w < 4:
            bad.append(f"düzeltme girdisi {k}: kelime ofseti {w} geçersiz")
            continue
        v = struct.unpack_from("<I", img, w)[0]
        if (e & REL_RAM and v >= RAM_SIZE) or (not e & REL_RAM and v >= ro):
            bad.append(f"düzeltme girdisi {k}: hedef 0x{v:X} sınır dışı")
        ents.append((w, v, e))
    if bad:
        return bad
    for w, v, e in ents:
        v += (RAM_BASE + slot * RAM_SIZE) if e & REL_RAM else (SLOT_BASE + slot * SLOT_SIZE)
        struct.pack_into("<I", img, w, v & 0xFFFFFFFF)
    return []


# --- ELF düzeltme çıkarımı (yalnız struct) ---
R_ARM_ABS32 = 2
# izin verilen PC-göreli Thumb türleri: THM_CALL 10, THM_PC8 11, THM_JUMP24 30, THM_JUMP19 51, THM_PC12 54, THM_JUMP11 102, THM_JUMP8 103.
# REL32 (3) kasıtlı yok: bölümler arası (flash-RAM) olabilir ve o zaman yuvaya bağımlı olur; hiçbir modül üretmiyor.
R_PCREL_OK = {10, 11, 30, 51, 54, 102, 103}
SHT_RELA, SHT_REL, SHF_ALLOC = 4, 9, 2
KNOWN_SECS = (".header", ".text", ".data")      # mod2.ld.in'in görüntüye koyduğu bölümler


def elf_sections(elf: bytes):
    """[(ad, tür, bayrak, adres, dosya ofseti, boyut, link, info)] ELF32 küçük endian."""
    shoff, = struct.unpack_from("<I", elf, 0x20)
    shentsize, shnum, shstr = struct.unpack_from("<HHH", elf, 0x2E)
    raw = [struct.unpack_from("<10I", elf, shoff + i * shentsize) for i in range(shnum)]
    strtab = elf[raw[shstr][4]:raw[shstr][4] + raw[shstr][5]]
    out = []
    for nm, ty, fl, ad, off, sz, lk, inf, _al, _es in raw:
        out.append((strtab[nm:strtab.index(b"\0", nm)].decode(), ty, fl, ad, off, sz, lk, inf))
    return out


def extract_relocs(name: str, elf: bytes, rom: bytes) -> tuple[bytearray, list[int]]:
    """ELF'in düzeltmelerini okur; ABS32 kelimelerini ofsete çevirip (RAM ise RAM ofseti) rom'a yazar.
    Döner: (düzeltilmiş rom, tablo girdileri). İzin verilmeyen tür / hizasız / sınır dışı ABS32 derlemeyi durdurur."""
    img = bytearray(rom)
    ro = len(img)                                    # tablo buradan başlar (rom 4'e hizalı)
    dl, dv = struct.unpack_from("<II", img, 16)
    secs = elf_sections(elf)
    entries, seen = [], set()
    for ad, ty, _fl, _a, off, sz, _lk, inf in secs:
        if ty == SHT_RELA:
            sys.exit(f"{name}: SHT_RELA bölümü ({ad}) desteklenmiyor; ARM GCC yalnız SHT_REL üretir, düzeltmeler sessizce atlanmasın")
        if ty != SHT_REL:
            continue
        tname, _t, tfl, taddr, _o, tsz, _l, _i = secs[inf]
        if not tfl & SHF_ALLOC:
            continue                                 # hata ayıklama vb. görüntüye girmez
        if tname not in KNOWN_SECS:
            sys.exit(f"{name}: düzeltme bölümü {ad} bilinmeyen bir görüntü bölümüne ({tname}) bağlı; yalnız {', '.join(KNOWN_SECS)} desteklenir")
        for k in range(sz // 8):
            r_off, r_info = struct.unpack_from("<II", elf, off + 8 * k)
            rt = r_info & 0xFF
            if rt in R_PCREL_OK:
                continue
            if rt != R_ARM_ABS32:
                sys.exit(f"{name}: izin verilmeyen düzeltme türü {rt} ({ad}, adres 0x{r_off:X}); "
                         "yalnız ABS32 ve PC-göreli Thumb türleri konum bağımsız olabilir (MOVW/MOVT ve REL32 yasak)")
            if tname == ".data":
                woff = dl + (r_off - (RAM2_ORG + dv))      # başlıktaki dv RAM ofseti; ELF'teki r_off gerçek VMA
            elif tname in (".text", ".header"):
                woff = r_off
            else:
                sys.exit(f"{name}: ABS32 düzeltmesi beklenmeyen bölümde ({tname}, 0x{r_off:X})")
            if woff & 3:
                sys.exit(f"{name}: hizasız ABS32 düzeltmesi (görüntü ofseti {woff}); kelimeyi 4'e hizala")
            if woff < HEADER2 or woff + 4 > ro:
                sys.exit(f"{name}: ABS32 düzeltmesi görüntü dışında (ofset {woff})")
            if woff in seen:
                continue
            seen.add(woff)
            v, = struct.unpack_from("<I", img, woff)
            if HEADER2 <= v < ro:
                e = woff // 4
            elif RAM2_ORG <= v < RAM2_ORG + RAM_SIZE:
                e = woff // 4 | REL_RAM
                struct.pack_into("<I", img, woff, v - RAM2_ORG)
            else:
                sys.exit(f"{name}: ABS32 değeri 0x{v:08X} (ofset {woff}) ne görüntü içinde ne RAM penceresinde; "
                         "mutlak adres modül dışına işaret edemez")
            if e & 0x3FFF != woff // 4:
                sys.exit(f"{name}: görüntü 64 KB'ı aşıyor, düzeltme girdisi sığmıyor")
            entries.append(e)
    entries.sort(key=lambda e: e & 0x3FFF)
    return img, entries


def read_relocs(img: bytes) -> list[int]:
    """Görüntünün düzeltme tablosu girdileri (sondaki 0xFFFF dolgu hariç)."""
    ro = struct.unpack_from("<I", img, 40)[0]
    return list(struct.unpack_from(f"<{count_relocs(img)}H", img, ro))


def count_relocs(img: bytes) -> int:
    ro = struct.unpack_from("<I", img, 40)[0]
    n = (len(img) - ro) // 2
    while n and img[ro + 2 * n - 2:ro + 2 * n] == b"\xFF\xFF":
        n -= 1
    return n


def link(name: str, srcs, slot_org: int, ram_org: int, mid: int, label: str, flags: int, uid: int,
         extra_cflags=(), outdir: Path | None = None, tag: str = "") -> tuple[bytes, bytes]:
    """mod2.ld.in ile bağlar; (elf, objcopy ile .header+.text+.data ikilisi) döner."""
    out = outdir or OUT
    out.mkdir(exist_ok=True)
    t = (HERE / "sdk" / "mod2.ld.in").read_text()
    for k, v in {"SLOT": f"0x{slot_org:08X}", "RAM": f"0x{ram_org:08X}", "ID": str(mid), "FLAGS": str(flags),
                 "N0": str(ord(label[0])), "N1": str(ord(label[1])), "UID": f"0x{uid:08X}"}.items():
        t = t.replace(f"@{k}@", v)
    ld, elf, rom = out / f"{name}{tag}.ld", out / f"{name}{tag}.elf", out / f"{name}{tag}.rom"
    ld.write_text(t)
    cc = gcc()
    subprocess.run([cc, *CFLAGS, *extra_cflags, "-Wl,--gc-sections", "-Wl,--no-warn-rwx-segments", "-Wl,--emit-relocs",
                    "-T", str(ld), "-o", str(elf), *map(str, srcs), str(HERE / "sdk" / "lib.c"), "-lgcc"], check=True)
    objcopy = str(Path(cc).with_name("arm-none-eabi-objcopy")) if os.sep in cc else "arm-none-eabi-objcopy"
    subprocess.run([objcopy, "-O", "binary", "-j", ".header", "-j", ".text", "-j", ".data", str(elf), str(rom)], check=True)
    return elf.read_bytes(), rom.read_bytes()


def image_api2(name: str, srcs=None, mid: int | None = None, label: str | None = None, flags: int | None = None,
               uid: int | None = None, extra_cflags=(), outdir: Path | None = None,
               manifest: dict | None = None) -> bytearray:
    """Konum bağımsız API 2 görüntüsü: başlık + kod + .data ilk değerleri + [manifest bloğu] + düzeltme tablosu (8'in katı).
    manifest verilirse (yazarın manifest.json sözlüğü) modmanifest.block ile denetlenip tablodan hemen önce eklenir ve
    başlığın 7. baytında (rsv) 0. bit kurulur; manifestin kimliği (uid, ad, yuva, bayrak) başlıkla aynı olmalı. manifest
    yoksa görüntü bayt bayt eskisi gibidir."""
    m = MODULES.get(name, (0, "XX", 0, 0x42390000))
    mid = m[0] if mid is None else mid
    label = m[1] if label is None else label
    flags = m[2] if flags is None else flags
    uid = m[3] if uid is None else uid
    srcs = srcs or sorted((HERE / name).glob("*.c"))
    if not srcs:
        sys.exit(f"{name}: kaynak yok (modules/{name}/*.c)")
    elf, rom = link(name, srcs, 0, RAM2_ORG, mid, label, flags, uid, extra_cflags, outdir)
    img, entries = extract_relocs(name, elf, rom)
    if manifest is not None:
        add_manifest(name, img, entries, manifest)
    struct.pack_into("<I", img, 40, len(img))
    for e in entries:
        img += struct.pack("<H", e)
    img += b"\xFF" * (-len(img) % 8)
    struct.pack_into("<I", img, 8, len(img))
    return img


def add_manifest(name: str, img: bytearray, entries: list[int], manifest: dict):
    """Bloğu .data ilk değerlerinin hemen ardına ekler, rsv bitini kurar. Blok ELF'te yok: extract_relocs girdileri bloktan
    önceki sınırla denetledi; yine de ayrıca doğrulanır."""
    try:
        m = MM.validate(manifest)
        blk = MM.pack(MM.canonical(m))
    except MM.ManifestError as e:
        sys.exit(f"{name}: manifest geçersiz ({e.code}): {MM.printable(e)}")
    h = parse_header2(bytes(img))
    if (m["uid"], m["label"].encode("ascii"), m["slot"], m["flags"]) != (h["uid"], h["name"][:2], h["id"], h["flags"]):
        sys.exit(f"{name}: manifestin kimliği (uid, ad, yuva, bayrak) başlıkla aynı değil")
    probe = bytearray(img) + blk                  # tablo henüz yok: aynı yerleşim kuralı, tabloyla birlikte kurulmuş görüntüde
    probe[7] |= MM.RSV_MANIFEST
    struct.pack_into("<I", probe, 40, len(probe))
    for e in entries:
        probe += struct.pack("<H", e)
    probe += b"\xFF" * (-len(probe) % 8)
    bad = MM.layout_problems(bytes(probe))
    if bad:
        sys.exit(f"{name}: manifest bloğu yerleştirilemez: " + "; ".join(bad))
    img += blk
    img[7] |= MM.RSV_MANIFEST


def rom_at_slot(name: str, slot: int, srcs=None, outdir: Path | None = None) -> bytes:
    """Eşdeğerlik testi için: aynı kaynak, aynı betik, doğrudan gerçek yuva/RAM adresine bağlı (düzeltmesiz) görüntü.
    MODULES'ta olmayan (test) modüller için srcs verilir; varsayılanlar image_api2 ile aynı."""
    mid, label, flags, uid = MODULES.get(name, (0, "XX", 0, 0x42390000))
    _elf, rom = link(name, srcs or sorted((HERE / name).glob("*.c")), SLOT_BASE + slot * SLOT_SIZE, RAM_BASE + slot * RAM_SIZE,
                     mid, label, flags, uid, outdir=outdir, tag=f".slot{slot}")
    return rom


def build(name: str, sign: bool):
    mid, label, flags, uid = MODULES[name]
    src = sorted((HERE / name).glob("*.c"))
    if not src:
        sys.exit(f"{name}: kaynak yok (modules/{name}/*.c)")
    OUT.mkdir(exist_ok=True)
    rom = OUT / f"{name}.rom"
    if uid is not None:                          # API 2: konum bağımsız görüntü + düzeltme tablosu
        img = image_api2(name)
        bad = check(bytes(img), mid)
        if bad:
            sys.exit(f"{name}: görüntü uygun değil: " + "; ".join(bad))
        need, _path, avail = enforce_stack(name, src, bytes(img))
        rom.write_bytes(img)
        h = parse_header2(bytes(img))
        print(f"{name}: kimlik {mid} ({label.strip()}), API 2, {len(img)} bayt / 16384, RAM {h['data_size'] + h['bss_size']} / 1024, "
              f"{count_relocs(bytes(img))} düzeltme, uid 0x{uid:08X}, yığın {need} / {avail} -> {rom}")
    else:                                        # API 1 (deneme modülü): yuvanın adresine bağlı
        ld = OUT / f"{name}.ld"
        t = (HERE / "sdk" / "mod.ld.in").read_text()
        for k, v in {"SLOT": f"0x{SLOT_BASE + mid * SLOT_SIZE:08X}", "RAM": f"0x{RAM_BASE + mid * RAM_SIZE:08X}",
                     "ID": str(mid), "FLAGS": str(flags), "N0": str(ord(label[0])), "N1": str(ord(label[1]))}.items():
            t = t.replace(f"@{k}@", v)
        ld.write_text(t)
        elf = OUT / f"{name}.elf"
        cc = gcc()
        subprocess.run([cc, *CFLAGS, "-Wl,--gc-sections", "-Wl,--no-warn-rwx-segments", "-T", str(ld), "-o", str(elf),
                        *map(str, src), str(HERE / "sdk" / "lib.c"), "-lgcc"], check=True)
        objcopy = str(Path(cc).with_name("arm-none-eabi-objcopy")) if os.sep in cc else "arm-none-eabi-objcopy"
        subprocess.run([objcopy, "-O", "binary", "-j", ".header", "-j", ".text", "-j", ".data", str(elf), str(rom)], check=True)
        img = bytearray(rom.read_bytes())
        img += b"\xFF" * (-len(img) % 8)
        struct.pack_into("<I", img, 8, len(img))
        bad = check(bytes(img), mid)
        if bad:
            sys.exit(f"{name}: görüntü uygun değil: " + "; ".join(bad))
        rom.write_bytes(img)
        _, _, _, _, _, _, _, _, _, dn, _, bn = struct.unpack_from("<I4BIIIIIII", img)
        print(f"{name}: kimlik {mid} ({label.strip()}), API 1, {len(img)} bayt / 16384, RAM {dn + bn} / 1024 -> {rom}")
    if sign:
        subprocess.run([sys.executable, str(SIGN), "sign-module", str(rom)], check=True)
        if name in TEST_ONLY:                    # deneme modülü uygulamaya hiç girmez
            print(f"  deneme modülü, uygulamaya kopyalanmadı: {rom.with_suffix('.romod')}")
            return
        APP_ASSETS.mkdir(parents=True, exist_ok=True)
        shutil.copy(rom.with_suffix(".romod"), APP_ASSETS / f"{name}.romod")
        print(f"  uygulamaya kopyalandı: {APP_ASSETS / (name + '.romod')}")


def load_manifest(src: Path) -> dict | None:
    """Klasördeki manifest.json (katı yol: modmanifest.load + validate); yoksa None. Geçersizse derleme durur."""
    path = Path(src) / "manifest.json"
    if not path.exists():
        return None
    try:
        return MM.validate(MM.load(path))
    except MM.ManifestError as e:
        sys.exit(f"{path}: manifest.json geçersiz ({e.code}): {MM.printable(e)}")


def build_author(src: Path, label: str | None = None, uid: int | None = None, slot: int | None = None,
                 flags: int | None = None, out: Path | None = None) -> Path:
    """Yazarın kendi modülü (kaynak MODULES dışında): API 2 görüntü, çekirdeğin kuralları ve yığın denetimiyle. İmzalanmaz,
    uygulamaya hiç kopyalanmaz; imza yazarın anahtarıyla: ota/sign.py sign-module-open ROM --key ANAHTAR.
    Klasörde manifest.json varsa kimlik oradan alınır ve mod bilgisi görüntüye gömülür; verilen label/uid/slot/flags
    manifestle aynı olmalı. Yoksa label ve uid zorunlu, slot 15, flags 0 varsayılır (manifestsiz görüntü eskisi gibi)."""
    m = load_manifest(src)
    if m is not None:
        for k, given in (("label", label), ("uid", uid), ("slot", slot), ("flags", flags)):
            if given is not None and given != m[k]:
                show = (lambda v: f"0x{v:08X}") if k == "uid" else repr
                sys.exit(f"--{k} {show(given)} manifest.json'daki {show(m[k])} ile ayrışıyor; birini kaldır ya da eşitle")
        label, uid, slot, flags = m["label"], m["uid"], m["slot"], m["flags"]
    elif label is None or uid is None:
        sys.exit(f"{src}: manifest.json yok; --label XY ve --uid 0x... gerekli")
    slot = 15 if slot is None else slot
    flags = 0 if flags is None else flags
    try:                                           # kimlik kuralı modmanifest'le tek: manifestli ve manifestsiz yol aynı
        MM.identity({"uid": uid, "label": label, "slot": slot, "flags": flags}, strict=False)
    except MM.ManifestError as e:
        sys.exit(f"kimlik geçersiz: {MM.printable(e)}")
    srcs = sorted(Path(src).glob("*.c"))
    if not srcs:
        sys.exit(f"{src}: kaynak yok (*.c)")
    name = Path(src).resolve().name
    out = Path(out) if out else OUT / "author"
    out.mkdir(parents=True, exist_ok=True)
    img = image_api2(name, srcs=srcs, mid=slot, label=label, flags=flags, uid=uid, outdir=out, manifest=m)
    bad = check(bytes(img), slot)
    if bad:
        sys.exit(f"{name}: görüntü uygun değil: " + "; ".join(bad))
    need, _path, avail = enforce_stack(name, srcs, bytes(img))
    rom = out / f"{name}.rom"
    rom.write_bytes(img)
    print(f"{name}: yazar modülü, tercih yuvası {slot} ({label}), API 2, {len(img)} bayt / 16384, uid 0x{uid:08X}, "
          f"yığın {need} / {avail} -> {rom}")
    if m is not None:
        names = ", ".join(f"{k}: {v}" for k, v in m["name"].items())
        print(f"  manifest: {MM.locate(bytes(img))[1]} / {MM.MAX_JSON} bayt; ad {names}; yazar {m['author']}")
        if "about" not in m:
            print("  uyarı: manifest.json'da about yok; uygulama \"Yazar bu mod için açıklama eklememiş.\" gösterir")
    print(f"  imzala: python3 ota/sign.py sign-module-open {rom} --key <yazar anahtarın>")
    return rom


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("name", nargs="?", choices=[*MODULES, "all"])
    ap.add_argument("--sign", action="store_true")
    ap.add_argument("--stack", action="store_true", help="yalnız yığın raporu (derlemez, imzalamaz)")
    ap.add_argument("--author", type=Path, metavar="KLASÖR", help="yazar modülü: bu klasördeki *.c (MODULES dışında, imzasız)")
    ap.add_argument("--label", help="--author: saatteki iki karakter")
    ap.add_argument("--uid", type=lambda s: int(s, 0), help="--author: modülün kalıcı kimliği (0 ve 0x4239xxxx olamaz)")
    ap.add_argument("--slot", type=int, help="--author: tercih edilen yuva (varsayılan 15; manifest.json varsa oradan)")
    ap.add_argument("--flags", type=int, help="--author: MOD_F_* bayrakları (varsayılan 0; manifest.json varsa oradan)")
    ap.add_argument("--out", type=Path, help="--author: çıktı klasörü (varsayılan modules/build/author)")
    a = ap.parse_args()
    if a.author:
        if a.sign or a.stack:
            sys.exit("--author ile --sign/--stack yok: yazar kendi anahtarıyla imzalar (ota/sign.py sign-module-open)")
        build_author(a.author, a.label, a.uid, a.slot, a.flags, a.out)
        return
    if not a.name:
        ap.error("modül adı (ya da all) veya --author gerekli")
    if a.stack:
        for n in ([m for m in MODULES if m not in TEST_ONLY] if a.name == "all" else [a.name]):
            need, path = stack_need(sorted((HERE / n).glob("*.c")))
            avail = stack_avail(bytes(image_api2(n)))
            print(f"{n}: yığın en kötü {need} / {avail} bayt {'TAMAM' if need <= avail else 'SIĞMAZ'}: {' > '.join(path)}")
        return
    for n in ([m for m in MODULES if m not in TEST_ONLY] if a.name == "all" else [a.name]):
        if a.name == "all" and not (HERE / n).is_dir():
            continue
        build(n, a.sign)


if __name__ == "__main__":
    main()
