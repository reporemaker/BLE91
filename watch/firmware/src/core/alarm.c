#include "alarm.h"

#define ALARM_MAGIC 0xA1000000u

void alarm_init(Alarm *a)
{
    for (int i = 0; i < ALARM_SLOTS; i++) { AlarmSlot e = { 0, 0, 0, 0 }; a->s[i] = e; }
    AlarmSlot first = { 7, 0, AL_DAILY, AL_USED };
    a->s[0] = first;
    a->chime_on = 0;
}

int alarm_on(const Alarm *a) { return (a->s[0].opt & AL_ON) != 0; }
void alarm_set_on(Alarm *a, int on) { a->s[0].opt = (uint8_t) ((a->s[0].opt & ~AL_ON) | (on ? AL_ON : 0)); }
int alarm_any(const Alarm *a)
{
    for (int i = 0; i < ALARM_SLOTS; i++) if ((a->s[i].opt & (AL_ON | AL_USED)) == (AL_ON | AL_USED)) return 1;
    return 0;
}

void alarm_cycle(Alarm *a)
{
    int st = alarm_on(a) | (a->chime_on << 1);           /* 0 kapalı, 1 alarm, 2 çan, 3 ikisi */
    st = (st + 1) & 3;
    alarm_set_on(a, st & 1); a->chime_on = (uint8_t) (st >> 1);
}

uint32_t alarm_pack(const Alarm *a)
{
    return ALARM_MAGIC | (uint32_t) (a->chime_on << 17) | (uint32_t) (alarm_on(a) << 16) | (uint32_t) (a->s[0].h << 8) | a->s[0].m;
}
int alarm_unpack(Alarm *a, uint32_t v)
{
    if ((v & 0xFFFC0000u) != ALARM_MAGIC || ((v >> 8) & 0xFF) > 23 || (v & 0xFF) > 59) return 0;
    a->s[0].h = (uint8_t) (v >> 8); a->s[0].m = (uint8_t) v;
    alarm_set_on(a, (v >> 16) & 1); a->chime_on = (v >> 17) & 1;
    return 1;
}

void alarm_table(const Alarm *a, uint8_t out[ALARM_BYTES])
{
    for (int i = 0; i < ALARM_SLOTS; i++)
    {
        out[4 * i] = a->s[i].h; out[4 * i + 1] = a->s[i].m; out[4 * i + 2] = a->s[i].days; out[4 * i + 3] = a->s[i].opt;
    }
}
int alarm_table_set(Alarm *a, const uint8_t in[ALARM_BYTES])
{
    if (!(in[3] & AL_USED)) return 0;                    /* saatteki alarm silinemez */
    for (int i = 0; i < ALARM_SLOTS; i++)
    {
        const uint8_t *e = in + 4 * i;
        if (e[0] > 23 || e[1] > 59 || e[2] > AL_DAILY || (e[3] & ~AL_OPTS)) return 0;
        if ((e[3] & AL_ON) && !(e[3] & AL_USED)) return 0;
    }
    for (int i = 0; i < ALARM_SLOTS; i++)
    {
        AlarmSlot e = { in[4 * i], in[4 * i + 1], in[4 * i + 2], in[4 * i + 3] };
        a->s[i] = e;
    }
    return 1;
}

static int fires(const AlarmSlot *s, int h, int m, int wd)
{
    return (s->opt & (AL_ON | AL_USED)) == (AL_ON | AL_USED) && s->h == h && s->m == m && (!s->days || (s->days & (1u << wd)));
}
Ring alarm_minute(const Alarm *a, int h, int m, int wd, int *slot)
{
    for (int i = 0; i < ALARM_SLOTS; i++) if (fires(&a->s[i], h, m, wd)) { *slot = i; return RING_ALARM; }
    return a->chime_on && m == 0 ? RING_CHIME : RING_NONE;
}
int alarm_fired(Alarm *a, int h, int m, int wd)
{
    int ch = 0;
    for (int i = 0; i < ALARM_SLOTS; i++)
        if (fires(&a->s[i], h, m, wd) && !a->s[i].days) { a->s[i].opt &= (uint8_t) ~AL_ON; ch = 1; }
    return ch;
}

/* Alarm 20 sn, geri sayım bitişi 10 sn (klasik desen), deneme 2 sn çalar. Çan: iki kısa bip.
   Klasik: saniyede dört kısa bip. Yavaş: saniyede bir uzun. Hızlı: aralıksız kısa bipler.
   Artan: 5 sn saniyede bir, 5 sn saniyede iki, sonra klasik (denemede her basamak yarım saniye). */
static int beat(int tune, uint32_t ms, uint32_t step)
{
    uint32_t p = ms % 1000u;
    if (tune == 1) return p < 400u;
    if (tune == 2) return ms % 125u < 60u;
    if (tune == 3 && ms < step) return p < 60u;
    if (tune == 3 && ms < 2u * step) return p % 500u < 60u;
    return p < 480u && p % 120u < 60u;
}
int ring_tone(Ring r, int tune, uint32_t ms)
{
    switch (r)
    {
    case RING_CHIME: return ms < 60 ? 1 : ms < 140 ? 0 : ms < 200 ? 1 : -1;
    case RING_TEST:  return ms >= 2000u ? -1 : beat(tune, ms, 500u);
    case RING_TIMER: return ms >= 10000u ? -1 : beat(0, ms, 0);
    case RING_ALARM: return ms >= 20000u ? -1 : beat(tune, ms, 5000u);
    default: return -1;
    }
}

void snooze_begin(Snooze *z, const AlarmSlot *s)
{
    z->on = 0; z->at = 0; z->tune = s->opt & AL_TUNE;
    z->left = s->opt & AL_SNOOZE ? SNOOZE_MAX : 0;
}
int snooze_later(Snooze *z, uint32_t now_ms)
{
    if (!z->left) return 0;
    z->left--; z->on = 1; z->at = now_ms + SNOOZE_MS;
    return 1;
}
void snooze_stop(Snooze *z) { z->on = 0; z->left = 0; }
int snooze_due(Snooze *z, uint32_t now_ms)
{
    if (!z->on || (int32_t) (now_ms - z->at) < 0) return 0;
    z->on = 0;
    return 1;
}

Ring ring_gate(Ring r, int al_on, int st_on)
{
    if (!al_on && (r == RING_ALARM || r == RING_CHIME)) return RING_NONE;
    if (!st_on && r == RING_TIMER) return RING_NONE;
    return r;
}
