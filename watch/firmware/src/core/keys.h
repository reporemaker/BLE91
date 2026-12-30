/* Tuş çözücü: ham tuş bitlerinden olay üretir. Donanımdan bağımsızdır, Mac'te de test edilir. */
#ifndef CORE_KEYS_H
#define CORE_KEYS_H
#include <stdint.h>

#define KEY_MODE  1   /* M, sol alt  */
#define KEY_LIGHT 2   /* L, sol üst  */
#define KEY_ALARM 4   /* A, sağ      */

#define KEY_LONG_MS   2000u   /* uzun basış eşiği (kullanıcı kararı, 19 Aralık 2026) */
#define KEY_UPDATE_MS 5000u   /* L + A birlikte: güncelleme modu */

typedef enum {
    KE_NONE = 0,
    KE_M, KE_L, KE_A,                 /* kısa basış: tuş bırakılınca (M: uzun basışı var) */
    KE_M_LONG, KE_L_LONG, KE_A_LONG,  /* uzun basış: eşik dolunca, bir kez */
    KE_UPDATE,                        /* L + A 5 sn */
    KE_M_L,                           /* M basılıyken (ya da onunla aynı anda) L'ye basıldı: sabit ışık */
    KE_L_DOWN, KE_A_DOWN              /* basıldığı an, tek başına basılınca (özgün Casio gibi). Aynı basış bırakılınca
                                         KE_L / KE_A ya da uzun olayını da verir: bir basışta ikisinden biri kullanılır */
} KeyEvent;

typedef struct {
    uint8_t  prev;        /* önceki tuş bitleri */
    uint8_t  longDone;    /* uzun basışı verilmiş tuşlar */
    uint8_t  spoiled;     /* bu basışta olay üretmeyecek tuşlar (birlikte basış) */
    uint8_t  comboDone;
    uint32_t downAt[3];
    uint32_t comboAt;
} Keys;

void keys_init(Keys *k, int bits_now);   /* o an basılı tuşlar yok sayılır */
/* Her döngüde çağrılır. Üretilen olayları out'a yazar, sayısını döndürür (en çok max). */
int keys_step(Keys *k, int bits, uint32_t now_ms, KeyEvent *out, int max);
#endif
