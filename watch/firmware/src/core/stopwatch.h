/* Kronometre (ST yüzü). Donanımdan bağımsızdır, Mac'te de test edilir.
   A başlat / durdur. L: çalışırken tur (ekran donar, tur sayısı artar; yeniden L ekranı bırakır),
   dururken donuksa ekranı bırakır, değilse sıfırlar. Süre 100 dakikada başa döner. */
#ifndef CORE_STOPWATCH_H
#define CORE_STOPWATCH_H
#include <stdint.h>

typedef struct {
    uint8_t  running, frozen, laps;
    uint32_t startMs;     /* çalışırken: son başlatma anı */
    uint32_t accMs;       /* önceki çalışmaların toplamı */
    uint32_t frozenMs;    /* donuk ekranda gösterilen süre */
} Stopwatch;

void     sw_init(Stopwatch *s);
void     sw_a(Stopwatch *s, uint32_t now_ms);
void     sw_l(Stopwatch *s, uint32_t now_ms);
uint32_t sw_elapsed(const Stopwatch *s, uint32_t now_ms);   /* gerçek süre */
uint32_t sw_shown(const Stopwatch *s, uint32_t now_ms);     /* ekrandaki süre (donuksa tur anı) */
int      sw_is_zero(const Stopwatch *s);
int      sw_moving(const Stopwatch *s);                     /* ekran sürekli değişiyor mu */
/* Kapalı ST (dev18): çalışıyorsa durdurur, süre ve tur yerinde kalır (A ile sürer, L sıfırlar). Değiştiyse 1. */
int      sw_halt(Stopwatch *s, uint32_t now_ms);
#endif
