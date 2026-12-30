/*
 * Sayfa düzeni: ilk 8 bayt onay işareti (sayfa tamamen yazıldıktan sonra konur), ardından kayıtlar.
 * Kayıt: anahtar (1), boy (1), CRC-16 (2), veri; 8 baytın katına 0xFF ile tamamlanır. Anahtar 0xFF olamaz.
 * Boyu 0 olan kayıt anahtarı siler. Yarım kalmış yazma CRC'den anlaşılır; açılışta sayfa sıkıştırılarak
 * temizlenir.
 */
#include "store.h"
#include "wipe.h"

static const uint8_t COMMIT[8] = { 'R', 'O', 'S', '1', 0xAD, 0xB0, 0xAC, 0xCE };
static const StoreHw *hw;
static uint32_t end, compactions;
static int mounted;

static uint16_t crc16(const uint8_t *p, int n, uint16_t c)
{
    while (n--)
    {
        c ^= (uint16_t) (*p++ << 8);
        for (int i = 0; i < 8; i++) c = (uint16_t) ((c & 0x8000) ? (c << 1) ^ 0x1021 : c << 1);
    }
    return c;
}
static int blank(const uint8_t *b, uint32_t off, uint32_t n)
{
    for (uint32_t i = 0; i < n; i++) if (b[off + i] != 0xFF) return 0;
    return 1;
}
static int commit_ok(int page)
{
    const uint8_t *b = hw->base(page);
    for (int i = 0; i < 8; i++) if (b[i] != COMMIT[i]) return 0;
    return 1;
}
static uint32_t rec_size(int len) { return 8u + (len > 4 ? (uint32_t) ((len - 4 + 7) / 8) * 8u : 0u); }

/* off'taki kayıt: boyu (8'in katı); 0 = boş (kayıtların sonu); -1 = bozuk */
static int rec_at(const uint8_t *b, uint32_t off)
{
    if (off + 8 > STORE_PAGE || blank(b, off, 8)) return 0;
    int len = b[off + 1];
    if (b[off] == 0xFF || len > STORE_MAX) return -1;
    uint32_t size = rec_size(len);
    if (off + size > STORE_PAGE) return -1;
    uint16_t c = crc16(b + off, 2, 0xFFFF);
    c = crc16(b + off + 4, len, c);
    if (b[off + 2] != (uint8_t) c || b[off + 3] != (uint8_t) (c >> 8)) return -1;
    return (int) size;
}
/* Geçerli kayıtların bittiği yer. Ardında boş olmayan bir şey varsa (yarım yazma) *dirty = 1. */
static uint32_t scan(int page, int *dirty)
{
    const uint8_t *b = hw->base(page);
    uint32_t off = 8;
    for (int r; (r = rec_at(b, off)) > 0; ) off += (uint32_t) r;
    *dirty = !blank(b, off, STORE_PAGE - off);
    return off;
}
/* Anahtarın limit'ten önceki son kaydı: başlığının yeri, yoksa 0. */
static uint32_t find(int page, uint32_t limit, uint8_t key)
{
    const uint8_t *b = hw->base(page);
    uint32_t off = 8, hit = 0;
    while (off < limit)
    {
        if (b[off] == key) hit = off;
        off += rec_size(b[off + 1]);
    }
    return hit;
}
static int append(int page, uint32_t *at, uint8_t key, const uint8_t *data, int len)
{
    uint8_t buf[8 + 64];
    uint32_t size = rec_size(len);
    if (*at + size > STORE_PAGE) return -1;
    for (uint32_t i = 0; i < size; i++) buf[i] = 0xFF;
    buf[0] = key; buf[1] = (uint8_t) len;
    for (int i = 0; i < len; i++) buf[4 + i] = data[i];
    uint16_t c = crc16(buf, 2, 0xFFFF);
    c = crc16(buf + 4, len, c);
    buf[2] = (uint8_t) c; buf[3] = (uint8_t) (c >> 8);
    int bad = 0;
    for (uint32_t i = 0; i < size && !bad; i += 8) bad = hw->prog(page, *at + i, buf + i) != 0;
    wipe_bytes(buf, sizeof buf);                                      /* eşleşme kaydının K'si yığında kalmasın */
    if (bad || rec_at(hw->base(page), *at) != (int) size) return -1;  /* yazılanı oku */
    *at += size;
    return 0;
}
/* from sayfasının canlı kayıtlarını (her anahtarın sonuncusu, silinmemiş olanlar) to sayfasına ekler. skip: bu anahtar
   kopyalanmaz (yer kalmamışken silme, store_put); -1 hepsi. Anahtar 0xFF olamadığı için 0xFF de "hiçbiri" demektir. */
static int copy_live(int from, uint32_t limit, int to, uint32_t *at, int skip)
{
    const uint8_t *b = hw->base(from);
    for (uint32_t off = 8; off < limit; off += rec_size(b[off + 1]))
    {
        if (b[off + 1] == 0 || b[off] == skip || find(from, limit, b[off]) != off) continue;
        if (append(to, at, b[off], b + off + 4, b[off + 1])) return -1;
    }
    return 0;
}
static int commit(int page) { return hw->prog(page, 0, COMMIT) || !commit_ok(page) ? -1 : 0; }
static int revoke(int page)                             /* onay işaretini sıfırla: sayfa artık geçersiz */
{
    static const uint8_t ZERO[8] = { 0 };
    return hw->prog(page, 0, ZERO) || commit_ok(page) ? -1 : 0;
}

/* Evi, onaylı geçici sayfadan yeniden kurar; sonra geçicinin onayını kaldırır. Çağrıldığında evin
   onayı yoktur (hiç olmadı ya da kaldırıldı). */
static int rebuild_home(uint32_t limit)
{
    uint32_t at = 8;
    if (hw->erase(0) || copy_live(1, limit, 0, &at, -1) || commit(0)) return -1;
    end = at;
    return revoke(1);
}
/* Sıkıştırmadan sonra ev sayfasında dolu bayt: onay + her anahtarın son, silinmemiş kaydı. Değişen anahtarın eski
   kaydı da taşınır (yazma yarıda kalırsa eski değer kalsın diye): o da sayılır. */
static uint32_t live_size(uint32_t limit)
{
    const uint8_t *b = hw->base(0);
    uint32_t n = 8;
    for (uint32_t off = 8; off < limit; off += rec_size(b[off + 1]))
        if (b[off + 1] != 0 && find(0, limit, b[off]) == off) n += rec_size(b[off + 1]);
    return n;
}
/* skip: sıkıştırmada atlanan anahtar (o anahtarın silinmesi; -1 yok). Geçici sayfa onaylanana kadar ev eski haliyle geçerli,
   sonra geçici yeni haliyle: kesinti ya eski değeri ya silinmiş hali bırakır, öteki anahtarlar her iki durumda da yerinde. */
static int compact(int skip)
{
    if (!mounted) return -1;
    uint32_t at = 8;
    if (hw->erase(1) || copy_live(0, end, 1, &at, skip) || commit(1)) return -1;   /* ev hâlâ sağlam ve onaylı */
    mounted = 0;
    if (revoke(0)) return -1;                                                /* kesilirse açılış geçiciden onarır */
    /* Geçici onaylı ve tam: ev kurulamadıysa (silme/yazma zaman aşımı) yeniden denenir. Veri yalnız geçicide
       kalmasın: o sayfa kaçış yollarında silinir. Olmazsa store_mounted 0 olur, main yeniden başlatır. */
    int tries = 0;
    while (rebuild_home(at)) if (++tries >= 3) return -1;
    mounted = 1;
    compactions++;
    return 0;
}
int store_compact(void) { return compact(-1); }

int store_init(const StoreHw *h)
{
    int dirty;
    hw = h; mounted = 0; end = 8;
    if (commit_ok(0))
    {
        /* İkisi de onaylıysa sıkıştırma, geçici onaylandıktan hemen sonra ya da ev yeniden kurulduktan
           hemen sonra kesilmiştir: iki durumda da ev tam. */
        if (commit_ok(1) && revoke(1)) return -1;
        end = scan(0, &dirty);
        mounted = 1;
        return dirty ? store_compact() : 0;
    }
    if (commit_ok(1))                                    /* sıkıştırma yarıda kalmış: ev geçiciden kurulur */
    {
        uint32_t limit = scan(1, &dirty);
        if (rebuild_home(limit)) return -1;
        mounted = 1;
        return 0;
    }
    if (!blank(hw->base(0), 0, STORE_PAGE) && hw->erase(0)) return -1;       /* ilk kullanım (ya da iki sayfa da bozuk) */
    if (commit(0)) return -1;
    mounted = 1;
    return 0;
}

int store_get(uint8_t key, void *buf, int max)
{
    if (!mounted || key == 0xFF) return -1;
    uint32_t off = find(0, end, key);
    const uint8_t *b = hw->base(0);
    if (!off || b[off + 1] == 0 || b[off + 1] > max) return -1;
    for (int i = 0; i < b[off + 1]; i++) ((uint8_t *) buf)[i] = b[off + 4 + i];
    return b[off + 1];
}

int store_put(uint8_t key, const void *data, int len)
{
    if (!mounted || key == 0xFF || len < 0 || len > STORE_MAX) return -1;
    const uint8_t *b = hw->base(0), *d = data;
    uint32_t off = find(0, end, key);
    if (!off && len == 0) return 0;
    if (off && b[off + 1] == len)
    {
        int same = 1;
        for (int i = 0; i < len && same; i++) same = b[off + 4 + i] == d[i];
        if (same) return 0;
    }
    if (end + rec_size(len) > STORE_PAGE)
    {
        /* Silme yer kalmamışsa silme kaydı eklenmez: o anahtarı atlayan sıkıştırma anahtarı siler. Canlı veri yalnız azalır,
           yani silme sayfa canlı kayıtlarla tam doluyken de olur (yoksa hiçbir şey silinemez, depo kilitlenirdi). */
        if (len == 0) return compact(key);
        if (live_size(end) + rec_size(len) > STORE_PAGE) return -1;   /* sıkıştırma da yer açmaz: sayfa boşuna silinmez */
        if (store_compact()) return -1;
    }
    return append(0, &end, key, d, len);
}

int store_fits(uint8_t key, int len)
{
    if (!mounted || key == 0xFF || len < 0 || len > STORE_MAX) return 0;
    if (len == 0 || end + rec_size(len) <= STORE_PAGE) return 1;      /* silme her zaman olur (store_put) */
    return live_size(end) + rec_size(len) <= STORE_PAGE;              /* store_put'un sıkıştırma kararıyla aynı */
}

uint32_t store_used(void) { return mounted ? end : 0; }
uint32_t store_live(void) { return mounted ? live_size(end) : 0; }
uint32_t store_compactions(void) { return compactions; }

int store_mounted(void) { return mounted; }

int store_salvage(const StoreHw *h, uint32_t bad_off)
{
    hw = h; mounted = 0;
    if (bad_off < 8 || bad_off >= STORE_PAGE || !commit_ok(0)) return -1;   /* onay bozuk ya da yok: kurtarılacak tam sayfa yok */
    const uint8_t *b = hw->base(0);
    uint32_t off = 8;
    /* Hatalı sözcüğe dokunan kayıt okunmaz (okumak yeniden NMI olur): ondan önceki kayıtlarda durulur. */
    while (off + 8 <= bad_off)
    {
        uint32_t size = rec_size(b[off + 1]);
        if (off + size > bad_off || rec_at(b, off) != (int) size) break;
        off += size;
    }
    uint32_t at = 8;
    if (hw->erase(1) || copy_live(0, off, 1, &at, -1) || commit(1)) return -1;
    return revoke(0);                                   /* ev artık onaysız: store_init geçiciden kurar */
}
