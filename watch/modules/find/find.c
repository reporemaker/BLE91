/* PL: telefon - laptop (0.2.0-dev7'ye kadar adı bU idi). Telefonu çaldırır ya da Mac'i kilitler.
   A: telefon çalar (telefona 'F'), basıldığı an (MOD_F_PRESS). Çalarken A: susturur ('S'). Telefonda Sustur'a basılırsa telefon 'S' gönderir.
   L uzun: geride kaldı uyarısını açar/kapatır; telefona bildirir ('C' açık dakika).
   Geride kaldı: telefon uzaklaştığı için kopan bağlantı ayarlı dakika boyunca dönmezse saat iki kez öter, kopma
   başına bir kez. Telefon bağlantıyı kendi kapattıysa (uygulama yeniden başladı, Bluetooth kapandı) sayılmaz.
   Arka planda çalışır (MOD_F_BACKGROUND): yüz ekranda değilken de saniyeyi sayar.

   Telefondan: 'S' sustu; 'C' açık dakika (ayar, depoya yazılır); '?' ayarı sor (cevap 'C' açık dakika);
   'D' + tür (0 telefon, 1 bilgisayar; RAM'de, depoya yazılmaz): bağlıyken " PHOnE" ya da " PC" yazılır. Tür bilinmiyorsa
   ve bağlantı koptuğunda telefon sayılır.
   Ana satır yazıları: 1. ve 3. haneye (a ile d bağlı) A, 7, b, L, P, F, t, Y, d düşmez (" PC   ": P 2. hanede, C 3. hanede, tamam). */
#include "modapi.h"

static uint8_t cfg[2] = { 0, 5 };            /* açık, dakika */
static int ringing, wasLinked, warned, beepAgain;
static uint32_t lostSecs, msgUntil;
static int isPc;                             /* bağlı cihaz bilgisayar ('D' 1); bağlantı kopunca sıfırlanır */
static int msg;                              /* 1 bağlantı yok, 2 uyarı açıldı, 3 uyarı kapandı */

static void say(const KApi *k, int m) { msg = m; msgUntil = k->ms() + 2000u; k->redraw(); }
static void report(const KApi *k) { uint8_t c[3] = { 'C', cfg[0], cfg[1] }; k->send(c, 3); }
/* Eski çekirdekte (away yok) her kopma sayılır. KAPI_HAS: sizeof(KApi) dev21'de büyüdü (60 -> 64); alanın kendi sonuna bakılır,
   yoksa yeniden derlenen modül dev6..dev20 saatte away'i yok sayardı. Görüntü baytları değişmez (sabit yine 60). */
static int away(const KApi *k) { return KAPI_HAS(k, away) ? k->away() : 1; }

__attribute__((section(".text.mod_main")))
int mod_main(const KApi *k, int ev, void *arg)
{
    switch (ev)
    {
    case MOD_EV_INIT:
    {
        uint8_t v[2];
        if (k->get(0, v, 2) == 2 && v[1] >= 1 && v[1] <= 60) { cfg[0] = v[0] != 0; cfg[1] = v[1]; }
        return 1;
    }
    case MOD_EV_KEY:
    {
        int key = (int) (intptr_t) arg;
        if (key == MOD_KEY_A)
        {
            uint8_t c = ringing ? 'S' : 'F';
            if (!k->linked()) { ringing = 0; say(k, 1); return 1; }
            if (k->send(&c, 1)) ringing = c == 'F';
            else if (ringing) ringing = 0;
            else say(k, 1);                              /* gitmedi: "nO bL" */
            k->redraw();
            return 1;
        }
        if (key == MOD_KEY_L_LONG)
        {
            cfg[0] = !cfg[0];
            k->set(0, cfg, 2);
            report(k);
            say(k, cfg[0] ? 2 : 3);
            return 1;
        }
        return 0;
    }
    case MOD_EV_PHONE:
    {
        const ModPhone *p = arg;
        if (p->len >= 1 && p->data[0] == 'S') { ringing = 0; k->redraw(); }
        else if (p->len >= 3 && p->data[0] == 'C' && p->data[2] >= 1 && p->data[2] <= 60)
        {
            cfg[0] = p->data[1] != 0; cfg[1] = p->data[2];
            k->set(0, cfg, 2);
        }
        else if (p->len >= 2 && p->data[0] == 'D' && p->data[1] <= 1)
        {
            if (isPc != p->data[1]) { isPc = p->data[1]; k->redraw(); }
        }
        else if (p->len >= 1 && p->data[0] == '?') report(k);
        return 1;
    }
    case MOD_EV_SECOND:
    {
        int linked = k->linked();
        if (beepAgain) { beepAgain = 0; k->beep(200); }
        if (linked) { wasLinked = 1; lostSecs = 0; warned = 0; }
        else
        {
            if (ringing) { ringing = 0; k->redraw(); }       /* telefon gitti */
            if (isPc) { isPc = 0; k->redraw(); }             /* tür bilinmeyene döner */
            if (!away(k)) lostSecs = 0;
            else if (wasLinked && cfg[0] && !warned && ++lostSecs >= (uint32_t) cfg[1] * 60u)
            {
                warned = 1;
                k->beep(200);
                beepAgain = 1;
            }
        }
        if (msg && (int32_t) (k->ms() - msgUntil) >= 0) { msg = 0; k->redraw(); }
        return 1;
    }
    case MOD_EV_DRAW:
    {
        ModDraw *d = arg;
        static const char *const MSG[] = { 0, " nO bL", " L On ", " L OFF" };
        const char *m = msg ? MSG[msg] : ringing ? "  rInG" : k->linked() ? (isPc ? " PC   " : " PHOnE") : "  ----";
        d->text[0] = 'P'; d->text[1] = 'L';
        for (int i = 0; i < 6; i++) d->text[4 + i] = m[i];
        return 1;
    }
    default:
        return 0;
    }
}
