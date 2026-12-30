/* HA Home Assistant: saat telefonsuz BTHome v2 yayını yapar (şifreli, bthome.h). HA yüzünde A ve L'nin tek,
   çift ve uzun basışı iki düğme nesnesi olarak gider (0x3A: 1 tek, 2 çift, 4 uzun; ilk nesne A, ikinci L).
   Çift basış: aynı tuşa 400 ms içinde ikinci basış; tek basış bu yüzden 400 ms sonra gider.

   Anahtar telefondan gelir ('K' + 16 bayt), saatin deposunda durur (anahtar 0), geri okunmaz. Sayaç
   (anahtar 1) yeniden oynatmaya karşı hep artar: depoya 16 basışta bir yazılır, açılışta 16 ileri atlanır.
   Ekran: anahtar yok "nO KEY", hazır " rEAdY", gönderildi "  SEnt", yayın yapılamadı "  Err ". */
#include "modapi.h"
#include "bthome.h"

static uint8_t key[16];
static int haveKey, pend, msg;                /* pend: bekleyen tek basış (1 A, 2 L) */
static uint32_t counter, msgUntil;

static void say(const KApi *k, int m) { msg = m; msgUntil = k->ms() + 2000u; k->redraw(); }

static void emit(const KApi *k, int btn, int ev)
{
    if (!haveKey) { say(k, 0); return; }
    uint8_t obj[4] = { 0x3A, (uint8_t) (btn == 1 ? ev : 0), 0x3A, (uint8_t) (btn == 2 ? ev : 0) }, mac[6], ad[24];
    counter++;
    if (counter % 16u == 0) k->set(1, &counter, 4);
    k->addr(mac);
    int n = bthome_ad(key, mac, counter, obj, 4, ad);
    say(k, k->adv(ad, n) ? 1 : 2);
}
static void flush(const KApi *k) { if (pend) { int b = pend; pend = 0; emit(k, b, 1); } }

__attribute__((section(".text.mod_main")))
int mod_main(const KApi *k, int ev, void *arg)
{
    switch (ev)
    {
    case MOD_EV_INIT:
        haveKey = k->get(0, key, 16) == 16;
        if (k->get(1, &counter, 4) != 4) counter = 0;
        counter += 16u;                       /* son yazmadan sonraki basışlar kaybolmuş olabilir */
        k->set(1, &counter, 4);
        return 1;
    case MOD_EV_KEY:
    {
        int kk = (int) (intptr_t) arg;
        int btn = kk == MOD_KEY_A || kk == MOD_KEY_A_LONG ? 1 : 2;
        if (kk == MOD_KEY_A_LONG || kk == MOD_KEY_L_LONG) { flush(k); emit(k, btn, 4); return 1; }
        if (pend == btn) { pend = 0; emit(k, btn, 2); return 1; }   /* çift */
        flush(k);
        pend = btn;
        k->timer(400);
        return 1;
    }
    case MOD_EV_TIMER:
        flush(k);
        return 1;
    case MOD_EV_PHONE:
    {
        const ModPhone *p = arg;
        if (p->len == 17 && p->data[0] == 'K')
        {
            for (int i = 0; i < 16; i++) key[i] = p->data[1 + i];
            k->set(0, key, 16);
            haveKey = 1;
            k->redraw();
        }
        return 1;
    }
    case MOD_EV_SECOND:
        if (msg && (int32_t) (k->ms() - msgUntil) >= 0) { msg = 0; k->redraw(); }
        return 1;
    case MOD_EV_HIDE:
        flush(k);
        msg = 0;
        return 1;
    case MOD_EV_DRAW:
    {
        ModDraw *d = arg;
        const char *m = !haveKey ? "nO KEY" : msg == 1 ? "  SEnt" : msg == 2 ? "  Err " : " rEAdY";
        d->text[0] = 'H'; d->text[1] = 'A';
        for (int i = 0; i < 6; i++) d->text[4 + i] = m[i];
        return 1;
    }
    default:
        return 0;
    }
}
