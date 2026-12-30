#include "otp.h"

typedef struct { uint32_t h[5]; uint8_t buf[64]; uint32_t n, len; } Sha1;
#define ROL(x, n) ((x) << (n) | (x) >> (32 - (n)))

static void sha1_block(Sha1 *s)
{
    /* çizelge 16 kelimelik halka: w[i & 15], w[i-16]'nın yerine yazılır (80 kelime 320 bayt yığın isterdi; modülün penceresi 1 KB) */
    uint32_t w[16], a = s->h[0], b = s->h[1], c = s->h[2], d = s->h[3], e = s->h[4];
    for (int i = 0; i < 16; i++) w[i] = (uint32_t) s->buf[4 * i] << 24 | (uint32_t) s->buf[4 * i + 1] << 16 | (uint32_t) s->buf[4 * i + 2] << 8 | s->buf[4 * i + 3];
    for (int i = 0; i < 80; i++)
    {
        uint32_t f, k;
        if (i >= 16) w[i & 15] = ROL(w[(i - 3) & 15] ^ w[(i - 8) & 15] ^ w[(i - 14) & 15] ^ w[i & 15], 1);
        if (i < 20) { f = (b & c) | (~b & d); k = 0x5A827999; }
        else if (i < 40) { f = b ^ c ^ d; k = 0x6ED9EBA1; }
        else if (i < 60) { f = (b & c) | (b & d) | (c & d); k = 0x8F1BBCDC; }
        else { f = b ^ c ^ d; k = 0xCA62C1D6; }
        uint32_t t = ROL(a, 5) + f + e + k + w[i & 15];
        e = d; d = c; c = ROL(b, 30); b = a; a = t;
    }
    s->h[0] += a; s->h[1] += b; s->h[2] += c; s->h[3] += d; s->h[4] += e;
}
static void sha1_init(Sha1 *s)
{
    s->h[0] = 0x67452301; s->h[1] = 0xEFCDAB89; s->h[2] = 0x98BADCFE; s->h[3] = 0x10325476; s->h[4] = 0xC3D2E1F0;
    s->n = s->len = 0;
}
static void sha1_add(Sha1 *s, const uint8_t *p, int n)
{
    s->len += (uint32_t) n;
    while (n--) { s->buf[s->n++] = *p++; if (s->n == 64) { sha1_block(s); s->n = 0; } }
}
static void sha1_done(Sha1 *s, uint8_t out[20])
{
    uint32_t bits = s->len * 8u;                     /* mesajlar kısa: 64 bitlik boyun üst yarısı 0 */
    uint8_t z = 0x80;
    sha1_add(s, &z, 1);
    z = 0;
    while (s->n != 56) sha1_add(s, &z, 1);
    uint8_t l[8] = { 0, 0, 0, 0, (uint8_t) (bits >> 24), (uint8_t) (bits >> 16), (uint8_t) (bits >> 8), (uint8_t) bits };
    sha1_add(s, l, 8);
    for (int i = 0; i < 20; i++) out[i] = (uint8_t) (s->h[i / 4] >> (24 - 8 * (i % 4)));
}

void hmac_sha1(const uint8_t *key, int klen, const uint8_t *msg, int mlen, uint8_t out[20])
{
    uint8_t k[64], pad[64];
    Sha1 s;
    for (int i = 0; i < 64; i++) k[i] = 0;
    if (klen > 64) { sha1_init(&s); sha1_add(&s, key, klen); sha1_done(&s, k); }
    else for (int i = 0; i < klen; i++) k[i] = key[i];
    for (int i = 0; i < 64; i++) pad[i] = k[i] ^ 0x36;
    sha1_init(&s); sha1_add(&s, pad, 64); sha1_add(&s, msg, mlen); sha1_done(&s, out);
    for (int i = 0; i < 64; i++) pad[i] = k[i] ^ 0x5C;
    sha1_init(&s); sha1_add(&s, pad, 64); sha1_add(&s, out, 20); sha1_done(&s, out);
}

uint32_t totp6(const uint8_t *key, int klen, uint32_t utc)
{
    uint32_t t = utc / 30u;
    uint8_t m[8] = { 0, 0, 0, 0, (uint8_t) (t >> 24), (uint8_t) (t >> 16), (uint8_t) (t >> 8), (uint8_t) t }, h[20];
    hmac_sha1(key, klen, m, 8, h);
    int o = h[19] & 15;
    uint32_t v = ((uint32_t) (h[o] & 0x7F) << 24 | (uint32_t) h[o + 1] << 16 | (uint32_t) h[o + 2] << 8 | h[o + 3]);
    return v % 1000000u;
}
