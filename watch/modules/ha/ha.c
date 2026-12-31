/* HA Home Assistant: saat telefonsuz BTHome v2 yayını yapar (şifreli, bthome.h). HA yüzünde A ve L'nin tek,
   çift ve uzun basışı iki düğme nesnesi olarak gider (0x3A: 1 tek, 2 çift, 4 uzun; ilk nesne A, ikinci L).
   Çift basış: aynı tuşa 400 ms içinde ikinci basış; tek basış bu yüzden 400 ms sonra gider.

   Anahtar telefondan gelir ('K' + 16 bayt), saatin deposunda durur (anahtar 0), geri okunmaz. Sayaç
   (anahtar 1) yeniden oynatmaya karşı hep artar: depoya 16 yayında bir yazılır, açılışta 16 ileri atlanır.
   Saat ayarlıysa sayaç en az 1970'ten beri geçen saniyedir: modül silinip aynı anahtarla yeniden kurulunca geri
   gitmez. 100'ün altına hiç inmez: Home Assistant o sayıları yeniden başlamış sayaç sayıp kabul eder.

   Kopyalanan yayın: Home Assistant yalnız sayacı küçük olan yayını reddeder, son basışın kaydı ise eşittir. Bu yüzden
   basışın yayını bitince (~6 sn) olaysız bir kapanış yayını gider; ondan sonra son basış da eski sayılır. Paket kimliği
   (nesne 0x00) basışın yayını sürerken gelen kopyayı eler.
   Kalan sınır (saatten kapatılamaz): son sayacı Home Assistant tutar. Yeniden başlayınca unutur; hazırlıklı bir
   saldırgan da ona unutturabilir. Tuşlar bu yüzden kapı kilidi gibi işler için değildir.
   Ekran: anahtar yok "nO KEY", hazır " rEAdY", gönderildi "  SEnt", yayın yapılamadı "  Err ". */
#include "modapi.h"
#include "bthome.h"

static uint8_t key[16];
#define BURST_MS 6000u                        /* çekirdeğin yayın süresi (ble_app.c ble_adv_burst) */
static int haveKey, pend, msg, closing;       /* pend: bekleyen tek basış (1 A, 2 L); closing: kapanış yayını bekliyor */
static uint32_t counter, msgUntil;

static void say(const KApi *k, int m) { msg = m; msgUntil = k->ms() + 2000u; k->redraw(); }

static void save(const KApi *k) { k->set(1, &counter, 4); }
/* Açılışta ve anahtar gelince: sayaç saatin saniyesinin ve 100'ün gerisinde kalmasın */
static void lift(const KApi *k)
{
    ModClock c;
    k->clock(&c);
    if (c.set && counter < c.unix) counter = c.unix;
    if (counter < 100u) counter = 100u;
    save(k);
}
/* a, l: iki düğmenin olayı (0 yok). Nesne sırası BTHome'un istediği gibi küçük kimlikten büyüğe. */
static int send(const KApi *k, int a, int l)
{
    uint8_t obj[6] = { 0x00, 0, 0x3A, (uint8_t) a, 0x3A, (uint8_t) l }, mac[6], ad[24];
    counter++;
    if (counter % 16u == 0) save(k);
    obj[1] = (uint8_t) counter;
    k->addr(mac);
    return k->adv(ad, bthome_ad(key, mac, counter, obj, sizeof obj, ad));
}
static void emit(const KApi *k, int btn, int ev)
{
    if (!haveKey) { say(k, 0); return; }
    closing = send(k, btn == 1 ? ev : 0, btn == 2 ? ev : 0);
    say(k, closing ? 1 : 2);
    if (closing) k->timer(BURST_MS);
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
        lift(k);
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
    case MOD_EV_TIMER:                        /* tek zamanlayıcı: bekleyen basış önce, onun kapanışı sonra */
        if (pend) flush(k);
        else if (closing) { closing = 0; send(k, 0, 0); }
        return 1;
    case MOD_EV_PHONE:
    {
        const ModPhone *p = arg;
        if (p->len == 17 && p->data[0] == 'K')
        {
            for (int i = 0; i < 16; i++) key[i] = p->data[1 + i];
            k->set(0, key, 16);
            haveKey = 1;
            lift(k);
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
