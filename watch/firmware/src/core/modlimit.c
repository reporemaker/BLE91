/* Modül depo payı ve yabancı modül sınırları: bkz. modlimit.h */
#include "modlimit.h"
#include "store.h"

uint32_t mod_store_cost(int n)
{
    if (n <= 0) return 0;
    return 8u + (n > 4 ? (uint32_t) ((n - 4 + 7) / 8) * 8u : 0u);   /* core/store.c rec_size ile aynı */
}

int mod_quota_ok(const int own[MOD_KEYS], int key, int n, uint32_t others)
{
    if (key < 0 || key >= MOD_KEYS || n < 0 || n > STORE_MAX) return 0;
    if (n == 0) return 1;                                            /* silmek yer açar */
    uint32_t mine = mod_store_cost(n);
    for (int k = 0; k < MOD_KEYS; k++) if (k != key) mine += mod_store_cost(own[k]);
    return mine <= MOD_QUOTA_EACH && others <= MOD_QUOTA_ALL && mine <= MOD_QUOTA_ALL - others;
}

_Static_assert(MOD_KERNEL_RESERVE + MOD_POOL_ALL <= STORE_PAGE, "çekirdek payı + modül havuzu depo sayfasına sığmalı");
_Static_assert(MOD_QUOTA_OURS == MOD_KEYS * 64u, "bizim modül sınırı: 7 anahtar x en büyük kayıt");

int mod_pool_ok(const int own[MOD_KEYS], int key, int n, int open, uint32_t others_open, uint32_t others_all)
{
    if (key < 0 || key >= MOD_KEYS || n < 0 || n > STORE_MAX) return 0;
    if (n == 0) return 1;                                            /* silmek yer açar */
    if (mod_store_cost(n) <= mod_store_cost(own[key])) return 1;     /* büyümüyor: toplam artmaz */
    uint32_t mine = mod_store_cost(n);
    for (int k = 0; k < MOD_KEYS; k++) if (k != key) mine += mod_store_cost(own[k]);
    if (mine > (open ? MOD_QUOTA_EACH : MOD_QUOTA_OURS)) return 0;
    if (others_all > MOD_POOL_ALL || mine > MOD_POOL_ALL - others_all) return 0;
    return !open || (others_open <= MOD_QUOTA_ALL && mine <= MOD_QUOTA_ALL - others_open);
}

/* Kovayı şimdiye getirir, hak harcamaz. Dolu kovada at = now: dolu beklemek kredi biriktirmez, ilk seri tam cap kadar olur. */
static void bucket_refill(ModBucket *b, uint32_t now, uint32_t cap, uint32_t period)
{
    if (!b->init) { b->init = 1; b->tokens = cap; b->at = now; }
    if (b->tokens >= cap) { b->tokens = cap; b->at = now; return; }
    /* geçen süre işaretsiz fark: taşmada doğru, 24,8 günden uzun aralıkta da dolar (işaretli fark orada eksiye düşüp dolmazdı) */
    uint32_t add = period ? (now - b->at) / period : 0;
    if (add)
    {
        b->tokens = add >= cap - b->tokens ? cap : b->tokens + add;
        b->at = b->tokens == cap ? now : b->at + add * period;       /* dolmadıysa artan süre bir sonraki hakka sayılır */
    }
}

int mod_adv_ok(int open) { return !open; }

int mod_key_writable(int open, int key)
{
    if (key < 0 || key >= MOD_KEYS) return 0;
    return !open || key != MOD_KEY_SETTINGS;
}

int mod_bucket_take(ModBucket *b, uint32_t now, uint32_t cap, uint32_t period)
{
    bucket_refill(b, now, cap, period);
    if (!b->tokens) return 0;
    b->tokens--;
    return 1;
}

ModSetVerdict mod_set_verdict(int same, int quota_ok, ModBucket *own, ModBucket *all, uint32_t now)
{
    if (same) return MOD_SET_SAME;
    if (!quota_ok) return MOD_SET_REFUSE;
    /* önce ikisine de hak var mı bak, sonra ikisinden birden harca: ortak kova boşken modülün kendi hakkı yanmaz, böylece
       başkalarının yazmaları yüzünden masum modül suçlanmaz */
    bucket_refill(own, now, MOD_SET_CAP, MOD_SET_PERIOD_MS);
    bucket_refill(all, now, MOD_SETALL_CAP, MOD_SETALL_PERIOD_MS);
    if (!own->tokens) return MOD_SET_BLAME;
    if (!all->tokens) return MOD_SET_REFUSE;
    own->tokens--; all->tokens--;
    return MOD_SET_ALLOW;
}

ModSetVerdict mod_kset_verdict(int open, int key, int same, int quota_ok, ModBucket *own, ModBucket *all, uint32_t now)
{
    if (!mod_key_writable(open, key)) return MOD_SET_REFUSE;        /* kilit önce: hak harcanmaz, modül suçlanmaz */
    if (open) return mod_set_verdict(same, quota_ok, own, all, now);
    if (same) return MOD_SET_SAME;
    return quota_ok ? MOD_SET_ALLOW : MOD_SET_REFUSE;
}

ModYsVerdict mod_ys_verdict(int foreign, int n, int same, int room, ModBucket *cfg, uint32_t now)
{
    if (!foreign || !cfg || n < 0 || n > STORE_MAX) return MOD_YS_BAD;
    if (same) return MOD_YS_SAME;
    /* önce hak var mı bak, sonra pay: ikisi de tutunca harca (FULL hak yakmaz, kova boşken BUSY kotadan önce) */
    bucket_refill(cfg, now, MOD_CFG_CAP, MOD_CFG_PERIOD_MS);
    if (!cfg->tokens) return MOD_YS_BUSY;
    if (!room) return MOD_YS_FULL;
    cfg->tokens--;
    return MOD_YS_WRITE;
}

const char *mod_ys_reply(ModYsVerdict v)
{
    switch (v)
    {
    case MOD_YS_WRITE: return "OK YS";
    case MOD_YS_SAME:  return "OK YS =";
    case MOD_YS_BUSY:  return "ERR YS BUSY";
    case MOD_YS_FULL:  return "ERR YS FULL";
    default:           return "ERR YS";
    }
}
