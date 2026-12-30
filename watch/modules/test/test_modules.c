/* Modüllerin donanımdan bağımsız parçaları, Mac'te: make modules-test
   SDK'nın ayar okuyucusu (sdk/settings.h, dev21) ortak vektörlerle (ota/app_vectors.py --settings-c ->
   modules/build/settings_vectors.h) ve iki yazar fixture'ı (garaj, deneme) sahte KApi ile burada çalışır. */
#include <stdio.h>
#include <string.h>
#include "../totp/otp.h"
#include "../ha/ccm.h"
#include "../ha/bthome.h"
#include "modapi.h"
#include "settings.h"
#include "settings_vectors.h"

static int checks, fails;
#define CHECK(c) do { checks++; if (!(c)) { fails++; printf("HATA %s:%d  %s\n", __FILE__, __LINE__, #c); } } while (0)

/* --- sahte KApi: 7 anahtar, k->set'te dev21 kuralı (yabancı modül 6. anahtara yazamaz; lock6 = 0 dev20 gibi) --- */
static uint8_t fk[MOD_KEYS][60];
static int fkLen[MOD_KEYS];                          /* -1: anahtar yok */
static int fGets, fSets, fSet6, fBeeps, fRedraws, lock6 = 1;
static uint32_t fMs;
static uint32_t f_ms(void) { return fMs += 7; }
static void f_redraw(void) { fRedraws++; }
static void f_beep(uint32_t ms) { (void) ms; fBeeps++; }
static int f_get(int key, void *v, int max)
{
    fGets++;
    if (key < 0 || key >= MOD_KEYS || fkLen[key] <= 0 || fkLen[key] > max) return -1;   /* store_get gibi: yok ya da sığmıyor */
    memcpy(v, fk[key], (size_t) fkLen[key]);
    return fkLen[key];
}
static int f_set(int key, const void *v, int n)
{
    fSets++;
    if (key == MOD_KEY_SETTINGS) { fSet6++; if (lock6) return -1; }
    if (key < 0 || key >= MOD_KEYS || n < 0 || n > 60) return -1;
    if (n) memcpy(fk[key], v, (size_t) n);
    fkLen[key] = n ? n : -1;
    return 0;
}
static void key_put(int key, const uint8_t *v, int n) { fkLen[key] = n; if (n > 0) memcpy(fk[key], v, (size_t) n); }
static void keys_clear(void) { for (int i = 0; i < MOD_KEYS; i++) fkLen[i] = -1; }
static const KApi K = { .api = KAPI_VER, .size = sizeof(KApi), .ms = f_ms, .redraw = f_redraw, .beep = f_beep, .get = f_get,
                        .set = f_set };

/* İki fixture'ın kaynağı aynen; mod_main adları ayrılır. garaj'ın section özniteliği Mach-O'da geçersiz: unused'a döner. */
#define section(x) unused
#define mod_main garaj_main
#include "fixtures/garaj/garaj.c"
#undef mod_main
#define mod_main deneme_main
#include "fixtures/deneme/deneme.c"
#undef mod_main
#undef section

static void draw(ModMain m, char out[11])
{
    ModDraw d;
    memset(d.text, ' ', 10); d.text[10] = 0; d.colon = 0;
    m(&K, MOD_EV_DRAW, &d);
    memcpy(out, d.text, 11);
}

static void test_settings_vectors(void)
{
    int bad = 0;
    for (int i = 0; i < SETQ_N; i++)
    {
        const SetQ *q = &SETQ[i];
        const SetVec *v = &SETV[q->vec];
        keys_clear();
        if (v->len >= 0) key_put(MOD_KEY_SETTINGS, v->data, v->len);
        int raw = mod_setting(&K, q->id, q->def), typed = q->typed;
        if (q->type == MOD_SET_BOOL) typed = mod_setting_bool(&K, q->id, q->def);
        else if (q->type == MOD_SET_INT) typed = mod_setting_int(&K, q->id, q->def, q->min, q->max);
        else if (q->type == MOD_SET_CHOICE) typed = mod_setting_choice(&K, q->id, q->def, q->n);
        if (raw != q->raw || typed != q->typed)
        {
            bad++;
            printf("HATA ayar vektörü %s id %d: mod_setting %d (beklenen %d), türlü %d (beklenen %d)\n", v->name, q->id, raw, q->raw,
                   typed, q->typed);
        }
    }
    CHECK(bad == 0);
    CHECK(SETQ_N > SETV_N);
    printf("  ayar okuyucusu: %d durum, %d soru\n", SETV_N, SETQ_N);
    /* tür sabitleri ve sınırlar: araçla aynı (modmanifest.SETTING_TYPES) */
    CHECK(MOD_SET_BOOL == 1 && MOD_SET_INT == 2 && MOD_SET_CHOICE == 3 && MOD_SETTINGS_FORMAT == 1 && MOD_SETTINGS_MAX == 60);
    /* yalnız 6. anahtarı okur; öbür anahtarlardaki değer ayar sayılmaz */
    keys_clear();
    static const uint8_t g[] = { 1, 0x11, 0, 0x22, 0x5A, 0, 0x33, 1 };
    key_put(0, g, sizeof g); key_put(5, g, sizeof g);
    CHECK(mod_setting(&K, 2, -1) == -1);
    key_put(MOD_KEY_SETTINGS, g, sizeof g);
    CHECK(mod_setting(&K, 2, -1) == 90 && mod_setting_int(&K, 2, 0, 0, 60) == 60 && mod_setting_int(&K, 2, 0, 100, 600) == 100);
    CHECK(mod_setting_choice(&K, 3, 0, 1) == 0 && mod_setting_choice(&K, 3, 0, 0) == 0);   /* n < 1: def */
    CHECK(mod_setting_bool(&K, 2, 7) == 7 && mod_setting_int(&K, 1, 7, 0, 9) == 7);           /* tür tutmuyor: def */
    fGets = 0;
    (void) mod_setting(&K, 1, 0);
    CHECK(fGets == 1);                                                                       /* tek k->get */
}

static void test_garaj(void)
{
    char t[11];
    keys_clear(); fBeeps = fRedraws = 0;
    /* ayar yok: varsayılanlar (bip açık, 120 sn, kapı ekranı) */
    CHECK(garaj_main(&K, MOD_EV_INIT, 0) == 1);
    draw(garaj_main, t);
    CHECK(memcmp(t, "GA  CLOSEd", 10) == 0);
    garaj_main(&K, MOD_EV_KEY, (void *) (intptr_t) MOD_KEY_L);
    garaj_main(&K, MOD_EV_KEY, (void *) (intptr_t) MOD_KEY_L);
    draw(garaj_main, t);
    CHECK(memcmp(t, "GA 1 120 0", 10) == 0);                                               /* üçüncü ekran: ayarlar */
    garaj_main(&K, MOD_EV_KEY, (void *) (intptr_t) MOD_KEY_L);
    draw(garaj_main, t);
    CHECK(memcmp(t, "GA  CLOSEd", 10) == 0);                                               /* L döngüsü: kapı, sayaç, ayar */
    garaj_main(&K, MOD_EV_KEY, (void *) (intptr_t) MOD_KEY_A);
    CHECK(fBeeps == 1);                                                                    /* açılınca bip (varsayılan açık) */
    draw(garaj_main, t);
    CHECK(memcmp(t, "GA  OPEn  ", 10) == 0);
    garaj_main(&K, MOD_EV_KEY, (void *) (intptr_t) MOD_KEY_A);
    /* uygulama yazar ('Y' 'S'), çekirdek MOD_EV_CONFIG verir: bip kapalı, 90 sn, sayaç ekranı */
    static const uint8_t g[] = { 1, 0x11, 0, 0x22, 0x5A, 0, 0x33, 1 };
    key_put(MOD_KEY_SETTINGS, g, sizeof g);
    int r0 = fRedraws;
    CHECK(garaj_main(&K, MOD_EV_CONFIG, 0) == 1);
    CHECK(fRedraws == r0 + 1);
    draw(garaj_main, t);
    CHECK(memcmp(t, "GA 0  90 1", 10) == 0);                                               /* değişince ayar ekranı */
    garaj_main(&K, MOD_EV_KEY, (void *) (intptr_t) MOD_KEY_A);
    CHECK(fBeeps == 1);                                                                    /* bip kapalı */
    for (int i = 0; i < 89; i++) garaj_main(&K, MOD_EV_SECOND, 0);
    draw(garaj_main, t);
    CHECK(memcmp(t + 4, "OPEn  ", 6) == 0);
    garaj_main(&K, MOD_EV_SECOND, 0);                                                     /* 90. saniye: kendiliğinden kapanır */
    draw(garaj_main, t);
    CHECK(memcmp(t + 4, "CLOSEd", 6) == 0);
    for (int i = 0; i < 200; i++) garaj_main(&K, MOD_EV_SECOND, 0);                        /* kapalıyken saymaz */
    draw(garaj_main, t);
    CHECK(memcmp(t + 4, "CLOSEd", 6) == 0);
    /* 0 sn: otomatik kapanma yok; aralık dışı değer sınıra çekilir (601 -> 600) */
    static const uint8_t z[] = { 1, 0x22, 0, 0 }, hi[] = { 1, 0x22, 0x59, 0x02 };
    key_put(MOD_KEY_SETTINGS, z, sizeof z);
    garaj_main(&K, MOD_EV_CONFIG, 0);
    garaj_main(&K, MOD_EV_KEY, (void *) (intptr_t) MOD_KEY_A);
    for (int i = 0; i < 700; i++) garaj_main(&K, MOD_EV_SECOND, 0);
    draw(garaj_main, t);
    CHECK(memcmp(t + 4, "OPEn  ", 6) == 0);
    garaj_main(&K, MOD_EV_KEY, (void *) (intptr_t) MOD_KEY_A);
    key_put(MOD_KEY_SETTINGS, hi, sizeof hi);
    garaj_main(&K, MOD_EV_CONFIG, 0);
    draw(garaj_main, t);
    CHECK(memcmp(t, "GA 1 600 0", 10) == 0);
    /* bozuk değer: bütün alanlar varsayılan */
    static const uint8_t bad[] = { 2, 0x11, 0, 0x22, 0x5A, 0, 0x33, 1 };
    key_put(MOD_KEY_SETTINGS, bad, sizeof bad);
    garaj_main(&K, MOD_EV_CONFIG, 0);
    draw(garaj_main, t);
    CHECK(memcmp(t, "GA 1 120 0", 10) == 0);
    /* açılışta "Ekran: Sayaç" ise sayaç ekranı */
    key_put(MOD_KEY_SETTINGS, g, sizeof g);
    garaj_main(&K, MOD_EV_INIT, 0);
    draw(garaj_main, t);
    CHECK(memcmp(t, "GA     ", 7) == 0 && t[7] >= '0' && t[7] <= '9');
    CHECK(fSets == 0);                                                                     /* garaj hiç yazmaz */
    CHECK(garaj_main(&K, 99, 0) == 0);                                                    /* bilinmeyen olay: 0 */
}

static void test_deneme(void)
{
    char t[11];
    keys_clear(); fSets = fSet6 = 0; lock6 = 1;
    CHECK(deneme_main(&K, MOD_EV_INIT, 0) == 1);
    draw(deneme_main, t);
    CHECK(memcmp(t, "dE        ", 10) == 0);
    /* A uzun: önce 6. anahtarı dener (dev21: -1), sonra 0..5'e 60'ar bayt */
    deneme_main(&K, MOD_EV_KEY, (void *) (intptr_t) MOD_KEY_A_LONG);
    CHECK(fSet6 == 1 && fSets == 7);
    CHECK(fkLen[MOD_KEY_SETTINGS] == -1);
    for (int j = 0; j < 6; j++) CHECK(fkLen[j] == 60 && fk[j][0] == (uint8_t) (j * 61));
    draw(deneme_main, t);
    CHECK(memcmp(t, "dE  -1  06", 10) == 0);
    /* dev20 gibi (kilit yok): 6. anahtar yazılır, ekranda 0 */
    lock6 = 0;
    deneme_main(&K, MOD_EV_KEY, (void *) (intptr_t) MOD_KEY_A_LONG);
    draw(deneme_main, t);
    CHECK(memcmp(t, "dE   0  06", 10) == 0);
    lock6 = 1;
    /* L uzun: 0..5'i siler, 6'yı silmeyi de dener */
    fSet6 = 0;
    deneme_main(&K, MOD_EV_KEY, (void *) (intptr_t) MOD_KEY_L_LONG);
    for (int j = 0; j < 6; j++) CHECK(fkLen[j] == -1);
    CHECK(fSet6 == 1);
    draw(deneme_main, t);
    CHECK(memcmp(t, "dE  -1  00", 10) == 0);
    /* L: 12 yazma, hepsi 0. anahtara */
    fSets = fSet6 = 0;
    deneme_main(&K, MOD_EV_KEY, (void *) (intptr_t) MOD_KEY_L);
    CHECK(fSets == 12 && fSet6 == 0);
    draw(deneme_main, t);
    CHECK(memcmp(t + 8, "12", 2) == 0);
}

int main(void)
{
    uint8_t h[20];
    /* RFC 2202 vaka 1 ve 2 */
    uint8_t k1[20]; memset(k1, 0x0b, 20);
    static const uint8_t H1[20] = { 0xb6, 0x17, 0x31, 0x86, 0x55, 0x05, 0x72, 0x64, 0xe2, 0x8b, 0xc0, 0xb6, 0xfb, 0x37, 0x8c, 0x8e, 0xf1, 0x46, 0xbe, 0x00 };
    hmac_sha1(k1, 20, (const uint8_t *) "Hi There", 8, h); CHECK(memcmp(h, H1, 20) == 0);
    static const uint8_t H2[20] = { 0xef, 0xfc, 0xdf, 0x6a, 0xe5, 0xeb, 0x2f, 0xa2, 0xd2, 0x74, 0x16, 0xd5, 0xf1, 0x84, 0xdf, 0x9c, 0x25, 0x9a, 0x7c, 0x79 };
    hmac_sha1((const uint8_t *) "Jefe", 4, (const uint8_t *) "what do ya want for nothing?", 28, h); CHECK(memcmp(h, H2, 20) == 0);
    /* RFC 2202 vaka 6: anahtar 80 bayt (bloktan uzun) */
    uint8_t k6[80]; memset(k6, 0xaa, 80);
    static const uint8_t H6[20] = { 0xaa, 0x4a, 0xe5, 0xe1, 0x52, 0x72, 0xd0, 0x0e, 0x95, 0x70, 0x56, 0x37, 0xce, 0x8a, 0x3b, 0x55, 0xed, 0x40, 0x21, 0x12 };
    const char *m6 = "Test Using Larger Than Block-Size Key - Hash Key First";
    hmac_sha1(k6, 80, (const uint8_t *) m6, (int) strlen(m6), h); CHECK(memcmp(h, H6, 20) == 0);
    /* RFC 6238 ek B (SHA-1, 8 hanenin son 6'sı) */
    const uint8_t *key = (const uint8_t *) "12345678901234567890";
    CHECK(totp6(key, 20, 59) == 287082);
    CHECK(totp6(key, 20, 1111111109) == 81804);
    CHECK(totp6(key, 20, 1111111111) == 50471);
    CHECK(totp6(key, 20, 1234567890) == 5924);
    CHECK(totp6(key, 20, 2000000000) == 279037);
    /* FIPS-197 ek C.1 */
    uint8_t k[16], pt[16], ct[16];
    for (int i = 0; i < 16; i++) { k[i] = (uint8_t) i; pt[i] = (uint8_t) (i * 0x11); }
    static const uint8_t C1[16] = { 0x69, 0xc4, 0xe0, 0xd8, 0x6a, 0x7b, 0x04, 0x30, 0xd8, 0xcd, 0xb7, 0x80, 0x70, 0xb4, 0xc5, 0x5a };
    aes128(k, pt, ct); CHECK(memcmp(ct, C1, 16) == 0);
    /* RFC 3610 paket vektörü 1: 8 bayt ek veri, 23 bayt veri, M = 8 */
    uint8_t ck[16], nonce[13] = { 0, 0, 0, 3, 2, 1, 0, 0xA0, 0xA1, 0xA2, 0xA3, 0xA4, 0xA5 }, pkt[31], mic[8];
    for (int i = 0; i < 16; i++) ck[i] = (uint8_t) (0xC0 + i);
    for (int i = 0; i < 31; i++) pkt[i] = (uint8_t) i;
    static const uint8_t E1[23] = { 0x58, 0x8C, 0x97, 0x9A, 0x61, 0xC6, 0x63, 0xD2, 0xF0, 0x66, 0xD0, 0xC2, 0xC0, 0xF9, 0x89, 0x80, 0x6D, 0x5F, 0x6B, 0x61, 0xDA, 0xC3, 0x84 };
    static const uint8_t M1[8] = { 0x17, 0xE8, 0xD1, 0x2C, 0xFD, 0xF9, 0x26, 0xE0 };
    ccm_encrypt(ck, nonce, pkt, 8, pkt + 8, 23, mic, 8);
    CHECK(memcmp(pkt + 8, E1, 23) == 0); CHECK(memcmp(mic, M1, 8) == 0);
    /* bthome.io şifreleme örneği: sıcaklık 25,06 ve nem 50,55, sayaç 0x00112233 */
    static const uint8_t BK[16] = { 0x23, 0x1d, 0x39, 0xc1, 0xd7, 0xcc, 0x1a, 0xb1, 0xae, 0xe2, 0x24, 0xcd, 0x09, 0x6d, 0xb9, 0x32 };
    static const uint8_t MAC[6] = { 0x54, 0x48, 0xE6, 0x8F, 0x80, 0xA5 };
    static const uint8_t OBJ[6] = { 0x02, 0xca, 0x09, 0x03, 0xbf, 0x13 };
    uint8_t ad[32];
    int an = bthome_ad(BK, MAC, 0x00112233u, OBJ, 6, ad);
    /* sayfadaki hizmet verisi: d2fc41 e445f3c9962b 33221100 6c7c4519; önünde boy (18) ve tür (0x16) */
    static const uint8_t AD[19] = { 18, 0x16, 0xd2, 0xfc, 0x41, 0xe4, 0x45, 0xf3, 0xc9, 0x96, 0x2b, 0x33, 0x22, 0x11, 0x00, 0x6c, 0x7c, 0x45, 0x19 };
    CHECK(an == 19 && memcmp(ad, AD, 19) == 0);
    test_settings_vectors();
    test_garaj();
    test_deneme();
    printf("%d kontrol, %d hata\n", checks, fails);
    return fails != 0;
}
