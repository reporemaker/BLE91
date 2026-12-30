/* Yalnız test: saatin gerçek protokol motorunu (core/proto.c) Python'dan sürmek için paylaşımlı kitaplık.
   Firmware'e girmez. make proto-shim derler, ota/test_proto_client.py ctypes ile yükler.
   Tek bir statik Proto ve ProtoHw tutar:
   - rand: tohumlu SHA-256 sayaç akışı (belirleyici; shim_seed ile Python tohumlar), shim_rand_fail ile hata benzetimi (N2);
   - ms: Python'un ayarladığı sayaç (shim_set_ms), gerçek bekleme yok;
   - peer_find / peer_add: 4 yuvalı bellek tablosu; dolunca en düşük sıralının yerine yazar (core/peers.h ile aynı kural);
   - owner (dev19): sahip kartı, gerçek core/owner.c ile; depo üç alanlık bellek tablosu (main.c'nin store_get/put/fits yerine).
     shim_owner_cmd main.c ble_on_cmd'in oturumdaki 'O' '?' / 'O' 'W' yolunu taklit eder. */
#include <stdint.h>
#include <string.h>
#include "proto.h"
#include "sha256.h"
#include "owner.h"

#define SLOTS 4
static Proto P;
static ProtoHw HW;
static char ver[41];
static uint32_t now;
static uint8_t seed[32];
static uint32_t rctr;
static int rfail;
static struct { int used; uint8_t id[8], k[32]; uint32_t seq; } peers[SLOTS];

static int hw_rand(uint8_t *out, size_t n)
{
    if (rfail) return 0;                                   /* N2: çıktıya dokunulmaz */
    while (n)
    {
        Sha256 s; uint8_t d[32], c[4] = { (uint8_t) rctr, (uint8_t) (rctr >> 8), (uint8_t) (rctr >> 16), (uint8_t) (rctr >> 24) };
        rctr++;
        sha256_init(&s); sha256_add(&s, seed, 32); sha256_add(&s, c, 4); sha256_done(&s, d);
        size_t m = n < 32 ? n : 32;
        memcpy(out, d, m); out += m; n -= m;
    }
    return 1;
}
static uint32_t hw_ms(void) { return now; }
static int hw_find(const uint8_t id[8], uint8_t key[32])
{
    for (int i = 0; i < SLOTS; i++)
        if (peers[i].used && memcmp(peers[i].id, id, 8) == 0) { memcpy(key, peers[i].k, 32); return 1; }
    return 0;
}
static int hw_add(const uint8_t id[8], const uint8_t key[32])
{
    int pick = -1; uint32_t top = 0;
    for (int i = 0; i < SLOTS; i++) if (peers[i].used && peers[i].seq > top) top = peers[i].seq;
    for (int i = 0; i < SLOTS && pick < 0; i++) if (!peers[i].used) pick = i;
    if (pick < 0)
    {
        pick = 0;
        for (int i = 1; i < SLOTS; i++) if (peers[i].seq < peers[pick].seq) pick = i;
    }
    peers[pick].used = 1; memcpy(peers[pick].id, id, 8); memcpy(peers[pick].k, key, 32); peers[pick].seq = top + 1;
    return 1;
}

/* Sahip kartı deposu: anahtar OWN_KEY0 + alan; ownFull ile "depo dolu" benzetimi (yazma sığmaz, silme sığar). */
static uint8_t ownVal[OWN_FIELDS][64]; static int ownLen[OWN_FIELDS], ownFull;
static int own_slot(uint8_t key) { return key >= OWN_KEY0 && key < OWN_KEY0 + OWN_FIELDS ? key - OWN_KEY0 : -1; }
static int own_get(uint8_t key, void *buf, int max)
{
    int f = own_slot(key);
    if (f < 0 || !ownLen[f] || ownLen[f] > max) return -1;
    memcpy(buf, ownVal[f], (size_t) ownLen[f]);
    return ownLen[f];
}
static int own_put(uint8_t key, const void *d, int len)
{
    int f = own_slot(key);
    if (f < 0 || len < 0 || len > 60 || (len && ownFull)) return -1;
    memcpy(ownVal[f], d, (size_t) len); ownLen[f] = len;
    return 0;
}
static int own_fits(uint8_t key, int len) { return own_slot(key) >= 0 && (len == 0 || !ownFull); }
static uint32_t own_live(void)
{
    uint32_t n = 8;
    for (int f = 0; f < OWN_FIELDS; f++) if (ownLen[f]) n += 8u + (ownLen[f] > 4 ? (uint32_t) ((ownLen[f] - 4 + 7) / 8) * 8u : 0u);
    return n;
}
static int ownChanged;                                     /* main.c'de sıkıştırma isteği */
static void own_changed(void) { ownChanged++; }
static const OwnerHw OWNHW = { own_get, own_put, own_fits, own_live, own_changed };
static int hw_owner(char *r, int rmax) { return owner_line(&OWNHW, r, rmax); }

/* Motoru ve rastgele akışı sıfırlar; eşleşmiş kayıtlara ve ms'ye dokunmaz (saat yeniden açılsa da depo kalır). */
void shim_init(const uint8_t wid[8], const char *v)
{
    size_t i = 0;
    for (; v[i] && i < sizeof ver - 1; i++) ver[i] = v[i];
    ver[i] = 0;
    HW.rand = hw_rand; HW.ms = hw_ms; HW.peer_find = hw_find; HW.peer_add = hw_add; HW.tick = 0; HW.owner = hw_owner;
    memset(seed, 0, sizeof seed); rctr = 0; rfail = 0;
    proto_init(&P, &HW, wid, ver);
}
void shim_seed(const uint8_t *s, int n) { memset(seed, 0, sizeof seed); if (n > 0) memcpy(seed, s, n < 32 ? (size_t) n : 32); rctr = 0; }
void shim_rand_fail(int on) { rfail = on; }
void shim_set_ms(uint32_t ms) { now = ms; }
uint32_t shim_get_ms(void) { return now; }

void shim_window_open(void) { proto_window_open(&P); }
int shim_open(const uint8_t *b, int n, int window, char *r, int rmax) { return proto_open(&P, b, n, window, r, rmax); }
int shim_unseal(const uint8_t *in, int n, uint8_t *pt) { return proto_unseal(&P, in, n, pt); }
int shim_seal(const uint8_t *pt, int n, uint8_t *out) { return proto_seal(&P, pt, n, out); }
int shim_code(char out[7])
{
    const char *c = proto_code(&P);
    if (!c) { out[0] = 0; return 0; }
    memcpy(out, c, 7);
    return 1;
}
int shim_confirm(void) { return proto_confirm(&P); }
void shim_cancel(void) { proto_cancel(&P); }
void shim_drop(void) { proto_drop(&P); }
int shim_take_event(void) { return proto_take_event(&P); }
int shim_session(void) { return proto_session(&P); }
void shim_session_id(uint8_t out[8]) { memcpy(out, proto_session_id(&P), 8); }
/* Sayaç sınırlarını sınamak için: oturumdaki alınan/gönderilen sayaçlarını doğrudan kurar. */
void shim_set_ctr(uint32_t cin, uint32_t cout) { P.cin = cin; P.cout = cout; }

int shim_peer_count(void)
{
    int c = 0;
    for (int i = 0; i < SLOTS; i++) c += peers[i].used;
    return c;
}
int shim_peer_key(const uint8_t id[8], uint8_t k[32]) { return hw_find(id, k); }
int shim_forget(const uint8_t id[8])
{
    for (int i = 0; i < SLOTS; i++)
        if (peers[i].used && memcmp(peers[i].id, id, 8) == 0) { memset(&peers[i], 0, sizeof peers[i]); return 1; }
    return 0;
}
void shim_forget_all(void) { memset(peers, 0, sizeof peers); }

/* Sahip kartı (dev19). shim_owner_cmd: oturumda açılmış komut 'O' '?' ya da 'O' 'W' (main.c ble_on_cmd ile aynı yol);
   başka komutta -1. shim_owner_clear: depodaki kartı siler (saat yeniden açılsa da kart kalır: shim_init dokunmaz). */
int shim_owner_cmd(const uint8_t *b, int n, char *r, int rmax)
{
    if (n == 2 && b[0] == 'O' && b[1] == '?') return owner_line(&OWNHW, r, rmax);
    if (n >= 2 && b[0] == 'O' && b[1] == 'W' && rmax >= 16) return owner_write(&OWNHW, b, n, r);
    return -1;
}
void shim_owner_clear(void) { memset(ownVal, 0, sizeof ownVal); memset(ownLen, 0, sizeof ownLen); ownFull = 0; ownChanged = 0; }
int shim_owner_changes(void) { return ownChanged; }
void shim_owner_full(int on) { ownFull = on; }
