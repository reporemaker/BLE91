/* Açık (başka yazarın) modül yüklemesinde onay kapısı (dev22, Faz 9). Sıra: 'Y' 'T' (bilet doğrulandı, saat parmak izini
   gösterir) -> kısa A (upgate_yes) -> 'Y' 'D' parçaları -> 'Y' 'F' -> kurulum. A'dan önce veri kabul edilmez; L ya da 30 sn
   (core/approve.h) veriden önce olur. Onaydan sonra UPGATE_DATA_MS içinde 'Y' 'F' gelmezse yükleme düşer. Onay yalnız
   o anki bilete bağlıdır: yeni bilet onayı siler. Bizim modüllerde (açık değil) onay yoktur. Süreler işaretli farkla
   karşılaştırılır (32 bit taşmada da). Donanımdan bağımsızdır, Mac'te test edilir. */
#ifndef CORE_UPGATE_H
#define CORE_UPGATE_H
#include <stdint.h>

#define UPGATE_DATA_MS 120000u
typedef struct { int open, approved; uint32_t at; } UpGate;     /* at: onay anı (wall_now, ms) */

void upgate_ticket(UpGate *g, int open);        /* bilet kabul edildi: açık mı; önceki onay silinir */
void upgate_yes(UpGate *g, uint32_t now);       /* saatte kısa A; yalnız açık bilette tutulur */
int  upgate_data_ok(const UpGate *g);           /* 'Y' 'D' ve 'Y' 'F' kabul edilir mi: bizim modül ya da onaylı açık */
int  upgate_expired(UpGate *g, uint32_t now);   /* onaylı açık bilette süre doldu: onayı siler, bir kez 1 */
#endif
