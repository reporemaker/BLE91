/* 8 Karar topu: soruyu içinden sor, A'ya bas; saat beş cevaptan birini gösterir.
   Cevaplar ana satırda sağa yaslıdır: ana satırın 1. ve 3. hanesi (a ile d bağlı) A, 7, b, L, P, F, t, Y, d
   çizemez; Y ve S bu yüzden 2. ve 4. haneye denk gelir. Cevap yüz ekrandan çıkana ya da yeniden A'ya
   basılana kadar durur. Sayı şifreli değildir (KApi.random), oyun için yeter. */
#include "modapi.h"

static const char *const ANSWER[] = { "   YES", "    nO", " 50-50", "  SurE", "  SOOn" };
static int shown = -1;                       /* -1: soru bekleniyor */
static int last = -1;

__attribute__((section(".text.mod_main")))
int mod_main(const KApi *k, int ev, void *arg)
{
    switch (ev)
    {
    case MOD_EV_SHOW:
    case MOD_EV_HIDE:
        shown = -1;
        return 1;
    case MOD_EV_KEY:
        if ((int) (intptr_t) arg != MOD_KEY_A) return 0;
        {
            int a;
            do a = (int) (k->random() % 5u); while (a == last);   /* aynı cevap üst üste gelmez: basış görünür olsun */
            shown = last = a;
        }
        k->redraw();
        return 1;
    case MOD_EV_DRAW:
    {
        ModDraw *d = arg;
        const char *m = shown < 0 ? "  ----" : ANSWER[shown];
        d->text[0] = '8';
        for (int i = 0; i < 6; i++) d->text[4 + i] = m[i];
        return 1;
    }
    default:
        return 0;
    }
}
