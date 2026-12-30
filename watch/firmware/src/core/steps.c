/* Adım sayar: bkz. steps.h */
#include "steps.h"
#include "store.h"

void steps_init(Steps *s)
{
    s->today = s->total = 0;
    s->raw = s->day = 0;
    s->on = 1; s->foreign = 1;                                       /* kullanıcı kararı (23 Aralık 2026): açık, yabancı okuyabilir */
}

void steps_chip_reset(Steps *s) { s->raw = 0; }

void steps_feed(Steps *s, uint16_t raw, uint16_t day, uint32_t secs)
{
    uint32_t d = (uint16_t) (raw - s->raw);                          /* 16 bit fark: sayacın sarması doğru çıkar */
    uint32_t max = secs > (0xFFFFu - STEPS_SLACK) / STEPS_RATE_MAX ? 0xFFFFu : secs * STEPS_RATE_MAX + STEPS_SLACK;
    if (d > max) d = raw;                                            /* çip sıfırlanmış: sayaç 0'dan başladı */
    s->raw = raw;
    s->total = (s->total + d) & STEPS_MAX;                           /* 31 bit, sarılır */
    if (s->today > STEPS_MAX) s->today = STEPS_MAX;
    s->today = d > STEPS_MAX - s->today ? STEPS_MAX : s->today + d;   /* fark önce eski güne */
    if (!day) return;                                                /* saat kurulu değil: dönüm yok, son bilinen gün kalır */
    if (s->day && day != s->day) s->today = 0;                       /* ileri ya da geri: yeni gün */
    s->day = day;
}

int steps_get(const Steps *s, int what, int open, int chip_ok)
{
    if (!s->on || !chip_ok || (open && !s->foreign)) return -1;
    if (what == STEPS_TODAY) return (int) (s->today & STEPS_MAX);
    if (what == STEPS_TOTAL) return (int) (s->total & STEPS_MAX);
    return -1;
}

int steps_flags(const Steps *s) { return (s->on ? STEPS_F_ON : 0) | (s->foreign ? STEPS_F_FOREIGN : 0); }

int steps_set_flags(Steps *s, int flags)
{
    if (flags < 0 || (flags & ~STEPS_F_ALL)) return 0;
    s->on = (flags & STEPS_F_ON) != 0;
    s->foreign = (flags & STEPS_F_FOREIGN) != 0;
    return 1;
}

void steps_pack(const Steps *s, uint8_t v[STEPS_REC])
{
    v[0] = STEPS_FORMAT;
    v[1] = (uint8_t) steps_flags(s);
    v[2] = (uint8_t) s->day; v[3] = (uint8_t) (s->day >> 8);
    for (int i = 0; i < 4; i++) v[4 + i] = (uint8_t) (s->today >> (8 * i));
}

int steps_unpack(Steps *s, const uint8_t *v, int n)
{
    if (n != STEPS_REC || v[0] != STEPS_FORMAT || (v[1] & ~STEPS_F_ALL)) return 0;
    uint32_t t = (uint32_t) v[4] | (uint32_t) v[5] << 8 | (uint32_t) v[6] << 16 | (uint32_t) v[7] << 24;
    steps_set_flags(s, v[1]);
    s->day = (uint16_t) (v[2] | v[3] << 8);
    s->today = t > STEPS_MAX ? STEPS_MAX : t;
    return 1;
}

uint32_t steps_bkp_word(const Steps *s) { return STEPS_BKP_MAGIC << 24 | (uint32_t) steps_flags(s) << 16 | s->day; }

int steps_bkp_load(Steps *s, uint32_t today, uint32_t total, uint32_t word)
{
    if (word >> 24 != STEPS_BKP_MAGIC || ((word >> 16) & 0xFFu & ~(uint32_t) STEPS_F_ALL)) return 0;
    steps_set_flags(s, (int) ((word >> 16) & 0xFFu));
    s->day = (uint16_t) word;
    s->today = today > STEPS_MAX ? STEPS_MAX : today;
    s->total = total & STEPS_MAX;
    return 1;
}

/* 1970'ten gün (Howard Hinnant'ın formülü; k_clock dev20'ye kadar bunu kendisi hesaplıyordu) - 2000'e kadarki gün + 1 */
uint16_t steps_day(int y, int mo, int d)
{
    if (y < 2000 || y > 2099 || mo < 1 || mo > 12 || d < 1 || d > 31) return 0;
    if (mo <= 2) y--;
    int era = y / 400, yoe = y - era * 400, doy = (153 * (mo + (mo > 2 ? -3 : 9)) + 2) / 5 + d - 1;
    int days = era * 146097 + yoe * 365 + yoe / 4 - yoe / 100 + doy - 719468;
    return (uint16_t) (days - (int) STEPS_DAY_1970 + 1);
}

int steps_rec_fits(int had, uint32_t live)
{
    if (had) return 1;                                               /* aynı boy: yeniden yazma büyümez */
    return live <= STORE_PAGE - STEPS_STORE_COST - STEPS_SPARE;
}
