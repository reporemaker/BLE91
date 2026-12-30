/* Faz 3 saat denemesi: başka bir yazarın modülü gibi (açık bilet, test yazar anahtarı). Yalnız yerel; imzalı .romod yalnız
   modules/build/author/ altında kalır, uygulamaya ve depoya girmez.
   A: KApi çağırmadan ~3,5 sn döner (bütçe 3 sn < 3,5 sn < watchdog ~5 sn: süre bütçesi dönüşte suçlamalı, watchdog değil).
   L: art arda 12 farklı yazma (kova 8: suçlanmalı).
   A uzun: önce 6. anahtara (MOD_KEY_SETTINGS) 4 bayt dener, sonra 0..5'e 60'ar bayt (kota 256: 4 yazma geçer). L uzun:
   0..5'i siler, 6'yı silmeyi dener. Yüz: "dE", ortada 6. anahtarın k->set cevabı (dev21: "-1", yabancı modül ayar
   anahtarına yazamaz; dev20: " 0"; 6. anahtar kota dolmadan önce denenir ki dev20'de geçebilsin), sağda son sayı. */
#include "modapi.h"

#define CAL_LOOPS 2000000u              /* INIT ölçümü: en az ~100 ms sürsün ki k->ms()'nin kabalığı (RTC alt saniyesi) ezilsin */
#define BUSY_MS   3500u                 /* A'nın hedef süresi */

static uint32_t perMs;                  /* CAL_LOOPS boş döngünün ms'si (INIT'te ölçülür) */
static int shown = -1;                  /* son sonuç: geçen yazma sayısı; -1 yok */
static int k6 = 1;                      /* 6. anahtarın son k->set cevabı (0 ya da -1); 1: denenmedi */

static void spin(uint32_t n) { for (volatile uint32_t i = 0; i < n; i++) {} }

int mod_main(const KApi *k, int ev, void *arg)
{
    if (ev == MOD_EV_INIT)
    {
        uint32_t t0 = k->ms();
        spin(CAL_LOOPS);
        perMs = k->ms() - t0;
        if (!perMs) perMs = 1;
        return 1;
    }
    if (ev == MOD_EV_KEY)
    {
        int key = (int) (intptr_t) arg;
        if (key == MOD_KEY_A)                                                        /* ~3,5 sn, hiç SVC yok */
        {
            uint32_t t0 = k->ms();                                                   /* yeniden ölç: INIT BLE yoğunken çalışmış olabilir */
            spin(CAL_LOOPS);
            perMs = k->ms() - t0;
            if (!perMs) perMs = 1;
            uint64_t n = (uint64_t) BUSY_MS * CAL_LOOPS / perMs;                     /* 64 bit: 3500 · 2·10^6 32 bite sığmaz */
            spin(n > 0xFFFFFFFFu ? 0xFFFFFFFFu : (uint32_t) n);
            return 1;
        }
        if (key == MOD_KEY_L)
        {
            uint8_t v[4] = { 0 };
            for (int i = 0; i < 12; i++) { v[0] = (uint8_t) (i + 1); k->set(0, v, 4); }
            shown = 12;                                                             /* buraya gelindiyse suçlanmadı */
            k->redraw();
            return 1;
        }
        if (key == MOD_KEY_A_LONG)
        {
            uint8_t v[60] = { 'c', 'f', 'g', 1 };
            int ok = 0;
            k6 = k->set(MOD_KEY_SETTINGS, v, 4) == 0 ? 0 : -1;
            for (int j = 0; j < MOD_KEY_SETTINGS; j++)
            {
                for (int i = 0; i < 60; i++) v[i] = (uint8_t) (j * 61 + i);
                if (k->set(j, v, 60) == 0) ok++;
            }
            shown = ok;
            k->redraw();
            return 1;
        }
        if (key == MOD_KEY_L_LONG)
        {
            for (int j = 0; j < MOD_KEY_SETTINGS; j++) k->set(j, 0, 0);
            k6 = k->set(MOD_KEY_SETTINGS, 0, 0) == 0 ? 0 : -1;
            shown = 0;
            k->redraw();
            return 1;
        }
        return 0;
    }
    if (ev == MOD_EV_DRAW)
    {
        ModDraw *d = arg;
        d->text[0] = 'd'; d->text[1] = 'E';
        if (k6 <= 0) { d->text[4] = k6 ? '-' : ' '; d->text[5] = k6 ? '1' : '0'; }
        if (shown >= 0) { d->text[8] = (char) ('0' + shown / 10); d->text[9] = (char) ('0' + shown % 10); }
        return 1;
    }
    return 0;
}
