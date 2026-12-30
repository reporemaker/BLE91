/* Ayar düzenleyicisi: alarm saati, geri sayım süresi ve saat ayarı aynı tuşları kullanır.
   L sonraki alan, A +1 (basılı tutunca hızlı), M ya da 60 sn boşta kaydeder. Seçili alan yanıp söner.
   Donanımdan bağımsızdır, Mac'te de test edilir. */
#ifndef CORE_EDIT_H
#define CORE_EDIT_H
#include <stdint.h>

#define EDIT_FIELDS    7
#define EDIT_IDLE_MS   60000u
#define EDIT_HOLD_MS   500u     /* A bu kadar basılı kalınca hızlı artış başlar */
#define EDIT_REPEAT_MS 150u

typedef struct {
    uint8_t  active, field, n;
    uint8_t  *val[EDIT_FIELDS];
    uint8_t  lo[EDIT_FIELDS], hi[EDIT_FIELDS];
    uint32_t lastMs, heldMs, repMs;
} Edit;

void edit_clear(Edit *e);
void edit_add(Edit *e, uint8_t *val, int lo, int hi);    /* alan ekle: değer lo..hi arasında döner */
void edit_begin(Edit *e, uint32_t now_ms);
void edit_next(Edit *e, uint32_t now_ms);
void edit_plus(Edit *e, uint32_t now_ms);
/* Her döngüde: A basılı tutuluyorsa hızlı artırır, boşta kaldıysa kapatır. Bir şey değiştiyse 1. */
int  edit_step(Edit *e, int plus_down, uint32_t now_ms);
int  edit_blank(const Edit *e, uint32_t now_ms);         /* seçili alan şu an boş mu çizilir */
#endif
