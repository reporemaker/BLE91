/* Ekran uykusu ayarı (00 yüzünün 3. ve 4. sayfası). Donanımdan bağımsızdır, Mac'te de test edilir. */
#ifndef CORE_SLEEPCFG_H
#define CORE_SLEEPCFG_H
#include <stdint.h>

enum { SLEEP_NO = 0, SLEEP_NIGHT, SLEEP_ALL };           /* nO SLEP, 23-7, ALL */
typedef struct { uint8_t mode, dur, lang, h12; } Settings; /* dur 0..3 = 30, 60, 90, 120 sn; lang: gün adı dili (DAY_*); h12: 12 saat biçimi */
enum { DAY_TR = 0, DAY_EN, DAY_DE, DAY_LANGS };

void     settings_init(Settings *s);
uint32_t settings_pack(const Settings *s);
int      settings_unpack(Settings *s, uint32_t v);
void     sleep_cycle_mode(Settings *s);
void     sleep_cycle_dur(Settings *s);
int      sleep_secs(const Settings *s);
int      sleep_window(const Settings *s, int hour);      /* bu saatte ekran uyuyabilir mi; çan da bu pencerede susar */
#endif
