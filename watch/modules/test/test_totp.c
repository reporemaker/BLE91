/* 2F modülünün (modules/totp/totp.c) mantığı, sahte KApi ile Mac'te: make modules-test
   Kalıcı depo bellekte (k->get/k->set çekirdekteki store_get/store_put gibi davranır), telefona gidenler
   yakalanır, saat elle kurulur, ışık ve yeniden çizim sayılır. Modülün durumu her vakada sıfırlanır. */
#include <stdio.h>
#include <string.h>
#define MOD_MAIN_ATTR                        /* Mach-O'da ".text.mod_main" bölüm adı geçmez */
#include "../totp/totp.c"
#include "../sdk/steps.h"

static int checks, fails;
#define CHECK(c) do { checks++; if (!(c)) { fails++; printf("HATA %s:%d  %s\n", __FILE__, __LINE__, #c); } } while (0)

/* --- sahte çekirdek --- */
static uint8_t st[MOD_KEYS][60];
static int stLen[MOD_KEYS];                  /* 0: yok */
static int nget, keyGets, lights, lastLight, redraws, sets;
static uint8_t sent[8][64];
static int sentLen[8], nsent;
static uint8_t slog[1 << 16]; static int slogLen;     /* bütün koşunun gönderim günlüğü */
static uint8_t keysSeen[64][32]; static int keysLen[64], nkeys;   /* yazılan her anahtar */
#define NOTE_KEY(p, l) do { memcpy(keysSeen[nkeys], (p), (size_t) (l)); keysLen[nkeys++] = (l); } while (0)
static ModClock clk;

static uint32_t f_ms(void) { return 0; }
static void f_clock(ModClock *c) { *c = clk; }
static void f_redraw(void) { redraws++; }
static void f_beep(uint32_t ms) { (void) ms; }
static void f_light(uint32_t ms) { lights++; lastLight = (int) ms; }
static uint32_t f_random(void) { return 4; }
static int f_send(const uint8_t *b, int n)
{
    if (n < 0 || n > 64 || nsent >= 8) return 0;
    memcpy(sent[nsent], b, (size_t) n); sentLen[nsent++] = n;
    if (slogLen + n <= (int) sizeof slog) { memcpy(slog + slogLen, b, (size_t) n); slogLen += n; }
    return 1;
}
static int f_get(int key, void *v, int max)                       /* store_get: yok, boş ya da max'tan uzun: -1 */
{
    nget++;
    if (key < 0 || key >= MOD_KEYS || !stLen[key] || stLen[key] > max) return -1;
    if (key < 6) keyGets++;
    memcpy(v, st[key], (size_t) stLen[key]);
    return stLen[key];
}
static int f_set(int key, const void *v, int n)
{
    if (key < 0 || key >= MOD_KEYS || n < 0 || n > 60) return -1;
    sets++;
    if (n) memcpy(st[key], v, (size_t) n);
    stLen[key] = n;
    return 0;
}
static int f_linked(void) { return 1; }
static int f_adv(const uint8_t *d, int n) { (void) d; (void) n; return 0; }
static void f_addr(uint8_t out[6]) { memset(out, 0, 6); }
static void f_timer(uint32_t ms) { (void) ms; }
static int f_away(void) { return 0; }
static int stepsCalls;
static int f_steps(int what) { stepsCalls++; return what == MOD_STEPS_TODAY ? 4321 : what == MOD_STEPS_TOTAL ? 98765 : -1; }
static const KApi K = { KAPI_VER, sizeof(KApi), f_ms, f_clock, f_redraw, f_beep, f_light, f_random, f_send, f_get, f_set,
                        f_linked, f_adv, f_addr, f_timer, f_away, f_steps };

static const uint8_t RFC[20] = { 0x31, 0x32, 0x33, 0x34, 0x35, 0x36, 0x37, 0x38, 0x39, 0x30, 0x31, 0x32, 0x33, 0x34, 0x35, 0x36, 0x37, 0x38, 0x39, 0x30 };              /* RFC 6238 ek B anahtarı */
static const uint8_t KEY2[10] = { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10 };

static void reset(void)
{
    memset(st, 0, sizeof st); memset(stLen, 0, sizeof stLen);
    nget = keyGets = lights = lastLight = redraws = sets = nsent = 0;
    memset(&clk, 0, sizeof clk); clk.set = 1;
    /* modülün kendi durumu: yeni yüklenmiş gibi (.bss sıfır, .data ilk değerler) */
    n = cur = zone = 0; memset(names, 0, sizeof names); lastStep = 0xFFFFFFFFu; code = 0; lastAcc = -1; showing = 0;
}
static void put(int key, const void *v, int len) { memcpy(st[key], v, (size_t) len); stLen[key] = len; }
static void put_old(int i, const char *two, const uint8_t *key, int kl)          /* eski kayıt: k0 k1 anahtar… */
{
    uint8_t r[40]; r[0] = (uint8_t) two[0]; r[1] = (uint8_t) two[1]; memcpy(r + 2, key, (size_t) kl); put(i, r, 2 + kl);
}
static void put_new(int i, const char *six, const uint8_t *key, int kl)          /* yeni kayıt: 0x00 ad[6] anahtar… */
{
    uint8_t r[40]; r[0] = 0; memcpy(r + 1, six, 6); memcpy(r + 7, key, (size_t) kl); put(i, r, 7 + kl);
}
static int ev(int e, intptr_t a) { return mod_main(&K, e, (void *) a); }
static int t_key(int k) { return ev(MOD_EV_KEY, k); }
static char scr[11];
static const char *t_draw(void)                                      /* çekirdek boşlukla doldurup verir */
{
    ModDraw d; memset(&d, 0, sizeof d); memset(d.text, ' ', 10);
    mod_main(&K, MOD_EV_DRAW, &d);
    memcpy(scr, d.text, 10); scr[10] = 0;
    return scr;
}
static int t_phone(const uint8_t *d, int len)
{
    ModPhone p = { d, len }; nsent = 0; redraws = 0;
    int r = mod_main(&K, MOD_EV_PHONE, &p);
    CHECK(redraws == 1);                         /* her telefon komutundan sonra yeniden çizim */
    return r;
}
static int same(const char *a, const char *b) { int ok = strcmp(a, b) == 0; if (!ok) printf("  ekran \"%s\", beklenen \"%s\"\n", a, b); return ok; }

int main(void)
{
    /* 1. eski kayıt: ad ekranı, L ile kod, mod hiç ışık yakmaz */
    reset();
    put_old(0, "GH", RFC, 20);
    ev(MOD_EV_INIT, 0);
    CHECK(n == 1);
    ev(MOD_EV_SHOW, 0);
    clk.unix = 59;                                                 /* RFC: 287082, kalan 1 sn */
    keyGets = 0;
    CHECK(same(t_draw(), "2F  GH    "));
    CHECK(keyGets == 0);                                           /* ad ekranında anahtar okunmaz */
    CHECK(t_key(MOD_KEY_L) == 1);
    CHECK(lights == 0);                                            /* kod açılınca ışık kendiliğinden yanmaz */
    CHECK(same(t_draw(), "2F 128)082"));                             /* 3. hanede 7 -> ')' */
    CHECK(keyGets == 1);
    t_draw(); CHECK(keyGets == 1);                                   /* aynı adımda yeniden okunmaz */
    clk.unix = 1111111109;                                         /* 081804, kalan 1 */
    CHECK(same(t_draw(), "2F 1081804"));
    clk.unix = 1111111111 - 1111111111 % 30 + 3;                   /* 050471, kalan 27 */
    CHECK(same(t_draw(), "2F27050471"));
    /* kod açıkken A hiçbir şey yapmaz ama tüketilir */
    redraws = 0;
    CHECK(t_key(MOD_KEY_A) == 1); CHECK(redraws == 1);
    CHECK(same(t_draw(), "2F27050471"));
    /* L uzun: kullanılmıyor, kodu kapatmaz */
    redraws = 0;
    CHECK(t_key(MOD_KEY_L_LONG) == 0); CHECK(redraws == 0);
    CHECK(lights == 0);
    CHECK(same(t_draw(), "2F27050471"));
    /* L tekrar: adlara dönüş, kod bellekten silinir */
    redraws = 0;
    CHECK(t_key(MOD_KEY_L) == 1); CHECK(redraws == 1);
    CHECK(same(t_draw(), "2F  GH    "));
    CHECK(code == 0);
    CHECK(t_key(MOD_KEY_A_LONG) == 0);
    CHECK(lights == 0);

    /* 2. yüzden çıkınca kod kapanır; dönüşte ad ekranı */
    t_key(MOD_KEY_L);
    CHECK(same(t_draw(), "2F27050471"));
    ev(MOD_EV_HIDE, 0);
    CHECK(code == 0 && lastAcc == -1);
    ev(MOD_EV_SHOW, 0);
    CHECK(same(t_draw(), "2F  GH    "));

    /* 3. birden çok hesap, eski ve yeni biçim karışık: A sıradaki ada geçer */
    reset();
    put_old(0, "GH", RFC, 20);
    put_new(1, "GitLab", RFC, 20);
    put_new(2, "bank 1", KEY2, 10);
    ev(MOD_EV_INIT, 0);
    CHECK(n == 3);
    clk.unix = 59;
    CHECK(same(t_draw(), "2F  GH    "));
    CHECK(t_key(MOD_KEY_A) == 1); CHECK(same(t_draw(), "2F  GitLab"));
    t_key(MOD_KEY_L);             CHECK(same(t_draw(), "2F 128)082"));   /* yeni biçimde de aynı anahtar, aynı kod */
    t_key(MOD_KEY_A);             CHECK(same(t_draw(), "2F 128)082"));   /* kod açıkken A etkisiz: hesap değişmedi */
    CHECK(cur == 1);
    t_key(MOD_KEY_L);
    t_key(MOD_KEY_A);             CHECK(same(t_draw(), "2F  bank 1"));
    t_key(MOD_KEY_A);             CHECK(same(t_draw(), "2F  GH    "));   /* başa döner */
    /* tek hesapta A yerinde kalır */
    reset();
    put_new(0, "solo  ", RFC, 20);
    ev(MOD_EV_INIT, 0);
    CHECK(t_key(MOD_KEY_A) == 1); CHECK(same(t_draw(), "2F  solo  "));

    /* 4. saat ayarsız: kod ekranında "----" */
    reset();
    put_old(0, "GH", RFC, 20);
    ev(MOD_EV_INIT, 0);
    keyGets = 0;
    clk.set = 0;
    CHECK(same(t_draw(), "2F  GH    "));
    t_key(MOD_KEY_L);
    CHECK(same(t_draw(), "2F    ----"));
    CHECK(keyGets == 0);

    /* 5. hesap yok: nOnE; L bir şey yapmaz */
    reset();
    ev(MOD_EV_INIT, 0);
    CHECK(same(t_draw(), "2F   nOnE "));
    CHECK(t_key(MOD_KEY_L) == 1); CHECK(showing == 0);
    CHECK(same(t_draw(), "2F   nOnE "));
    CHECK(t_key(MOD_KEY_A) == 1);
    CHECK(t_key(MOD_KEY_L_LONG) == 0); CHECK(lights == 0);

    /* 6. eski 'A' komutu: eski biçimle yazar (eski uygulama); cevap önce 'L' (2 harf), sonra 'N' (6 harf) */
    reset();
    ev(MOD_EV_INIT, 0);
    {
        uint8_t c[2 + 2 + 20] = { 'A', 0, 'G', 'H' }; memcpy(c + 4, RFC, 20);
        CHECK(t_phone(c, sizeof c) == 1);
        CHECK(stLen[0] == 22 && memcmp(st[0], c + 2, 22) == 0);
        CHECK(n == 1);
        CHECK(nsent == 2);
        static const uint8_t L1[] = { 'L', 1, 'G', 'H' };
        CHECK(sentLen[0] == 4 && memcmp(sent[0], L1, 4) == 0);
        static const uint8_t N1[] = { 'N', 1, 'G', 'H', ' ', ' ', ' ', ' ' };
        CHECK(sentLen[1] == 8 && memcmp(sent[1], N1, 8) == 0);
    }

    /* 7. yeni 'S' komutu: 6 harfli adla ekler / değiştirir; kayıt 0x00 ad[6] anahtar… */
    {
        uint8_t c[8 + 32]; c[0] = 'S'; c[1] = 1; memcpy(c + 2, "GitHub", 6); memcpy(c + 8, RFC, 20);
        CHECK(t_phone(c, 8 + 20) == 1);
        CHECK(stLen[1] == 27 && st[1][0] == 0 && memcmp(st[1] + 1, "GitHub", 6) == 0 && memcmp(st[1] + 7, RFC, 20) == 0);
        CHECK(n == 2);
        static const uint8_t L2[] = { 'L', 2, 'G', 'H', 'G', 'i' };
        CHECK(nsent == 2 && sentLen[0] == 6 && memcmp(sent[0], L2, 6) == 0);
        static const uint8_t N2[] = { 'N', 2, 'G', 'H', ' ', ' ', ' ', ' ', 'G', 'i', 't', 'H', 'u', 'b' };
        CHECK(sentLen[1] == 14 && memcmp(sent[1], N2, 14) == 0);
        t_key(MOD_KEY_A); CHECK(same(t_draw(), "2F  GitHub"));
        /* en uzun anahtar (32) ve en kısa (10) */
        uint8_t k32[32]; for (int i = 0; i < 32; i++) k32[i] = (uint8_t) (i + 1);
        c[1] = 2; memcpy(c + 2, "max 32", 6); memcpy(c + 8, k32, 32);
        CHECK(t_phone(c, 40) == 1 && stLen[2] == 39 && n == 3);
        c[1] = 3; memcpy(c + 8, KEY2, 10);
        CHECK(t_phone(c, 18) == 1 && stLen[3] == 17 && n == 4);
        /* geçersiz: anahtar 9 ya da 33 bayt, sıra boşluk bırakıyor, sıra 6 */
        sets = 0;
        CHECK(t_phone(c, 17) == 1 && sets == 0 && n == 4 && nsent == 2);
        uint8_t big[8 + 33]; memcpy(big, c, 8); memset(big + 8, 7, 33);
        CHECK(t_phone(big, 41) == 1 && sets == 0 && n == 4);
        c[1] = 5; CHECK(t_phone(c, 18) == 1 && sets == 0 && n == 4);
        c[1] = 6; CHECK(t_phone(c, 18) == 1 && sets == 0 && n == 4);
        /* var olanı değiştirme: sıra 0 (eski biçim) yeni biçimle yazılır */
        c[1] = 0; memcpy(c + 2, "GH new", 6); memcpy(c + 8, KEY2, 10);
        CHECK(t_phone(c, 18) == 1 && stLen[0] == 17 && st[0][0] == 0 && n == 4);
    }

    /* 8. yalnız adı değiştir ('R'): anahtar korunur, eski kayıt yeni biçime geçer, kod aynı kalır */
    reset();
    put_old(0, "GH", RFC, 20);
    put_new(1, "GitLab", KEY2, 10);
    ev(MOD_EV_INIT, 0);
    clk.unix = 59;
    t_key(MOD_KEY_L);
    CHECK(same(t_draw(), "2F 128)082"));
    {
        uint8_t c[8] = { 'R', 0, 'G', 'i', 't', 'H', 'u', 'b' };
        CHECK(t_phone(c, 8) == 1);
        CHECK(stLen[0] == 27 && st[0][0] == 0 && memcmp(st[0] + 1, "GitHub", 6) == 0 && memcmp(st[0] + 7, RFC, 20) == 0);
        CHECK(stLen[1] == 17 && memcmp(st[1] + 7, KEY2, 10) == 0);
        static const uint8_t N3[] = { 'N', 2, 'G', 'i', 't', 'H', 'u', 'b', 'G', 'i', 't', 'L', 'a', 'b' };
        CHECK(nsent == 2 && sentLen[1] == 14 && memcmp(sent[1], N3, 14) == 0);
        static const uint8_t L3[] = { 'L', 2, 'G', 'i', 'G', 'i' };
        CHECK(sentLen[0] == 6 && memcmp(sent[0], L3, 6) == 0);
        CHECK(showing == 0 && same(t_draw(), "2F  GitHub"));         /* gösterilen kayıt yeniden yazıldı: kod kapandı */
        t_key(MOD_KEY_L);
        CHECK(same(t_draw(), "2F 128)082"));                         /* anahtar korundu: kod aynı */
        t_key(MOD_KEY_L);
        CHECK(same(t_draw(), "2F  GitHub"));
        /* yeni biçimli kaydın adı */
        uint8_t c2[8] = { 'R', 1, 'w', 'o', 'r', 'k', ' ', ' ' };
        CHECK(t_phone(c2, 8) == 1);
        CHECK(stLen[1] == 17 && st[1][0] == 0 && memcmp(st[1] + 1, "work  ", 6) == 0 && memcmp(st[1] + 7, KEY2, 10) == 0);
        /* en uzun eski kayıt (2 + 32): yeni biçimde 39 bayt */
        uint8_t k32[32]; for (int i = 0; i < 32; i++) k32[i] = (uint8_t) (0xA0 + i);
        put_old(2, "XY", k32, 32);
        ev(MOD_EV_INIT, 0);
        uint8_t c3[8] = { 'R', 2, 'l', 'o', 'n', 'g', 'e', 'r' };
        CHECK(t_phone(c3, 8) == 1 && stLen[2] == 39 && st[2][0] == 0 && memcmp(st[2] + 7, k32, 32) == 0);
        /* geçersiz: sıra yok, boy yanlış */
        sets = 0;
        uint8_t c4[8] = { 'R', 3, 'a', 'b', 'c', 'd', 'e', 'f' };
        CHECK(t_phone(c4, 8) == 1 && sets == 0 && stLen[3] == 0);
        CHECK(t_phone(c4, 7) == 1 && sets == 0);
        /* anahtar telefona hiç gitmez */
        for (int i = 0; i < nsent; i++) for (int j = 0; j + 10 <= sentLen[i]; j++) CHECK(memcmp(sent[i] + j, KEY2, 10) != 0);
    }

    /* 9. çizilemeyen karakter boşluk olur (kayıtta da); 1. ve 3. hanede 7 -> ')' */
    reset();
    ev(MOD_EV_INIT, 0);
    {
        uint8_t c[18] = { 'S', 0, '7', '%', '7', 0x00, 0xC3, '-' }; memcpy(c + 8, KEY2, 10);
        t_phone(c, 18);
        CHECK(memcmp(st[0] + 1, "7 7  -", 6) == 0);
        CHECK(same(t_draw(), "2F  ) )  -"));
        uint8_t r[8] = { 'R', 0, 'a', 'Z', '0', '9', ' ', '~' };
        t_phone(r, 8);
        CHECK(memcmp(st[0] + 1, "aZ09  ", 6) == 0);
        CHECK(same(t_draw(), "2F  aZ09  "));
        /* eski kayıttaki garip harf de ekranda boşluk; 'L' cevabı ise kayıttaki baytları aynen verir */
        put_old(1, "%\x01", KEY2, 10);
        uint8_t q[1] = { '?' };
        t_phone(q, 1);
        CHECK(n == 2 && nsent == 2 && sent[0][4] == '%' && sent[0][5] == 0x01);
        t_key(MOD_KEY_A);
        CHECK(same(t_draw(), "2F        "));
    }

    /* 10. 'D' karışık biçimleri kaydırır; gösterilen hesabı etkileyen komut kodu kapatır */
    reset();
    put_old(0, "GH", KEY2, 10);
    put_new(1, "GitHub", RFC, 20);
    put_old(2, "zz", KEY2, 10);
    ev(MOD_EV_INIT, 0);
    clk.unix = 59;
    {
        uint8_t d[2] = { 'D', 0 };
        t_phone(d, 2);
        CHECK(n == 2 && stLen[2] == 0 && stLen[0] == 27 && st[0][0] == 0 && stLen[1] == 12 && st[1][0] == 'z');
        CHECK(same(t_draw(), "2F  GitHub"));
        t_key(MOD_KEY_L);
        CHECK(same(t_draw(), "2F 128)082"));
        uint8_t d1[2] = { 'D', 1 };                                  /* gösterilenden sonraki silinir: kod açık kalır */
        t_phone(d1, 2);
        CHECK(n == 1 && showing == 1 && same(t_draw(), "2F 128)082"));
        uint8_t d0[2] = { 'D', 0 };
        t_phone(d0, 2);
        CHECK(n == 0 && showing == 0 && same(t_draw(), "2F   nOnE "));
    }
    /* gösterilen hesaptan önceki silinince kod kapanır (başka hesabın kodu sessizce görünmez), gösterilen yeniden yazılınca da */
    reset();
    put_old(0, "GH", KEY2, 10);
    put_new(1, "GitHub", RFC, 20);
    put_old(2, "zz", KEY2, 10);
    ev(MOD_EV_INIT, 0);
    clk.unix = 59;
    {
        t_key(MOD_KEY_A);
        t_key(MOD_KEY_L);
        CHECK(showing == 1 && cur == 1 && same(t_draw(), "2F 128)082"));
        uint8_t d0[2] = { 'D', 0 };
        t_phone(d0, 2);
        CHECK(showing == 0 && code == 0 && n == 2);                      /* cur 1 artık "zz" */
        CHECK(same(t_draw(), "2F  zz    "));
        t_key(MOD_KEY_L);
        uint8_t r[8] = { 'R', 1, 'n', 'e', 'w', ' ', ' ', ' ' };      /* gösterilen kayıt yeniden yazılır */
        t_phone(r, 8);
        CHECK(showing == 0 && same(t_draw(), "2F  new   "));
        t_key(MOD_KEY_L);
        uint8_t r0[8] = { 'R', 0, 'o', 't', 'h', 'e', 'r', ' ' };      /* başka hesabın adı: kod açık kalır */
        t_phone(r0, 8);
        CHECK(showing == 1);
        t_key(MOD_KEY_L);
    }

    /* 11. 'Z' saat dilimi: yerel saat 1 sa ileri, kod UTC'den */
    reset();
    put_old(0, "GH", RFC, 20);
    ev(MOD_EV_INIT, 0);
    {
        uint8_t z[3] = { 'Z', 60, 0 };
        t_phone(z, 3);
        CHECK(zone == 60 && stLen[K_ZONE] == 2 && nsent == 2 && sent[0][0] == 'L' && sent[1][0] == 'N');
        clk.unix = 59 + 3600;
        t_key(MOD_KEY_L);
        CHECK(same(t_draw(), "2F 128)082"));
    }

    /* 12. yeniden açılış (INIT): kayıtlar ve dilim depodan, ad ekranı */
    reset();
    put_new(0, "GitHub", RFC, 20);
    { int16_t z = -120; put(K_ZONE, &z, 2); }
    ev(MOD_EV_INIT, 0);
    CHECK(n == 1 && zone == -120 && showing == 0);
    CHECK(same(t_draw(), "2F  GitHub"));
    /* bozuk kayıt (kısa) listeyi orada bitirir */
    reset();
    put_new(0, "GitHub", RFC, 20);
    { uint8_t b[12] = { 0, 'b', 'a', 'd' }; put(1, b, 12); }      /* yeni biçimde anahtar 5 bayt: geçersiz */
    put_new(2, "later ", RFC, 20);
    ev(MOD_EV_INIT, 0);
    CHECK(n == 1);

    /* 13. eski 'A' ile ilk bayt 0: anahtar ad gibi okunmamalı (yeni biçim sanılıp ekrana sızardı) */
    reset();
    ev(MOD_EV_INIT, 0);
    {
        static const uint8_t SK[15] = { 'S', 'E', 'C', 'R', 'T', 'k', 'e', 'y', 'b', 'y', 't', 'e', 's', '1', '2' };
        NOTE_KEY(SK, 15);
        uint8_t c[2 + 2 + 15] = { 'A', 0, 0, 'X' }; memcpy(c + 4, SK, 15);
        t_phone(c, sizeof c);
        CHECK(stLen[0] == 17 && st[0][0] != 0 && st[0][1] == 'X' && memcmp(st[0] + 2, SK, 15) == 0);   /* eski biçim, k0 -> boşluk */
        CHECK(n == 1 && nsent == 2);
        CHECK(same(t_draw(), "2F   X    "));
        clk.unix = 59;
        t_key(MOD_KEY_L);
        t_draw();
        t_key(MOD_KEY_L);
        uint8_t c1[2 + 2 + 15] = { 'A', 1, 0, 0 }; memcpy(c1 + 4, SK, 15);   /* k0 = k1 = 0 */
        t_phone(c1, sizeof c1);
        CHECK(st[1][0] != 0 && n == 2);
        t_key(MOD_KEY_A);
        CHECK(strstr(t_draw(), "SECRT") == 0);
    }

    /* 14. kayıt kod ekranında okunamazsa 000000 değil "----" */
    reset();
    put_old(0, "GH", RFC, 20);
    ev(MOD_EV_INIT, 0);
    clk.unix = 59;
    t_key(MOD_KEY_L);
    stLen[0] = 0;                                                    /* kayıt araya girip silindi / bozuldu */
    CHECK(same(t_draw(), "2F    ----"));

    /* anahtarın hiçbir 5 baytlık penceresi, bütün koşuda telefona gidenlerde yok */
    {
        uint8_t k32a[32], k32b[32];
        for (int i = 0; i < 32; i++) { k32a[i] = (uint8_t) (i + 1); k32b[i] = (uint8_t) (0xA0 + i); }
        NOTE_KEY(RFC, 20); NOTE_KEY(KEY2, 10); NOTE_KEY(k32a, 32); NOTE_KEY(k32b, 32);
        int hits = 0;
        for (int q = 0; q < nkeys; q++) for (int w = 0; w + 5 <= keysLen[q]; w++)
            for (int j = 0; j + 5 <= slogLen; j++) if (memcmp(slog + j, keysSeen[q] + w, 5) == 0) hits++;
        CHECK(slogLen > 0);
        CHECK(hits == 0);
    }

    /* SDK (dev21): mod_steps yalnız tablo steps'i kapsıyorsa çağırır; eski çekirdekte (dev6..dev20, size = steps'in ofseti) -1 */
    {
        KApi old = K;
        stepsCalls = 0;
        CHECK(mod_steps(&K, MOD_STEPS_TODAY) == 4321 && mod_steps(&K, MOD_STEPS_TOTAL) == 98765 && mod_steps(&K, 7) == -1 && stepsCalls == 3);
        old.size = (uint16_t) __builtin_offsetof(KApi, steps);
        CHECK(mod_steps(&old, MOD_STEPS_TODAY) == -1 && stepsCalls == 3);                   /* eski çekirdek: çağrılmaz */
        CHECK(KAPI_HAS(&old, away) && !KAPI_HAS(&old, steps));                              /* find.c'nin away sorusu eski saatte de 1 */
    }
    printf("%d kontrol, %d hata\n", checks, fails);
    return fails != 0;
}
