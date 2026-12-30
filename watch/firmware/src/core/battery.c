#include "battery.h"

void batt_new(Batt *b, uint32_t cap)
{
    b->used = b->secs = b->seed = 0; b->seeded = 0;
    b->rate = b->dayUsed = b->daySecs = 0;
    b->cap = cap ? cap : BATT_CAP_DEFAULT;
    for (unsigned i = 0; i < BATT_HIST; i++) b->hist[i] = 0;
}
void batt_charge(Batt *b, uint32_t uas) { if (b->used <= 0xFFFFFFFFu - uas) b->used += uas; }

/* µA, tahmin (ölçülmedi). Dayanaklar:
   - Taban 10: üreticinin "varsayılan ayarlarla yaklaşık 10 ay" değeri (75 mAh / 300 gün). O kullanımda
     Bluetooth yalnız tuşla açılır; saat, ekran ve sensörün hafif kullanımı bunun içindedir.
   - İvmeölçer +7: ST veri sayfası 50 Hz düşük güçte 6,5 µA veriyor; biz vuruş için 400 Hz kullanıyoruz
     (gerçeği daha yüksek olabilir).
   - Adım sayar +2 (dev21, tahmin, ölçülmedi): veri sayfası (DS14071) ayrı bir değer vermiyor; algoritma 25 Hz'de ayrı düşük güç
     alanında çalışıyor; bir kullanıcının ölçümü 25 Hz ULP'de bütün çip için yaklaşık 6 µA (ST değeri değil). Çip zaten 400 Hz'de
     (+7). Okumanın işlemci payı (dakikada bir, ~1 ms) ihmal edilir.
   - Radyo: alıcı 4,5 mA, verici 5,2 mA (ST DS11929). Saniyede bir yayın ~10, 2,5 sn'de bir ~4,
     100 ms'de bir ~90. Bağlıyken boşta (~2 sn'de bir olay) ~3, hızlı (30-50 ms, komut sırasında) ~60.
   - Işık: beyaz LED. Çalma: buzzer + işlemci uyanık. */
uint32_t batt_current(int f)
{
    uint32_t ua = 10;
    if (f & BP_ACCEL) ua += 7;
    if (f & BP_STEPS) ua += 2;
    if (f & BP_ADV_FAST) ua += 90;
    if (f & BP_ADV_SLOW) ua += 10;
    if (f & BP_ADV_SLOWER) ua += 4;
    if (f & BP_CONN) ua += 3;
    if (f & BP_CONN_FAST) ua += 60;
    if (f & BP_LED) ua += 3000;
    if (f & BP_RING) ua += 5000;
    if (f & BP_AWAKE) ua += 200;
    return ua;
}
void batt_tick(Batt *b, int flags)
{
    uint32_t ua = batt_current(flags);
    if (b->used <= 0xFFFFFFFFu - ua) b->used += ua;
    if (b->secs != 0xFFFFFFFFu) b->secs++;
    b->dayUsed += ua;
    if (++b->daySecs >= 86400u)
    {
        uint32_t r = b->dayUsed / 86400u;
        if (!r) r = 1;
        b->rate = b->rate ? (b->rate + r + 1u) / 2u : r;
        for (unsigned i = BATT_HIST - 1u; i > 0; i--) b->hist[i] = b->hist[i - 1];
        b->hist[0] = (uint16_t) r;
        b->dayUsed = b->daySecs = 0;
    }
}
void batt_seed(Batt *b, int pct)
{
    if (pct < 0) pct = 0;
    if (pct > 100) pct = 100;
    uint32_t s = b->cap / 100u * (uint32_t) (100 - pct);
    if (!b->seeded) { b->seeded = 1; b->seed = s; b->used += s; }
    else if (b->secs < 3600u && s < b->seed) { b->used -= b->seed - s; b->seed = s; }   /* pil dinlendikçe yükselen okuma */
}
static uint32_t left(const Batt *b) { return b->cap > b->used ? b->cap - b->used : 0; }
int batt_pct(const Batt *b) { return (int) ((left(b) + b->cap / 200u) / (b->cap / 100u)); }
uint32_t batt_rate(const Batt *b)
{
    uint32_t sum = 0;
    unsigned i;
    for (i = 0; i < BATT_HIST && b->hist[i]; i++) sum += b->hist[i];
    if (i == BATT_HIST) return (sum + BATT_HIST / 2u) / BATT_HIST;   /* 4 tam gün: düz ortalama (dev23) */
    uint32_t base = b->rate ? b->rate : BATT_RATE_DEFAULT;
    uint32_t left = b->daySecs < 86400u ? 86400u - b->daySecs : 0;
    uint32_t today = (b->dayUsed + base * left) / 86400u;  /* günün kalanı eski düzende geçecek sayılır */
    uint32_t r = b->rate ? (b->rate + today) / 2u : today;
    return r ? r : 1;
}
int batt_days(const Batt *b, int mv)
{
    if (!b->seeded) return -1;
    uint32_t d = left(b) / 86400u / batt_rate(b);
    if (mv > 0 && mv < 2500 && d > 1) d = 1;
    return d > 999 ? 999 : (int) d;
}
int batt_same_cell(int power_on, int boot_mv, int snap_mv)
{
    if (!power_on) return 1;                                           /* güncelleme ya da yeniden başlatma */
    if (boot_mv <= 0) return 0;
    return boot_mv < 2850 && boot_mv <= snap_mv + 100;                 /* yeni pil yük altında bile 2,85 V'un üstündedir */
}
uint32_t batt_learn(const Batt *old, int last_mv)
{
    if (!old->seeded || old->seed > old->cap / 10u) return 0;          /* dolu başlamamış */
    if (last_mv <= 0 || last_mv >= 2600) return 0;                     /* boşalmadan çıkarılmış */
    uint32_t run = old->used - old->seed;
    if (run < 20u * BATT_UAS_PER_MAH) return 0;
    if (run < 30u * BATT_UAS_PER_MAH) run = 30u * BATT_UAS_PER_MAH;
    if (run > 150u * BATT_UAS_PER_MAH) run = 150u * BATT_UAS_PER_MAH;
    return run;
}
void batt_hist_pack(const Batt *b, uint32_t w[2])
{
    w[0] = (uint32_t) b->hist[0] | (uint32_t) b->hist[1] << 16;
    w[1] = (uint32_t) b->hist[2] | (uint32_t) b->hist[3] << 16;
}
void batt_hist_unpack(Batt *b, const uint32_t w[2])
{
    const uint16_t h[BATT_HIST] = { (uint16_t) w[0], (uint16_t) (w[0] >> 16), (uint16_t) w[1], (uint16_t) (w[1] >> 16) };
    int gap = 0;
    for (unsigned i = 0; i < BATT_HIST; i++) { if (!h[i]) gap = 1; b->hist[i] = gap ? 0 : h[i]; }
}
