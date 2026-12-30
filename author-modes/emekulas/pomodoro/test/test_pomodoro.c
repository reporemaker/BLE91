/* Pomodoro mantık sınaması (Mac): sahte KApi, sahte ms. pomodoro.c doğrudan içerilir. Pomodoro klasöründen:
   cc -std=c11 -Wall -Wextra -Werror -I../../../watch/firmware/src/core -I../../../watch/modules/sdk test/test_pomodoro.c -o /tmp/test_pomodoro && /tmp/test_pomodoro
   Bağlayıcı "tapi error" verirse: cc'den sonra -isysroot "$(xcrun --sdk macosx --show-sdk-path)" ekle. */
#include <stdio.h>
#include <string.h>
#include "../pomodoro.c"

static int fails, checks;
#define CHECK(c) do { checks++; if (!(c)) { fails++; printf("HATA %s:%d: %s\n", __FILE__, __LINE__, #c); } } while (0)

/* ---- sahte çekirdek ---- */
static uint32_t now;
static int beeps, lights, redraws, sets, getCalls, timers, forbidden;
static uint32_t lastLight, lastTimer, lastBeep;
static uint8_t store[8]; static int storeLen = -1;
static uint8_t setStore[16]; static int setLen = -1;   /* 6. anahtar: uygulamanın yazdığı ayarlar */

static uint32_t f_ms(void) { return now; }
static void f_clock(ModClock *c) { memset(c, 0, sizeof *c); }
static void f_redraw(void) { redraws++; }
static void f_beep(uint32_t ms) { beeps++; lastBeep = ms; }
static void f_light(uint32_t ms) { lights++; lastLight = ms; }
static uint32_t f_random(void) { return 4; }
static int f_send(const uint8_t *b, int n) { (void) b; (void) n; forbidden++; return 0; }
static int f_get(int k, void *v, int max)
{
    getCalls++;
    if (k == MOD_KEY_SETTINGS)
    {
        if (setLen < 0) return -1;
        int m = setLen < max ? setLen : max;
        memcpy(v, setStore, (size_t) m);
        return setLen;
    }
    if (k != 0 || storeLen < 0) return -1;
    int n = storeLen < max ? storeLen : max;
    memcpy(v, store, (size_t) n);
    return storeLen;
}
static int f_set(int k, const void *v, int n)
{
    sets++;
    if (k != 0 || n > (int) sizeof store) return -1;
    memcpy(store, v, (size_t) n); storeLen = n;
    return 0;
}
static int f_linked(void) { forbidden++; return 1; }
static int f_adv(const uint8_t *d, int n) { (void) d; (void) n; forbidden++; return 0; }
static void f_addr(uint8_t o[6]) { memset(o, 0, 6); }
static void f_timer(uint32_t ms) { timers++; lastTimer = ms; }
static int f_away(void) { return 0; }
static int f_steps(int w) { (void) w; return -1; }

static const KApi K = { KAPI_VER, sizeof(KApi), f_ms, f_clock, f_redraw, f_beep, f_light, f_random, f_send, f_get, f_set,
                        f_linked, f_adv, f_addr, f_timer, f_away, f_steps };

static void ev(int e) { mod_main(&K, e, 0); }
static void press(int k) { mod_main(&K, MOD_EV_KEY, (void *) (intptr_t) k); }
static void longp(int k) { press(k == MOD_KEY_A_LONG ? MOD_KEY_A : MOD_KEY_L); now += 2000; press(k); }   /* çekirdek: önce kısa, 2 sn sonra uzun */
/* saniye olaylarıyla zaman geçir */
static void pass(uint32_t ms) { while (ms >= 1000) { now += 1000; ms -= 1000; ev(MOD_EV_SECOND); } now += ms; }
static int fire_timers(void) { int n = 0; while (S.beeps && n < 10) { ev(MOD_EV_TIMER); n++; } return n; }

static char txt[11]; static uint8_t col;
static const char *draw(void)
{
    ModDraw d; memset(&d, ' ', sizeof d.text); d.text[10] = 0; d.colon = 0;
    mod_main(&K, MOD_EV_DRAW, &d);
    memcpy(txt, d.text, 10); txt[10] = 0; col = d.colon;
    return txt;
}

/* 6. anahtara uygulamanın yazacağı biçim: [1] + dört int alan (id << 4 | 2, 16 bit küçük uçlu) */
static void app_write(int w, int sh, int lo, int rn)
{
    int v[4] = { w, sh, lo, rn }, n = 0;
    setStore[n++] = 1;
    for (int i = 0; i < 4; i++) { setStore[n++] = (uint8_t) ((i + 1) << 4 | 2); setStore[n++] = (uint8_t) (v[i] & 255); setStore[n++] = (uint8_t) (v[i] >> 8); }
    setLen = n;
}

/* açılış; keep 0 ise depo boş (her bölüm ötekinden bağımsız) */
static void boot_k(uint32_t t0, int keep)
{
    if (!keep) { storeLen = -1; setLen = -1; }
    memset(&S, 0, sizeof S);
    now = t0; beeps = lights = redraws = sets = getCalls = timers = forbidden = 0;
    ev(MOD_EV_INIT); ev(MOD_EV_SHOW);
}
static void boot(uint32_t t0) { boot_k(t0, 0); }

int main(void)
{
    /* 1. varsayılan, kayıt yok */
    boot(1000);
    CHECK(!strcmp(draw(), "WO 12500  ") && col == 0);
    CHECK(S.cfg[0] == 25 && S.cfg[1] == 5 && S.cfg[2] == 15 && S.cfg[3] == 4);

    /* 2. başlat, 60 sn, duraklat; duraklatılmışken zaman durur */
    press(MOD_KEY_A);
    CHECK(col == 0 && S.s.run.running);
    pass(60000);
    CHECK(!strcmp(draw(), "WO 12400  ") && col == 1);
    pass(500);
    CHECK(!strcmp(draw(), "WO 12400  "));                 /* 23:59,5 -> yukarı yuvarlanır */
    press(MOD_KEY_A);
    CHECK(!S.s.run.running && S.s.run.left == 25u * 60000u - 60500u);
    pass(600000);
    CHECK(!strcmp(draw(), "WO 12400  ") && col == 0);
    /* sürdür: kalan tam korunur */
    press(MOD_KEY_A); pass(500);
    CHECK(!strcmp(draw(), "WO 12359  ") && col == 1);

    /* 3. çalışırken L bir şey yapmaz, duraklatılmışken sıfırlar */
    press(MOD_KEY_L);
    CHECK(S.s.run.running && run_left(&S.s.run, now) == 25u * 60000u - 61000u);
    press(MOD_KEY_A); press(MOD_KEY_L);
    CHECK(!S.s.run.running && S.s.run.left == 25u * 60000u && S.s.run.round == 1 && S.s.run.phase == PH_WORK);

    /* 4. evre sonu: 3 bip, ışık 3 sn, kısa mola kendiliğinden başlar */
    boot(5000);
    press(MOD_KEY_A);
    pass(25u * 60000u - 1000u);
    CHECK(beeps == 0 && S.s.run.phase == PH_WORK);
    pass(1000);
    CHECK(beeps == 1 && lastBeep == BEEP_MS && lights == 1 && lastLight == 3000u && lastTimer == GAP_MS);
    CHECK(fire_timers() == 2 && beeps == 3);
    ev(MOD_EV_TIMER); CHECK(beeps == 3);                  /* fazladan zamanlayıcı bip çalmaz */
    CHECK(!strcmp(draw(), "SH 10500  ") && col == 1);

    /* 5. bütün döngü: 4 çalışma, 3 kısa, uzun; sonra durur (çalışma 1, duraklatılmış, tam süre) */
    boot(7000);
    press(MOD_KEY_A);
    int ends = 0;
    for (int i = 0; i < 4; i++)
    {
        int lb = beeps;
        pass(25u * 60000u); fire_timers(); ends += beeps - lb == 3;
        CHECK(S.s.run.round == i + 1);
        if (i < 3) { CHECK(S.s.run.phase == PH_SHORT); lb = beeps; pass(5u * 60000u); fire_timers(); ends += beeps - lb == 3; }
    }
    CHECK(S.s.run.phase == PH_LONG && S.s.run.running);
    CHECK(!strcmp(draw(), "LO 41500  ") && col == 1);
    pass(15u * 60000u - 1000u); CHECK(S.s.run.phase == PH_LONG);
    pass(1000); fire_timers(); ends++;
    CHECK(ends == 8 && beeps == 24 && lights == 8);
    CHECK(!strcmp(draw(), "WO 12500  ") && col == 0 && !S.s.run.running);
    pass(3600000u); CHECK(beeps == 24 && !strcmp(draw(), "WO 12500  "));   /* durdu */

    /* 6. L uzun: sıradaki evre. Duraklatılmışken L kısa sıfırlar; uzun gelince geri alınır */
    boot(9000);
    press(MOD_KEY_A);
    longp(MOD_KEY_L_LONG);                               /* çalışırken: kısa molaya geç, hemen başlar */
    CHECK(S.s.run.phase == PH_SHORT && S.s.run.running && run_left(&S.s.run, now) == 5u * 60000u);
    longp(MOD_KEY_L_LONG);                               /* kısa mola -> çalışma 2 */
    CHECK(S.s.run.phase == PH_WORK && S.s.run.round == 2);
    pass(90000); press(MOD_KEY_A);                       /* çalışma 2 yarıda, duraklatılmış */
    longp(MOD_KEY_L_LONG);
    CHECK(S.s.run.phase == PH_SHORT && S.s.run.round == 2 && !S.s.run.running && S.s.run.left == 5u * 60000u);
    CHECK(!strcmp(draw(), "SH 20500  ") && col == 0);
    CHECK(beeps == 0);                                   /* atlamak bip çalmaz */
    S.s.run.phase = PH_LONG; S.s.run.round = 4;
    longp(MOD_KEY_L_LONG);                               /* uzun moladan atlamak döngüyü sıfırlar */
    CHECK(S.s.run.phase == PH_WORK && S.s.run.round == 1 && !S.s.run.running);
    S.s.run.phase = PH_WORK; S.s.run.round = 4;
    longp(MOD_KEY_L_LONG);                               /* 4. çalışmadan sonra uzun mola */
    CHECK(S.s.run.phase == PH_LONG && S.s.run.left == 15u * 60000u);

    /* 7. A uzun: kısa A'nın duraklatması geri alınır, ayar açılır; sayaç ayarda da sürer */
    boot(11000);
    press(MOD_KEY_A); pass(10000);
    longp(MOD_KEY_A_LONG);
    CHECK(S.s.run.running && S.s.field == 1);
    CHECK(!strcmp(draw(), "WO  SE  25") && col == 0);
    CHECK(run_left(&S.s.run, now) == 25u * 60000u - 12000u);

    /* 8. ayar: +1 başa sarar, L sonraki alan, sınırlar */
    for (int i = 0; i < 65; i++) press(MOD_KEY_A);       /* 25 + 65 = 90 */
    CHECK(S.s.edit[0] == 90 && !strcmp(draw(), "WO  SE  90"));
    press(MOD_KEY_A); CHECK(S.s.edit[0] == 1 && !strcmp(draw(), "WO  SE   1"));
    press(MOD_KEY_L); CHECK(S.s.field == 2 && !strcmp(draw(), "SH  SE   5"));
    for (int i = 0; i < 25; i++) press(MOD_KEY_A);
    CHECK(S.s.edit[1] == 30); press(MOD_KEY_A); CHECK(S.s.edit[1] == 1);
    press(MOD_KEY_L); CHECK(!strcmp(draw(), "LO  SE  15"));
    for (int i = 0; i < 45; i++) press(MOD_KEY_A);
    CHECK(S.s.edit[2] == 60); press(MOD_KEY_A); CHECK(S.s.edit[2] == 1);
    press(MOD_KEY_L); CHECK(!strcmp(draw(), "rn  SE   4"));
    for (int i = 0; i < 4; i++) press(MOD_KEY_A);
    CHECK(S.s.edit[3] == 8); press(MOD_KEY_A); CHECK(S.s.edit[3] == 2);
    press(MOD_KEY_L); CHECK(S.s.field == 1);              /* başa döner */
    longp(MOD_KEY_L_LONG); CHECK(S.s.field == 1);         /* ayarda L uzun bir şey yapmaz */
    /* A uzun: kısa A'nın +1'i geri alınır, kaydedilir */
    sets = 0;
    longp(MOD_KEY_A_LONG);
    CHECK(S.s.field == 0 && sets == 1 && storeLen == 4);
    CHECK(store[0] == 1 && store[1] == 1 && store[2] == 1 && store[3] == 2);
    CHECK(S.cfg[0] == 1 && S.s.run.running && run_left(&S.s.run, now) > 60000u);   /* çalışan evre eski süreyle sürer */

    /* 9. ayar yalnız değişince yazılır */
    sets = 0;
    longp(MOD_KEY_A_LONG); longp(MOD_KEY_A_LONG);         /* aç, değiştirmeden kaydet */
    CHECK(sets == 0 && S.s.field == 0);
    longp(MOD_KEY_A_LONG); press(MOD_KEY_A); press(MOD_KEY_A); longp(MOD_KEY_A_LONG);   /* 1 -> 3 */
    CHECK(sets == 1 && store[0] == 3);
    longp(MOD_KEY_A_LONG); press(MOD_KEY_A); ev(MOD_EV_HIDE);   /* ekrandan çıkınca kaydedilmez */
    CHECK(sets == 1 && S.s.field == 0 && S.cfg[0] == 3);
    ev(MOD_EV_SHOW);

    /* 10. kayıt açılışta okunur; bozuk kayıt varsayılana döner */
    store[0] = 50; store[1] = 10; store[2] = 20; store[3] = 6; storeLen = 4;
    boot_k(13000, 1);
    CHECK(S.cfg[0] == 50 && S.cfg[3] == 6 && !strcmp(draw(), "WO 15000  "));
    store[0] = 91; boot_k(13000, 1); CHECK(S.cfg[0] == 25);
    store[0] = 50; store[3] = 1; boot_k(13000, 1); CHECK(S.cfg[3] == 4);
    store[3] = 6; storeLen = 3; boot_k(13000, 1); CHECK(S.cfg[0] == 25);
    store[3] = 6; storeLen = 4; boot_k(13000, 1); CHECK(S.cfg[0] == 50 && getCalls == 1 && sets == 0);   /* açılış yazmaz */

    /* 11. duraklatılmış, dokunulmamış evre yeni süreyle başlar */
    boot(15000);
    longp(MOD_KEY_A_LONG); for (int i = 0; i < 5; i++) press(MOD_KEY_A); longp(MOD_KEY_A_LONG);
    CHECK(!strcmp(draw(), "WO 13000  "));
    press(MOD_KEY_A); pass(1000); press(MOD_KEY_A);       /* yarıda duraklatılmış: değişmez */
    longp(MOD_KEY_A_LONG); press(MOD_KEY_A); longp(MOD_KEY_A_LONG);
    CHECK(S.cfg[0] == 31 && S.s.run.left == 30u * 60000u - 1000u);

    /* 12. 70..79 dk: onlar hanesi ']' */
    boot(17000);
    longp(MOD_KEY_A_LONG); for (int i = 0; i < 50; i++) press(MOD_KEY_A); longp(MOD_KEY_A_LONG);
    CHECK(S.cfg[0] == 75 && !strcmp(draw(), "WO 1]500  "));
    longp(MOD_KEY_A_LONG); for (int i = 0; i < 15; i++) press(MOD_KEY_A); longp(MOD_KEY_A_LONG);
    CHECK(!strcmp(draw(), "WO 19000  "));

    /* 13. ms taşması: başlangıç 2^32'nin 30 sn altında */
    boot(0xFFFFFFFFu - 30000u);
    press(MOD_KEY_A);
    pass(25u * 60000u - 1000u);
    CHECK(now < 0x10000000u && S.s.run.phase == PH_WORK && !strcmp(draw(), "WO 10001  "));
    pass(1000);
    CHECK(S.s.run.phase == PH_SHORT && beeps == 1);
    /* taşmada duraklat / sürdür */
    boot(0xFFFFFFFFu - 500u);
    press(MOD_KEY_A); pass(2000); press(MOD_KEY_A);
    CHECK(S.s.run.left == 25u * 60000u - 2000u);

    /* 14. arka planda: yüz ekranda değil, evre biter, bip çalar, yeniden çizim istenmez */
    boot(19000);
    press(MOD_KEY_A); ev(MOD_EV_HIDE);
    redraws = 0;
    pass(25u * 60000u);
    CHECK(beeps == 1 && lights == 1 && redraws == 0 && S.s.run.phase == PH_SHORT);
    fire_timers(); CHECK(beeps == 3);
    ev(MOD_EV_SHOW); pass(1000); CHECK(redraws == 1);    /* ekrandayken her saniye */

    /* 15. ölçüm ms ile: saniye olayları gecikse/kaçsa da kayma yok */
    boot(21000);
    press(MOD_KEY_A);
    now += 25u * 60000u + 700u; ev(MOD_EV_SECOND);       /* 25 dk hiç saniye olayı gelmedi */
    CHECK(S.s.run.phase == PH_SHORT && run_left(&S.s.run, now) == 5u * 60000u - 700u);
    now += 3u * 3600000u; ev(MOD_EV_SECOND);              /* 3 saat: döngü bir kez biter, durur */
    CHECK(S.s.run.phase == PH_WORK && S.s.run.round == 1 && !S.s.run.running && beeps == 2);

    /* 16. evre sonu bekleyen kısa basışın geri alınmasını iptal eder */
    boot(23000);
    press(MOD_KEY_A); pass(25u * 60000u - 1000u);
    press(MOD_KEY_L); pass(1000);                         /* L basılı tutulurken evre bitti */
    press(MOD_KEY_L_LONG);
    CHECK(S.s.run.phase == PH_WORK && S.s.run.round == 2);   /* kısa mola atlandı, eski duruma dönülmedi */

    /* 16b. uygulamadan ayar (MOD_EV_CONFIG) */
    boot(25000);
    app_write(40, 10, 20, 3);
    CHECK(mod_main(&K, MOD_EV_CONFIG, 0) == 1);
    CHECK(S.cfg[0] == 40 && S.cfg[1] == 10 && S.cfg[2] == 20 && S.cfg[3] == 3);
    CHECK(sets == 1 && storeLen == 4 && store[0] == 40 && store[3] == 3 && redraws == 1);
    CHECK(S.s.run.left == 40u * 60000u && !strcmp(draw(), "WO 14000  "));   /* dokunulmamış evre yeni süreyle */
    /* aynı değerler: kayıt yazılmaz */
    sets = 0; redraws = 0;
    ev(MOD_EV_CONFIG);
    CHECK(sets == 0 && redraws == 0);
    /* çalışan evre sürer, sıradaki evre yeni süreyle */
    boot(26000);
    press(MOD_KEY_A); pass(1000);
    app_write(30, 7, 15, 4); ev(MOD_EV_CONFIG);
    CHECK(S.s.run.left == 25u * 60000u && S.cfg[1] == 7 && S.s.run.running);
    /* sınır dışı değer sınıra çekilir */
    app_write(500, 0, 15, 4); ev(MOD_EV_CONFIG);
    CHECK(S.cfg[0] == 90 && S.cfg[1] == 1);
    /* ayar ekranı açıkken CONFIG: ekran kapanır, uygulamanınki geçerli */
    boot(27000);
    longp(MOD_KEY_A_LONG); press(MOD_KEY_A);
    CHECK(S.s.field == 1);
    app_write(50, 5, 15, 4); ev(MOD_EV_CONFIG);
    CHECK(S.s.field == 0 && S.cfg[0] == 50 && sets == 1 && !strcmp(draw(), "WO 15000  "));
    /* ayar ekranı açıkken değer aynıysa ekran açık kalır */
    boot(28000);
    longp(MOD_KEY_A_LONG); app_write(25, 5, 15, 4); ev(MOD_EV_CONFIG);
    CHECK(S.s.field == 1 && sets == 0);
    /* anahtar yok (0 bayt): varsayılanlara döner ve kaydedilir */
    boot(29000);
    app_write(40, 10, 20, 3); ev(MOD_EV_CONFIG);
    setLen = 0; sets = 0; ev(MOD_EV_CONFIG);
    CHECK(S.cfg[0] == 25 && S.cfg[1] == 5 && S.cfg[2] == 15 && S.cfg[3] == 4 && sets == 1);
    /* saatteki ayar ve uygulama: son yapılan geçerli */
    boot(30000);
    app_write(40, 5, 15, 4); ev(MOD_EV_CONFIG);
    longp(MOD_KEY_A_LONG); press(MOD_KEY_A); longp(MOD_KEY_A_LONG);
    CHECK(S.cfg[0] == 41);
    app_write(35, 5, 15, 4); ev(MOD_EV_CONFIG);
    CHECK(S.cfg[0] == 35);
    /* yeniden açılışta kendi kaydı okunur, 6. anahtar değil */
    boot_k(31000, 1);
    CHECK(S.cfg[0] == 35);

    /* 17. yabancı modülün kullanmadığı çağrılar */
    CHECK(forbidden == 0);
    CHECK(mod_main(&K, MOD_EV_PHONE, 0) == 0);
    CHECK(mod_main(&K, MOD_EV_KEY, (void *) (intptr_t) 9) == 0);

    printf("%d denetim, %d hata\n", checks, fails);
    return fails != 0;
}
