/* Geri sayım (CN yüzü). Arkada da sürer. Donanımdan bağımsızdır, Mac'te de test edilir.
   A başlat / duraklat. L: duraklamışsa ayarlanan süreye döner. */
#ifndef CORE_COUNTDOWN_H
#define CORE_COUNTDOWN_H
#include <stdint.h>

typedef struct {
    uint8_t  h, m, s;     /* ayarlanan süre */
    uint8_t  running;
    uint8_t  paused;      /* yarıda duraklatıldı: leftMs geçerli */
    uint32_t endMs;       /* çalışırken bitiş anı */
    uint32_t leftMs;
} Countdown;

void     cd_init(Countdown *c);                          /* 0:05:00 */
uint32_t cd_total(const Countdown *c);                   /* ayarlanan süre, ms */
void     cd_a(Countdown *c, uint32_t now_ms);
void     cd_reset(Countdown *c);
uint32_t cd_left(const Countdown *c, uint32_t now_ms);   /* kalan ms */
int      cd_fresh(const Countdown *c);                   /* başlatılmamış, ayarlanan sürede duruyor */
int      cd_step(Countdown *c, uint32_t now_ms);         /* her döngüde: az önce bittiyse 1 */
/* Kapalı ST (dev18, CN onunla): çalışıyorsa duraklatır, bitmez ve çalmaz; ayarlanan süre değişmez. Değiştiyse 1. Süre zaten
   dolmuşsa (cd_step henüz görmedi) başa alınır: kapalıyken bitiş çalmaz. */
int      cd_halt(Countdown *c, uint32_t now_ms);
#endif
