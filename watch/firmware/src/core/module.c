#include "module.h"
#include "modptr.h"
#include "ed25519.h"
#include "sha256.h"

static uint32_t le32(const uint8_t *p) { return (uint32_t) p[0] | (uint32_t) p[1] << 8 | (uint32_t) p[2] << 16 | (uint32_t) p[3] << 24; }

/* api: 1 ya da 2; başlık boyu API'ye göre */
static int size_ok(uint32_t size, int api) { return size >= (api == 2 ? MOD_HEADER2_LEN : MOD_HEADER_LEN) && size <= MOD_SLOT_SIZE && size % 8u == 0; }

ModResult mod_ticket_check(const uint8_t *t, int n, const uint8_t pk[32], ModTicket *out, void (*tick)(void))
{
    if (n != MOD_TICKET_LEN) return MOD_LEN_BAD;
    if (le32(t) != MOD_MAGIC) return MOD_MAGIC_BAD;
    if (t[4] >= MOD_SLOTS) return MOD_ID_BAD;
    if (t[5] < 1 || t[5] > MOD_API) return MOD_API_BAD;
    if (!size_ok(le32(t + 12), t[5])) return MOD_SIZE_BAD;
    if (!ed25519_verify(t + 48, t, 48, pk, tick)) return MOD_SIG_BAD;
    out->id = t[4]; out->api = t[5]; out->flags = t[6];
    out->time = le32(t + 8); out->size = le32(t + 12);
    for (int i = 0; i < 32; i++) out->hash[i] = t[16 + i];
    return MOD_OK;
}

const char MOD_FP_ALPHA[17] = "012345689CEGHhnr";

ModResult mod_ticket_open_check(const uint8_t *t, int n, const uint8_t ours[32], ModTicket *out, uint8_t pk_out[32], void (*tick)(void))
{
    if (n != MOD_OPEN_TICKET_LEN) return MOD_LEN_BAD;
    if (le32(t) != MOD_OPEN_MAGIC) return MOD_MAGIC_BAD;
    if (t[4] >= MOD_SLOTS) return MOD_ID_BAD;
    if (t[5] != 2) return MOD_API_BAD;                               /* yabancı yazar yuvayı bilemez: konum bağımsız olmalı */
    if (!size_ok(le32(t + 12), 2)) return MOD_SIZE_BAD;
    const uint8_t *pk = t + 48;
    int ourkey = 1;
    for (int i = 0; i < 32; i++) ourkey &= pk[i] == ours[i];
    if (ourkey || !ed25519_pk_ok(pk)) return MOD_KEY_BAD;
    if (!ed25519_verify(t + 80, t, 80, pk, tick)) return MOD_SIG_BAD;
    out->id = t[4]; out->api = t[5]; out->flags = t[6];
    out->time = le32(t + 8); out->size = le32(t + 12);
    for (int i = 0; i < 32; i++) { out->hash[i] = t[16 + i]; pk_out[i] = pk[i]; }
    return MOD_OK;
}

void mod_author_tag(const uint8_t pk[32], uint8_t tag[MOD_TAG_LEN])
{
    uint8_t h[32];
    sha256(h, pk, 32);
    for (int i = 0; i < MOD_TAG_LEN; i++) tag[i] = h[i];
}

void mod_fingerprint(const uint8_t pk[32], char out[MOD_FP_LEN + 1])
{
    uint8_t h[32];
    sha256(h, pk, 32);
    for (int i = 0; i < MOD_FP_LEN / 2; i++) { out[2 * i] = MOD_FP_ALPHA[h[i] >> 4]; out[2 * i + 1] = MOD_FP_ALPHA[h[i] & 15]; }
    out[MOD_FP_LEN] = 0;
}

/* [a, a + n) içinde [lo, hi) mi; taşmaya dayanıklı */
static int inside(uint32_t a, uint32_t n, uint32_t lo, uint32_t hi) { return a >= lo && a <= hi && n <= hi - a; }

/* API 2 görüntüsünün düzeltme tablosu: reloc_off'u denetler, tablonun gerçek girdi sayısını *n'e yazar (sondaki 0xFFFF dolgu hariç) */
static int reloc_table(const uint8_t *img, uint32_t len, uint32_t *ro, uint32_t *n)
{
    uint32_t r = le32(img + 40);
    if (r & 3u || r < MOD_HEADER2_LEN || r > len) return 0;
    uint32_t cnt = (len - r) / 2u;
    while (cnt && ((uint32_t) img[r + 2 * (cnt - 1)] | (uint32_t) img[r + 2 * (cnt - 1) + 1] << 8) == 0xFFFFu) cnt--;
    *ro = r; *n = cnt;
    return 1;
}

ModResult mod_header_check(const uint8_t *img, uint32_t len, int slot)
{
    if (slot < 0 || slot >= MOD_SLOTS || len < 6) return MOD_SIZE_BAD;
    int api = img[5];
    if (le32(img) != MOD_MAGIC || api < 1 || api > (int) MOD_API) return MOD_HEADER_BAD;
    if (!size_ok(len, api)) return MOD_SIZE_BAD;
    if (le32(img + 8) != len) return MOD_HEADER_BAD;
    /* API 1: kimlik = yuva, adresler mutlak. API 2: kimlik yalnız tercih, adresler ofset (taban eklenerek aynı denetim). */
    uint32_t base, r0, hlen = api == 2 ? MOD_HEADER2_LEN : MOD_HEADER_LEN;
    if (api == 1) { if (img[4] != slot) return MOD_HEADER_BAD; base = MOD_SLOT(slot); r0 = MOD_RAM(slot); }
    else { if (img[4] >= MOD_SLOTS) return MOD_HEADER_BAD; base = 0; r0 = 0; }
    uint32_t entry = le32(img + 12);
    uint32_t dl = le32(img + 16), dv = le32(img + 20), dn = le32(img + 24), bv = le32(img + 28), bn = le32(img + 32);
    uint32_t r1 = r0 + MOD_RAM_SIZE;
    /* kod ve .data ilk değerleri görüntünün sonuna değil düzeltme tablosundan öncesine sığmalı (API 1'de tablo yok: len) */
    uint32_t code_end = len;
    if (api == 2) { uint32_t ro, cnt; if (!reloc_table(img, len, &ro, &cnt)) return MOD_HEADER_BAD; code_end = ro; }
    if (!(entry & 1u) || !inside(entry & ~1u, 2, base + hlen, base + code_end)) return MOD_HEADER_BAD;
    if (dn && (!inside(dl, dn, base + hlen, base + code_end) || !inside(dv, dn, r0, r1) || (dl | dv | dn) & 3u)) return MOD_HEADER_BAD;
    if (bn && (!inside(bv, bn, r0, r1) || (bv | bn) & 3u)) return MOD_HEADER_BAD;
    if (dn && bn && dv < bv + bn && bv < dv + dn) return MOD_HEADER_BAD;     /* üst üste binmez */
    /* yığına yer: kopyasız bir olay bile verilemeyecekse (svc.c mod_run, aynı hesap) modül hiç çalışamaz */
    uint32_t used = MOD_RAM(slot), c, p;
    if (dn && dv - r0 + dn + MOD_RAM(slot) > used) used = dv - r0 + dn + MOD_RAM(slot);
    if (bn && bv - r0 + bn + MOD_RAM(slot) > used) used = bv - r0 + bn + MOD_RAM(slot);
    if (!mod_psp_plan(slot, used, 0, &c, &p)) return MOD_HEADER_BAD;
    return MOD_OK;
}

ModResult mod_relocate(uint8_t *img, uint32_t len, int slot)
{
    if (len < 6) return MOD_HEADER_BAD;                              /* api baytı bile yok */
    if (img[5] != 2) return MOD_OK;                                  /* API 1: düzeltme yok */
    if (len < MOD_HEADER2_LEN) return MOD_HEADER_BAD;                /* kısa API 2 görüntüsü sessizce geçmez */
    if (slot < 0 || slot >= MOD_SLOTS || !size_ok(len, 2)) return MOD_SIZE_BAD;
    if (le32(img) != MOD_MAGIC || le32(img + 8) != len) return MOD_HEADER_BAD;
    uint32_t ro, cnt;
    if (!reloc_table(img, len, &ro, &cnt)) return MOD_HEADER_BAD;
    /* 1. tur: hepsini denetle. Sondaki dolgu reloc_table'da atıldı; ortada kalan 0xFFFF (bit 14 kurulu) geçersiz sayılır. */
    uint32_t prev = 0;
    for (uint32_t i = 0; i < cnt; i++)
    {
        uint32_t e = (uint32_t) img[ro + 2 * i] | (uint32_t) img[ro + 2 * i + 1] << 8;
        if (e & 0x4000u) return MOD_HEADER_BAD;
        uint32_t w = (e & 0x3FFFu) * 4u;
        /* kesin artan kelime ofseti: doğrulama özgün değerlere göre, aynı kelime iki kez listelense taban iki kez eklenirdi */
        if (i && w <= prev) return MOD_HEADER_BAD;
        prev = w;
        if (w < MOD_HEADER2_LEN || w > ro || ro - w < 4u) return MOD_HEADER_BAD;      /* başlığa, tabloya, dışına dokunmaz */
        uint32_t v = le32(img + w);
        if (e & MOD_REL_RAM) { if (v >= MOD_RAM_SIZE) return MOD_HEADER_BAD; }
        else if (v >= ro) return MOD_HEADER_BAD;
    }
    /* 2. tur: uygula */
    for (uint32_t i = 0; i < cnt; i++)
    {
        uint32_t e = (uint32_t) img[ro + 2 * i] | (uint32_t) img[ro + 2 * i + 1] << 8;
        uint32_t w = (e & 0x3FFFu) * 4u;
        uint32_t v = le32(img + w) + ((e & MOD_REL_RAM) ? MOD_RAM(slot) : MOD_SLOT(slot));
        img[w] = (uint8_t) v; img[w + 1] = (uint8_t) (v >> 8); img[w + 2] = (uint8_t) (v >> 16); img[w + 3] = (uint8_t) (v >> 24);
    }
    return MOD_OK;
}

static void add32(uint8_t *p, uint32_t v)
{
    v += le32(p);
    p[0] = (uint8_t) v; p[1] = (uint8_t) (v >> 8); p[2] = (uint8_t) (v >> 16); p[3] = (uint8_t) (v >> 24);
}

ModResult mod_bind(uint8_t *img, uint32_t len, int slot)
{
    ModResult r = mod_header_check(img, len, slot);
    if (r != MOD_OK || img[5] == 1) return r;                        /* API 1 zaten yuvasına bağlı */
    if ((r = mod_relocate(img, len, slot)) != MOD_OK) return r;      /* hata: görüntüye dokunulmadı */
    /* buradan sonra hata olamaz: API 2 denetimi ofsetlerin yuva içinde olduğunu gösterdi, taban eklenince API 1 sınırları da tutar */
    add32(img + 12, MOD_SLOT(slot));                                 /* giriş */
    add32(img + 16, MOD_SLOT(slot));                                 /* .data lma */
    add32(img + 20, MOD_RAM(slot));                                  /* .data vma */
    add32(img + 28, MOD_RAM(slot));                                  /* .bss vma */
    img[4] = (uint8_t) slot;
    img[5] = 1;
    return mod_header_check(img, len, slot);
}

int mod_keys_wipe(uint8_t key0, int (*has)(uint8_t key), int (*del)(uint8_t key))
{
    for (int k = 0; k < MOD_KEYS; k++) if (has((uint8_t) (key0 + k))) (void) del((uint8_t) (key0 + k));
    for (int k = 0; k < MOD_KEYS; k++) if (has((uint8_t) (key0 + k))) return 0;   /* del'in dönüşüne değil depoya güvenilir */
    return 1;
}

ModResult mod_slot_check(int target, const ModTicket *t, uint32_t t_uid, int slot_used, int has_uid, uint32_t slot_uid)
{
    if (target < 0 || target >= MOD_SLOTS) return MOD_ID_BAD;
    if (t->api == 1 && target != t->id) return MOD_ID_BAD;           /* API 1 görüntüsü yalnız kendi yuvasına bağlıdır */
    if (!slot_used) return MOD_OK;
    if (has_uid) return t->api == 2 && t_uid == slot_uid ? MOD_OK : MOD_SLOT_BUSY;
    return t->id == target ? MOD_OK : MOD_SLOT_BUSY;                 /* eski kayıt: yuva = modül kimliği */
}

int mod_rec_parse(const uint8_t *r, int n, ModRec *out)
{
    if (!r || !out || (n != MOD_REC_OLD && n != MOD_REC_LEN && n != MOD_REC_OPEN)) return 0;
    out->time = le32(r); out->size = le32(r + 4);
    for (int i = 0; i < 32; i++) out->hash[i] = r[8 + i];
    out->off = r[40];
    out->has_uid = n != MOD_REC_OLD;
    out->uid = out->has_uid ? le32(r + 41) : 0;
    out->open = n == MOD_REC_OPEN;
    for (int i = 0; i < MOD_TAG_LEN; i++) out->tag[i] = out->open ? r[45 + i] : 0;
    return 1;
}

int mod_uid_open_ok(uint32_t uid) { return uid != 0 && (uid & MOD_UID_OURS_MASK) != MOD_UID_OURS; }

ModResult mod_author_check(int open, const uint8_t tag[MOD_TAG_LEN], int slot_used, const ModRec *o)
{
    if (!slot_used) return MOD_OK;
    if (!o) return MOD_SLOT_BUSY;
    if (!open) return o->open ? MOD_SLOT_BUSY : MOD_OK;              /* bizim bilet: yalnız bizim kayıt */
    if (!o->open || !tag) return MOD_SLOT_BUSY;                      /* yabancı bilet bizim modülün yerine geçemez */
    for (int i = 0; i < MOD_TAG_LEN; i++) if (tag[i] != o->tag[i]) return MOD_SLOT_BUSY;
    return MOD_OK;                                                   /* aynı yazar: uid ve zaman mod_slot_check'te */
}

int mod_cmd_allowed(int pending, int ready, int cmd)
{
    if (!pending && !ready) return 1;
    return cmd != 'T' && cmd != 'D' && cmd != 'F' && cmd != 'X' && cmd != 'S';
}

const char *mod_error(ModResult r)
{
    switch (r)
    {
    case MOD_OK:         return "OK YT";
    case MOD_LEN_BAD:    return "ERR Y LEN";
    case MOD_MAGIC_BAD:  return "ERR Y MAGIC";
    case MOD_ID_BAD:     return "ERR Y ID";
    case MOD_API_BAD:    return "ERR Y API";
    case MOD_SIZE_BAD:   return "ERR Y SIZE";
    case MOD_OLD:        return "ERR Y OLD";
    case MOD_SIG_BAD:    return "ERR Y SIG";
    case MOD_HASH_BAD:   return "ERR Y HASH";
    case MOD_SLOT_BUSY:  return "ERR Y yuva dolu";
    case MOD_KEY_BAD:    return "ERR Y KEY";
    case MOD_UID_BAD:    return "ERR Y UID";
    case MOD_STORE_DOWN: return "ERR Y STORE";
    default:             return "ERR Y HEADER";
    }
}

static char *put_dec(char *p, int v)                                 /* 0..99 */
{
    if (v >= 10) *p++ = (char) ('0' + v / 10);
    *p++ = (char) ('0' + v % 10);
    return p;
}
static char *put_hex8(char *p, uint32_t v)
{
    static const char hx[] = "0123456789abcdef";
    for (int i = 28; i >= 0; i -= 4) *p++ = hx[(v >> i) & 15u];
    return p;
}

int mod_list_format(char *r, int cap, const ModListEnt e[MOD_SLOTS], int start, int up, int up_wait)
{
    /* sonda her zaman en büyük kuyruğa yer kalır: "|+15" (4) ya da "|U15W" (5) ve sondaki 0 */
    enum { ENT_MAX = 25, TAIL_MAX = 5 };
    if (cap < 1 + ENT_MAX + TAIL_MAX + 1) { if (cap > 0) *r = 0; return 0; }
    char *p = r, *end = r + cap - 1 - TAIL_MAX;
    *p++ = 'Y';
    int id = start < 0 ? 0 : start, more = 0;
    for (; id < MOD_SLOTS; id++)
    {
        if (!e[id].state) continue;
        if (p + ENT_MAX > end) { more = 1; break; }
        *p++ = '|'; p = put_dec(p, id); *p++ = ':';
        *p++ = (char) ('0' + (e[id].state > 9 ? 9 : e[id].state)); *p++ = ':';
        p = put_hex8(p, e[id].time); *p++ = ':';
        p = put_hex8(p, e[id].uid); *p++ = ':';
        *p++ = e[id].open ? 'y' : 'o';
    }
    if (more) { *p++ = '|'; *p++ = '+'; p = put_dec(p, id); }
    else if (up >= 0 && up < MOD_SLOTS) { *p++ = '|'; *p++ = 'U'; p = put_dec(p, up); if (up_wait) *p++ = 'W'; }
    *p = 0;
    return (int) (p - r);
}

int mod_info_format(char *r, int cap, int slot, int used, const uint8_t name[4], uint8_t flags, const ModRec *o)
{
    enum { MAX = 3 + 2 + 1 + 8 + 1 + 16 + 1 + 10 + 1 + 2 + 1 + 1 + 1 };   /* "YI|" + yuva + "|" + ad + "|" + etiket + "|" + boyut + "|" + bayrak + "|" + o|y + 0 = 48 (en uzun cevap 47 + 0) */
    if (cap < 7) { if (cap > 0) *r = 0; return 0; }
    if (!used || !o || cap < MAX || slot < 0 || slot >= MOD_SLOTS) { const char *e = "ERR YI"; for (int i = 0; i < 7; i++) r[i] = e[i]; return 6; }
    static const char hx[] = "0123456789abcdef";
    char *p = r;
    *p++ = 'Y'; *p++ = 'I'; *p++ = '|'; p = put_dec(p, slot); *p++ = '|';
    for (int i = 0; i < 4; i++) { *p++ = hx[name[i] >> 4]; *p++ = hx[name[i] & 15]; }
    *p++ = '|';
    if (o->open) for (int i = 0; i < MOD_TAG_LEN; i++) { *p++ = hx[o->tag[i] >> 4]; *p++ = hx[o->tag[i] & 15]; }
    else *p++ = '-';
    *p++ = '|';
    char d[10]; int k = 0;
    uint32_t v = o->size;
    do { d[k++] = (char) ('0' + v % 10u); v /= 10u; } while (v);
    while (k) *p++ = d[--k];
    *p++ = '|'; *p++ = hx[flags >> 4]; *p++ = hx[flags & 15]; *p++ = '|';
    *p++ = o->open ? 'y' : 'o';
    *p = 0;
    return (int) (p - r);
}

_Static_assert(MOD_SETTINGS_REPLY_MAX == 3 + 2 + 1 + 2 * 60 + 1, "'Y' 'G': en uzun cevap 126 bayt + sondaki 0");
_Static_assert(MOD_SETTINGS_REPLY_MAX <= MOD_LIST_CAP, "'Y' 'G' cevabı cevap tamponuna sığmalı");

static int put_err(char *r, int cap, const char *e, int n)          /* n: e'nin uzunluğu; sığmazsa 0 ve r[0] = 0 */
{
    if (cap <= n) { if (cap > 0) *r = 0; return 0; }
    for (int i = 0; i <= n; i++) r[i] = e[i];
    return n;
}

static char *put_hex(char *p, const uint8_t *v, int n)
{
    static const char hx[] = "0123456789abcdef";
    for (int i = 0; i < n; i++) { *p++ = hx[v[i] >> 4]; *p++ = hx[v[i] & 15]; }
    return p;
}

int mod_settings_format(char *r, int cap, int slot, const uint8_t *v, int n)
{
    if (cap < MOD_SETTINGS_REPLY_MAX || slot < 0 || slot >= MOD_SLOTS || n > 60 || (n > 0 && !v)) return put_err(r, cap, "ERR YG", 6);
    char *p = r;
    *p++ = 'Y'; *p++ = 'G'; *p++ = '|'; p = put_dec(p, slot); *p++ = '|';
    if (n > 0) p = put_hex(p, v, n); else *p++ = '-';
    *p = 0;
    return (int) (p - r);
}

int mod_uid_taken(uint32_t uid, int target, const uint8_t has[MOD_SLOTS], const uint32_t uids[MOD_SLOTS])
{
    if (!uid) return -1;
    for (int i = 0; i < MOD_SLOTS; i++) if (i != target && has[i] && uids[i] == uid) return i;
    return -1;
}

int mod_manifest_find(const uint8_t *img, uint32_t len, int slot, uint32_t *start, uint32_t *n)
{
    if (!img || len < MOD_HEADER2_LEN || slot < -1 || slot >= MOD_SLOTS) return 0;
    if (le32(img) != MOD_MAGIC || !(img[7] & MOD_RSV_MANIFEST)) return 0;
    if (slot < 0 ? img[5] != 2 : img[5] != 1 || img[4] != slot) return 0;            /* bağlanmış: mod_bind API 1 ve yuva yazar */
    uint32_t lma = le32(img + 16) - (slot < 0 ? 0u : MOD_SLOT(slot));               /* mod_bind'ın eklediği taban geri alınır */
    uint64_t dend = (uint64_t) lma + le32(img + 24);                                 /* 33 bit olabilir: sarmaz */
    uint32_t ro = le32(img + 40);
    if (ro > len || ro < MOD_HEADER2_LEN + 8u) return 0;
    const uint8_t *t = img + ro - 8;
    uint32_t bn = (uint32_t) t[0] | (uint32_t) t[1] << 8;
    if (t[2] != 1 || t[3] != 0 || t[4] != 'B' || t[5] != 'M' || t[6] != 'F' || t[7] != '1' || bn < 1 || bn > MOD_MANIFEST_JSON_MAX) return 0;
    uint32_t pad = (bn + 3u) & ~3u;
    if (ro - 8u < pad) return 0;
    uint32_t st = ro - 8u - pad;
    if (st < MOD_HEADER2_LEN || (uint64_t) st < dend) return 0;
    for (uint32_t i = st + bn; i < ro - 8u; i++) if (img[i]) return 0;               /* dolgu sıfır */
    /* yerleşim kuralı (modmanifest.layout_problems): .data'nın hemen ardında, düzeltme girdisi bloğa düşmez */
    if ((uint64_t) st != ((dend + 3u) & ~(uint64_t) 3u)) return 0;
    uint32_t cnt = (len - ro) / 2u;
    while (cnt && ((uint32_t) img[ro + 2 * (cnt - 1)] | (uint32_t) img[ro + 2 * (cnt - 1) + 1] << 8) == 0xFFFFu) cnt--;
    for (uint32_t k = 0; k < cnt; k++)
    {
        uint32_t w = (((uint32_t) img[ro + 2 * k] | (uint32_t) img[ro + 2 * k + 1] << 8) & 0x3FFFu) * 4u;
        if (w + 4u > st && w < ro) return 0;
    }
    *start = st; *n = bn;
    return 1;
}

static char *put_u32(char *p, uint32_t v)
{
    char d[10]; int k = 0;
    do { d[k++] = (char) ('0' + v % 10u); v /= 10u; } while (v);
    while (k) *p++ = d[--k];
    return p;
}

_Static_assert(MOD_MANIFEST_REPLY_MAX == 3 + 2 + 1 + 4 + 1 + 4 + 1 + 2 * MOD_MANIFEST_CHUNK + 1, "'Y' 'M': en uzun cevap 112 bayt + sondaki 0");
_Static_assert(MOD_MANIFEST_REPLY_MAX <= MOD_LIST_CAP, "'Y' 'M' cevabı cevap tamponuna sığmalı");

int mod_manifest_format(char *r, int cap, int slot, const uint8_t *img, uint32_t len, uint32_t off)
{
    if (cap < MOD_MANIFEST_REPLY_MAX || slot < 0 || slot >= MOD_SLOTS) return put_err(r, cap, "ERR YM", 6);
    uint32_t st, n;
    char *p = r;
    *p++ = 'Y'; *p++ = 'M'; *p++ = '|'; p = put_dec(p, slot); *p++ = '|';
    if (!mod_manifest_find(img, len, slot, &st, &n)) { *p++ = '-'; *p = 0; return (int) (p - r); }
    if (off >= n) return put_err(r, cap, "ERR YM", 6);
    uint32_t k = n - off < MOD_MANIFEST_CHUNK ? n - off : MOD_MANIFEST_CHUNK;
    p = put_u32(p, off); *p++ = '|'; p = put_u32(p, n); *p++ = '|';
    p = put_hex(p, img + st + off, (int) k);
    *p = 0;
    return (int) (p - r);
}

int mod_cfg_take(uint16_t *pend, uint16_t on)
{
    if (!pend) return -1;
    for (int id = 0; id < MOD_SLOTS; id++)
        if (*pend & on & (1u << id)) { *pend &= (uint16_t) ~(1u << id); return id; }
    return -1;
}
