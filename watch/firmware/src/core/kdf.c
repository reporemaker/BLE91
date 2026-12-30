#include "kdf.h"
#include "wipe.h"
#include <string.h>

void hmac256_init(Hmac256 *h, const uint8_t *key, size_t kn)
{
    uint8_t k[64] = { 0 }, p[64];
    if (kn > 64) sha256(k, key, kn); else memcpy(k, key, kn);
    for (int i = 0; i < 64; i++) p[i] = k[i] ^ 0x36;
    sha256_init(&h->in); sha256_add(&h->in, p, 64);
    for (int i = 0; i < 64; i++) p[i] = k[i] ^ 0x5c;
    sha256_init(&h->out); sha256_add(&h->out, p, 64);
    wipe_bytes(k, sizeof k); wipe_bytes(p, sizeof p);
}
void hmac256_add(Hmac256 *h, const uint8_t *m, size_t n) { sha256_add(&h->in, m, n); }
void hmac256_done(Hmac256 *h, uint8_t out[32])
{
    uint8_t ih[32];
    sha256_done(&h->in, ih);
    sha256_add(&h->out, ih, 32);
    sha256_done(&h->out, out);
    wipe_bytes(ih, sizeof ih);
}
void hmac256(uint8_t out[32], const uint8_t *key, size_t kn, const uint8_t *m, size_t n)
{
    Hmac256 h;
    hmac256_init(&h, key, kn); hmac256_add(&h, m, n); hmac256_done(&h, out);
}

int hkdf256(uint8_t *out, size_t L, const uint8_t *salt, size_t sn, const uint8_t *ikm, size_t in, const uint8_t *info, size_t infon)
{
    if (L > 64) return 0;
    uint8_t prk[32], t[32];
    hmac256(prk, salt, sn, ikm, in);
    size_t done = 0;
    for (uint8_t i = 1; done < L; i++)
    {
        Hmac256 h;
        hmac256_init(&h, prk, 32);
        if (i > 1) hmac256_add(&h, t, 32);
        hmac256_add(&h, info, infon);
        hmac256_add(&h, &i, 1);
        hmac256_done(&h, t);
        size_t m = L - done < 32 ? L - done : 32;
        memcpy(out + done, t, m);
        done += m;
    }
    wipe_bytes(prk, sizeof prk); wipe_bytes(t, sizeof t);
    return 1;
}

int ct_eq(const uint8_t *a, const uint8_t *b, size_t n)
{
    uint8_t d = 0;
    for (size_t i = 0; i < n; i++) d |= a[i] ^ b[i];
    return d == 0;
}
