/* Vuruş sayacı: ivmeölçerin bildirdiği tek tek vuruşlardan 3'lü ve 5'li diziyi ayırır.
   Kural (kullanıcı kararı, 10 Aralık 2026): son vuruştan sonra yaklaşık 0,6 sn beklenir;
   3 vuruş ve 5 vuruş bildirilir, başka sayılar yok sayılır. Donanıma dokunmaz. */
#ifndef TAPS_H
#define TAPS_H
#include <stdint.h>

#define TAP_GAP_MS 600u    /* bu kadar sessizlik diziyi kapatır */
#define TAP_MIN_MS 60u     /* daha sık gelen bildirim aynı vuruşun yankısıdır */

typedef struct { uint8_t n; uint32_t lastMs; } Taps;

void taps_reset(Taps *t);
void taps_tap(Taps *t, uint32_t now_ms);          /* ivmeölçer bir vuruş bildirdi */
int  taps_step(Taps *t, uint32_t now_ms);         /* dizi kapandıysa 3 ya da 5, yoksa 0 */
int  taps_open(const Taps *t);                    /* dizi sürüyor: döngü sık dönmeli */
#endif
