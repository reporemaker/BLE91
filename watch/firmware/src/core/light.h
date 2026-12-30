/* Saatin ışığı (dev22, Faz 9): L'ye basınca yanma süresi ve her yerde kullanılan renk (L, geri sayım bitişi, k_light).
   Bluetooth açılamadı uyarısının kırmızısı bu ayara bağlı değildir. Renk bitleri main.c led() gibi: 4 kırmızı, 2 yeşil,
   1 mavi. Depoda SK_LIGHT, LIGHT_LEN bayt (süre, renk). Donanımdan bağımsızdır, Mac'te test edilir. */
#ifndef CORE_LIGHT_H
#define CORE_LIGHT_H
#include <stdint.h>

#define LIGHT_DURS   4                                   /* 0..3 = 1, 2, 3, 5 sn */
#define LIGHT_COLORS 7                                   /* 0 yeşil, 1 mavi, 2 kırmızı, 3 sarı, 4 turkuaz, 5 mor, 6 beyaz */
#define LIGHT_LEN    2
typedef struct { uint8_t dur, color; } Light;

void     light_init(Light *l);                                  /* 2 sn, beyaz (dev21 davranışı) */
int      light_set(Light *l, uint8_t dur, uint8_t color);       /* sınır dışıysa 0, değişmez */
int      light_unpack(Light *l, const uint8_t *v, int n);       /* boy LIGHT_LEN ve sınır içi değilse 0, değişmez */
void     light_pack(const Light *l, uint8_t v[LIGHT_LEN]);
uint32_t light_ms(const Light *l);
int      light_bits(const Light *l);

/* Sabit ışık: M basılıyken L açar ve kapatır, iki menüde de. Kendiliğinden söner: ikinci menüden çıkınca, ekran uyuyunca
   ya da LIGHT_HOLD_MS tuşsuz kalınca (saat ekranında da; menünün boşta dönüşü orada çalışmaz). Depoya yazılmaz. */
#define LIGHT_HOLD_MS   120000u                          /* 2 dk (kullanıcı kararı, 30 Aralık 2026) */
#define LIGHT_BOUNCE_MS 250u                             /* tuş sekmesi ışığı açıp hemen kapatmasın */
typedef struct { uint8_t on, second; uint32_t at; } LightHold;
int      light_hold_toggle(LightHold *h, uint32_t now_ms);      /* değiştiyse 1 */
int      light_hold_step(LightHold *h, int second, int asleep, uint32_t idle_ms);   /* her döngüde; yanıyorsa 1 */
#endif
