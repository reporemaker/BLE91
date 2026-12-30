/* Örnek ve test modülü (Faz 7): manifestli yazar modülü. manifest.json bu klasörde; build.py --author ile kimlik
   (uid, ad, yuva, bayrak) oradan alınır, mod bilgisi imzalı görüntüye gömülür. Yalnız yerel: imzalı hali
   modules/build/author/ altında kalır, uygulamaya girmez.
   Garaj kapısı sayacı: A kapıyı açar ya da kapatır, L ekranı değiştirir (kapı, sayaç, ayarlar), A uzun sayacı sıfırlar.
   Ayarlar (dev21, sdk/settings.h; şema manifest.json'da): 1 "Açılınca bip" (bool), 2 "Otomatik kapanma" (int, 0..600 sn,
   0 kapalı; yalnız yüz ekrandayken sayar: MOD_F_BACKGROUND yok), 3 "Ekran" (choice: açılışta kapı ya da sayaç). Uygulama
   yazınca (MOD_EV_CONFIG) değerler yeniden okunur ve ayar ekranı açılır: "GA 1 120 0" = bip, saniye, ekran.
   .data içinde flash ve RAM hedefli işaretçiler var: manifest bloğu .data ilk değerlerinin hemen ardında durur ve
   düzeltme girdileri bloğa düşmez (test_reloc, test_author). Mac'te test_modules.c çalıştırır. */
#include "modapi.h"
#include "settings.h"

static int open_ = 0;                                       /* .bss */
static int count = 0;                                       /* .bss */
static int view = 1;                                        /* .data: 1 kapı, 2 sayaç, 3 ayarlar */
static const char *const words[] = { "CLOSEd", "OPEn  " };  /* .rodata */
const char *const *wp = words;                              /* .data -> flash */
int *cp = &count;                                           /* .data -> RAM */
static int beepOn, autoClose, dispMode, openSecs;           /* .bss: ayarlar ve açık kalma süresi */

static void load(const KApi *k)
{
    beepOn = mod_setting_bool(k, 1, 1);
    autoClose = mod_setting_int(k, 2, 120, 0, 600);
    dispMode = mod_setting_choice(k, 3, 0, 2);
}

__attribute__((section(".text.mod_main")))
int mod_main(const KApi *k, int ev, void *arg)
{
    if (ev == MOD_EV_INIT)
    {
        load(k);
        view = dispMode ? 2 : 1;
        return 1;
    }
    if (ev == MOD_EV_CONFIG)                                /* uygulama ayarı yazdı */
    {
        load(k);
        view = 3;
        k->redraw();
        return 1;
    }
    if (ev == MOD_EV_SECOND)
    {
        if (open_ && autoClose && ++openSecs >= autoClose) { open_ = 0; view = 1; k->redraw(); }
        return 1;
    }
    if (ev == MOD_EV_KEY)
    {
        int key = (int) (intptr_t) arg;
        if (key == MOD_KEY_A)
        {
            open_ = !open_;
            openSecs = 0;
            if (open_) { (*cp)++; if (beepOn) k->beep(100); }
            view = 1;
        }
        else if (key == MOD_KEY_L) view = view % 3 + 1;
        else if (key == MOD_KEY_A_LONG) { *cp = 0; view = 2; }
        else return 0;
        k->redraw();
        return 1;
    }
    if (ev == MOD_EV_DRAW)
    {
        ModDraw *d = arg;
        d->text[0] = 'G'; d->text[1] = 'A';
        if (view == 1)
        {
            const char *w = wp[open_ ? 1 : 0];
            for (int i = 0; i < 6; i++) d->text[4 + i] = w[i];
        }
        else if (view == 3)
        {
            d->text[3] = (char) ('0' + beepOn);
            d->text[5] = (char) (autoClose >= 100 ? '0' + autoClose / 100 : ' ');
            d->text[6] = (char) (autoClose >= 10 ? '0' + autoClose / 10 % 10 : ' ');
            d->text[7] = (char) ('0' + autoClose % 10);
            d->text[9] = (char) ('0' + dispMode);
        }
        else
        {
            int n = *cp % 1000;
            d->text[7] = (char) ('0' + n / 100);
            d->text[8] = (char) ('0' + n / 10 % 10);
            d->text[9] = (char) ('0' + n % 10);
        }
        return 1;
    }
    return 0;
}
