/* core/proto.c — türetmeler */
#include "proto.h"
#include "kdf.h"
#include "sha256.h"
#include "wipe.h"
#include <string.h>

#define LBL(s) (const uint8_t *) (s), sizeof(s) - 1
static const char L_ADDR[] = "BLE91 adres v1", L_WID[] = "BLE91 saat v1", L_COMMIT[] = "BLE91 taahhut v1",
                  L_SAS[] = "BLE91 kod v1", L_PAIR[] = "BLE91 esles v1", L_DEVID[] = "BLE91 cihaz v1",
                  L_SESS[] = "BLE91 oturum anahtar v1";

void proto_addr(uint8_t addr[6], const uint8_t uid[8])
{
    Sha256 s; uint8_t d[32];
    sha256_init(&s); sha256_add(&s, LBL(L_ADDR)); sha256_add(&s, uid, 8); sha256_done(&s, d);
    memcpy(addr, d, 6);
    addr[5] |= 0xC0;
    int zero = (addr[5] & 0x3F) == 0, ones = (addr[5] & 0x3F) == 0x3F;
    for (int i = 0; i < 5; i++) { zero &= addr[i] == 0; ones &= addr[i] == 0xFF; }
    if (zero || ones) addr[0] ^= 1;
}

void proto_wid(uint8_t wid[8], const uint8_t uid[8])
{
    Sha256 s; uint8_t d[32];
    sha256_init(&s); sha256_add(&s, LBL(L_WID)); sha256_add(&s, uid, 8); sha256_done(&s, d);
    memcpy(wid, d, 8);
}

void proto_commit(uint8_t c[16], const uint8_t nw[16], const uint8_t pw[32], const uint8_t pa[32])
{
    Hmac256 h; uint8_t t[32];
    hmac256_init(&h, nw, 16); hmac256_add(&h, LBL(L_COMMIT)); hmac256_add(&h, pw, 32); hmac256_add(&h, pa, 32); hmac256_done(&h, t);
    memcpy(c, t, 16);
}

void proto_sas(char out[7], const uint8_t wid[8], const uint8_t pa[32], const uint8_t pw[32], const uint8_t na[16], const uint8_t nw[16])
{
    static const char S9[] = "012345689";
    Sha256 s; uint8_t d[32];
    sha256_init(&s); sha256_add(&s, LBL(L_SAS)); sha256_add(&s, wid, 8); sha256_add(&s, pa, 32); sha256_add(&s, pw, 32);
    sha256_add(&s, na, 16); sha256_add(&s, nw, 16); sha256_done(&s, d);
    uint32_t v = ((uint32_t) d[0] << 24 | (uint32_t) d[1] << 16 | (uint32_t) d[2] << 8 | d[3]) % 810000u;
    uint32_t low = v % 1000u, t = v / 1000u, d2 = t % 9u;
    t /= 9u;
    out[0] = S9[t / 10u]; out[1] = (char) ('0' + t % 10u); out[2] = S9[d2];
    out[3] = (char) ('0' + low / 100u); out[4] = (char) ('0' + low / 10u % 10u); out[5] = (char) ('0' + low % 10u); out[6] = 0;
}

void proto_pair_key(uint8_t k[32], uint8_t id[8], const uint8_t wid[8], const uint8_t dh[32], const uint8_t pa[32], const uint8_t pw[32], const uint8_t na[16], const uint8_t nw[16])
{
    enum { LP = sizeof L_PAIR - 1 };
    uint8_t salt[32], info[LP + 8 + 64], d[32];
    memcpy(salt, na, 16); memcpy(salt + 16, nw, 16);
    memcpy(info, L_PAIR, LP); memcpy(info + LP, wid, 8); memcpy(info + LP + 8, pa, 32); memcpy(info + LP + 40, pw, 32);
    hkdf256(k, 32, salt, 32, dh, 32, info, sizeof info);
    Sha256 s;
    sha256_init(&s); sha256_add(&s, LBL(L_DEVID)); sha256_add(&s, k, 32); sha256_done(&s, d);
    memcpy(id, d, 8);
    wipe_bytes(d, sizeof d); wipe_bytes(salt, sizeof salt); wipe_bytes(info, sizeof info);
}

void proto_tag(uint8_t t[16], const uint8_t k[32], const char *label, const uint8_t *d, size_t n)
{
    Hmac256 h; uint8_t o[32];
    size_t ln = 0;
    while (label[ln]) ln++;
    hmac256_init(&h, k, 32); hmac256_add(&h, (const uint8_t *) label, ln);
    if (n) hmac256_add(&h, d, n);
    hmac256_done(&h, o);
    memcpy(t, o, 16);
}

void proto_sess_keys(uint8_t kaw[32], uint8_t kwa[32], const uint8_t k[32], const uint8_t z[32], const uint8_t na[16], const uint8_t nw[16], const uint8_t ea[32], const uint8_t ew[32])
{
    enum { LS = sizeof L_SESS - 1 };
    uint8_t salt[32], ikm[64], info[LS + 64], o[64];
    memcpy(salt, na, 16); memcpy(salt + 16, nw, 16);
    memcpy(ikm, k, 32); memcpy(ikm + 32, z, 32);
    memcpy(info, L_SESS, LS); memcpy(info + LS, ea, 32); memcpy(info + LS + 32, ew, 32);
    hkdf256(o, 64, salt, 32, ikm, 64, info, sizeof info);
    memcpy(kaw, o, 32); memcpy(kwa, o + 32, 32);
    wipe_bytes(o, sizeof o); wipe_bytes(ikm, sizeof ikm);
}

void proto_nonce(uint8_t nonce[12], uint32_t ctr)
{
    memset(nonce, 0, 12);
    nonce[4] = (uint8_t) ctr; nonce[5] = (uint8_t) (ctr >> 8); nonce[6] = (uint8_t) (ctr >> 16); nonce[7] = (uint8_t) (ctr >> 24);
}

#include "x25519.h"
#include "aead.h"

static const char L_CONF_A[] = "BLE91 onay a v1", L_CONF_W[] = "BLE91 onay s v1",
                  L_AUTH_A[] = "BLE91 oturum a v1", L_AUTH_W[] = "BLE91 oturum s v1";

#include "wipe.h"
static void wipe(void *v, size_t n) { wipe_bytes(v, n); }
static int hexput(char *r, const uint8_t *b, int n)
{
    static const char HX[] = "0123456789abcdef";
    for (int i = 0; i < n; i++) { r[2 * i] = HX[b[i] >> 4]; r[2 * i + 1] = HX[b[i] & 15]; }
    r[2 * n] = 0;
    return 2 * n;
}
static int say(char *r, const char *s) { int n = 0; while (s[n]) { r[n] = s[n]; n++; } r[n] = 0; return n; }
static uint32_t ld32(const uint8_t *p) { return (uint32_t) p[0] | (uint32_t) p[1] << 8 | (uint32_t) p[2] << 16 | (uint32_t) p[3] << 24; }

static void pair_clear(Proto *p)      /* deneme hakkı geri verilmez: yalnız proto_window_open verir */
{
    p->pair = PP_IDLE; p->codeAt = 0;
    wipe(p->dh, 32); wipe(p->pa, 32); wipe(p->pw, 32); wipe(p->nw, 16); wipe(p->na, 16); wipe(p->code, 7);
}
static void ev_fail(Proto *p) { if (p->event != PE_PAIRED) p->event = PE_FAILED; }   /* alınmamış PE_PAIRED ezilmez */
static int pair_fail(Proto *p, char *r, const char *msg)    /* deneme silinir, main pencereyi kapatır */
{
    p->armed = 0;
    pair_clear(p);
    ev_fail(p);
    return say(r, msg);
}
static void sess_clear(Proto *p)
{
    p->sess = 0; p->authPending = 0; p->cin = p->cout = 0;
    wipe(p->k, 32); wipe(p->kin, 32); wipe(p->kout, 32); wipe(p->id, 8); wipe(p->na2, 16); wipe(p->nw2, 16);
    wipe(p->ea, 32); wipe(p->ew, 32); wipe(p->ewp, 32);
}
static void auth_tag(uint8_t t[16], const Proto *p, const char *label)
{
    uint8_t d[104];
    memcpy(d, p->id, 8); memcpy(d + 8, p->na2, 16); memcpy(d + 24, p->nw2, 16); memcpy(d + 40, p->ea, 32); memcpy(d + 72, p->ewp, 32);
    proto_tag(t, p->k, label, d, sizeof d);
}

void proto_init(Proto *p, const ProtoHw *hw, const uint8_t wid[8], const char *ver)
{
    memset(p, 0, sizeof *p);
    p->hw = hw; memcpy(p->wid, wid, 8); p->ver = ver;
}
void proto_window_open(Proto *p) { proto_cancel(p); if (p->event != PE_PAIRED) p->event = PE_NONE; p->armed = 1; }
void proto_cancel(Proto *p)
{
    if (p->pair != PP_IDLE) ev_fail(p);
    p->armed = 0;
    pair_clear(p);
}
void proto_drop(Proto *p) { if (p->pair != PP_IDLE) proto_cancel(p); sess_clear(p); }
const char *proto_code(const Proto *p) { return p->pair >= PP_SENT_P2 ? p->code : 0; }
int proto_confirm(Proto *p)
{
    if (p->pair != PP_SENT_P2 || p->hw->ms() - p->codeAt < PROTO_CONFIRM_MS) return 0;
    p->pair = PP_CONFIRMED;
    return 1;
}
int proto_take_event(Proto *p) { int v = p->event; p->event = PE_NONE; return v; }
int proto_session(const Proto *p) { return p->sess; }
int proto_pairing(const Proto *p) { return p->pair != PP_IDLE; }   /* ble_app.c: pencere açıkken boş bağlantının 20 sn kuralı */
const uint8_t *proto_session_id(const Proto *p)
{
    static const uint8_t ZERO8[8] = { 0 };
    return p->sess ? p->id : ZERO8;
}

static int open_pair(Proto *p, const uint8_t *b, int n, int window, char *r)
{
    if (p->sess || p->authPending) return say(r, "ERR P STATE");          /* hiçbir şey değişmez */
    if (!window)
    {
        if (p->pair != PP_IDLE) { pair_clear(p); ev_fail(p); }
        return say(r, "ERR P CLOSED");
    }
    if (b[1] == '1' && n == 34 && p->pair == PP_IDLE && p->armed)
    {
        uint8_t skw[32], c[16];
        p->armed = 0;                                                      /* pencerenin tek hakkı (N1) */
        memcpy(p->pa, b + 2, 32);
        if (!p->hw->rand(skw, 32) || !p->hw->rand(p->nw, 16))              /* N2: cevap yok */
        {
            wipe(skw, 32); pair_clear(p); ev_fail(p);
            return 0;
        }
        x25519_base(p->pw, skw, p->hw->tick);
        int ok = x25519(p->dh, skw, p->pa, p->hw->tick);
        wipe(skw, 32);
        if (!ok) return pair_fail(p, r, "ERR P KEY");                       /* PW gönderilmeden (F6) */
        proto_commit(c, p->nw, p->pw, p->pa);
        p->pair = PP_SENT_P1;
        int o = say(r, "P1|"); o += hexput(r + o, p->pw, 32); r[o++] = '|'; o += hexput(r + o, c, 16);
        return o;
    }
    if (b[1] == '2' && n == 18 && p->pair == PP_SENT_P1)
    {
        memcpy(p->na, b + 2, 16);
        proto_sas(p->code, p->wid, p->pa, p->pw, p->na, p->nw);
        p->pair = PP_SENT_P2;
        p->codeAt = p->hw->ms();
        int o = say(r, "P2|"); return o + hexput(r + o, p->nw, 16);
    }
    if (b[1] == '3' && n == 18 && p->pair == PP_SENT_P2) return say(r, "ERR P WAIT");
    if (b[1] == '3' && n == 18 && p->pair == PP_CONFIRMED)
    {
        uint8_t k[32], id[8], t[16];
        proto_pair_key(k, id, p->wid, p->dh, p->pa, p->pw, p->na, p->nw);
        proto_tag(t, k, L_CONF_A, 0, 0);
        if (!ct_eq(t, b + 2, 16)) { wipe(k, 32); return pair_fail(p, r, "ERR P TAG"); }
        if (!p->hw->peer_add(id, k)) { wipe(k, 32); return pair_fail(p, r, "ERR P STORE"); }
        proto_tag(t, k, L_CONF_W, 0, 0);
        wipe(k, 32);
        pair_clear(p);
        p->event = PE_PAIRED;
        int o = say(r, "P3|"); return o + hexput(r + o, t, 16);
    }
    return pair_fail(p, r, "ERR P STATE");                                  /* ikinci P1/P2 dahil (F1) */
}

static int open_auth(Proto *p, const uint8_t *b, int n, char *r)
{
    if (p->sess || p->pair != PP_IDLE) return say(r, "ERR A STATE");      /* hiçbir şey değişmez (F5) */
    if (b[1] == '1' && n == 58)
    {
        uint32_t t0 = p->hw->ms();
        if (p->a1Seen && t0 - p->a1At < PROTO_A1_GAP_MS) return say(r, "ERR A BUSY");
        p->a1Seen = 1; p->a1At = t0;
        sess_clear(p);
        if (!p->hw->peer_find(b + 2, p->k)) { wipe(p->k, sizeof p->k); return say(r, "ERR A UNKNOWN"); }
        memcpy(p->id, b + 2, 8); memcpy(p->na2, b + 10, 16); memcpy(p->ea, b + 26, 32);
        if (!p->hw->rand(p->nw2, 16) || !p->hw->rand(p->ew, 32)) { sess_clear(p); return 0; }   /* N2: cevap yok */
        x25519_base(p->ewp, p->ew, p->hw->tick);
        uint8_t t[16];
        auth_tag(t, p, L_AUTH_W);
        p->authPending = 1;
        int o = say(r, "A1|"); o += hexput(r + o, p->nw2, 16); r[o++] = '|'; o += hexput(r + o, p->ewp, 32); r[o++] = '|';
        return o + hexput(r + o, t, 16);
    }
    if (b[1] == '2' && n == 18 && p->authPending)
    {
        uint8_t t[16], z[32];
        auth_tag(t, p, L_AUTH_A);
        if (!ct_eq(t, b + 2, 16)) { sess_clear(p); return say(r, "ERR A TAG"); }
        int ok = x25519(z, p->ew, p->ea, p->hw->tick);                     /* yalnız TA tuttuktan sonra (F3) */
        if (!ok) { wipe(z, 32); sess_clear(p); return say(r, "ERR A KEY"); }
        uint8_t kin[32], kout[32], id[8];
        proto_sess_keys(kin, kout, p->k, z, p->na2, p->nw2, p->ea, p->ewp);
        wipe(z, 32);
        memcpy(id, p->id, 8);
        sess_clear(p);
        memcpy(p->kin, kin, 32); memcpy(p->kout, kout, 32); wipe(kin, 32); wipe(kout, 32);
        memcpy(p->id, id, 8);                                              /* K X için (N3) */
        p->sess = 1;
        return say(r, "A2|OK");
    }
    sess_clear(p);
    return say(r, "ERR A STATE");
}

int proto_open(Proto *p, const uint8_t *b, int n, int window, char *r, int rmax)
{
    if (rmax < 140 || n < 1) return -1;
    if (b[0] == 'H' && n == 1)                          /* "H|1|sürüm|wid|pencere|oturum"; sürüm en çok 40 karakter */
    {
        int o = say(r, "H|1|");
        for (int i = 0; p->ver[i] && i < 40; i++) r[o++] = p->ver[i];
        r[o++] = '|';
        o += hexput(r + o, p->wid, 8);
        r[o++] = '|'; r[o++] = window ? '1' : '0'; r[o++] = '|'; r[o++] = p->sess ? '1' : '0'; r[o] = 0;
        return o;
    }
    if (b[0] == 'P' && n >= 2) return open_pair(p, b, n, window, r);
    if (b[0] == 'A' && n >= 2) return open_auth(p, b, n, r);
    if (b[0] == 'O' && n == 2 && b[1] == '?')          /* sahip kartı (dev19): eşleşmesiz okunur, hiçbir durum değişmez */
    {
        int o = p->hw->owner ? p->hw->owner(r, rmax) : 0;
        return o > 0 && o < rmax ? o : say(r, "O|||");
    }
    return -1;                                          /* 'O' 'W' dahil: yazma yalnız oturumdan */
}

int proto_unseal(Proto *p, const uint8_t *in, int n, uint8_t *pt)
{
    if (!p->sess) return -1;                                               /* oturum yok: hiçbir şey değişmez */
    int m = n - PROTO_OVER;
    if (m < 0 || m > PROTO_PT_MAX || in[0] != 'Z') { sess_clear(p); return -1; }
    uint32_t c = ld32(in + 1);
    uint8_t nonce[12];
    proto_nonce(nonce, c);
    if (p->cin == 0xFFFFFFFFu) { sess_clear(p); return -1; }                /* alıcı sayacı taştı */
    if (c != p->cin + 1u || !aead_open(pt, in + 5, (size_t) m, in + 5 + m, in, 5, p->kin, nonce)) { sess_clear(p); return -1; }
    if (m > 0 && (pt[0] == 'H' || pt[0] == 'P' || (pt[0] == 'A' && m >= 2 && (pt[1] == '1' || pt[1] == '2')))) { sess_clear(p); return -1; }   /* F5: açık komut biçimleri; A, AR, AW geçer */
    p->cin = c;
    return m;
}

int proto_seal(Proto *p, const uint8_t *pt, int n, uint8_t *out)
{
    if (!p->sess || n < 0 || n > PROTO_PT_MAX) return -1;
    if (p->cout >= 0xFFFFFFFEu) { sess_clear(p); return -1; }              /* F4 */
    uint32_t c = ++p->cout;
    uint8_t nonce[12];
    out[0] = 'Z'; out[1] = (uint8_t) c; out[2] = (uint8_t) (c >> 8); out[3] = (uint8_t) (c >> 16); out[4] = (uint8_t) (c >> 24);
    proto_nonce(nonce, c);
    aead_seal(out + 5, out + 5 + n, pt, (size_t) n, out, 5, p->kout, nonce);
    return n + PROTO_OVER;
}
