/* Ana menü yüzlerinin ekran yazısı. Donanımdan bağımsızdır, Mac'te de test edilir.
   Çıktı 10 karakter: 2 gün adı + 2 gün + 6 ana satır (disp_text'in beklediği biçim). */
#ifndef CORE_FACES_H
#define CORE_FACES_H
#include "menu.h"

typedef struct {
    int h, m, s, d, mo, y, wd;   /* wd 0 = Pazar, y 0..99 */
    int lang;                /* gün adı dili: 0 Türkçe, 1 İngilizce, 2 Almanca */
    int h12;                 /* 12 saat biçimi (PM simgesini çağıran yakar) */
    const char *wa;          /* WA yüzü: ana satırın 6 karakteri (LOSt, CHAt ya da numaranın bir parçası) */
    int wa_part;             /* numara parçası 1..; 0 = yazı sayfası */
    int blank;               /* ayarda yanıp sönen alan, 0 = yok. Saat yüzü: 1 saat, 2 dakika, 3 saniye,
                                4 gün, 5 ay, 6 yıl, 7 dil. AL: 1 saat, 2 dakika. CN: 1 saat, 2 dakika, 3 saniye */
    int date;                /* Saat yüzü ayarında ana satır tarihi gösterir (gün ay yıl) */
    int al_h, al_m;          /* alarm saati */
    int ge;                  /* ST yüzü geri sayım modunda */
    uint32_t sw_ms;          /* kronometrede ekrandaki süre */
    int sw_laps;
    uint32_t cd_ms;          /* geri sayımda kalan süre */
    int page;                /* 00 yüzü: 1..4 */
    int batt_mv;
    int batt_days;      /* kalan gün tahmini; bilinmiyorsa -1 */
    int sleep_mode, sleep_secs;
} FaceCtx;

void face_text(MainFace f, const FaceCtx *c, char out[11]);
int  face_colon(MainFace f);          /* iki nokta yanar mı */
int  face_hour12(int h);              /* 0..23 -> 12, 1..11 */

/* Kayıp ekranının sayfaları: 0 " LOSt ", 1 " CHAt ", sonra numara en çok 6'şar karakter. Bir 7,
   onu çizemeyen 1. ya da 3. haneye denk gelecekse sayfa boşlukla kaydırılır. */
int  wa_pages(const char *number);
void wa_page(const char *number, int page, char out[7], int *part);
int  wa_number_ok(const char *s, int n);     /* yalnız rakam, +, boşluk, tire; 1..36 karakter */
int  face_ticks(MainFace f);          /* yüz her saniye yeniden çizilir mi */
#endif
