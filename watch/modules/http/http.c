/* Ht telefondan istek: Ht yüzünde basılan tuş telefona gider ('K' tuş: 1 A, 2 L, 3 A uzun, 4 L uzun);
   telefon o tuşa bağlı adrese istek yapar, sonucu geri yazar ('R' + en çok 6 karakter). Telefon bağlı olmalı.
   Ekran: bekliyor " PrESS", gönderildi "  SEnd", 15 sn cevap yoksa "  Err ", sonra sonuç; sonuç yüz ekrandan
   çıkana ya da yeni basışa kadar durur. Ana satırın 1. ve 3. hanesine A, 7, b, L, P, F, t, Y, d düşmez:
   sonucu telefon biçimler (uygulama: http düğmeleri). */
#include "modapi.h"

static char res[6];
static int state;                            /* 0 bekliyor, 1 gönderildi, 2 sonuç, 3 cevap yok, 4 bağlantı yok */
static uint32_t sentAt, msgUntil;

static void show(const KApi *k, int s) { state = s; msgUntil = k->ms() + 2000u; k->redraw(); }

__attribute__((section(".text.mod_main")))
int mod_main(const KApi *k, int ev, void *arg)
{
    switch (ev)
    {
    case MOD_EV_SHOW:
    case MOD_EV_HIDE:
        state = 0;
        return 1;
    case MOD_EV_KEY:
    {
        int key = (int) (intptr_t) arg;
        uint8_t m[2] = { 'K', (uint8_t) key };
        if (!k->linked() || !k->send(m, 2)) { show(k, 4); return 1; }
        state = 1;
        sentAt = k->ms();
        k->redraw();
        return 1;
    }
    case MOD_EV_PHONE:
    {
        const ModPhone *p = arg;
        if (p->len < 1 || p->data[0] != 'R' || state != 1) return 1;   /* geç kalan cevap yok sayılır */
        int n = p->len - 1 > 6 ? 6 : p->len - 1;
        for (int i = 0; i < 6; i++) res[i] = ' ';
        for (int i = 0; i < n; i++) res[6 - n + i] = (char) p->data[1 + i];   /* sağa yaslı */
        state = 2;
        k->redraw();
        return 1;
    }
    case MOD_EV_SECOND:
        if (state == 1 && k->ms() - sentAt >= 15000u) { state = 3; k->redraw(); }
        if (state == 4 && (int32_t) (k->ms() - msgUntil) >= 0) { state = 0; k->redraw(); }
        return 1;
    case MOD_EV_DRAW:
    {
        ModDraw *d = arg;
        static const char *const TXT[] = { " PrESS", "  SEnd", 0, "  Err ", " nO bL" };
        const char *m = state == 2 ? res : TXT[state];
        d->text[0] = 'H'; d->text[1] = 't';
        for (int i = 0; i < 6; i++) d->text[4 + i] = m[i];
        return 1;
    }
    default:
        return 0;
    }
}
