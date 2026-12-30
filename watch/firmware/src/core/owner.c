/* Sahip kartı: bkz. owner.h */
#include "owner.h"
#include "store.h"

int owner_max(int field)
{
    return field == OWN_NAME ? OWN_NAME_MAX : field == OWN_MAIL ? OWN_MAIL_MAX : field == OWN_TEL ? OWN_TEL_MAX : -1;
}

/* Kesin UTF-8 ve yasak karakter denetimi. Çok baytlı dizide ikinci baytın aralığı ilk bayta göre daraltılır: fazla uzun
   kodlama (C0, C1, E0 80..9F, F0 80..8F), vekiller (ED A0..BF) ve U+10FFFF üstü (F4 90.., F5..FF) böyle elenir. Çözülen kod
   noktasında C1 denetimleri ve yön/biçim karakterleri de elenir (owner.h). */
static int cp_banned(uint32_t cp)
{
    return (cp >= 0x80 && cp <= 0x9F) || cp == 0x200E || cp == 0x200F || (cp >= 0x202A && cp <= 0x202E) || (cp >= 0x2066 && cp <= 0x2069);
}
static int text_ok(const uint8_t *v, int n)
{
    for (int i = 0; i < n; )
    {
        uint8_t c = v[i];
        if (c < 0x80)
        {
            if (c < 0x20 || c == 0x7F || c == '|') return 0;
            i++;
            continue;
        }
        int k; uint8_t lo = 0x80, hi = 0xBF;
        if (c >= 0xC2 && c <= 0xDF) k = 1;
        else if (c >= 0xE0 && c <= 0xEF) { k = 2; if (c == 0xE0) lo = 0xA0; else if (c == 0xED) hi = 0x9F; }
        else if (c >= 0xF0 && c <= 0xF4) { k = 3; if (c == 0xF0) lo = 0x90; else if (c == 0xF4) hi = 0x8F; }
        else return 0;
        if (n - i - 1 < k) return 0;                                     /* yarım dizi */
        if (v[i + 1] < lo || v[i + 1] > hi) return 0;
        for (int j = 2; j <= k; j++) if (v[i + j] < 0x80 || v[i + j] > 0xBF) return 0;
        uint32_t cp = c & (0x3Fu >> k);
        for (int j = 1; j <= k; j++) cp = cp << 6 | (v[i + j] & 0x3Fu);
        if (cp_banned(cp)) return 0;
        i += 1 + k;
    }
    return 1;
}

int owner_valid(int field, const uint8_t *v, int n)
{
    int max = owner_max(field);
    if (max < 0 || n < 0 || n > max) return 0;
    return text_ok(v, n);
}

int owner_line(const OwnerHw *hw, char *r, int rmax)
{
    if (rmax < OWN_LINE_MAX + 1) return -1;
    int o = 0;
    r[o++] = 'O';
    for (int f = 0; f < OWN_FIELDS; f++)
    {
        uint8_t v[STORE_MAX];
        int n = hw ? hw->get((uint8_t) (OWN_KEY0 + f), v, (int) sizeof v) : -1;
        r[o++] = '|';
        if (n > 0 && owner_valid(f, v, n)) for (int i = 0; i < n; i++) r[o++] = (char) v[i];
    }
    r[o] = 0;
    return o;
}

static int say(char *r, const char *s) { int n = 0; while (s[n]) { r[n] = s[n]; n++; } r[n] = 0; return n; }

static uint32_t rec_cost(int n) { return n <= 0 ? 0u : 8u + (n > 4 ? (uint32_t) ((n - 4 + 7) / 8) * 8u : 0u); }   /* core/store.c rec_size */

int owner_write(const OwnerHw *hw, const uint8_t *b, int n, char *r)
{
    if (n < 3 || b[0] != 'O' || b[1] != 'W' || !owner_valid(b[2], b + 3, n - 3)) return say(r, "ERR OW");
    if (!hw) return say(r, "ERR OW STORE");
    uint8_t key = (uint8_t) (OWN_KEY0 + b[2]), old[STORE_MAX];
    int len = n - 3, on = hw->get(key, old, (int) sizeof old);
    if (on < 0) on = 0;
    int same = on == len;
    for (int i = 0; i < len && same; i++) same = old[i] == b[3 + i];
    if (len && !same)
    {
        if (!hw->fits(key, len)) return say(r, "ERR OW STORE");
        uint32_t nc = rec_cost(len), oc = rec_cost(on), live = hw->live();
        if (nc > oc && live - oc + nc + OWN_SPARE > STORE_PAGE) return say(r, "ERR OW STORE");   /* çekirdeğin boşluğu kalsın */
    }
    if (hw->put(key, b + 3, len)) return say(r, "ERR OW STORE");
    if (on && !same && hw->changed) hw->changed();
    return say(r, "OK OW");
}
