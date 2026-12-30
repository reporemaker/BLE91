#include "texts.h"

static int ctx_ok(uint8_t c)
{
    return c == TXT_CTX_TR || c == TXT_CTX_EN || c == TXT_CTX_DE || c == TXT_CTX_BT || (c >= 0x01 && c <= 0x04) || (c >= 0x10 && c <= 0x1F);
}

int txt_parse(const uint8_t *b, int n, TxtRec *r)
{
    if (n < 3) return 0;
    uint8_t ctx = b[0], from = b[1], len = b[2];
    if (!ctx_ok(ctx) || len < 1 || len > TXT_MAX || from >= 10 || from + len > 10 || n != 3 + 3 * len) return 0;
    r->ctx = ctx; r->from = from; r->len = len;
    for (int i = 0; i < len; i++)
    {
        uint8_t c = b[3 + i];
        if (c < 0x20 || c > 0x7E) return 0;
        r->orig[i] = (char) c;
        uint16_t m = (uint16_t) (b[3 + len + 2 * i] | b[4 + len + 2 * i] << 8);
        int p = from + i;
        uint16_t allowed = p == 0 ? 0x1FF : p == 1 ? 0x17F : 0x7F;     /* h yalnız hane 0'da, nokta 0 ve 1'de */
        if (m & ~allowed) return 0;
        r->mask[i] = m;
    }
    return 1;
}

int txt_pack(const TxtRec *r, uint8_t *out)
{
    out[0] = r->ctx; out[1] = r->from; out[2] = r->len;
    for (int i = 0; i < r->len; i++)
    {
        out[3 + i] = (uint8_t) r->orig[i];
        out[3 + r->len + 2 * i] = (uint8_t) (r->mask[i] & 0xFF);
        out[4 + r->len + 2 * i] = (uint8_t) (r->mask[i] >> 8);
    }
    return 3 + 3 * r->len;
}

uint16_t txt_apply(const TxtRec *recs, uint32_t used, uint8_t ctx, const char s[10], uint16_t masks[10])
{
    uint16_t done = 0;
    for (int k = 0; k < TXT_SLOTS; k++)
    {
        if (!(used & (1u << k))) continue;
        const TxtRec *r = &recs[k];
        if (r->ctx != ctx) continue;
        int same = 1;
        for (int i = 0; i < r->len && same; i++) same = s[r->from + i] == r->orig[i];
        if (!same) continue;
        for (int i = 0; i < r->len; i++) { masks[r->from + i] = r->mask[i]; done |= (uint16_t) (1u << (r->from + i)); }
    }
    return done;
}
