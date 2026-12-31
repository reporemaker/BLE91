/* HA modülü sahte KApi ile, Mac'te: make modules-test. Kopyalanan yayına karşı kurallar burada sınanır:
   her basıştan sonra olaysız bir kapanış yayını gider, sayaç hiç geri gitmez ve 100'ün altına inmez
   (Home Assistant 100'ün altındaki sayacı yeniden başlamış sayıp kabul eder).
   Bağımsız değişken verilirse yayınlar o dosyaya yazılır: "milisaniye onaltılık-AD". */
#include <stdio.h>
#include <string.h>
#define section(x) unused                            /* Mach-O'da ".text.mod_main" bölüm adı geçmez */
#include "../ha/ha.c"
#undef section

static int checks, fails;
#define CHECK(c) do { checks++; if (!(c)) { fails++; printf("HATA %s:%d  %s\n", __FILE__, __LINE__, #c); } } while (0)

static const uint8_t KEY[16] = { 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15 }, MAC[6] = { 0xC3, 0xA1, 0x0F, 0, 0, 1 };
static uint8_t store[2][16]; static int storeLen[2];
static uint32_t now, timerAt, unixNow; static int clockSet, radio = 1;
static struct { uint32_t t; int n; uint8_t d[24]; } ads[64]; static int nads;

static uint32_t f_ms(void) { return now; }
static void f_clock(ModClock *c) { memset(c, 0, sizeof *c); c->unix = unixNow + now / 1000u; c->set = clockSet; }
static void f_redraw(void) { }
static int f_get(int k, void *v, int max) { if (!storeLen[k] || storeLen[k] > max) return -1; memcpy(v, store[k], (size_t) storeLen[k]); return storeLen[k]; }
static int f_set(int k, const void *v, int n) { memcpy(store[k], v, (size_t) n); storeLen[k] = n; return 0; }
static int f_adv(const uint8_t *d, int n)
{
    CHECK(n >= 2 && n <= 24 && d[0] == n - 1);        /* ble_app.c ble_adv_burst sınırı */
    if (!radio) return 0;
    ads[nads].t = now; ads[nads].n = n; memcpy(ads[nads++].d, d, (size_t) n);
    return 1;
}
static void f_addr(uint8_t o[6]) { memcpy(o, MAC, 6); }
static void f_timer(uint32_t ms) { timerAt = now + ms; }
static const KApi K = { .ms = f_ms, .clock = f_clock, .redraw = f_redraw, .get = f_get, .set = f_set, .adv = f_adv, .addr = f_addr, .timer = f_timer };

static int ev(int e, intptr_t a) { return mod_main(&K, e, (void *) a); }
static void run(uint32_t ms)                          /* süre geçsin; dolan zamanlayıcı bir kez gelir */
{
    uint32_t end = now + ms;
    while (timerAt && timerAt <= end) { now = timerAt; timerAt = 0; ev(MOD_EV_TIMER, 0); }
    now = end;
}
static void boot(void) { haveKey = pend = msg = 0; counter = 0; timerAt = 0; ev(MOD_EV_INIT, 0); }
static void give_key(void) { uint8_t b[17] = { 'K' }; memcpy(b + 1, KEY, 16); ModPhone p = { b, 17 }; ev(MOD_EV_PHONE, (intptr_t) &p); }
static uint32_t ctr(int i) { const uint8_t *p = ads[i].d + ads[i].n - 8; return p[0] | (uint32_t) p[1] << 8 | (uint32_t) p[2] << 16 | (uint32_t) p[3] << 24; }
/* i. yayın tam olarak bu iki düğme değerini mi taşıyor (aynı sayaçla yeniden şifrelenip karşılaştırılır) */
static int carries(int i, int a, int l)
{
    uint8_t o[6] = { 0x00, (uint8_t) ctr(i), 0x3A, (uint8_t) a, 0x3A, (uint8_t) l }, d[24];
    int n = bthome_ad(KEY, MAC, ctr(i), o, 6, d);
    return n == ads[i].n && memcmp(d, ads[i].d, (size_t) n) == 0;
}

int main(int argc, char **argv)
{
    /* yeni kurulum, saat ayarlı */
    unixNow = 1798700000u; clockSet = 1;
    boot(); give_key();
    ev(MOD_EV_KEY, MOD_KEY_A); run(1000);
    CHECK(nads == 1 && carries(0, 1, 0));
    CHECK(ctr(0) >= unixNow);                         /* modül silinip aynı anahtarla yeniden kurulsa da sayaç ileride */
    run(20000);
    CHECK(nads == 2 && carries(1, 0, 0));             /* kapanış: olay yok, sayaç bir ileride */
    CHECK(nads == 2 && ctr(1) == ctr(0) + 1 && ads[1].t - ads[0].t >= 6000);   /* basışın 6 sn'lik yayını kısalmaz */
    run(60000); CHECK(nads == 2);                     /* yalnız bir kez */

    /* art arda basış: ikinci basış ilk kapanışın yerini alır, sonunda tek kapanış */
    ev(MOD_EV_KEY, MOD_KEY_L); run(1000); ev(MOD_EV_KEY, MOD_KEY_L); run(100); ev(MOD_EV_KEY, MOD_KEY_L); run(20000);
    CHECK(nads == 5 && carries(2, 0, 1) && carries(3, 0, 2) && carries(4, 0, 0));
    /* uzun basış; yüz hemen değişir: kapanış yine gider */
    ev(MOD_EV_KEY, MOD_KEY_A_LONG); ev(MOD_EV_HIDE, 0); run(20000);
    CHECK(nads == 7 && carries(5, 4, 0) && carries(6, 0, 0));
    /* tek basış beklerken yüz değişir */
    ev(MOD_EV_KEY, MOD_KEY_A); ev(MOD_EV_HIDE, 0); run(20000);
    CHECK(nads == 9 && carries(7, 1, 0) && carries(8, 0, 0));
    /* Bluetooth kapalı: ne basış ne kapanış, sonra düzelir */
    radio = 0; ev(MOD_EV_KEY, MOD_KEY_A); run(20000); CHECK(nads == 9 && msg == 2); radio = 1;

    /* pil değişti: saat ayarsız. Sayaç yine geri gitmez */
    clockSet = 0; unixNow = 946684800u;
    boot(); ev(MOD_EV_KEY, MOD_KEY_A); run(20000);
    CHECK(nads == 11 && carries(9, 1, 0) && carries(10, 0, 0));
    /* 0.9.1'den gelen küçük sayaç, saat ayarsız: 100'ün altında kalmaz */
    uint32_t eski = 20; f_set(1, &eski, 4); int ilk = nads;
    boot(); ev(MOD_EV_KEY, MOD_KEY_A); run(20000);
    CHECK(nads == ilk + 2 && ctr(ilk) >= 100);
    for (int i = 1; i < ilk; i++) CHECK(ctr(i) > ctr(i - 1));

    if (argc > 1)
    {
        FILE *f = fopen(argv[1], "w");
        for (int i = 0; f && i < ilk; i++) { fprintf(f, "%u ", ads[i].t); for (int j = 0; j < ads[i].n; j++) fprintf(f, "%02x", ads[i].d[j]); fputc('\n', f); }
        if (f) fclose(f);
    }
    printf("HA: %d kontrol, %d hata\n", checks, fails);
    return fails != 0;
}
