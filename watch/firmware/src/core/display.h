/* Ekran katmanı: karakteri hanenin segmentlerine çevirir. Donanımdan bağımsızdır, Mac'te de test edilir.
   Haneler: 0-1 gün adı (sol üst), 2-3 ayın günü (sağ üst), 4-5 saat, 6-7 dakika, 8-9 saniye. */
#ifndef CORE_DISPLAY_H
#define CORE_DISPLAY_H
#include <stdint.h>

#define DISP_POSITIONS 10
typedef void (*DispSet)(int com, int seg, int on);

/* Bir haneye karakter yazar: hanenin bütün segmentlerini kapatır, gerekenleri açar. */
void disp_char(int pos, char c, DispSet set);
/* 10 karakter: 2 gün adı + 2 gün + 6 ana satır. Kısa metnin kalanı boş bırakılır. */
void disp_text(const char *ten, DispSet set);
/* Hanenin çizgileri doğrudan: bit0 = a ... bit6 = g, bit7 = h (yalnız hane 0), bit8 nokta (hane 0 ve 1). */
void disp_mask(int pos, uint16_t m, DispSet set);
/* Test için: karakterin o hanede yanacak segmentleri, bit0 = a ... bit6 = g, bit7 = h */
uint8_t disp_segments(int pos, char c);

/* Simgeler. Saatte tek tek yakılıp gözle belirlendi (19 Aralık 2026). */
typedef enum { IND_BELL, IND_COLON, IND_24H, IND_LAP, IND_CHIME, IND_PM, IND_COUNT } DispInd;
void disp_ind(DispInd i, int on, DispSet set);

/* Tablonun kapsamadığı 8 parça, test firmware'i için: nokta, zil, iki nokta, 24H, LAP, ses, PM, nokta */
#define DISP_EXTRA_COUNT 8
extern const uint8_t disp_extra[DISP_EXTRA_COUNT];   /* (com << 6) | seg */
#endif
