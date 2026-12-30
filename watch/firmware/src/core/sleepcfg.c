#include "sleepcfg.h"

#define SET_MAGIC 0x5E000000u

void settings_init(Settings *s) { s->mode = SLEEP_NO; s->dur = 0; s->lang = DAY_EN; s->h12 = 0; }   /* dil: dev23'ten beri İngilizce */
uint32_t settings_pack(const Settings *s)
{
    /* dil: bit 8 (0.2.0-dev5'e kadar tek bit, İngilizce) ve bit 10 (Almanca); eski kayıtlar aynen okunur */
    return SET_MAGIC | (uint32_t) ((s->lang >> 1 & 1) << 10) | (uint32_t) (s->h12 << 9) | (uint32_t) ((s->lang & 1) << 8) | (uint32_t) (s->dur << 4) | s->mode;
}
int settings_unpack(Settings *s, uint32_t v)
{
    int lang = (int) ((v >> 8) & 1) | (int) ((v >> 10) & 1) << 1;
    if ((v & 0xFFFFF800u) != SET_MAGIC || (v & 0xF) > SLEEP_ALL || ((v >> 4) & 0xF) > 3 || lang >= DAY_LANGS) return 0;
    s->mode = v & 0xF; s->dur = (v >> 4) & 0xF; s->lang = (uint8_t) lang; s->h12 = (v >> 9) & 1;
    return 1;
}
void sleep_cycle_mode(Settings *s) { s->mode = (uint8_t) ((s->mode + 1) % 3); }
void sleep_cycle_dur(Settings *s) { s->dur = (uint8_t) ((s->dur + 1) % 4); }
int sleep_secs(const Settings *s) { return 30 * (s->dur + 1); }
int sleep_window(const Settings *s, int hour)
{
    if (s->mode == SLEEP_ALL) return 1;
    return s->mode == SLEEP_NIGHT && (hour >= 23 || hour < 7);
}
