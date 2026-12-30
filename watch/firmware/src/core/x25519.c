/* X25519: Montgomery merdiveni, sabit zamanlı seçimlerle (sel25519). */
#include "x25519.h"
#include "gf25519.h"
#include "wipe.h"

static const gf k121665 = { 0xDB41, 1 };

int x25519(uint8_t out[32], const uint8_t sk[32], const uint8_t pk[32], void (*tick)(void))
{
    uint8_t z[32];
    i64 x[80];
    gf a, b, c, d, e, f;
    for (int i = 0; i < 31; i++) z[i] = sk[i];
    z[31] = (uint8_t) ((sk[31] & 127) | 64);
    z[0] &= 248;
    unpack25519(x, pk);
    for (int i = 0; i < 16; i++) { b[i] = x[i]; d[i] = a[i] = c[i] = 0; }
    a[0] = d[0] = 1;
    for (int i = 254; i >= 0; --i)
    {
        int r = (z[i >> 3] >> (i & 7)) & 1;
        sel25519(a, b, r);
        sel25519(c, d, r);
        A(e, a, c); Z(a, a, c); A(c, b, d); Z(b, b, d);
        S(d, e); S(f, a); M(a, c, a); M(c, b, e);
        A(e, a, c); Z(a, a, c); S(b, a); Z(c, d, f);
        M(a, c, k121665); A(a, a, d); M(c, c, a); M(a, d, f);
        M(d, b, x); S(b, e);
        sel25519(a, b, r);
        sel25519(c, d, r);
        if (tick && (i & 31) == 0) tick();
    }
    for (int i = 0; i < 16; i++) { x[i + 16] = a[i]; x[i + 32] = c[i]; x[i + 48] = b[i]; x[i + 64] = d[i]; }
    inv25519(x + 32, x + 32);
    M(x + 16, x + 16, x + 32);
    pack25519(out, x + 16);
    uint8_t acc = 0;
    for (int i = 0; i < 32; i++) acc |= out[i];
    wipe_bytes(z, sizeof z); wipe_bytes(x, sizeof x);
    wipe_bytes(a, sizeof a); wipe_bytes(b, sizeof b); wipe_bytes(c, sizeof c); wipe_bytes(d, sizeof d); wipe_bytes(e, sizeof e); wipe_bytes(f, sizeof f);
    return acc != 0;
}

int x25519_base(uint8_t out[32], const uint8_t sk[32], void (*tick)(void))
{
    static const uint8_t nine[32] = { 9 };
    return x25519(out, sk, nine, tick);
}
