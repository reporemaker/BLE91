/* Ekran yazılarının düzeltmeleri: uygulamanın segment düzenleyicisinden gelir, saatte kalıcı depoda durur.
   Bir düzeltme "şu yerde, şu hanelerde şu yazı çizilecekse onun yerine şu çizgileri yak" der. Çekirdek
   yazının kimden geldiğini bilmek zorunda değildir: kendi yüzleri de modüllerin yazıları da aynı yoldan geçer.

   Yer (ctx): 0x00 Saat yüzü Türkçe gün adlarıyla, 0x40 Saat yüzü İngilizce, 0x41 Almanca gün adlarıyla, 0x01..0x04 AL, ST,
   00, WA; 0x10 + kimlik modül yüzleri; 0x20 Bluetooth ekranları (bL, hangi yüzde olursa olsun).
   Kayıt (depoda, en çok 21 bayt): yer, ilk hane, hane sayısı (1..6), asıl yazı, hane başına iki bayt çizgi
   (küçük uçlu; bit0 = a ... bit6 = g, bit7 = h yalnız hane 0'da, bit8 nokta yalnız hane 0 ve 1'de).
   Donanımdan bağımsızdır, Mac'te test edilir. */
#ifndef CORE_TEXTS_H
#define CORE_TEXTS_H
#include <stdint.h>

#define TXT_SLOTS 32
#define TXT_MAX   6
#define TXT_REC   (3 + TXT_MAX * 3)   /* en büyük kayıt */

#define TXT_CTX_TR  0x00u
#define TXT_CTX_EN  0x40u
#define TXT_CTX_DE  0x41u
#define TXT_CTX_BT  0x20u

typedef struct {
    uint8_t ctx, from, len;
    char orig[TXT_MAX];
    uint16_t mask[TXT_MAX];
} TxtRec;

/* Kaydı çözer ve denetler; 1 geçerli. */
int txt_parse(const uint8_t *b, int n, TxtRec *r);
/* Kaydı bayta çevirir, boyunu döndürür (en çok TXT_REC). */
int txt_pack(const TxtRec *r, uint8_t *out);
/* ctx yerinde çizilecek on karakterlik s için düzeltmeleri uygular: eşleşen kaydın hanelerine çizgileri yazar
   ve o hanelerin bitini döndürür (bit p = hane p düzeltildi). used: geçerli kayıtların bitleri. */
uint16_t txt_apply(const TxtRec *recs, uint32_t used, uint8_t ctx, const char s[10], uint16_t masks[10]);
#endif
