/* core/peers.c — eşleşmiş cihaz kayıtları (core/peers.h). Yalnız store API'si; K okunduğu her yerel dizi silinir. */
#include "peers.h"
#include "store.h"
#include "wipe.h"
#include <string.h>

int peer_pick(const uint8_t used[PEER_SLOTS], const uint32_t seq[PEER_SLOTS])
{
    for (int s = 0; s < PEER_SLOTS; s++) if (!used[s]) return s;
    int best = 0;
    for (int s = 1; s < PEER_SLOTS; s++) if (seq[s] < seq[best]) best = s;
    return best;
}

/* Yuvanın kaydı r'ye; 44 baytlık kayıt varsa 1. Çağıran r'yi siler. */
static int rec_get(int s, uint8_t r[PEER_REC]) { return store_get((uint8_t) (PEER_KEY0 + s), r, PEER_REC) == PEER_REC; }
static int id_eq(const uint8_t *a, const uint8_t *b) { int d = 0; for (int i = 0; i < 8; i++) d |= a[i] ^ b[i]; return d == 0; }   /* memcmp yok (-nostdlib) */
static uint32_t rec_seq(const uint8_t r[PEER_REC]) { return (uint32_t) r[40] | (uint32_t) r[41] << 8 | (uint32_t) r[42] << 16 | (uint32_t) r[43] << 24; }

/* Dolu yuvalar ve sıraları; dolu sayısını döndürür. */
static int scan(uint8_t used[PEER_SLOTS], uint32_t seq[PEER_SLOTS])
{
    uint8_t r[PEER_REC];
    int n = 0;
    for (int s = 0; s < PEER_SLOTS; s++)
    {
        used[s] = (uint8_t) rec_get(s, r);
        seq[s] = used[s] ? rec_seq(r) : 0;
        n += used[s];
    }
    wipe_bytes(r, sizeof r);
    return n;
}

int peer_count(void) { uint8_t u[PEER_SLOTS]; uint32_t q[PEER_SLOTS]; return scan(u, q); }

int peer_replace_slot(void)
{
    uint8_t u[PEER_SLOTS]; uint32_t q[PEER_SLOTS];
    return scan(u, q) == PEER_SLOTS ? peer_pick(u, q) : -1;
}

int peer_find(const uint8_t id[8], uint8_t key[32])
{
    uint8_t r[PEER_REC];
    int found = 0;
    for (int s = 0; s < PEER_SLOTS && !found; s++)
        if (rec_get(s, r) && id_eq(r, id)) { memcpy(key, r + 8, 32); found = 1; }
    wipe_bytes(r, sizeof r);
    return found;
}

int peer_add(const uint8_t id[8], const uint8_t key[32])
{
    uint8_t u[PEER_SLOTS], r[PEER_REC];
    uint32_t q[PEER_SLOTS], top = 0;
    scan(u, q);
    for (int s = 0; s < PEER_SLOTS; s++) if (u[s] && q[s] > top) top = q[s];
    int s = peer_pick(u, q);
    uint32_t v = top + 1u;
    memcpy(r, id, 8); memcpy(r + 8, key, 32);
    r[40] = (uint8_t) v; r[41] = (uint8_t) (v >> 8); r[42] = (uint8_t) (v >> 16); r[43] = (uint8_t) (v >> 24);
    int ok = store_put((uint8_t) (PEER_KEY0 + s), r, PEER_REC) == 0;
    wipe_bytes(r, sizeof r);
    return ok;
}

int peer_forget(const uint8_t id[8])
{
    uint8_t r[PEER_REC];
    int ok = 1;
    for (int s = 0; s < PEER_SLOTS; s++)
        if (rec_get(s, r) && id_eq(r, id) && store_put((uint8_t) (PEER_KEY0 + s), 0, 0)) ok = 0;
    wipe_bytes(r, sizeof r);
    return ok;
}

int peer_forget_all(void)
{
    int ok = 1;
    for (int s = 0; s < PEER_SLOTS; s++) if (store_put((uint8_t) (PEER_KEY0 + s), 0, 0)) ok = 0;
    return ok;
}
