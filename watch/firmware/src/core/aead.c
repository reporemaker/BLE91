#include "aead.h"
#include "wipe.h"
#include <string.h>

static uint32_t ld32(const uint8_t *p) { return (uint32_t) p[0] | (uint32_t) p[1] << 8 | (uint32_t) p[2] << 16 | (uint32_t) p[3] << 24; }
static void st32(uint8_t *p, uint32_t v) { p[0] = (uint8_t) v; p[1] = (uint8_t) (v >> 8); p[2] = (uint8_t) (v >> 16); p[3] = (uint8_t) (v >> 24); }
#define ROTL(a, b) (((a) << (b)) | ((a) >> (32 - (b))))
#define QR(a, b, c, d) (a += b, d ^= a, d = ROTL(d, 16), c += d, b ^= c, b = ROTL(b, 12), \
                        a += b, d ^= a, d = ROTL(d, 8), c += d, b ^= c, b = ROTL(b, 7))

void chacha20_block(uint8_t out[64], const uint8_t key[32], uint32_t counter, const uint8_t nonce[12])
{
    uint32_t s[16], x[16];
    s[0] = 0x61707865u; s[1] = 0x3320646eu; s[2] = 0x79622d32u; s[3] = 0x6b206574u;
    for (int i = 0; i < 8; i++) s[4 + i] = ld32(key + 4 * i);
    s[12] = counter; s[13] = ld32(nonce); s[14] = ld32(nonce + 4); s[15] = ld32(nonce + 8);
    for (int i = 0; i < 16; i++) x[i] = s[i];
    for (int i = 0; i < 10; i++)
    {
        QR(x[0], x[4], x[8], x[12]); QR(x[1], x[5], x[9], x[13]); QR(x[2], x[6], x[10], x[14]); QR(x[3], x[7], x[11], x[15]);
        QR(x[0], x[5], x[10], x[15]); QR(x[1], x[6], x[11], x[12]); QR(x[2], x[7], x[8], x[13]); QR(x[3], x[4], x[9], x[14]);
    }
    for (int i = 0; i < 16; i++) st32(out + 4 * i, x[i] + s[i]);
}

void chacha20_xor(uint8_t *buf, size_t n, const uint8_t key[32], uint32_t counter, const uint8_t nonce[12])
{
    uint8_t ks[64];
    for (size_t off = 0; off < n; off += 64, counter++)
    {
        chacha20_block(ks, key, counter, nonce);
        size_t m = n - off < 64 ? n - off : 64;
        for (size_t i = 0; i < m; i++) buf[off + i] ^= ks[i];
    }
    wipe_bytes(ks, sizeof ks);
}

/* poly1305-donna yaklaşımı: 26 bitlik 5 limb, 64 bitlik ara çarpımlar */
void poly1305(uint8_t tag[16], const uint8_t *m, size_t n, const uint8_t key[32])
{
    const uint32_t r0 = ld32(key) & 0x3ffffffu, r1 = (ld32(key + 3) >> 2) & 0x3ffff03u, r2 = (ld32(key + 6) >> 4) & 0x3ffc0ffu,
                   r3 = (ld32(key + 9) >> 6) & 0x3f03fffu, r4 = (ld32(key + 12) >> 8) & 0x00fffffu;
    const uint32_t s1 = r1 * 5, s2 = r2 * 5, s3 = r3 * 5, s4 = r4 * 5;
    uint32_t h0 = 0, h1 = 0, h2 = 0, h3 = 0, h4 = 0, c;
    while (n > 0)
    {
        uint8_t blk[16];
        size_t k = n < 16 ? n : 16;
        uint32_t hibit = 1u << 24;
        for (size_t i = 0; i < 16; i++) blk[i] = i < k ? m[i] : 0;
        if (k < 16) { blk[k] = 1; hibit = 0; }
        h0 += ld32(blk) & 0x3ffffffu;
        h1 += (ld32(blk + 3) >> 2) & 0x3ffffffu;
        h2 += (ld32(blk + 6) >> 4) & 0x3ffffffu;
        h3 += (ld32(blk + 9) >> 6) & 0x3ffffffu;
        h4 += (ld32(blk + 12) >> 8) | hibit;
        uint64_t d0 = (uint64_t) h0 * r0 + (uint64_t) h1 * s4 + (uint64_t) h2 * s3 + (uint64_t) h3 * s2 + (uint64_t) h4 * s1;
        uint64_t d1 = (uint64_t) h0 * r1 + (uint64_t) h1 * r0 + (uint64_t) h2 * s4 + (uint64_t) h3 * s3 + (uint64_t) h4 * s2;
        uint64_t d2 = (uint64_t) h0 * r2 + (uint64_t) h1 * r1 + (uint64_t) h2 * r0 + (uint64_t) h3 * s4 + (uint64_t) h4 * s3;
        uint64_t d3 = (uint64_t) h0 * r3 + (uint64_t) h1 * r2 + (uint64_t) h2 * r1 + (uint64_t) h3 * r0 + (uint64_t) h4 * s4;
        uint64_t d4 = (uint64_t) h0 * r4 + (uint64_t) h1 * r3 + (uint64_t) h2 * r2 + (uint64_t) h3 * r1 + (uint64_t) h4 * r0;
        c = (uint32_t) (d0 >> 26); h0 = (uint32_t) d0 & 0x3ffffffu; d1 += c;
        c = (uint32_t) (d1 >> 26); h1 = (uint32_t) d1 & 0x3ffffffu; d2 += c;
        c = (uint32_t) (d2 >> 26); h2 = (uint32_t) d2 & 0x3ffffffu; d3 += c;
        c = (uint32_t) (d3 >> 26); h3 = (uint32_t) d3 & 0x3ffffffu; d4 += c;
        c = (uint32_t) (d4 >> 26); h4 = (uint32_t) d4 & 0x3ffffffu; h0 += c * 5;
        c = h0 >> 26; h0 &= 0x3ffffffu; h1 += c;
        m += k; n -= k;
    }
    c = h1 >> 26; h1 &= 0x3ffffffu; h2 += c;
    c = h2 >> 26; h2 &= 0x3ffffffu; h3 += c;
    c = h3 >> 26; h3 &= 0x3ffffffu; h4 += c;
    c = h4 >> 26; h4 &= 0x3ffffffu; h0 += c * 5;
    c = h0 >> 26; h0 &= 0x3ffffffu; h1 += c;
    uint32_t g0 = h0 + 5; c = g0 >> 26; g0 &= 0x3ffffffu;
    uint32_t g1 = h1 + c; c = g1 >> 26; g1 &= 0x3ffffffu;
    uint32_t g2 = h2 + c; c = g2 >> 26; g2 &= 0x3ffffffu;
    uint32_t g3 = h3 + c; c = g3 >> 26; g3 &= 0x3ffffffu;
    uint32_t g4 = h4 + c - (1u << 26);
    uint32_t mask = (g4 >> 31) - 1u;                     /* h ≥ p ise hepsi 1: g seçilir */
    h0 = (h0 & ~mask) | (g0 & mask); h1 = (h1 & ~mask) | (g1 & mask); h2 = (h2 & ~mask) | (g2 & mask);
    h3 = (h3 & ~mask) | (g3 & mask); h4 = (h4 & ~mask) | (g4 & mask);
    uint64_t f;
    f = (uint64_t) (h0 | (h1 << 26)) + ld32(key + 16); st32(tag, (uint32_t) f);
    f = (uint64_t) ((h1 >> 6) | (h2 << 20)) + ld32(key + 20) + (f >> 32); st32(tag + 4, (uint32_t) f);
    f = (uint64_t) ((h2 >> 12) | (h3 << 14)) + ld32(key + 24) + (f >> 32); st32(tag + 8, (uint32_t) f);
    f = (uint64_t) ((h3 >> 18) | (h4 << 8)) + ld32(key + 28) + (f >> 32); st32(tag + 12, (uint32_t) f);
}

static size_t macdata(uint8_t *d, const uint8_t *aad, size_t an, const uint8_t *ct, size_t n)
{
    size_t o = 0;
    for (size_t i = 0; i < an; i++) d[o++] = aad[i];
    while (o % 16) d[o++] = 0;
    for (size_t i = 0; i < n; i++) d[o++] = ct[i];
    while (o % 16) d[o++] = 0;
    for (int i = 0; i < 8; i++) d[o++] = (uint8_t) ((uint64_t) an >> (8 * i));
    for (int i = 0; i < 8; i++) d[o++] = (uint8_t) ((uint64_t) n >> (8 * i));
    return o;
}

static void tag_of(uint8_t tag[16], const uint8_t *ct, size_t n, const uint8_t *aad, size_t an, const uint8_t key[32], const uint8_t nonce[12])
{
    uint8_t otk[64], d[AEAD_MAX + 48];
    chacha20_block(otk, key, 0, nonce);
    poly1305(tag, d, macdata(d, aad, an, ct, n), otk);
    wipe_bytes(otk, sizeof otk);
}

int aead_seal(uint8_t *ct, uint8_t tag[16], const uint8_t *pt, size_t n, const uint8_t *aad, size_t an, const uint8_t key[32], const uint8_t nonce[12])
{
    if (n > AEAD_MAX || an > 16) return 0;
    for (size_t i = 0; i < n; i++) ct[i] = pt[i];     /* ct == pt olabilir; başka örtüşme yok */
    chacha20_xor(ct, n, key, 1, nonce);
    tag_of(tag, ct, n, aad, an, key, nonce);
    return 1;
}

int aead_open(uint8_t *pt, const uint8_t *ct, size_t n, const uint8_t tag[16], const uint8_t *aad, size_t an, const uint8_t key[32], const uint8_t nonce[12])
{
    if (n > AEAD_MAX || an > 16) return 0;
    uint8_t t[16], diff = 0;
    tag_of(t, ct, n, aad, an, key, nonce);
    for (int i = 0; i < 16; i++) diff |= t[i] ^ tag[i];
    if (diff) return 0;
    for (size_t i = 0; i < n; i++) pt[i] = ct[i];
    chacha20_xor(pt, n, key, 1, nonce);
    return 1;
}
