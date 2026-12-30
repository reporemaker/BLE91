/* Çekirdek mantığının Mac'te çalışan testleri: make firmware-test */
#include <stdio.h>
#include "keys.h"
#include "menu.h"
#include "display.h"
#include "faces.h"
#include "stopwatch.h"
#include "alarm.h"
#include "edit.h"
#include "countdown.h"
#include "sleepcfg.h"
#include "ed25519.h"
#include "ticket.h"
#include "store.h"
#include "taps.h"
#include "battery.h"
#include "sha256.h"
#include "module.h"
#include "texts.h"
#include "mpu.h"
#include "modapi.h"
#include "modptr.h"
#include "approve.h"
#include "modlimit.h"
#include "peers.h"
#include "linkguard.h"
#include "owner.h"
#include "steps.h"
#include "upgate.h"
#include "light.h"
#include "vectors.h"
#include "open_vectors.h"
#include "open_app_vectors.h"
#include "pubkey.h"
#include <string.h>
#include <stdlib.h>
#include <stddef.h>

static int fails, checks;
#define CHECK(c) do { checks++; if (!(c)) { fails++; printf("HATA %s:%d  %s\n", __FILE__, __LINE__, #c); } } while (0)

/* tuşları 20 ms adımlarla sürer; olayları toplar (basış anı olayları ayrı sayılır) */
static KeyEvent got[16]; static int ngot, downL, downA;
static void run(Keys *k, int bits, uint32_t *t, uint32_t ms)
{
    for (uint32_t e = 0; e < ms; e += 20) { *t += 20; KeyEvent ev[6]; int n = keys_step(k, bits, *t, ev, 6);
        for (int i = 0; i < n && ngot < 16; i++) { if (ev[i] == KE_L_DOWN) downL++; else if (ev[i] == KE_A_DOWN) downA++; else got[ngot++] = ev[i]; } }
}

static void test_keys(void)
{
    Keys k; uint32_t t = 1000;
    keys_init(&k, 0);

    ngot = 0; run(&k, KEY_MODE, &t, 200); CHECK(ngot == 0); run(&k, 0, &t, 40);
    CHECK(ngot == 1 && got[0] == KE_M);                       /* kısa basış bırakınca */

    ngot = 0; run(&k, KEY_ALARM, &t, 1900); CHECK(ngot == 0); run(&k, KEY_ALARM, &t, 200);
    CHECK(ngot == 1 && got[0] == KE_A_LONG);                  /* uzun basış eşikte, bir kez */
    run(&k, KEY_ALARM, &t, 3000); run(&k, 0, &t, 40);
    CHECK(ngot == 1);                                         /* tutmaya devam: yeni olay yok, bırakınca kısa yok */

    ngot = 0; run(&k, KEY_LIGHT | KEY_ALARM, &t, 4900); CHECK(ngot == 0);
    run(&k, KEY_LIGHT | KEY_ALARM, &t, 200);
    CHECK(ngot == 1 && got[0] == KE_UPDATE);                  /* L + A 5 sn */
    run(&k, KEY_LIGHT | KEY_ALARM, &t, 4000); run(&k, 0, &t, 40);
    CHECK(ngot == 1);                                         /* bir kez; tek tuş olayı üretmez */

    ngot = 0; run(&k, KEY_LIGHT, &t, 100); run(&k, KEY_LIGHT | KEY_MODE, &t, 100); run(&k, KEY_MODE, &t, 100); run(&k, 0, &t, 40);
    CHECK(ngot == 0);                                         /* üst üste binen basışlar yok sayılır */

    ngot = 0; run(&k, KEY_LIGHT, &t, 100); run(&k, 0, &t, 40);
    CHECK(ngot == 1 && got[0] == KE_L);                       /* sonraki temiz basış yine çalışır */

    downL = downA = 0; run(&k, KEY_ALARM, &t, 20); CHECK(downA == 1 && downL == 0);      /* basıldığı an, bir kez */
    run(&k, KEY_ALARM, &t, 3000); run(&k, 0, &t, 40); CHECK(downA == 1);
    run(&k, KEY_LIGHT, &t, 20); CHECK(downL == 1); run(&k, KEY_LIGHT | KEY_ALARM, &t, 100); run(&k, 0, &t, 40);
    CHECK(downA == 1);                                        /* L basılıyken gelen A: birlikte basış, olay yok */
    run(&k, KEY_MODE, &t, 40); run(&k, 0, &t, 40); CHECK(downA == 1 && downL == 1);      /* M'nin basış olayı yok */
    run(&k, KEY_LIGHT | KEY_ALARM, &t, 40); run(&k, 0, &t, 40); CHECK(downA == 1 && downL == 1);   /* aynı anda ikisi */

    /* M basılıyken L: sabit ışık; menü değişmez, L'nin kendi olayları çıkmaz */
    ngot = 0; downL = 0; run(&k, KEY_MODE, &t, 100); run(&k, KEY_MODE | KEY_LIGHT, &t, 3000); run(&k, KEY_MODE, &t, 3000); run(&k, 0, &t, 40);
    CHECK(ngot == 1 && got[0] == KE_M_L && downL == 0);
    ngot = 0; run(&k, KEY_MODE, &t, 2100); run(&k, KEY_MODE | KEY_LIGHT, &t, 100); run(&k, 0, &t, 40);
    CHECK(ngot == 2 && got[0] == KE_M_LONG && got[1] == KE_M_L);      /* M uzun menüyü açar, bırakmadan L ışığı */
    ngot = 0; run(&k, KEY_MODE | KEY_LIGHT, &t, 100); run(&k, 0, &t, 40);
    CHECK(ngot == 1 && got[0] == KE_M_L);                             /* aynı anda da sayılır: L kendi işini yapmadı */
    ngot = 0; run(&k, KEY_MODE | KEY_ALARM, &t, 100); run(&k, 7, &t, 100); run(&k, 0, &t, 40);
    CHECK(ngot == 0);                                                 /* üç tuş: ışık değişmez */

    Keys h; keys_init(&h, KEY_MODE); ngot = 0;                /* açılışta basılı tuş yok sayılır */
    run(&h, KEY_MODE, &t, 2500); run(&h, 0, &t, 40);
    CHECK(ngot == 0);

    Keys w; keys_init(&w, 0); ngot = 0; t = 0xFFFFFF00u;      /* ms sayacı taşarken de doğru */
    run(&w, KEY_MODE, &t, 2200);
    CHECK(ngot == 1 && got[0] == KE_M_LONG);
}

static void test_menu(void)
{
    Menu m; menu_init(&m, 0);
    CHECK(menu_face(&m) == FACE_SAAT && !menu_is_second(&m));
    menu_next(&m, 10); CHECK(menu_face(&m) == FACE_AL);
    menu_next(&m, 20); CHECK(menu_face(&m) == FACE_ST);
    menu_next(&m, 25); CHECK(menu_face(&m) == FACE_GE);       /* geri sayım ST'nin ardından */
    menu_next(&m, 30); CHECK(menu_face(&m) == FACE_00);
    menu_next(&m, 35); CHECK(menu_face(&m) == FACE_SET);      /* saat ayarı son yüz */
    menu_next(&m, 40); CHECK(menu_face(&m) == FACE_SAAT);     /* WA gizli: SET'ten sonra saat */

    CHECK(menu_other(&m, 50) == 0 && !menu_is_second(&m));    /* ikinci menü boş: açılmaz */
    const uint8_t mainA[] = { FACE_SAAT, FACE_AL, FACE_ST, FACE_00 };
    const uint8_t sec5[] = { 0x10, 0x11, 0x12, 0x13, 0x14 };
    menu_layout(&m, mainA, 4, sec5, 5);
    CHECK(menu_other(&m, 60) == 1 && menu_is_second(&m) && menu_face(&m) == 0x10);   /* PL ilk */
    for (int i = 0; i < 5; i++) menu_next(&m, 70);
    CHECK(menu_face(&m) == 0x10);                             /* ikinci menü kendi içinde döner */
    CHECK(menu_other(&m, 80) == 1 && !menu_is_second(&m) && menu_face(&m) == FACE_SAAT);

    menu_next(&m, 1000);                                      /* AL'de 3 dk boşta: saate dön */
    CHECK(menu_tick(&m, 1000 + MENU_IDLE_MS - 1) == 0 && menu_face(&m) == FACE_AL);
    CHECK(menu_tick(&m, 1000 + MENU_IDLE_MS) == 1 && menu_face(&m) == FACE_SAAT);
    CHECK(menu_tick(&m, 1000 + 2 * MENU_IDLE_MS) == 0);       /* zaten saatte */

    menu_set_lost(&m, 1);                                     /* kayıp modu ekranı alır, WA son yüz olur */
    CHECK(menu_face(&m) == FACE_WA);
    menu_next(&m, 500000); CHECK(menu_face(&m) == FACE_SAAT);
    for (int i = 0; i < 6; i++) menu_next(&m, 500000);
    CHECK(menu_face(&m) == FACE_WA);
    menu_next(&m, 600000);
    CHECK(menu_tick(&m, 600000 + MENU_IDLE_MS) == 1 && menu_face(&m) == FACE_WA);   /* kayıpken boşta: WA'ya dön */
    menu_set_lost(&m, 0);                                     /* telefon bağlandı: gizlenir, saate dönülür */
    CHECK(menu_face(&m) == FACE_SAAT);

    /* yerleşim: telefonun yazdığı sıra ve yerler */
    const uint8_t mainB[] = { FACE_SAAT, FACE_00, FACE_AL };  /* ST kapalı, 00 öne alındı */
    const uint8_t secB[] = { FACE_ST, 0x14 };                 /* ST ikinci menüde */
    CHECK(menu_layout_ok(mainB, 3, secB, 2));
    {   /* sınır: ana menü en çok 5, ikinci en çok 6 */
        const uint8_t m6[] = { FACE_SAAT, FACE_AL, FACE_ST, FACE_00, 0x10, 0x11 };
        const uint8_t s7[] = { 0x12, 0x13, 0x14, 0x15, 0x16, 0x17, 0x18 };
        CHECK(menu_layout_ok(m6, 5, s7, 6) && !menu_layout_ok(m6, 6, 0, 0) && !menu_layout_ok(m6, 4, s7, 7));
    }
    menu_next(&m, 700000); CHECK(menu_face(&m) == FACE_AL);   /* AL açıkken yerleşim değişir */
    menu_layout(&m, mainB, 3, secB, 2);
    CHECK(!menu_is_second(&m) && menu_face(&m) == FACE_AL);   /* açık yüz yerinde duruyor: ekranda kalır */
    menu_next(&m, 700000); CHECK(menu_face(&m) == FACE_SET);
    menu_next(&m, 700000); CHECK(menu_face(&m) == FACE_SAAT);
    menu_next(&m, 700000); CHECK(menu_face(&m) == FACE_00);
    CHECK(menu_show(&m, FACE_ST) == 1 && menu_is_second(&m) && menu_face(&m) == FACE_ST);
    CHECK(menu_show(&m, FACE_GE) == 1 && menu_is_second(&m) && menu_face(&m) == FACE_GE);   /* biten geri sayım ikinci menüde de bulunur */
    CHECK(menu_has(&m, 0x14) && menu_has(&m, FACE_ST) && !menu_has(&m, 0x10) && !menu_has(&m, FACE_GE));   /* GE listede durmaz */
    menu_next(&m, 700000); CHECK(menu_face(&m) == 0x14); menu_next(&m, 700000); CHECK(menu_face(&m) == FACE_ST);   /* ikinci menüde SET yok */
    const uint8_t mainC[] = { FACE_SAAT, FACE_00 };
    menu_layout(&m, mainC, 2, 0, 0);                          /* açık yüz (ST) kaldırıldı: saate düşer */
    CHECK(!menu_is_second(&m) && menu_face(&m) == FACE_SAAT);
    CHECK(!menu_has(&m, 0x14) && menu_has(&m, FACE_00));   /* menüden çıkan modül: Kapalı */
    CHECK(menu_show(&m, FACE_GE) == 0 && menu_show(&m, FACE_ST) == 0 && menu_face(&m) == FACE_SAAT);
    CHECK(menu_other(&m, 800000) == 0);

    /* geçersiz yerleşimler */
    const uint8_t noClock[] = { FACE_AL, FACE_SAAT, FACE_00 };
    const uint8_t no00[] = { FACE_SAAT, FACE_AL };
    const uint8_t twice[] = { FACE_SAAT, FACE_AL, FACE_00, FACE_AL };
    const uint8_t withWa[] = { FACE_SAAT, FACE_00, FACE_WA };
    const uint8_t clock2[] = { FACE_SAAT };
    const uint8_t bad[] = { FACE_SAAT, FACE_00, 0x20 };
    const uint8_t nine[] = { FACE_SAAT, FACE_00, 0x10, 0x11, 0x12, 0x13, 0x14, 0x15, 0x16 };
    CHECK(!menu_layout_ok(noClock, 3, 0, 0));
    CHECK(!menu_layout_ok(no00, 2, 0, 0));
    CHECK(menu_layout_ok(no00, 2, mainC + 1, 1));             /* 00 ikinci menüde de olabilir */
    CHECK(!menu_layout_ok(twice, 4, 0, 0));
    CHECK(!menu_layout_ok(mainC, 2, mainC + 1, 1));           /* 00 iki menüde birden */
    CHECK(!menu_layout_ok(withWa, 3, 0, 0));
    const uint8_t withGe[] = { FACE_SAAT, FACE_00, FACE_GE }, withSet[] = { FACE_SAAT, FACE_00, FACE_SET };
    CHECK(!menu_layout_ok(withGe, 3, 0, 0) && !menu_layout_ok(withSet, 3, 0, 0));   /* telefon bunları yazamaz */
    CHECK(!menu_layout_ok(mainC, 2, clock2, 1));              /* saat ikinci menüye gidemez */
    CHECK(!menu_layout_ok(bad, 3, 0, 0));
    CHECK(!menu_layout_ok(nine, 9, 0, 0));
    CHECK(!menu_layout_ok(mainC, 0, 0, 0));
}

static void test_lost(void)
{
    CHECK(LOST_AFTER_SEC == 129600u);                         /* 36 saat (kullanıcı kararı, 23 Aralık 2026) */
    Lost l; lost_init(&l);
    for (uint32_t i = 0; i < LOST_AFTER_SEC - 1; i++) CHECK(lost_second(&l, 0, 1) == 0);
    CHECK(lost_second(&l, 0, 1) == 1 && l.lost);              /* 36 saat bağlantısız */
    CHECK(lost_second(&l, 0, 1) == 0 && l.lost);
    CHECK(lost_second(&l, 1, 1) == 1 && !l.lost);             /* telefon bağlandı */

    for (uint32_t i = 0; i < LOST_AFTER_SEC - 10; i++) lost_second(&l, 0, 1);
    for (uint32_t i = 0; i < 100000; i++) lost_second(&l, 0, 0);   /* Bluetooth vuruşla kapalı: sayaç durur */
    CHECK(!l.lost);
    for (int i = 0; i < 9; i++) lost_second(&l, 0, 1);
    CHECK(!l.lost);
    CHECK(lost_second(&l, 0, 1) == 1 && l.lost);              /* kaldığı yerden devam */
    lost_second(&l, 1, 1);
    for (uint32_t i = 0; i < 1000; i++) lost_second(&l, 0, 1);
    lost_second(&l, 1, 1);                                    /* kısa bağlantı sayacı sıfırlar */
    for (uint32_t i = 0; i < LOST_AFTER_SEC - 1; i++) lost_second(&l, 0, 1);
    CHECK(!l.lost);
    /* dev18: WA ayarı kapalı ya da numara yok (armed = 0) */
    lost_init(&l);
    for (uint32_t i = 0; i < LOST_AFTER_SEC * 2; i++) lost_second_armed(&l, 0, 1, 0);
    CHECK(!l.lost && l.secs == 0);                            /* kapalıyken kayıp moduna hiç girilmez */
    for (uint32_t i = 0; i < LOST_AFTER_SEC - 1; i++) lost_second_armed(&l, 0, 1, 1);
    CHECK(!l.lost);
    CHECK(lost_second_armed(&l, 0, 1, 1) == 1 && l.lost);     /* açık + numara var: 36 saat sonra girer */
    CHECK(lost_second_armed(&l, 0, 1, 0) == 1 && !l.lost && l.secs == 0);   /* kayıptayken kapatınca hemen çıkılır */
    CHECK(lost_second_armed(&l, 0, 1, 0) == 0);
    for (uint32_t i = 0; i < 100; i++) lost_second_armed(&l, 0, 1, 1);
    lost_second_armed(&l, 0, 1, 0);                           /* kapatıp açınca sayaç baştan */
    for (uint32_t i = 0; i < LOST_AFTER_SEC - 1; i++) lost_second_armed(&l, 0, 1, 1);
    CHECK(!l.lost);
}

static uint8_t pix[3][32];
static void rec(int com, int seg, int on) { pix[com][seg] = (uint8_t) on; }
static int lit(void) { int n = 0; for (int c = 0; c < 3; c++) for (int s = 0; s < 32; s++) n += pix[c][s]; return n; }
static void wipe(void) { for (int c = 0; c < 3; c++) for (int s = 0; s < 32; s++) pix[c][s] = 0; }

static void test_display(void)
{
    CHECK(disp_segments(4, '8') == 0x7F);
    CHECK(disp_segments(5, '1') == 0x06);
    CHECK(disp_segments(4, '7') == 0x44);                     /* hane 4: a tek başına yanamaz, 7 -> "cg" */
    CHECK(disp_segments(5, '7') == 0x07);
    CHECK(disp_segments(6, 'A') == 0x5F);                     /* hane 6: büyük A çizilemez, küçük a olur */
    CHECK(disp_segments(4, 'L') == 0x60);                     /* hane 4: L -> "fg" */
    CHECK(disp_segments(0, 'M') == 0xB7);                     /* hane 0: ortadaki dikey çizgi (h) var */
    CHECK(disp_segments(5, 'M') == 0x37);                     /* diğer hanelerde h yok */
    CHECK(disp_segments(1, 'T') == 0x78 && disp_segments(1, 't') == 0x78);   /* hane 1: T okunmaz, küçük t */
    CHECK(disp_segments(1, 'R') == 0x31 && disp_segments(1, 'r') == 0x31);   /* hane 1: R A gibi okunurdu (FA): r = Γ */
    CHECK(disp_segments(1, 'I') == 0x30 && disp_segments(0, 'd') == 0x5E);   /* Almanca gün adları: dI, MI, dO */
    CHECK(disp_segments(7, 'T') == 0x78);                     /* ana satırda T -> t */
    CHECK(disp_segments(3, 'R') == 0x50);                     /* R -> r, hane 1 dışında */
    CHECK(disp_segments(9, 'u') == disp_segments(9, 'v'));
    CHECK(disp_segments(10, '8') == 0 && disp_segments(-1, '8') == 0);

    wipe(); disp_char(2, '1', rec);                           /* hane 2: b = 0/24, c = 2/24 */
    CHECK(lit() == 2 && pix[0][24] && pix[2][24] && !pix[1][24]);
    wipe(); disp_char(2, '7', rec);                           /* a, d, g ortak elektrot: 1/24 */
    CHECK(lit() == 3 && pix[1][24]);
    disp_char(2, ' ', rec); CHECK(lit() == 0);                /* yazılan hane önce temizlenir */
    wipe(); disp_char(1, '1', rec);                           /* b ve c ortak: tek piksel */
    CHECK(lit() == 1 && pix[1][28]);

    wipe();                                                   /* her hane dolu: 64 ayrı piksel */
    disp_char(0, '@', rec);
    for (int p = 1; p < DISP_POSITIONS; p++) disp_char(p, '8', rec);
    CHECK(lit() == 65 && pix[0][8]);                          /* 64 + '@' işaretinin noktası */
    pix[0][8] = 0;
    for (int i = 0; i < DISP_EXTRA_COUNT; i++)                /* 8 ek parça tabloyla çakışmaz */
    {
        CHECK(!pix[disp_extra[i] >> 6][disp_extra[i] & 0x3F]);
        pix[disp_extra[i] >> 6][disp_extra[i] & 0x3F] = 1;
    }
    CHECK(lit() == 72);                                       /* 24 SEG x 3 COM */

    wipe();                                                   /* simgeler: her biri ayrı bir ek parça */
    for (int i = 0; i < IND_COUNT; i++) disp_ind((DispInd) i, 1, rec);
    CHECK(lit() == IND_COUNT && pix[1][9] && pix[0][9] && pix[2][21]);
    disp_ind(IND_COLON, 0, rec); CHECK(lit() == IND_COUNT - 1 && !pix[1][9]);
    wipe(); disp_char(0, 'B', rec); CHECK(pix[0][8]);         /* B noktalı, 8 noktasız */
    disp_char(0, '8', rec); CHECK(!pix[0][8] && lit() == 7);
    wipe(); disp_char(1, 'D', rec); CHECK(pix[0][29]);        /* hane 1'in noktası: D */
    disp_char(1, 'T', rec); CHECK(!pix[0][29]);               /* T artık noktasız t */

    wipe(); disp_text("MO19123456", rec);
    int full = lit();
    wipe(); disp_text("MO", rec);                             /* kısa metnin kalanı boş */
    CHECK(lit() > 0 && lit() < full);
}

static void test_faces(void)
{
    char s[11];
    FaceCtx c = { 0 };
    c.h = 9; c.m = 5; c.s = 7; c.d = 3; c.mo = 12; c.y = 26; c.wd = 6; c.batt_mv = 2605; c.page = 2;
    face_text(FACE_SAAT, &c, s); CHECK(!strcmp(s, "Ct 3 90507"));       /* onlar hanesi boş, dakika ve saniye sıfırlı */
    c.lang = 1; c.h = 23; c.d = 19;
    face_text(FACE_SAAT, &c, s); CHECK(!strcmp(s, "SA19230507"));
    c.h = 0; face_text(FACE_SAAT, &c, s); CHECK(!strcmp(s, "SA19 00507"));
    c.lang = 2; c.wd = 0; face_text(FACE_SAAT, &c, s); CHECK(s[0] == 'S' && s[1] == 'O');      /* Almanca: pazar SO */
    c.wd = 3; face_text(FACE_SAAT, &c, s); CHECK(s[0] == 'M' && s[1] == 'I');
    c.wd = 4; face_text(FACE_SAAT, &c, s); CHECK(s[0] == 'd' && s[1] == 'O');
    c.wd = 9; c.lang = 0; face_text(FACE_SAAT, &c, s); CHECK(s[0] == 'P' && s[1] == 'A');   /* bozuk gün: taşma yok */
    c.wd = 6;

    /* saat ayarı: seçili alan boş çizilir; tarih alanlarında ana satır gün ay yıl */
    c.h = 23; c.blank = 1; face_text(FACE_SAAT, &c, s); CHECK(!strcmp(s, "Ct19  0507"));
    c.blank = 2; face_text(FACE_SAAT, &c, s); CHECK(!strcmp(s, "Ct1923  07"));
    c.blank = 3; face_text(FACE_SAAT, &c, s); CHECK(!strcmp(s, "Ct192305  "));
    c.blank = 7; face_text(FACE_SAAT, &c, s); CHECK(!strcmp(s, "  19230507"));
    c.date = 1; c.blank = 0; face_text(FACE_SAAT, &c, s); CHECK(!strcmp(s, "Ct19191226"));
    c.blank = 4; face_text(FACE_SAAT, &c, s); CHECK(!strcmp(s, "Ct    1226"));
    c.blank = 5; face_text(FACE_SAAT, &c, s); CHECK(!strcmp(s, "Ct1919  26"));
    c.blank = 6; face_text(FACE_SAAT, &c, s); CHECK(!strcmp(s, "Ct191912  "));
    c.date = 0; c.blank = 0;

    /* 00 yüzünün dört sayfası */
    face_text(FACE_00, &c, s); CHECK(!strcmp(s, "00 2  2605"));
    c.batt_days = -1;
    c.page = 1; face_text(FACE_00, &c, s); CHECK(!strcmp(s, "00 1 d  --"));
    c.batt_days = 0;    face_text(FACE_00, &c, s); CHECK(!strcmp(s, "00 1 d   0"));
    c.batt_days = 5;    face_text(FACE_00, &c, s); CHECK(!strcmp(s, "00 1 d   5"));
    c.batt_days = 42;   face_text(FACE_00, &c, s); CHECK(!strcmp(s, "00 1 d  42"));
    c.batt_days = 110;  face_text(FACE_00, &c, s); CHECK(!strcmp(s, "00 1 d 110"));
    c.batt_days = 1500; face_text(FACE_00, &c, s); CHECK(!strcmp(s, "00 1 d 999"));
    c.batt_days = -1;
    c.page = 3; c.sleep_mode = 0; face_text(FACE_00, &c, s); CHECK(!strcmp(s, "00 3nOSLEP"));
    c.sleep_mode = 1; face_text(FACE_00, &c, s); CHECK(!strcmp(s, "00 323-7  "));
    c.sleep_mode = 2; face_text(FACE_00, &c, s); CHECK(!strcmp(s, "00 3   ALL"));
    c.page = 4; c.sleep_secs = 30; face_text(FACE_00, &c, s); CHECK(!strcmp(s, "00 4 30SEC"));
    c.sleep_secs = 120; face_text(FACE_00, &c, s); CHECK(!strcmp(s, "00 4120SEC"));
    c.sleep_secs = 60; face_text(FACE_00, &c, s); CHECK(!strcmp(s, "00 4 60SEC"));
    c.sleep_secs = 90; face_text(FACE_00, &c, s); CHECK(!strcmp(s, "00 4 90SEC"));

    face_text(FACE_AL, &c, s); CHECK(!strcmp(s, "AL   000  "));       /* alarm saati 0:00 */
    face_text(FACE_WA, &c, s); CHECK(!strcmp(s, "WA        "));

    /* kayıp ekranı: LOSt, CHAt, sonra numara 6'şar karakter; gün hanesi parça numarası */
    char w[7]; int part;
    CHECK(wa_pages("") == 2 && wa_pages(NULL) == 2 && wa_pages("+00 76") == 3 && wa_pages("+00 76 123 45 67") == 5);
    wa_page("+00 76 123 45 67", 0, w, &part); CHECK(!strcmp(w, " LOSt ") && part == 0);
    wa_page("+00 76 123 45 67", 1, w, &part); CHECK(!strcmp(w, " CHAt ") && part == 0);
    wa_page("+00 76 123 45 67", 2, w, &part); CHECK(!strcmp(w, "+00 76") && part == 1);
    wa_page("+00 76 123 45 67", 3, w, &part); CHECK(!strcmp(w, " 123 4") && part == 2);
    wa_page("+00 76 123 45 67", 4, w, &part); CHECK(!strcmp(w, "5 67  ") && part == 3);
    wa_page("+00 76 123 45 67", 9, w, &part); CHECK(!strcmp(w, " LOSt ") && part == 0);   /* olmayan sayfa */
    /* 7, ana satırın 1. ve 3. hanesine (sayfanın 0. ve 2. karakteri) hiç denk gelmez; hiçbir karakter kaybolmaz */
    wa_page("+00 12 345 67 89", 4, w, &part); CHECK(!strcmp(w, " 7 89 ") && part == 3);
    CHECK(wa_pages("7777777") == 5);
    wa_page("7777777", 2, w, &part); CHECK(!strcmp(w, "   777"));
    static const char *NUMS[] = { "+00 76 123 45 67", "7", "77", "0707070707", "+7 777 77 77 777", "1 7 7 7 7 7 7 7 7", "123456789012345678901234567890123456", "777777777777777777777777777777777777" };
    for (unsigned k = 0; k < sizeof NUMS / sizeof *NUMS; k++)
    {
        char joined[80]; int j = 0, digits = 0, pages = wa_pages(NUMS[k]);
        for (int pg = 2; pg < pages; pg++)
        {
            wa_page(NUMS[k], pg, w, &part);
            CHECK(part == pg - 1 && w[0] != '7' && w[2] != '7' && strlen(w) == 6);
            for (int i = 0; i < 6; i++) if (w[i] != ' ') joined[j++] = w[i];
        }
        joined[j] = 0;
        char want[80]; int q = 0;
        for (const char *x = NUMS[k]; *x; x++) if (*x != ' ') { want[q++] = *x; digits++; }
        want[q] = 0;
        CHECK(!strcmp(joined, want) && pages <= 2 + digits);
        wa_page(NUMS[k], pages, w, &part); CHECK(!strcmp(w, " LOSt ") && part == 0);
    }
    c.wa = "+00 76"; c.wa_part = 1; face_text(FACE_WA, &c, s); CHECK(!strcmp(s, "WA 1+00 76"));
    c.wa = " LOSt "; c.wa_part = 0; face_text(FACE_WA, &c, s); CHECK(!strcmp(s, "WA   LOSt "));
    CHECK(wa_number_ok("+00 76-12", 9) && !wa_number_ok("", 0) && !wa_number_ok("12a", 3) && !wa_number_ok("0123456789012345678901234567890123456", 37));

    /* 12 saat biçimi */
    CHECK(face_hour12(0) == 12 && face_hour12(1) == 1 && face_hour12(12) == 12 && face_hour12(13) == 1 && face_hour12(23) == 11);
    c.h12 = 1; c.h = 0;  face_text(FACE_SAAT, &c, s); CHECK(!strncmp(s + 4, "12", 2));
    c.h = 15; face_text(FACE_SAAT, &c, s); CHECK(!strncmp(s + 4, " 3", 2));
    c.h12 = 0; c.h = 23;
    CHECK(face_ticks(FACE_SAAT) && !face_ticks(FACE_00));
    CHECK(face_colon(FACE_SAAT) && !face_colon(FACE_WA));

    /* hiçbir yüz, sayfa ya da mod ekrana küçük a yazdırmaz: ne doğrudan ne de hane kuralıyla
       (ana satırın 1. ve 3. hanesinde A küçük a'ya döner) */
    for (int f = 0; f < FACE_MAIN_COUNT; f++)
        for (int page = 1; page <= 4; page++)
            for (int mode = 0; mode < 3; mode++)
                for (int ge = 0; ge < 2; ge++)
                {
                    c.page = page; c.sleep_mode = mode; c.ge = ge;
                    face_text((MainFace) f, &c, s);
                    for (int p = 0; p < 10; p++)
                    {
                        CHECK(s[p] != 'a');
                        CHECK(!((p == 4 || p == 6) && s[p] == 'A'));
                    }
                }
}

static void test_stopwatch(void)
{
    Stopwatch s; sw_init(&s);
    CHECK(sw_is_zero(&s) && sw_shown(&s, 5000) == 0);
    sw_a(&s, 1000); CHECK(sw_moving(&s) && sw_elapsed(&s, 3500) == 2500);
    sw_l(&s, 4000);                                           /* tur: ekran donar, süre akar */
    CHECK(s.laps == 1 && !sw_moving(&s) && sw_shown(&s, 9000) == 3000 && sw_elapsed(&s, 9000) == 8000);
    sw_l(&s, 9500); CHECK(sw_moving(&s) && s.laps == 1 && sw_shown(&s, 9500) == 8500);
    sw_a(&s, 11000); CHECK(!s.running && sw_elapsed(&s, 99999) == 10000 && !sw_is_zero(&s));
    sw_a(&s, 20000); sw_a(&s, 21000); CHECK(sw_elapsed(&s, 30000) == 11000);   /* kaldığı yerden sürer */
    sw_a(&s, 40000); sw_l(&s, 41000); sw_a(&s, 42000);        /* donukken durdur: ekranda tur, L bırakır, L sıfırlar */
    CHECK(sw_shown(&s, 50000) == 12000 && s.laps == 2);
    sw_l(&s, 50000); CHECK(sw_shown(&s, 50000) == 13000 && !sw_is_zero(&s));
    sw_l(&s, 50000); CHECK(sw_is_zero(&s) && s.laps == 0);
    sw_a(&s, 0xFFFFFF00u); CHECK(sw_elapsed(&s, 0x100u) == 0x200u);             /* sayaç taşması */

    char t[11];
    FaceCtx c = { 0 };
    c.sw_ms = 83450; c.sw_laps = 2;
    face_text(FACE_ST, &c, t); CHECK(!strcmp(t, "ST 2 12345"));                 /* 1:23.45, 2 tur */
    c.sw_ms = 0; c.sw_laps = 0;
    face_text(FACE_ST, &c, t); CHECK(!strcmp(t, "ST   00000"));
    c.sw_ms = 60u * 60000u + 1000u;                                            /* 60 dakikada başa döner */
    face_text(FACE_ST, &c, t); CHECK(!strcmp(t, "ST   00100"));
}

static void test_alarm(void)
{
    Alarm a; int sl = -1; alarm_init(&a);
    CHECK(a.s[0].h == 7 && a.s[0].m == 0 && a.s[0].days == AL_DAILY && !alarm_on(&a) && !a.chime_on && !alarm_any(&a));
    alarm_cycle(&a); CHECK(alarm_on(&a) && !a.chime_on && alarm_any(&a));   /* 10 */
    alarm_cycle(&a); CHECK(!alarm_on(&a) && a.chime_on);      /* 01 */
    alarm_cycle(&a); CHECK(alarm_on(&a) && a.chime_on);       /* 11 */
    for (int i = 0; i < 4; i++) alarm_cycle(&a);
    CHECK(alarm_on(&a) && a.chime_on);                        /* üç adım + bir = aynı durum (deneme çalması geri alır) */
    CHECK(alarm_minute(&a, 7, 0, 3, &sl) == RING_ALARM && sl == 0);         /* alarm çandan önce gelir */
    CHECK(alarm_minute(&a, 8, 0, 3, &sl) == RING_CHIME && alarm_minute(&a, 7, 1, 3, &sl) == RING_NONE);
    Alarm b; alarm_init(&b); CHECK(alarm_unpack(&b, alarm_pack(&a)) && b.s[0].h == 7 && b.s[0].m == 0 && alarm_on(&b) && b.chime_on);
    alarm_cycle(&a); CHECK(!alarm_on(&a) && !a.chime_on);     /* 00 */
    CHECK(alarm_minute(&a, 7, 0, 3, &sl) == RING_NONE && alarm_minute(&a, 8, 0, 3, &sl) == RING_NONE);
    CHECK(!alarm_unpack(&b, 0) && !alarm_unpack(&b, 0xFFFFFFFFu) && !alarm_unpack(&b, 0xA1001800u) && !alarm_unpack(&b, 0xA100003Cu));

    /* altı yer: hafta içi, tek sefer, silinmiş */
    uint8_t tb[ALARM_BYTES], tb2[ALARM_BYTES]; alarm_table(&a, tb);
    tb[4] = 6; tb[5] = 45; tb[6] = 0x3E; tb[7] = AL_USED | AL_ON | AL_SNOOZE | 2;      /* pzt-cum 06:45, hızlı, ertelenir */
    tb[8] = 6; tb[9] = 45; tb[10] = 0; tb[11] = AL_USED | AL_ON;                        /* tek sefer, aynı saat */
    CHECK(alarm_table_set(&a, tb)); alarm_table(&a, tb2); CHECK(!memcmp(tb, tb2, ALARM_BYTES));
    CHECK(!alarm_on(&a) && alarm_any(&a));
    CHECK(alarm_minute(&a, 6, 45, 1, &sl) == RING_ALARM && sl == 1);
    CHECK(alarm_minute(&a, 6, 45, 0, &sl) == RING_ALARM && sl == 2);                    /* pazar: yalnız tek seferlik */
    CHECK(alarm_fired(&a, 6, 45, 1) == 1 && !(a.s[2].opt & AL_ON) && (a.s[1].opt & AL_ON));   /* aynı dakikadaki tek seferlik de kapanır */
    CHECK(alarm_minute(&a, 6, 45, 0, &sl) == RING_NONE && alarm_fired(&a, 6, 45, 1) == 0);
    uint32_t pk = alarm_pack(&a); CHECK(alarm_unpack(&a, pk) && a.s[1].h == 6 && a.s[1].days == 0x3E);   /* eski kayıt öbür yerlere dokunmaz */
    memcpy(tb2, tb, ALARM_BYTES); tb2[4] = 24; CHECK(!alarm_table_set(&a, tb2));
    memcpy(tb2, tb, ALARM_BYTES); tb2[5] = 60; CHECK(!alarm_table_set(&a, tb2));
    memcpy(tb2, tb, ALARM_BYTES); tb2[6] = 0x80; CHECK(!alarm_table_set(&a, tb2));
    memcpy(tb2, tb, ALARM_BYTES); tb2[7] = 0x10 | AL_USED; CHECK(!alarm_table_set(&a, tb2));
    memcpy(tb2, tb, ALARM_BYTES); tb2[7] = AL_ON; CHECK(!alarm_table_set(&a, tb2));     /* boş yer açık olamaz */
    memcpy(tb2, tb, ALARM_BYTES); tb2[3] = 0; CHECK(!alarm_table_set(&a, tb2) && a.s[1].h == 6);   /* 0. yer silinemez; ret hiçbir şeyi değiştirmez */

    /* erteleme: 5 dk sonra, en çok üç kez */
    Snooze z; snooze_begin(&z, &a.s[1]); CHECK(z.tune == 2 && !snooze_due(&z, 0));
    uint32_t zt = 0xFFFFFF00u;                                /* ms sayacı taşarken de */
    for (int i = 0; i < SNOOZE_MAX; i++)
    {
        CHECK(snooze_later(&z, zt) && !snooze_due(&z, zt + SNOOZE_MS - 1) && snooze_due(&z, zt + SNOOZE_MS) && !snooze_due(&z, zt + SNOOZE_MS));
        zt += SNOOZE_MS;
    }
    CHECK(!snooze_later(&z, zt));
    snooze_begin(&z, &a.s[1]); snooze_later(&z, 0); snooze_stop(&z); CHECK(!snooze_due(&z, SNOOZE_MS) && !snooze_later(&z, 0));
    snooze_begin(&z, &a.s[2]); CHECK(!snooze_later(&z, 0));   /* ertelenemeyen alarm */

    CHECK(ring_tone(RING_CHIME, 0, 0) == 1 && ring_tone(RING_CHIME, 0, 100) == 0 && ring_tone(RING_CHIME, 0, 150) == 1 && ring_tone(RING_CHIME, 0, 200) == -1);
    static const int WANT[4][3] = { { 4, 4, 4 }, { 1, 1, 1 }, { 8, 8, 8 }, { 1, 2, 4 } };   /* 0., 5. ve 10. saniyedeki bip sayısı */
    for (int tune = 0; tune < 4; tune++)
        for (int k = 0; k < 3; k++)
        {
            int beeps = 0, prev = 0;
            for (uint32_t ms = 0; ms < 1000; ms++) { int v = ring_tone(RING_ALARM, tune, (uint32_t) k * 5000u + ms); if (v == 1 && !prev) beeps++; prev = v; }
            CHECK(beeps == WANT[tune][k]);
        }
    CHECK(ring_tone(RING_ALARM, 1, 19999) != -1 && ring_tone(RING_ALARM, 1, 20000) == -1);
    CHECK(ring_tone(RING_TIMER, 0, 9999) != -1 && ring_tone(RING_TIMER, 0, 10000) == -1 && RING_ALARM > RING_TIMER && RING_TIMER > RING_CHIME);
    CHECK(ring_tone(RING_TEST, 0, 1999) != -1 && ring_tone(RING_TEST, 0, 2000) == -1 && ring_tone(RING_NONE, 0, 0) == -1);

    char s[11];
    FaceCtx c = { 0 };
    c.al_h = 7; c.al_m = 5;
    face_text(FACE_AL, &c, s); CHECK(!strcmp(s, "AL   705  "));
    c.blank = 1; face_text(FACE_AL, &c, s); CHECK(!strcmp(s, "AL    05  "));
    c.blank = 2; face_text(FACE_AL, &c, s); CHECK(!strcmp(s, "AL   7    "));
    CHECK(face_colon(FACE_AL) && face_colon(FACE_ST) && !face_colon(FACE_00));
}

static void test_edit(void)
{
    uint8_t h = 7, m = 59, d = 31;
    Edit e; edit_clear(&e);
    CHECK(!edit_step(&e, 1, 100) && !edit_blank(&e, 100));              /* kapalıyken hiçbir şey yapmaz */
    edit_begin(&e, 0); CHECK(!e.active);                                /* alansız açılmaz */
    edit_add(&e, &h, 0, 23); edit_add(&e, &m, 0, 59); edit_add(&e, &d, 1, 31);
    edit_begin(&e, 1000);
    CHECK(e.active && e.field == 0 && !edit_blank(&e, 1100) && edit_blank(&e, 1300) && !edit_blank(&e, 1600));
    edit_plus(&e, 2000); CHECK(h == 8);
    h = 23; edit_plus(&e, 2100); CHECK(h == 0);
    edit_next(&e, 2200); edit_plus(&e, 2300); CHECK(m == 0 && h == 0);  /* dakika taşması saati değiştirmez */
    edit_next(&e, 2400); edit_plus(&e, 2500); CHECK(d == 1);            /* alt sınır 1 */
    edit_next(&e, 2600); CHECK(e.field == 0);                           /* son alandan ilkine */
    uint32_t t = 3000; int ups = 0;                                     /* L basılı: 0,5 sn sonra 150 ms'de bir artar */
    for (; t < 3500; t += 20) ups += edit_step(&e, 1, t);
    CHECK(ups == 0 && !edit_blank(&e, t) && !e.repMs);
    for (; t < 4000; t += 20) ups += edit_step(&e, 1, t);
    CHECK(ups >= 3 && ups <= 4 && h == ups && e.repMs != 0);
    edit_step(&e, 0, t); CHECK(e.active);
    CHECK(!edit_step(&e, 0, t + EDIT_IDLE_MS - 100) && e.active);
    CHECK(edit_step(&e, 0, t + EDIT_IDLE_MS + 100) && !e.active);       /* 60 sn boşta: kapanır */
    uint8_t x[9]; edit_clear(&e);
    for (int i = 0; i < 9; i++) edit_add(&e, &x[i], 0, 1);
    CHECK(e.n == EDIT_FIELDS);                                          /* fazla alan yok sayılır */
}

static void test_countdown(void)
{
    Countdown c; cd_init(&c);
    CHECK(cd_total(&c) == 300000 && cd_fresh(&c) && cd_left(&c, 123) == 300000);
    cd_a(&c, 1000); CHECK(c.running && !cd_fresh(&c) && cd_left(&c, 61000) == 240000);
    CHECK(!cd_step(&c, 61000));
    cd_a(&c, 61000); CHECK(!c.running && c.paused && cd_left(&c, 999999) == 240000);    /* duraklat */
    cd_a(&c, 100000); CHECK(cd_left(&c, 101000) == 239000);                             /* kaldığı yerden */
    CHECK(!cd_step(&c, 339999) && cd_step(&c, 340000));                                 /* tam bitişte bir kez */
    CHECK(!cd_step(&c, 340001) && cd_fresh(&c) && cd_left(&c, 0) == 300000);            /* ayarlanan süreye döner */
    cd_a(&c, 0); cd_a(&c, 5000); cd_reset(&c); CHECK(cd_fresh(&c));                     /* duraklamışken başa al */
    c.h = 0; c.m = 0; c.s = 0; cd_a(&c, 0); CHECK(!c.running);                          /* süre 0: başlamaz */
    c.s = 10; cd_a(&c, 0xFFFFF000u);                                                    /* sayaç taşması */
    CHECK(cd_left(&c, 0xFFFFFF00u) == 10000 - 0xF00 && !cd_step(&c, 0x100) && cd_step(&c, 10000 - 0x1000));

    char s[11];
    FaceCtx f = { 0 };
    f.ge = 1; f.cd_ms = 300000; face_text(FACE_ST, &f, s); CHECK(!strcmp(s, "CN  000500"));
    f.cd_ms = 299001; face_text(FACE_ST, &f, s); CHECK(!strcmp(s, "CN  000500"));       /* yukarı yuvarlar */
    f.cd_ms = 1; face_text(FACE_ST, &f, s); CHECK(!strcmp(s, "CN  000001"));
    f.cd_ms = 0; face_text(FACE_ST, &f, s); CHECK(!strcmp(s, "CN  000000"));
    f.cd_ms = 3723000; f.blank = 2; face_text(FACE_ST, &f, s); CHECK(!strcmp(s, "CN  01  03"));
}

static void test_sleep(void)
{
    Settings s; settings_init(&s);
    CHECK(s.lang == DAY_EN && s.h12 == 0);                    /* dev23: yeni saat İngilizce başlar; dil uygulamadan gelir */
    CHECK(s.mode == SLEEP_NO && sleep_secs(&s) == 30 && !sleep_window(&s, 3) && !sleep_window(&s, 12));
    sleep_cycle_mode(&s); CHECK(s.mode == SLEEP_NIGHT);
    CHECK(sleep_window(&s, 23) && sleep_window(&s, 0) && sleep_window(&s, 6) && !sleep_window(&s, 7) && !sleep_window(&s, 22));
    sleep_cycle_mode(&s); CHECK(s.mode == SLEEP_ALL && sleep_window(&s, 12));
    sleep_cycle_dur(&s); sleep_cycle_dur(&s); sleep_cycle_dur(&s); CHECK(sleep_secs(&s) == 120);
    s.lang = DAY_EN;
    Settings b; CHECK(settings_unpack(&b, settings_pack(&s)) && b.mode == SLEEP_ALL && b.dur == 3 && b.lang == DAY_EN && b.h12 == 0);
    CHECK(settings_pack(&s) == 0x5E000132u);                  /* İngilizce eski yerinde (bit 8): dev5'in kaydı aynen okunur */
    s.h12 = 1; CHECK(settings_unpack(&b, settings_pack(&s)) && b.h12 == 1 && b.lang == DAY_EN);
    s.lang = DAY_DE; CHECK(settings_unpack(&b, settings_pack(&s)) && b.lang == DAY_DE && b.h12 == 1 && b.mode == SLEEP_ALL);
    CHECK(!settings_unpack(&b, 0x5E000500u));                 /* iki dil biti birden (3) geçersiz */
    s.h12 = 0; s.lang = DAY_EN;
    sleep_cycle_dur(&s); CHECK(sleep_secs(&s) == 30);
    sleep_cycle_mode(&s); CHECK(s.mode == SLEEP_NO);
    CHECK(!settings_unpack(&b, 0) && !settings_unpack(&b, 0xFFFFFFFFu) && !settings_unpack(&b, 0x5E000003u) && !settings_unpack(&b, 0x5E000040u));
}

static int ticks;
static void tick(void) { ticks++; }

static void test_sign(void)
{
    uint8_t h[64], m[200];
    for (int i = 0; i < 200; i++) m[i] = (uint8_t) i;
    sha512(h, (const uint8_t *) "abc", 3); CHECK(!memcmp(h, SHA_ABC, 64));
    sha512(h, m, 0);   CHECK(!memcmp(h, SHA_0, 64));
    sha512(h, m, 111); CHECK(!memcmp(h, SHA_111, 64));        /* dolgu tek bloğa sığar */
    sha512(h, m, 112); CHECK(!memcmp(h, SHA_112, 64));        /* dolgu ikinci bloğa taşar */
    sha512(h, m, 200); CHECK(!memcmp(h, SHA_200, 64));

    CHECK(ed25519_verify(V0_SIG, V0_MSG, V0_LEN, V0_PK, NULL));
    CHECK(ed25519_verify(V1_SIG, V1_MSG, V1_LEN, V1_PK, NULL));
    CHECK(ed25519_verify(V2_SIG, V2_MSG, V2_LEN, V2_PK, tick) && ticks > 0);
    CHECK(!ed25519_verify(V1_SIG, V2_MSG, V2_LEN, V1_PK, NULL));          /* başka mesaj */
    CHECK(!ed25519_verify(V1_SIG, V1_MSG, V1_LEN, V2_PK, NULL));          /* başka anahtar */
    uint8_t sig[64];
    for (int bit = 0; bit < 512; bit += 37)                               /* imzanın herhangi bir biti bozuk */
    {
        memcpy(sig, V2_SIG, 64); sig[bit / 8] ^= (uint8_t) (1 << (bit % 8));
        CHECK(!ed25519_verify(sig, V2_MSG, V2_LEN, V2_PK, NULL));
    }
    memset(sig, 0xFF, 64); CHECK(!ed25519_verify(sig, V2_MSG, V2_LEN, V2_PK, NULL));
    memset(sig, 0, 64);    CHECK(!ed25519_verify(sig, V2_MSG, V2_LEN, V2_PK, NULL));
    CHECK(!ed25519_verify(V2_SIG, m, ED_MSG_MAX + 1, V2_PK, NULL));

    /* bilet: kart 01.05, zaman 1000, RFC'nin 1. anahtarıyla imzalı */
    CHECK(ticket_check(TICKET, TICKET_LEN, V0_PK, 999, 1, 5, NULL) == TICKET_OK);
    CHECK(ticket_check(TICKET, TICKET_LEN, V0_PK, 1000, 1, 5, NULL) == TICKET_OLD);   /* kurulmuş sürümün bileti */
    CHECK(ticket_check(TICKET, TICKET_LEN, V0_PK, 5000, 1, 5, NULL) == TICKET_OLD);
    {   /* çekirdek bileti 128 KB'tan büyük görüntü bildiremez (imzadan önce reddedilir); geri dönüş biletine sınır yok */
        uint8_t big[TICKET_LEN];
        for (int i = 0; i < TICKET_LEN; i++) big[i] = TICKET[i];
        big[12] = 0x01; big[13] = 0x00; big[14] = 0x02; big[15] = 0x00;   /* 131073 */
        big[6] = 0;
        CHECK(ticket_check(big, TICKET_LEN, V0_PK, 999, 1, 5, NULL) == TICKET_LEN_BAD);
        big[12] = big[13] = big[14] = big[15] = 0;
        CHECK(ticket_check(big, TICKET_LEN, V0_PK, 999, 1, 5, NULL) == TICKET_LEN_BAD);
        big[12] = 0x01; big[14] = 0x02; big[6] = 1;
        CHECK(ticket_check(big, TICKET_LEN, V0_PK, 999, 1, 5, NULL) != TICKET_LEN_BAD);
        /* geri dönüş bileti: çekirdeğin derleme zamanına bakılmaz, yalnız dönem (imzası bozuk: SIG'e kadar gelir) */
        uint32_t ep = TICKET_RESTORE_EPOCH + 5u;
        big[8] = (uint8_t) ep; big[9] = (uint8_t) (ep >> 8); big[10] = (uint8_t) (ep >> 16); big[11] = (uint8_t) (ep >> 24);
        CHECK(ticket_check(big, TICKET_LEN, V0_PK, 0xF0000000u, 1, 5, NULL) == TICKET_SIG_BAD);
        big[6] = 0;
        CHECK(ticket_check(big, TICKET_LEN, V0_PK, 0xF0000000u, 1, 5, NULL) == TICKET_OLD);   /* çekirdek bileti: eski */
        ep = TICKET_RESTORE_EPOCH - 1u; big[6] = 1;
        big[8] = (uint8_t) ep; big[9] = (uint8_t) (ep >> 8); big[10] = (uint8_t) (ep >> 16); big[11] = (uint8_t) (ep >> 24);
        CHECK(ticket_check(big, TICKET_LEN, V0_PK, 0, 1, 5, NULL) == TICKET_OLD);
    }
    CHECK(ticket_check(TICKET, TICKET_LEN, V0_PK, 999, 1, 4, NULL) == TICKET_HW_BAD);
    CHECK(ticket_check(TICKET, TICKET_LEN, V0_PK, 999, 2, 2, NULL) == TICKET_HW_BAD);
    CHECK(ticket_check(TICKET, TICKET_LEN - 1, V0_PK, 999, 1, 5, NULL) == TICKET_LEN_BAD);
    CHECK(ticket_check(TICKET, 0, V0_PK, 999, 1, 5, NULL) == TICKET_LEN_BAD);
    CHECK(ticket_check(TICKET, TICKET_LEN, V1_PK, 999, 1, 5, NULL) == TICKET_SIG_BAD); /* başkasının anahtarı */
    uint8_t t[TICKET_LEN];
    memcpy(t, TICKET, TICKET_LEN); t[0] = 'X';
    CHECK(ticket_check(t, TICKET_LEN, V0_PK, 999, 1, 5, NULL) == TICKET_MAGIC_BAD);
    for (int i = 4; i < TICKET_LEN; i++)                                  /* imzalı alanların ya da imzanın her baytı */
    {
        memcpy(t, TICKET, TICKET_LEN); t[i] ^= 0x10;
        CHECK(ticket_check(t, TICKET_LEN, V0_PK, 0, t[4], t[5], NULL) != TICKET_OK);
    }
    memcpy(t, TICKET, TICKET_LEN); t[11] = 0x7F;                          /* zamanı ileri almak imzayı bozar */
    CHECK(ticket_check(t, TICKET_LEN, V0_PK, 999, 1, 5, NULL) == TICKET_SIG_BAD);
    CHECK(!strcmp(ticket_error(TICKET_OK), "OK U") && !strcmp(ticket_error(TICKET_SIG_BAD), "ERR U SIG"));
}

/* ---- kalıcı depo: benzetilmiş flash, istenen işlemde elektrik kesilir ---- */
static uint8_t fl[2][STORE_PAGE];
static long fl_budget;            /* kaç işlem sonra elektrik kesilir; < 0 = kesilmez */
static int fl_dead, fl_illegal, fl_ops;
static long fl_erase_budget = -1; /* kaçıncı silmede elektrik kesilir; < 0 = kesilmez */
static int fl_keep_head;          /* kesilen silmede sayfanın başı (onay işareti) olduğu gibi kalsın */
static int fl_erases;
static uint32_t fl_rng = 12345;
static uint32_t rnd(void) { fl_rng = fl_rng * 1664525u + 1013904223u; return fl_rng >> 8; }
static const uint8_t *fl_base(int page) { return fl[page]; }
static int fl_tick(void) { fl_ops++; if (fl_dead) return 1; if (fl_budget == 0) { fl_dead = 1; return 2; } if (fl_budget > 0) fl_budget--; return 0; }
static int fl_erase(int page)
{
    int t = fl_tick();
    if (t == 1) return -1;
    fl_erases++;
    if (t == 0 && fl_erase_budget == 0) { fl_dead = 1; t = 2; }
    else if (fl_erase_budget > 0) fl_erase_budget--;
    if (t == 2)                                               /* yarıda kalan silme: sayfa belirsiz durumda */
    {
        int keepHead = fl_keep_head || rnd() % 3 == 0;                        /* en kötü durum: sayfanın başı (onay işareti) olduğu gibi kalır */
        for (uint32_t i = keepHead ? 8 : 0; i < STORE_PAGE; i++) if (rnd() & 1) fl[page][i] = (uint8_t) (rnd() & 2 ? 0xFF : rnd());
        return -1;
    }
    memset(fl[page], 0xFF, STORE_PAGE);
    return 0;
}
static int fl_prog(int page, uint32_t off, const uint8_t dw[8])
{
    int t = fl_tick();
    if (t == 1) return -1;
    if (off % 8 || off + 8 > STORE_PAGE) { fl_illegal++; return -1; }
    int zero = 1;
    for (int i = 0; i < 8; i++) zero &= dw[i] == 0;           /* hepsi sıfır: dolu yerin üstüne yazılabilir */
    for (int i = 0; i < 8; i++) if (!zero && fl[page][off + i] != 0xFF) fl_illegal++;   /* silinmemiş yere yazma */
    int n = t == 2 ? (int) (rnd() % 8) : 8;                   /* yarıda kalan yazma: ilk birkaç bayt */
    for (int i = 0; i < n; i++) fl[page][off + i] &= dw[i];
    return t == 2 ? -1 : 0;
}
static const StoreHw FL = { fl_base, fl_erase, fl_prog };

#define SKEYS 6
static uint8_t model[SKEYS][STORE_MAX]; static int modelLen[SKEYS];
static void make_val(int step, int key, uint8_t *v, int *len)
{
    *len = (step * 7 + key * 3) % 41;                         /* 0..40; 0 = silme */
    for (int i = 0; i < *len; i++) v[i] = (uint8_t) (step * 31 + key * 17 + i);
}
static int same_as_model(int key)
{
    uint8_t got[STORE_MAX];
    int n = store_get((uint8_t) (key + 1), got, sizeof got);
    if (modelLen[key] == 0) return n == -1;
    return n == modelLen[key] && !memcmp(got, model[key], (size_t) n);
}
/* steps kadar yazma yapar; elektrik kesilirse o adımı döndürür, kesilmezse -1 */
static int run_puts(int from, int steps)
{
    for (int s = from; s < from + steps; s++)
    {
        int key = s % SKEYS, len; uint8_t v[STORE_MAX];
        make_val(s, key, v, &len);
        int r = store_put((uint8_t) (key + 1), v, len);
        if (fl_dead) return s;
        CHECK(r == 0);
        memcpy(model[key], v, (size_t) len); modelLen[key] = len;
    }
    return -1;
}

/* Ev sayfasında ECC hatası: hatalı sözcüğün altındaki tam kayıtlar kurtarılır, gerisi kaybolur. */
static void test_store_salvage(void)
{
    uint8_t b[STORE_MAX], v12[12];
    memset(v12, 'b', sizeof v12);
    for (int bad = 0; bad < 2; bad++)
    {
        memset(fl, 0xFF, sizeof fl); fl_budget = -1; fl_dead = 0; fl_illegal = 0;
        CHECK(store_init(&FL) == 0);
        CHECK(store_put(1, "aaaa", 4) == 0);                  /* 8..16 */
        CHECK(store_put(2, v12, 12) == 0);                    /* 16..32 */
        CHECK(store_put(1, "zz", 2) == 0);                    /* 32..40 */
        uint32_t off = bad ? 20u : 32u;                      /* 2'nin içinde ya da 1'in yeni kaydında */
        for (int i = 0; i < 8; i++) fl[0][(off & ~7u) + i] ^= 0x5A;   /* okunamayan sözcük (okunsa CRC tutmaz) */
        CHECK(store_salvage(&FL, off) == 0);
        CHECK(store_init(&FL) == 0 && !fl_illegal);
        CHECK(store_get(1, b, sizeof b) == 4 && !memcmp(b, "aaaa", 4));   /* eski değer kalır */
        CHECK(bad ? store_get(2, b, sizeof b) == -1 : store_get(2, b, sizeof b) == 12);
        CHECK(store_put(3, "ok", 2) == 0 && store_get(3, b, sizeof b) == 2);   /* ev yeniden kuruldu, yazılabilir */
    }
    memset(fl, 0xFF, sizeof fl);
    CHECK(store_init(&FL) == 0);
    CHECK(store_salvage(&FL, 4) == -1);                       /* onay sözcüğü bozuksa kurtarılamaz: ev silinir */
}

/* Faz 3: yabancı modüllerin depo kotası ve yazma kovası */
static void test_modlimit(void)
{
    CHECK(mod_store_cost(0) == 0 && mod_store_cost(-1) == 0 && mod_store_cost(1) == 8 && mod_store_cost(4) == 8);
    CHECK(mod_store_cost(5) == 16 && mod_store_cost(12) == 16 && mod_store_cost(13) == 24 && mod_store_cost(60) == 64);
    /* maliyet = depodaki gerçek kayıt boyu (core/store.c rec_size) */
    memset(fl, 0xFF, sizeof fl); fl_budget = -1; fl_dead = 0;
    CHECK(store_init(&FL) == 0);
    static const int ns[] = { 1, 4, 5, 12, 13, 20, 21, 44, 45, 52, 53, 60 };
    for (int i = 0; i < (int) (sizeof ns / sizeof ns[0]); i++)
    {
        uint8_t v[STORE_MAX];
        memset(v, 0x30 + i, sizeof v);
        uint32_t u = store_used();
        CHECK(store_put((uint8_t) (0x90 + i), v, ns[i]) == 0 && store_used() - u == mod_store_cost(ns[i]));
    }
    /* modül kotası */
    int own[MOD_KEYS] = { 0 };
    CHECK(mod_quota_ok(own, 0, 60, 0));
    own[0] = own[1] = own[2] = 60;                                         /* 192 */
    CHECK(mod_quota_ok(own, 3, 60, 0));                                    /* 256: tam sınır */
    own[3] = 60;
    CHECK(!mod_quota_ok(own, 4, 1, 0));                                    /* 264 */
    CHECK(mod_quota_ok(own, 0, 60, 0) && mod_quota_ok(own, 0, 1, 0));      /* üstüne yazmak eskisinin yerine geçer */
    CHECK(mod_quota_ok(own, 4, 0, 0) && mod_quota_ok(own, 0, 0, 5000u));   /* silmek her zaman */
    /* toplam kota */
    int none[MOD_KEYS] = { 0 };
    CHECK(mod_quota_ok(none, 0, 60, MOD_QUOTA_ALL - 64u));
    CHECK(!mod_quota_ok(none, 0, 60, MOD_QUOTA_ALL - 63u));
    CHECK(!mod_quota_ok(none, 0, 1, 0xFFFFFFF0u));                         /* taşmaz */
    CHECK(!mod_quota_ok(none, -1, 4, 0) && !mod_quota_ok(none, MOD_KEYS, 4, 0) && !mod_quota_ok(none, 0, 61, 0) && !mod_quota_ok(none, 0, -1, 0));
    CHECK(MOD_QUOTA_EACH == 256u && MOD_QUOTA_ALL == 768u);
    /* jeton kovası */
    ModBucket b = { 0 };
    int got = 0;
    for (int i = 0; i < 20; i++) got += mod_bucket_take(&b, 1000u, MOD_SET_CAP, MOD_SET_PERIOD_MS);
    CHECK(got == 8);                                                       /* art arda 8 */
    CHECK(!mod_bucket_take(&b, 1000u + MOD_SET_PERIOD_MS - 1u, MOD_SET_CAP, MOD_SET_PERIOD_MS));
    CHECK(mod_bucket_take(&b, 1000u + MOD_SET_PERIOD_MS, MOD_SET_CAP, MOD_SET_PERIOD_MS));
    CHECK(!mod_bucket_take(&b, 1000u + MOD_SET_PERIOD_MS, MOD_SET_CAP, MOD_SET_PERIOD_MS));
    CHECK(mod_bucket_take(&b, 1000u + 3u * MOD_SET_PERIOD_MS, MOD_SET_CAP, MOD_SET_PERIOD_MS));   /* iki hak birikti */
    CHECK(mod_bucket_take(&b, 1000u + 3u * MOD_SET_PERIOD_MS, MOD_SET_CAP, MOD_SET_PERIOD_MS));
    CHECK(!mod_bucket_take(&b, 1000u + 3u * MOD_SET_PERIOD_MS, MOD_SET_CAP, MOD_SET_PERIOD_MS));
    got = 0;                                                               /* uzun aradan sonra en çok 8 */
    for (int i = 0; i < 20; i++) got += mod_bucket_take(&b, 1000u + 100u * 3600000u, MOD_SET_CAP, MOD_SET_PERIOD_MS);
    CHECK(got == 8);
    ModBucket w = { 0 };                                                   /* 32 bit ms sayacı taşar */
    for (int i = 0; i < 8; i++) CHECK(mod_bucket_take(&w, 0xFFFFFF00u, MOD_SET_CAP, MOD_SET_PERIOD_MS));
    CHECK(!mod_bucket_take(&w, 0xFFFFFF00u + MOD_SET_PERIOD_MS - 1u, MOD_SET_CAP, MOD_SET_PERIOD_MS));
    CHECK(mod_bucket_take(&w, 0xFFFFFF00u + MOD_SET_PERIOD_MS, MOD_SET_CAP, MOD_SET_PERIOD_MS));
    ModBucket lg = { 0 };                                                  /* 25 günlük boşluk (> 2^31 ms): yine dolar */
    for (int i = 0; i < 8; i++) CHECK(mod_bucket_take(&lg, 5u, MOD_SET_CAP, MOD_SET_PERIOD_MS));
    CHECK(!mod_bucket_take(&lg, 5u, MOD_SET_CAP, MOD_SET_PERIOD_MS));
    CHECK(mod_bucket_take(&lg, 5u + 25u * 86400000u, MOD_SET_CAP, MOD_SET_PERIOD_MS));
    CHECK(MOD_SET_CAP == 8u && MOD_SET_PERIOD_MS == 600000u && MOD_SETALL_CAP == 16u && MOD_SETALL_PERIOD_MS == 600000u);
    /* k_set kararı (main.c yalnız uygular): aynı değer -> SAME, hak harcanmaz; kota dolu -> REFUSE, suç yok; kendi kovası boş
       -> BLAME (modül kapatılır); ortak kova boş -> REFUSE (suç başka modülün olabilir) */
    ModBucket m1 = { 0 }, m2 = { 0 }, m3 = { 0 }, all = { 0 };
    CHECK(mod_set_verdict(1, 1, &m1, &all, 1000u) == MOD_SET_SAME && !m1.init && !all.init);
    CHECK(mod_set_verdict(1, 0, &m1, &all, 1000u) == MOD_SET_SAME);                       /* aynı değer kotaya bakılmadan */
    CHECK(mod_set_verdict(0, 0, &m1, &all, 1000u) == MOD_SET_REFUSE && !m1.init && !all.init);
    for (int i = 0; i < 8; i++) CHECK(mod_set_verdict(0, 1, &m1, &all, 1000u) == MOD_SET_ALLOW);
    CHECK(mod_set_verdict(0, 1, &m1, &all, 1000u) == MOD_SET_BLAME);                      /* 9. yazma: suçlanır */
    CHECK(mod_set_verdict(1, 1, &m1, &all, 1000u) == MOD_SET_SAME);                       /* aynı değer hâlâ serbest */
    CHECK(mod_set_verdict(0, 0, &m1, &all, 1000u) == MOD_SET_REFUSE);                     /* kota önce: kovası boş da olsa suç yok */
    for (int i = 0; i < 8; i++) CHECK(mod_set_verdict(0, 1, &m2, &all, 1000u) == MOD_SET_ALLOW);   /* ortak kova 16'yı bitirdi */
    CHECK(mod_set_verdict(0, 1, &m3, &all, 1000u) == MOD_SET_REFUSE);                     /* öteki modül suçlanmaz */
    CHECK(mod_set_verdict(0, 1, &m3, &all, 1000u + MOD_SETALL_PERIOD_MS) == MOD_SET_ALLOW);
    CHECK(mod_set_verdict(0, 1, &m1, &all, 1000u + MOD_SET_PERIOD_MS) == MOD_SET_REFUSE); /* ortak kovanın tek hakkını m3 aldı */
    CHECK(mod_set_verdict(0, 1, &m1, &all, 1000u + 2u * MOD_SET_PERIOD_MS) == MOD_SET_ALLOW);   /* 20 dk sonra ikisi de hak verdi */
    /* Düzeltme 1: ortak kova boşken modülün kendi hakkı yanmaz, masum modül suçlanmaz */
    ModBucket in = { 0 }, sh = { 0 };
    for (int i = 0; i < 16; i++) CHECK(mod_bucket_take(&sh, 5000u, MOD_SETALL_CAP, MOD_SETALL_PERIOD_MS));   /* başkaları boşalttı */
    for (int i = 0; i < 30; i++) CHECK(mod_set_verdict(0, 1, &in, &sh, 5000u) == MOD_SET_REFUSE);          /* yeniden deneme sağanağı */
    CHECK(!in.init || in.tokens == MOD_SET_CAP);                                                          /* kendi kovası dokunulmadı */
    CHECK(mod_set_verdict(0, 1, &in, &sh, 5000u + MOD_SETALL_PERIOD_MS) == MOD_SET_ALLOW && in.tokens == MOD_SET_CAP - 1u);
    /* kendi hızını aşan, ortak kova da boşsa yine suçlanır */
    ModBucket own9 = { 0 }, sh2 = { 0 };
    for (int i = 0; i < 8; i++) CHECK(mod_bucket_take(&own9, 7000u, MOD_SET_CAP, MOD_SET_PERIOD_MS));
    for (int i = 0; i < 16; i++) CHECK(mod_bucket_take(&sh2, 7000u, MOD_SETALL_CAP, MOD_SETALL_PERIOD_MS));
    CHECK(mod_set_verdict(0, 1, &own9, &sh2, 7000u) == MOD_SET_BLAME);
    /* Düzeltme 1: dolu kovada bekleme kredi biriktirmez, ilk seri tam 8 */
    ModBucket fc = { 0 }; int burst = 0;
    mod_bucket_take(&fc, 0u, MOD_SET_CAP, MOD_SET_PERIOD_MS); fc.tokens = MOD_SET_CAP;   /* dolu, at eski */
    for (int i = 0; i < 20; i++) burst += mod_bucket_take(&fc, MOD_SET_PERIOD_MS - 1u, MOD_SET_CAP, MOD_SET_PERIOD_MS);
    CHECK(burst == 8);
    CHECK(!mod_bucket_take(&fc, 2u * MOD_SET_PERIOD_MS - 2u, MOD_SET_CAP, MOD_SET_PERIOD_MS));   /* kredi taşınmadı */
    CHECK(mod_bucket_take(&fc, 2u * MOD_SET_PERIOD_MS - 1u, MOD_SET_CAP, MOD_SET_PERIOD_MS));
}

static void test_store(void)
{
    /* kesintisiz: kur, yaz, oku, yeniden aç, sıkıştır */
    memset(fl, 0xFF, sizeof fl); memset(modelLen, 0, sizeof modelLen);
    fl_budget = -1; fl_dead = 0; fl_ops = 0;
    uint8_t b[STORE_MAX];
    CHECK(store_get(1, b, sizeof b) == -1 || 1);              /* kurulmadan önce çökmemeli */
    CHECK(store_init(&FL) == 0 && store_used() == 8);
    CHECK(store_get(1, b, sizeof b) == -1);
    CHECK(store_put(1, "abc", 3) == 0 && store_get(1, b, sizeof b) == 3 && !memcmp(b, "abc", 3));
    uint32_t u = store_used();
    CHECK(store_put(1, "abc", 3) == 0 && store_used() == u);  /* aynı değer yeniden yazılmaz */
    CHECK(store_put(1, "abcd", 4) == 0 && store_used() > u && store_get(1, b, 2) == -1);   /* sığmıyorsa -1 */
    CHECK(store_put(0xFF, "x", 1) == -1 && store_put(2, b, STORE_MAX + 1) == -1);
    CHECK(store_put(2, b, 0) == 0 && store_used() == u + 8);  /* olmayan anahtarı silmek yazmaz */
    CHECK(store_put(1, b, 0) == 0 && store_get(1, b, sizeof b) == -1);
    memset(fl, 0xFF, sizeof fl); CHECK(store_init(&FL) == 0);
    CHECK(run_puts(0, 600) == -1 && store_compactions() >= 2 && !fl_illegal);
    for (int k = 0; k < SKEYS; k++) CHECK(same_as_model(k));
    CHECK(store_init(&FL) == 0);                              /* yeniden açılış */
    for (int k = 0; k < SKEYS; k++) CHECK(same_as_model(k));
    memset(fl[1], 0xFF, STORE_PAGE);                          /* güncelleme geçici sayfayı siler */
    CHECK(store_init(&FL) == 0);
    for (int k = 0; k < SKEYS; k++) CHECK(same_as_model(k));
    CHECK(store_compact() == 0);
    for (int k = 0; k < SKEYS; k++) CHECK(same_as_model(k));
    int total = fl_ops;

    /* sayfa canlı kayıtlarla dolunca: yeni anahtar reddedilir, sayfa boşuna silinmez; var olanı değiştirmek ve silmek çalışır */
    {
        memset(fl, 0xFF, sizeof fl); fl_budget = -1; fl_dead = 0;
        CHECK(store_init(&FL) == 0);
        uint8_t v[STORE_MAX]; memset(v, 0x5A, sizeof v);
        int k = 0x10;
        while (store_put((uint8_t) k, v, STORE_MAX) == 0) k++;
        CHECK(k > 0x10 + 50 && k < 0x10 + 64);
        int e0 = fl_erases;
        for (int i = 0; i < 5; i++) CHECK(store_put((uint8_t) k, v, STORE_MAX) == -1);
        CHECK(fl_erases == e0);                                    /* dolu sayfa her denemede silinmez */
        v[0] = 1; CHECK(store_put(0x10, v, STORE_MAX) == -1 && fl_erases == e0);   /* tam doluyken değiştirmek de yer ister */
        CHECK(store_get(0x10, b, sizeof b) == STORE_MAX && b[0] == 0x5A);          /* eski değer yerinde */
        CHECK(store_put(0x11, v, 0) == 0 && store_get(0x11, b, sizeof b) == -1);   /* silmek yalnız 8 bayt ister */
        CHECK(store_put(0x10, v, STORE_MAX) == 0);                                 /* şimdi sıkıştırmayla yer açılır */
        CHECK(store_get(0x10, b, sizeof b) == STORE_MAX && b[0] == 1);
        CHECK(store_put(0x12, v, 0) == 0 && store_put((uint8_t) k, v, STORE_MAX) == 0);   /* silinenin yerine yenisi */
        CHECK(!fl_illegal);
        memset(fl, 0xFF, sizeof fl); memset(modelLen, 0, sizeof modelLen);
        CHECK(store_init(&FL) == 0);
        CHECK(run_puts(0, 600) == -1);
        total = fl_ops;
    }

    /* her işlemde bir kez elektrik kes: açılıştan sonra tamamlanmış yazmalar yerinde, yarım kalan
       anahtar ya eski ya yeni değerinde olmalı; depo kullanılmaya devam edebilmeli */
    int cuts = 0;
    for (long cut = 0; cut < total; cut += 1 + cut / 400)
    {
        memset(fl, 0xFF, sizeof fl); memset(modelLen, 0, sizeof modelLen);
        fl_budget = -1; fl_dead = 0;
        CHECK(store_init(&FL) == 0);
        fl_budget = cut;
        int at = run_puts(0, 600);
        if (at < 0) break;
        cuts++;
        int key = at % SKEYS, newLen; uint8_t newVal[STORE_MAX];
        make_val(at, key, newVal, &newLen);
        fl_budget = -1; fl_dead = 0;
        CHECK(store_init(&FL) == 0);                          /* yeniden açılış onarır */
        for (int k = 0; k < SKEYS; k++)
        {
            if (k != key) { CHECK(same_as_model(k)); continue; }
            int old = same_as_model(k);
            memcpy(model[k], newVal, (size_t) newLen); modelLen[k] = newLen;
            CHECK(old || same_as_model(k));
            store_put((uint8_t) (k + 1), newVal, newLen);     /* yarım kalanı tamamla */
        }
        CHECK(run_puts(at + 1, 60) == -1);                    /* depo çalışmaya devam ediyor */
        for (int k = 0; k < SKEYS; k++) CHECK(same_as_model(k));
        /* onarım sırasında da kes */
        if (cut % 7 == 0)
        {
            fl_budget = cut % 23; fl_dead = 0;
            store_compact();
            fl_budget = -1; fl_dead = 0;
            CHECK(store_init(&FL) == 0);
            for (int k = 0; k < SKEYS; k++) CHECK(same_as_model(k));
        }
    }
    CHECK(cuts > 300 && !fl_illegal);

    /* aynısı, kesinti tam bir sayfa silme sırasında: her silme, işaret bozulmuş ve bozulmamış halde */
    memset(fl, 0xFF, sizeof fl); memset(modelLen, 0, sizeof modelLen);
    fl_budget = -1; fl_dead = 0; fl_erases = 0;
    CHECK(store_init(&FL) == 0 && run_puts(0, 600) == -1);
    int erases = fl_erases, ecuts = 0;
    CHECK(erases >= 6);
    for (int e = 0; e < erases; e++)
        for (fl_keep_head = 0; fl_keep_head < 2; fl_keep_head++)
        {
            memset(fl, 0xFF, sizeof fl); memset(modelLen, 0, sizeof modelLen);
            fl_budget = -1; fl_dead = 0; fl_erase_budget = -1;
            CHECK(store_init(&FL) == 0);
            fl_erase_budget = e;
            int at = run_puts(0, 600);
            fl_erase_budget = -1; fl_dead = 0;
            if (at < 0) continue;
            ecuts++;
            int key = at % SKEYS, newLen; uint8_t newVal[STORE_MAX];
            make_val(at, key, newVal, &newLen);
            CHECK(store_init(&FL) == 0);
            for (int k = 0; k < SKEYS; k++)
            {
                if (k != key) { CHECK(same_as_model(k)); continue; }
                int old = same_as_model(k);
                memcpy(model[k], newVal, (size_t) newLen); modelLen[k] = newLen;
                CHECK(old || same_as_model(k));
                store_put((uint8_t) (k + 1), newVal, newLen);
            }
            CHECK(run_puts(at + 1, 60) == -1);
            for (int k = 0; k < SKEYS; k++) CHECK(same_as_model(k));
        }
    fl_keep_head = 0;
    CHECK(ecuts >= 2 * (erases - 1) && !fl_illegal);
}

static void test_taps(void)
{
    Taps t;
    taps_reset(&t);
    CHECK(taps_step(&t, 5000) == 0 && !taps_open(&t));
    for (int want = 1; want <= 7; want++)                     /* yalnız 3 ve 5 bildirilir */
    {
        uint32_t now = 100000u * (uint32_t) want;
        for (int i = 0; i < want; i++) { taps_tap(&t, now); CHECK(taps_open(&t)); CHECK(taps_step(&t, now + 100) == 0); now += 250; }
        now -= 250;
        CHECK(taps_step(&t, now + TAP_GAP_MS - 1) == 0);
        CHECK(taps_step(&t, now + TAP_GAP_MS) == ((want == 3 || want == 5) ? want : 0));
        CHECK(!taps_open(&t) && taps_step(&t, now + 5000) == 0);
    }
    taps_tap(&t, 1000); taps_tap(&t, 1000 + TAP_MIN_MS - 1);  /* yankı sayılmaz */
    taps_tap(&t, 1300); taps_tap(&t, 1600);
    CHECK(taps_step(&t, 1600 + TAP_GAP_MS) == 3);
    taps_tap(&t, 0xFFFFFF00u); taps_tap(&t, 0xFFFFFFF0u); taps_tap(&t, 0x00000100u);   /* sayaç taşması */
    CHECK(taps_step(&t, 0x00000100u + TAP_GAP_MS) == 3);
    taps_tap(&t, 9000); taps_tap(&t, 9200); taps_reset(&t);   /* tuş basılınca dizi silinir */
    taps_tap(&t, 9400);
    CHECK(taps_step(&t, 9400 + TAP_GAP_MS) == 0);
}

static void test_battery(void)
{
    Batt b;
    batt_new(&b, 0);
    CHECK(b.cap == BATT_CAP_DEFAULT && batt_days(&b, 3000) == -1 && batt_pct(&b) == 100);
    batt_seed(&b, 100);                                       /* yeni pil */
    CHECK(batt_pct(&b) == 100 && b.seed == 0);
    CHECK(batt_days(&b, 3000) == (int) (BATT_CAP_DEFAULT / 86400u / BATT_RATE_DEFAULT));
    CHECK(batt_days(&b, 3000) == 156);
    CHECK(batt_current(0) == 10 && batt_current(BP_ACCEL | BP_ADV_SLOW) == 27 && batt_current(BP_ACCEL | BP_CONN) == 20);
    CHECK(BATT_CAP_DEFAULT / 86400u / batt_current(0) == 312);          /* Bluetooth ve vuruş kapalı: üreticinin ~10 ayı */
    CHECK(BP_STEPS == 512 && batt_current(BP_STEPS) == 12 && batt_current(BP_ACCEL | BP_STEPS) == 19);   /* adım sayar +2 µA (dev21, tahmin) */
    CHECK(batt_current(BP_ACCEL | BP_STEPS | BP_CONN) == 22);
    /* 30 gün, telefon bağlı ve boşta (20 µA): yüzde ve kalan gün tutarlı olmalı */
    for (uint32_t i = 0; i < 30u * 86400u; i++) batt_tick(&b, BP_ACCEL | BP_CONN);
    CHECK(b.secs == 30u * 86400u && b.used == 20u * 30u * 86400u && batt_rate(&b) == 20);
    CHECK(batt_pct(&b) == 81);                                /* 75 mAh'ten 14,4 mAh gitti */
    CHECK(batt_days(&b, 2950) == 126);                        /* kalan 60,6 mAh / 0,48 mAh gün */
    CHECK(batt_days(&b, 2450) == 1);                          /* gerilim çökmüş: 1 günle sınırlı */
    batt_seed(&b, 10);                                        /* ilk saatten sonra gerilim defteri değiştirmez */
    CHECK(batt_pct(&b) == 81);
    for (uint32_t i = 0; i < 400u * 86400u; i++) batt_tick(&b, BP_ACCEL | BP_CONN);
    CHECK(batt_pct(&b) == 0 && batt_days(&b, 2700) == 0);     /* kapasite aşılınca eksiye düşmez */

    /* kullanılmış pil: ilk okuma yük altında düşük, dinlendikçe yükselir; düşen okuma dikkate alınmaz */
    batt_new(&b, 0);
    batt_seed(&b, 3);  CHECK(batt_pct(&b) == 3);
    for (int i = 0; i < 600; i++) batt_tick(&b, BP_ADV_SLOW);
    batt_seed(&b, 6);  CHECK(batt_pct(&b) == 6);
    batt_seed(&b, 2);  CHECK(batt_pct(&b) == 6);
    CHECK(batt_days(&b, 2580) == 9);                          /* 4,5 mAh / 0,48 mAh gün */
    for (int i = 0; i < 3600; i++) batt_tick(&b, BP_ADV_SLOW);
    batt_seed(&b, 50); CHECK(batt_pct(&b) == 6);              /* bir saat geçti: başlangıç kilitlendi */

    /* ilk gün: ortalama, varsayılanla harmanlanır (bir saatlik ışık tahmini uçurmaz) */
    batt_new(&b, 0); batt_seed(&b, 100);
    for (int i = 0; i < 60; i++) batt_tick(&b, BP_LED);
    CHECK(batt_rate(&b) >= BATT_RATE_DEFAULT && batt_rate(&b) < 40 && batt_days(&b, 3000) > 75);

    /* yoğun dönem (geliştirme) tahmini kalıcı bozmaz: ortalama son günleri izler */
    batt_new(&b, 0); batt_seed(&b, 100);
    for (uint32_t i = 0; i < 3u * 86400u; i++) batt_tick(&b, BP_ACCEL | BP_ADV_FAST | BP_AWAKE);   /* 307 µA */
    CHECK(batt_rate(&b) == 307);
    int heavy = batt_days(&b, 2950);
    for (uint32_t i = 0; i < 5u * 86400u; i++) batt_tick(&b, BP_ACCEL | BP_ADV_SLOW);              /* 27 µA */
    CHECK(batt_rate(&b) >= 27 && batt_rate(&b) <= 40);       /* 5 günde yeni düzene yakın */
    CHECK(batt_days(&b, 2950) > heavy * 4);
    for (uint32_t i = 0; i < 5u * 86400u; i++) batt_tick(&b, BP_ACCEL | BP_ADV_SLOW);
    CHECK(batt_rate(&b) <= 28);
    { uint32_t u = b.used, r = batt_rate(&b); batt_charge(&b, BATT_OTA_COST); CHECK(b.used == u + BATT_OTA_COST && batt_rate(&b) == r); }

    /* dev23: 4 tam gün olunca kalan gün son 4 günün düz ortalamasından (kullanıcı kararı, 25 Aralık 2026) */
    batt_new(&b, 0); batt_seed(&b, 100);
    CHECK(b.hist[0] == 0 && b.hist[3] == 0);
    for (uint32_t i = 0; i < 3u * 86400u; i++) batt_tick(&b, BP_ACCEL | BP_ADV_FAST | BP_AWAKE);   /* 307 µA */
    CHECK(b.hist[0] == 307 && b.hist[2] == 307 && b.hist[3] == 0 && batt_rate(&b) == 307);    /* 3 gün: eski yol */
    for (uint32_t i = 0; i < 86400u; i++) batt_tick(&b, BP_ACCEL | BP_ADV_SLOW);              /* 27 µA */
    CHECK(b.hist[0] == 27 && b.hist[3] == 307);
    CHECK(batt_rate(&b) == 237);                              /* (27 + 3 x 307 + 2) / 4; eski yol 167 derdi */
    for (uint32_t i = 0; i < 43200u; i++) batt_tick(&b, BP_LED);                               /* 3010 µA, yarım gün */
    CHECK(batt_rate(&b) == 237);                              /* bitmemiş gün ortalamaya girmez */
    for (uint32_t i = 0; i < 43200u; i++) batt_tick(&b, BP_LED);
    CHECK(b.hist[0] == 3010 && batt_rate(&b) == 913);         /* (3010 + 27 + 307 + 307 + 2) / 4; en eski 307 düştü */
    {
        uint32_t w[2];
        Batt c;
        batt_hist_pack(&b, w);
        CHECK(w[0] == (3010u | 27u << 16) && w[1] == (307u | 307u << 16));
        batt_new(&c, 0); batt_hist_unpack(&c, w);
        CHECK(c.hist[0] == 3010 && c.hist[1] == 27 && c.hist[2] == 307 && c.hist[3] == 307);
        w[0] = 5u; w[1] = 7u | 8u << 16; batt_hist_unpack(&c, w);
        CHECK(c.hist[0] == 5 && c.hist[1] == 0 && c.hist[2] == 0 && c.hist[3] == 0);   /* ilk boşluktan sonrası sayılmaz */
    }

    /* kapasite öğrenme: yalnız dolu başlayıp boşalarak biten pilden */
    Batt o;
    batt_new(&o, 0); batt_seed(&o, 100); o.used = 60u * BATT_UAS_PER_MAH; o.secs = 70u * 86400u;
    CHECK(batt_learn(&o, 2550) == 60u * BATT_UAS_PER_MAH);
    CHECK(batt_learn(&o, 2900) == 0);                         /* boşalmadan çıkarılmış */
    CHECK(batt_learn(&o, 0) == 0);
    o.used = 10u * BATT_UAS_PER_MAH; CHECK(batt_learn(&o, 2550) == 0);            /* çok az sayılmış */
    o.used = 25u * BATT_UAS_PER_MAH; CHECK(batt_learn(&o, 2550) == 30u * BATT_UAS_PER_MAH);
    o.used = 400u * BATT_UAS_PER_MAH; CHECK(batt_learn(&o, 2550) == 150u * BATT_UAS_PER_MAH);
    batt_new(&o, 0); batt_seed(&o, 50); o.used += 30u * BATT_UAS_PER_MAH;
    CHECK(batt_learn(&o, 2550) == 0);                         /* yarım pille başlamış */
    batt_new(&o, 0); o.used = 60u * BATT_UAS_PER_MAH;
    CHECK(batt_learn(&o, 2550) == 0);                         /* başlangıç alınmamış */
    CHECK(batt_same_cell(0, 3100, 2600) && batt_same_cell(0, 0, 0));   /* güncelleme: defter sürer */
    CHECK(batt_same_cell(1, 2590, 2580));                     /* aynı pil çıkarılıp takılmış */
    CHECK(!batt_same_cell(1, 3050, 2580));                    /* yeni pil */
    CHECK(!batt_same_cell(1, 2800, 2600));                    /* belirgin biçimde daha dolu bir pil */
    CHECK(!batt_same_cell(1, 0, 2600));                       /* ölçülemedi: yeni say */
    batt_new(&b, 60u * BATT_UAS_PER_MAH); batt_seed(&b, 100);
    CHECK(batt_days(&b, 3000) == 125);                        /* öğrenilen kapasiteyle: 60 mAh / 0,48 */
}

static void test_module(void)
{
    uint8_t h[32];
    static const uint8_t ABC[32] = { 0xba, 0x78, 0x16, 0xbf, 0x8f, 0x01, 0xcf, 0xea, 0x41, 0x41, 0x40, 0xde, 0x5d, 0xae, 0x22, 0x23,
                                     0xb0, 0x03, 0x61, 0xa3, 0x96, 0x17, 0x7a, 0x9c, 0xb4, 0x10, 0xff, 0x61, 0xf2, 0x00, 0x15, 0xad };
    static const uint8_t EMPTY[32] = { 0xe3, 0xb0, 0xc4, 0x42, 0x98, 0xfc, 0x1c, 0x14, 0x9a, 0xfb, 0xf4, 0xc8, 0x99, 0x6f, 0xb9, 0x24,
                                       0x27, 0xae, 0x41, 0xe4, 0x64, 0x9b, 0x93, 0x4c, 0xa4, 0x95, 0x99, 0x1b, 0x78, 0x52, 0xb8, 0x55 };
    static const uint8_t LONG2[32] = { 0x24, 0x8d, 0x6a, 0x61, 0xd2, 0x06, 0x38, 0xb8, 0xe5, 0xc0, 0x26, 0x93, 0x0c, 0x3e, 0x60, 0x39,
                                       0xa3, 0x3c, 0xe4, 0x59, 0x64, 0xff, 0x21, 0x67, 0xf6, 0xec, 0xed, 0xd4, 0x19, 0xdb, 0x06, 0xc1 };
    sha256(h, (const uint8_t *) "abc", 3); CHECK(memcmp(h, ABC, 32) == 0);
    sha256(h, (const uint8_t *) "", 0); CHECK(memcmp(h, EMPTY, 32) == 0);
    const char *l2 = "abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq";     /* 56 bayt: dolgu iki blok */
    sha256(h, (const uint8_t *) l2, strlen(l2)); CHECK(memcmp(h, LONG2, 32) == 0);
    Sha256 s; sha256_init(&s);                                          /* parça parça aynı sonuç */
    for (size_t i = 0; i < strlen(l2); i += 5) sha256_add(&s, (const uint8_t *) l2 + i, strlen(l2) - i < 5 ? strlen(l2) - i : 5);
    sha256_done(&s, h); CHECK(memcmp(h, LONG2, 32) == 0);

    ModTicket t;
    CHECK(mod_ticket_check(MOD_TICKET, 112, V0_PK, &t, 0) == MOD_OK);
    CHECK(t.id == 4 && t.api == 1 && t.time == 1000 && t.size == 64);
    sha256(h, MOD_IMAGE, sizeof MOD_IMAGE); CHECK(memcmp(h, t.hash, 32) == 0);
    CHECK(mod_ticket_check(MOD_TICKET, 111, V0_PK, &t, 0) == MOD_LEN_BAD);
    CHECK(mod_ticket_check(TICKET, 112, V0_PK, &t, 0) == MOD_MAGIC_BAD);      /* çekirdek bileti modül bileti olamaz */
    uint8_t b[112];
    memcpy(b, MOD_TICKET, 112); b[4] = 16; CHECK(mod_ticket_check(b, 112, V0_PK, &t, 0) == MOD_ID_BAD);
    memcpy(b, MOD_TICKET, 112); b[5] = 3; CHECK(mod_ticket_check(b, 112, V0_PK, &t, 0) == MOD_API_BAD);                       /* 1 ve 2 geçer, 3 yok */
    memcpy(b, MOD_TICKET, 112); b[5] = 2; CHECK(mod_ticket_check(b, 112, V0_PK, &t, 0) == MOD_SIG_BAD);   /* API 2 kabul, ama imza bozuldu */
    memcpy(b, MOD_TICKET, 112); b[5] = 0; CHECK(mod_ticket_check(b, 112, V0_PK, &t, 0) == MOD_API_BAD);
    memcpy(b, MOD_TICKET, 112); b[12] = 65; CHECK(mod_ticket_check(b, 112, V0_PK, &t, 0) == MOD_SIZE_BAD);
    memcpy(b, MOD_TICKET, 112); b[13] = 0x40; b[12] = 8; CHECK(mod_ticket_check(b, 112, V0_PK, &t, 0) == MOD_SIZE_BAD);   /* 16 KB + 8 */
    memcpy(b, MOD_TICKET, 112); b[4] = 3; CHECK(mod_ticket_check(b, 112, V0_PK, &t, 0) == MOD_SIG_BAD);   /* başka yuvaya taşınamaz */
    memcpy(b, MOD_TICKET, 112); b[20] ^= 1; CHECK(mod_ticket_check(b, 112, V0_PK, &t, 0) == MOD_SIG_BAD);  /* özet değişti */
    CHECK(mod_ticket_check(MOD_TICKET, 112, V1_PK, &t, 0) == MOD_SIG_BAD);    /* başka anahtar */

    CHECK(mod_header_check(MOD_IMAGE, 64, 4) == MOD_OK);
    CHECK(mod_header_check(MOD_IMAGE, 64, 3) == MOD_HEADER_BAD);              /* başka kimliğin yuvası */
    CHECK(mod_header_check(MOD_IMAGE, 56, 4) == MOD_HEADER_BAD);              /* başlıktaki boyla uyuşmuyor */
    CHECK(mod_header_check(MOD_IMAGE, 60, 4) == MOD_SIZE_BAD);
    uint8_t im[64];
#define PUT32(o, v) do { uint32_t v_ = (v); im[o] = (uint8_t) v_; im[o + 1] = (uint8_t) (v_ >> 8); im[o + 2] = (uint8_t) (v_ >> 16); im[o + 3] = (uint8_t) (v_ >> 24); } while (0)
    uint32_t slot = MOD_SLOT(4), ram = MOD_RAM(4);
    memcpy(im, MOD_IMAGE, 64); PUT32(12, slot + 40); CHECK(mod_header_check(im, 64, 4) == MOD_HEADER_BAD);       /* Thumb biti yok */
    memcpy(im, MOD_IMAGE, 64); PUT32(12, slot + 1); CHECK(mod_header_check(im, 64, 4) == MOD_HEADER_BAD);        /* başlığın içine */
    memcpy(im, MOD_IMAGE, 64); PUT32(12, slot + 64 | 1); CHECK(mod_header_check(im, 64, 4) == MOD_HEADER_BAD);   /* görüntünün dışına */
    memcpy(im, MOD_IMAGE, 64); PUT32(12, 0x08007001); CHECK(mod_header_check(im, 64, 4) == MOD_HEADER_BAD);      /* çekirdeğe */
    memcpy(im, MOD_IMAGE, 64); PUT32(20, ram + MOD_RAM_SIZE - 4); CHECK(mod_header_check(im, 64, 4) == MOD_HEADER_BAD);   /* .data pencereden taşar */
    memcpy(im, MOD_IMAGE, 64); PUT32(20, MOD_RAM(5)); CHECK(mod_header_check(im, 64, 4) == MOD_HEADER_BAD);      /* başka modülün RAM'i */
    memcpy(im, MOD_IMAGE, 64); PUT32(16, slot + 60); CHECK(mod_header_check(im, 64, 4) == MOD_HEADER_BAD);       /* ilk değerler dışarıda */
    memcpy(im, MOD_IMAGE, 64); PUT32(28, 0x20000100); CHECK(mod_header_check(im, 64, 4) == MOD_HEADER_BAD);      /* .bss çekirdeğin RAM'inde */
    memcpy(im, MOD_IMAGE, 64); PUT32(32, 0xFFFFFFF0u); CHECK(mod_header_check(im, 64, 4) == MOD_HEADER_BAD);     /* taşma */
    memcpy(im, MOD_IMAGE, 64); PUT32(28, ram + 4); CHECK(mod_header_check(im, 64, 4) == MOD_HEADER_BAD);         /* .data ile üst üste */
    memcpy(im, MOD_IMAGE, 64); PUT32(28, ram + 9); CHECK(mod_header_check(im, 64, 4) == MOD_HEADER_BAD);         /* hizasız */
    memcpy(im, MOD_IMAGE, 64); PUT32(0, 0); CHECK(mod_header_check(im, 64, 4) == MOD_HEADER_BAD);
    memcpy(im, MOD_IMAGE, 64); im[5] = 2; CHECK(mod_header_check(im, 64, 4) == MOD_HEADER_BAD);
    memcpy(im, MOD_IMAGE, 64); PUT32(24, 0); PUT32(32, 0); CHECK(mod_header_check(im, 64, 4) == MOD_OK);        /* bölümsüz modül */
    CHECK(mod_header_check(MOD_IMAGE, 64, 16) == MOD_SIZE_BAD);
    /* .data/.bss'in üstünde yığına en az MOD_FRAME + MOD_STACK_MIN kalmalı (svc.c mod_run, kopyasız olay bile) */
    uint32_t room = MOD_RAM_SIZE - MOD_FRAME - MOD_STACK_MIN;                                                    /* .data/.bss sonu en çok ram + room */
    memcpy(im, MOD_IMAGE, 64); PUT32(32, room - 8); CHECK(mod_header_check(im, 64, 4) == MOD_OK);              /* tam sınırda */
    memcpy(im, MOD_IMAGE, 64); PUT32(32, room - 4); CHECK(mod_header_check(im, 64, 4) == MOD_HEADER_BAD);      /* 4 bayt fazla */
    memcpy(im, MOD_IMAGE, 64); PUT32(32, MOD_RAM_SIZE - 8); CHECK(mod_header_check(im, 64, 4) == MOD_HEADER_BAD);   /* pencere dolu */
    memcpy(im, MOD_IMAGE, 64); PUT32(32, 0); PUT32(20, ram + MOD_RAM_SIZE - 8); CHECK(mod_header_check(im, 64, 4) == MOD_HEADER_BAD);   /* .data tepede */
    memcpy(im, MOD_IMAGE, 64); PUT32(24, 0); PUT32(28, ram + room - 16); CHECK(mod_header_check(im, 64, 4) == MOD_OK);   /* .bss tam sınırda biter */
    memcpy(im, MOD_IMAGE, 64); PUT32(24, 0); PUT32(28, ram + room - 12); CHECK(mod_header_check(im, 64, 4) == MOD_HEADER_BAD);
    CHECK(MOD_SLOT(MOD_SLOTS) <= 0x080BE000u && MOD_SLOT(0) >= 0x08027000u);   /* yuvalar çekirdekle depo arasında */
    CHECK(MOD_RAM(MOD_SLOTS) <= 0x20017000u);                                 /* RAM pencereleri NOINIT'in altında */
    CHECK(sizeof(ModHeader) == MOD_HEADER_LEN);
}

/* Faz 2: API 2 başlığı, düzeltme tablosu, yuva kuralları, modül kaydı */
static uint32_t rd32(const uint8_t *p) { return (uint32_t) p[0] | (uint32_t) p[1] << 8 | (uint32_t) p[2] << 16 | (uint32_t) p[3] << 24; }
static void wr32(uint8_t *p, uint32_t v) { p[0] = (uint8_t) v; p[1] = (uint8_t) (v >> 8); p[2] = (uint8_t) (v >> 16); p[3] = (uint8_t) (v >> 24); }
static void wr16(uint8_t *p, unsigned v) { p[0] = (uint8_t) v; p[1] = (uint8_t) (v >> 8); }

/* Sentetik API 2 görüntü, 72 bayt: başlık 0..47, kod 48..59 (3 kelime), .data 60..63, tablo 64..71 */
static void mk_img2(uint8_t im[72])
{
    memset(im, 0, 72);
    wr32(im, MOD_MAGIC); im[4] = 3; im[5] = 2; wr32(im + 8, 72);
    wr32(im + 12, 49);                                        /* entry: ofset 48, Thumb */
    wr32(im + 16, 60); wr32(im + 20, 0); wr32(im + 24, 4);     /* .data: flash 60 -> RAM 0, 4 bayt */
    wr32(im + 28, 4); wr32(im + 32, 8);                       /* .bss: RAM 4..12 */
    memcpy(im + 36, "TT\0\0", 4);
    wr32(im + 40, 64); wr32(im + 44, 0x42393199u);            /* reloc_off, uid */
    wr32(im + 48, 0x11111111u); wr32(im + 52, 0x30); wr32(im + 56, 0x22222222u);   /* 52: flash ofseti 0x30 */
    wr32(im + 60, 0x10);                                      /* 60: RAM ofseti 0x10 */
    wr16(im + 64, 52 / 4); wr16(im + 66, MOD_REL_RAM | 60 / 4); wr16(im + 68, 0xFFFF); wr16(im + 70, 0xFFFF);
}

/* mod_keys_wipe için sahte depo: anahtar var mı, silme başarılı mı (fkFail: silinemeyen, fkLie: "silindi" deyip kalan) */
static uint8_t fkHas[256];
static int fkFail = -1, fkLie = -1, fkDels;
static int fk_has(uint8_t k) { return fkHas[k]; }
static int fk_del(uint8_t k)
{
    fkDels++;
    if (k == fkFail) return -1;
    if (k != fkLie) fkHas[k] = 0;
    return 0;
}

static void test_module2(void)
{
    uint8_t a[72], b[72], c[72];
    mk_img2(a);
    CHECK(sizeof(ModHeader2) == MOD_HEADER2_LEN && MOD_HEADER2_LEN == 48u && MOD_API == 2u && KAPI_VER == 1u);
    /* (d) başlık denetimi: API 2 görüntü her yuvada kabul */
    for (int sl = 0; sl < MOD_SLOTS; sl++) CHECK(mod_header_check(a, 72, sl) == MOD_OK);
    CHECK(mod_header_check(a, 72, 16) == MOD_SIZE_BAD && mod_header_check(a, 72, -1) == MOD_SIZE_BAD);
    CHECK(mod_header_check(a, 64, 3) == MOD_HEADER_BAD);                    /* başlıktaki boyla uyuşmuyor */
    CHECK(mod_header_check(a, 68, 3) == MOD_SIZE_BAD);
    memcpy(b, a, 72); b[4] = 16; CHECK(mod_header_check(b, 72, 3) == MOD_HEADER_BAD);       /* tercih edilen yuva geçersiz */
    memcpy(b, a, 72); b[4] = 9; CHECK(mod_header_check(b, 72, 3) == MOD_OK);                /* tercih ≠ hedef serbest */
    memcpy(b, a, 72); wr32(b + 12, 48); CHECK(mod_header_check(b, 72, 3) == MOD_HEADER_BAD);    /* Thumb biti yok */
    memcpy(b, a, 72); wr32(b + 12, 47 | 1); CHECK(mod_header_check(b, 72, 3) == MOD_HEADER_BAD);   /* başlığın içine */
    memcpy(b, a, 72); wr32(b + 12, 72 | 1); CHECK(mod_header_check(b, 72, 3) == MOD_HEADER_BAD);   /* görüntünün dışına */
    memcpy(b, a, 72); wr32(b + 12, MOD_SLOT(3) + 49); CHECK(mod_header_check(b, 72, 3) == MOD_HEADER_BAD);   /* mutlak adres artık ofset değil */
    memcpy(b, a, 72); wr32(b + 16, 70); CHECK(mod_header_check(b, 72, 3) == MOD_HEADER_BAD);      /* ilk değerler dışarıda */
    memcpy(b, a, 72); wr32(b + 16, 44); CHECK(mod_header_check(b, 72, 3) == MOD_HEADER_BAD);      /* başlığın içinde */
    memcpy(b, a, 72); wr32(b + 20, MOD_RAM_SIZE - 4); wr32(b + 28, 0); wr32(b + 32, 0); CHECK(mod_header_check(b, 72, 3) == MOD_HEADER_BAD);   /* yığın payı */
    memcpy(b, a, 72); wr32(b + 20, MOD_RAM_SIZE); CHECK(mod_header_check(b, 72, 3) == MOD_HEADER_BAD);   /* .data pencerenin dışı */
    memcpy(b, a, 72); wr32(b + 28, 0x20013000u); CHECK(mod_header_check(b, 72, 3) == MOD_HEADER_BAD);    /* .bss mutlak adres */
    memcpy(b, a, 72); wr32(b + 28, 2); CHECK(mod_header_check(b, 72, 3) == MOD_HEADER_BAD);             /* hizasız */
    memcpy(b, a, 72); wr32(b + 28, 0); CHECK(mod_header_check(b, 72, 3) == MOD_HEADER_BAD);             /* .data ile üst üste */
    memcpy(b, a, 72); wr32(b + 40, 62); CHECK(mod_header_check(b, 72, 3) == MOD_HEADER_BAD);            /* reloc_off hizasız */
    memcpy(b, a, 72); wr32(b + 40, 44); CHECK(mod_header_check(b, 72, 3) == MOD_HEADER_BAD);            /* başlığın içinde */
    memcpy(b, a, 72); wr32(b + 40, 76); CHECK(mod_header_check(b, 72, 3) == MOD_HEADER_BAD);            /* görüntünün dışı */
    memcpy(b, a, 72); wr32(b + 40, 72); CHECK(mod_header_check(b, 72, 3) == MOD_OK);                    /* boş tablo */
    /* giriş ve ilk değerler tablodan önce olmalı (reloc_off sınırı, len değil) */
    memcpy(b, a, 72); wr32(b + 12, 64 | 1); CHECK(mod_header_check(b, 72, 3) == MOD_HEADER_BAD);      /* giriş tablonun içinde */
    memcpy(b, a, 72); wr32(b + 12, 62 | 1); CHECK(mod_header_check(b, 72, 3) == MOD_OK);              /* tam sınır: 62..64 */
    memcpy(b, a, 72); wr32(b + 16, 64); CHECK(mod_header_check(b, 72, 3) == MOD_HEADER_BAD);      /* .data ilk değerleri tabloda */
    memcpy(b, a, 72); wr32(b + 16, 60); wr32(b + 24, 4); CHECK(mod_header_check(b, 72, 3) == MOD_OK);   /* tam sınır: 60..64 */
    memcpy(b, a, 72); wr32(b + 40, 60); CHECK(mod_header_check(b, 72, 3) == MOD_HEADER_BAD);      /* tablo .data'nın üstüne biner */
    /* taşma: 32 bit sarma ile aralık içine düşen değerler reddedilir */
    memcpy(b, a, 72); wr32(b + 12, 0xFFFFFFFDu); CHECK(mod_header_check(b, 72, 3) == MOD_HEADER_BAD);
    memcpy(b, a, 72); wr32(b + 16, 0xFFFFFFFCu); CHECK(mod_header_check(b, 72, 3) == MOD_HEADER_BAD);
    memcpy(b, a, 72); wr32(b + 20, 0xFFFFFFFCu); CHECK(mod_header_check(b, 72, 3) == MOD_HEADER_BAD);
    memcpy(b, a, 72); wr32(b + 28, 0xFFFFFFFCu); CHECK(mod_header_check(b, 72, 3) == MOD_HEADER_BAD);
    memcpy(b, a, 72); wr32(b + 24, 0xFFFFFFFCu); CHECK(mod_header_check(b, 72, 3) == MOD_HEADER_BAD);
    memcpy(b, a, 72); wr32(b + 32, 0xFFFFFFFCu); CHECK(mod_header_check(b, 72, 3) == MOD_HEADER_BAD);
    memcpy(b, a, 72); b[5] = 3; CHECK(mod_header_check(b, 72, 3) == MOD_HEADER_BAD);
    memcpy(b, a, 72); wr32(b, 0); CHECK(mod_header_check(b, 72, 3) == MOD_HEADER_BAD);
    {   /* yığın payı API 2'de de geçerli: .data/.bss sonu en çok room */
        uint32_t room = MOD_RAM_SIZE - MOD_FRAME - MOD_STACK_MIN;
        memcpy(b, a, 72); wr32(b + 32, room - 4); CHECK(mod_header_check(b, 72, 3) == MOD_OK);       /* bss 4..room */
        memcpy(b, a, 72); wr32(b + 32, room - 3 & ~3u); CHECK(mod_header_check(b, 72, 3) == MOD_OK);
        memcpy(b, a, 72); wr32(b + 32, room); CHECK(mod_header_check(b, 72, 3) == MOD_HEADER_BAD);   /* 4 bayt fazla */
    }
    /* (c) API 1 görüntü mod_relocate ile değişmez */
    {
        uint8_t o[64]; memcpy(o, MOD_IMAGE, 64); memcpy(c, MOD_IMAGE, 64);
        CHECK(mod_relocate(c, 64, 4) == MOD_OK && memcmp(c, o, 64) == 0);
    }
    /* (a) iki yuvaya düzeltme */
    memcpy(b, a, 72);
    CHECK(mod_relocate(b, 72, 3) == MOD_OK);
    CHECK(rd32(b + 52) == MOD_SLOT(3) + 0x30 && rd32(b + 60) == MOD_RAM(3) + 0x10);
    CHECK(rd32(b + 48) == 0x11111111u && rd32(b + 56) == 0x22222222u);       /* ötekilere dokunmaz */
    CHECK(memcmp(b, a, 48) == 0 && memcmp(b + 64, a + 64, 8) == 0);          /* başlık ve tablo aynı */
    memcpy(c, a, 72);
    CHECK(mod_relocate(c, 72, 7) == MOD_OK);
    CHECK(rd32(c + 52) == MOD_SLOT(7) + 0x30 && rd32(c + 60) == MOD_RAM(7) + 0x10);
    CHECK(mod_relocate(c, 72, 16) == MOD_SIZE_BAD && mod_relocate(c, 72, -1) == MOD_SIZE_BAD);
    memcpy(c, a, 72); CHECK(mod_relocate(c, 72, 0) == MOD_OK && rd32(c + 52) == MOD_SLOT(0) + 0x30);
    CHECK(mod_relocate(a, 72, 3) == MOD_OK); mk_img2(a);                     /* a bu çağrıyla değişti; yeniden kur */
    /* boş tablo: dokunmaz */
    memcpy(b, a, 72); wr32(b + 40, 72); memcpy(c, b, 72); CHECK(mod_relocate(c, 72, 5) == MOD_OK && memcmp(b, c, 72) == 0);
    /* (b) bozuk girdiler: MOD_HEADER_BAD ve görüntü baytları değişmemiş; ilk girdi geçerli (yarım değişmez) */
    {
        static const struct { unsigned e0, e1; const char *ne; } BAD[] = {
            { 52 / 4, 0 / 4, "başlığa" }, { 52 / 4, 44 / 4, "başlığın son kelimesine" },
            { 52 / 4, 64 / 4, "tabloya" }, { 52 / 4, 68 / 4, "tabloya (2)" },
            { 52 / 4, 72 / 4, "görüntü sonuna" }, { 52 / 4, 62 / 4 + 1, "reloc_off'u aşar" },
            { 52 / 4, 0x3FFF, "çok uzağa" }, { 52 / 4, MOD_REL_RAM | 48 / 4 + 100, "RAM, görüntü dışı" },
            { 52 / 4, 0x4000 | 56 / 4, "bit 14 kurulu" }, { 52 / 4, MOD_REL_RAM | 0x4000 | 56 / 4, "bit 14 + RAM" },
        };
        for (unsigned i = 0; i < sizeof BAD / sizeof BAD[0]; i++)
        {
            memcpy(b, a, 72); wr16(b + 64, BAD[i].e0); wr16(b + 66, BAD[i].e1);
            memcpy(c, b, 72);
            CHECK(mod_relocate(c, 72, 3) == MOD_HEADER_BAD);
            CHECK(memcmp(b, c, 72) == 0);
        }
        /* hedef değeri sınır dışı: flash hedefi >= reloc_off, RAM hedefi >= 0x400 */
        uint32_t tv[] = { 64, 0x1000, 0xFFFFFFFFu };
        for (unsigned i = 0; i < 3; i++)
        {
            memcpy(b, a, 72); wr32(b + 52, tv[i]);
            memcpy(c, b, 72); CHECK(mod_relocate(c, 72, 3) == MOD_HEADER_BAD && memcmp(b, c, 72) == 0);
        }
        memcpy(b, a, 72); wr32(b + 52, 60);                                  /* flash hedefi reloc_off-4 sınırı geçer */
        CHECK(mod_relocate(b, 72, 3) == MOD_OK && rd32(b + 52) == MOD_SLOT(3) + 60);
        memcpy(b, a, 72); wr32(b + 60, MOD_RAM_SIZE);
        memcpy(c, b, 72); CHECK(mod_relocate(c, 72, 3) == MOD_HEADER_BAD && memcmp(b, c, 72) == 0);
        memcpy(b, a, 72); wr32(b + 60, MOD_RAM_SIZE - 1);
        CHECK(mod_relocate(b, 72, 3) == MOD_OK && rd32(b + 60) == MOD_RAM(3) + MOD_RAM_SIZE - 1);
        /* dolgu (0xFFFF) yalnız sonda: ortada ise bozuk; ardından gerçek girdi gelemez */
        memcpy(b, a, 72); wr16(b + 64, 0xFFFF); wr16(b + 66, 52 / 4);
        memcpy(c, b, 72); CHECK(mod_relocate(c, 72, 3) == MOD_HEADER_BAD && memcmp(b, c, 72) == 0);
        memcpy(b, a, 72); wr16(b + 68, 0xFFFF); wr16(b + 70, 52 / 4);       /* dolgudan sonra girdi */
        memcpy(c, b, 72); CHECK(mod_relocate(c, 72, 3) == MOD_HEADER_BAD && memcmp(b, c, 72) == 0);
        memcpy(b, a, 72); wr16(b + 64, 0xFFFF); wr16(b + 66, 0xFFFF);        /* yalnız dolgu: girdisiz */
        memcpy(c, b, 72); CHECK(mod_relocate(c, 72, 3) == MOD_OK && memcmp(b, c, 72) == 0);
        /* geçersiz başlık */
        memcpy(b, a, 72); wr32(b + 40, 66); memcpy(c, b, 72); CHECK(mod_relocate(c, 72, 3) == MOD_HEADER_BAD && memcmp(b, c, 72) == 0);
        memcpy(b, a, 72); wr32(b + 8, 64); memcpy(c, b, 72); CHECK(mod_relocate(c, 72, 3) == MOD_HEADER_BAD && memcmp(b, c, 72) == 0);
        CHECK(mod_relocate(a, 68, 3) == MOD_SIZE_BAD);
        /* kısa API 2 görüntü: sessizce OK değil */
        memcpy(b, a, 72); memcpy(c, b, 72); CHECK(mod_relocate(c, 40, 3) == MOD_HEADER_BAD && memcmp(b, c, 72) == 0);
        CHECK(mod_relocate(c, 5, 3) == MOD_HEADER_BAD && mod_relocate(c, 0, 3) == MOD_HEADER_BAD);
        /* yinelenen ya da azalan kelime ofseti: aynı kelimeye taban iki kez eklenirdi; kesin artan olmalı */
        memcpy(b, a, 72); wr16(b + 64, 52 / 4); wr16(b + 66, 52 / 4);                 /* aynı kelime iki kez */
        memcpy(c, b, 72); CHECK(mod_relocate(c, 72, 3) == MOD_HEADER_BAD && memcmp(b, c, 72) == 0);
        CHECK(mod_header_check(b, 72, 3) == MOD_OK);                                  /* başlık denetimi tabloya bakmaz */
        memcpy(b, a, 72); wr16(b + 64, 52 / 4); wr16(b + 66, MOD_REL_RAM | 52 / 4);   /* aynı kelime, farklı hedef türü */
        memcpy(c, b, 72); CHECK(mod_relocate(c, 72, 3) == MOD_HEADER_BAD && memcmp(b, c, 72) == 0);
        memcpy(b, a, 72); wr16(b + 64, MOD_REL_RAM | 60 / 4); wr16(b + 66, 52 / 4);   /* azalan */
        memcpy(c, b, 72); CHECK(mod_relocate(c, 72, 3) == MOD_HEADER_BAD && memcmp(b, c, 72) == 0);
        memcpy(b, a, 72); wr16(b + 64, 48 / 4); wr16(b + 66, 52 / 4); wr16(b + 68, 52 / 4); wr16(b + 70, 0xFFFF);   /* üç girdi, sondakiler aynı */
        wr32(b + 40, 64); memcpy(c, b, 72); CHECK(mod_relocate(c, 72, 3) == MOD_HEADER_BAD && memcmp(b, c, 72) == 0);
    }
    /* (e) yuva kuralları */
    {
        ModTicket t2 = { 3, 2, 0, 1000, 72, { 0 } };
        ModTicket t1 = { 4, 1, 0, 1000, 64, { 0 } };
        CHECK(mod_slot_check(3, &t2, 7, 0, 0, 0) == MOD_OK);                 /* boş yuva */
        CHECK(mod_slot_check(9, &t2, 7, 0, 0, 0) == MOD_OK);                 /* boş, tercih edilenden başka */
        CHECK(mod_slot_check(9, &t2, 7, 1, 1, 7) == MOD_OK);                 /* aynı uid: güncelleme */
        CHECK(mod_slot_check(9, &t2, 7, 1, 1, 8) == MOD_SLOT_BUSY);          /* farklı uid */
        CHECK(mod_slot_check(3, &t2, 7, 1, 0, 0) == MOD_OK);                 /* eski kayıt, kimlik == hedef */
        CHECK(mod_slot_check(9, &t2, 7, 1, 0, 0) == MOD_SLOT_BUSY);          /* eski kayıt, kimlik != hedef */
        CHECK(mod_slot_check(4, &t1, 0, 0, 0, 0) == MOD_OK);                 /* API 1, kendi yuvası */
        CHECK(mod_slot_check(4, &t1, 0, 1, 0, 0) == MOD_OK);                 /* API 1 güncelleme (eski kayıt) */
        CHECK(mod_slot_check(5, &t1, 0, 0, 0, 0) == MOD_ID_BAD);             /* API 1 başka yuvaya kurulamaz */
        CHECK(mod_slot_check(5, &t1, 0, 1, 1, 9) == MOD_ID_BAD);
        CHECK(mod_slot_check(16, &t2, 7, 0, 0, 0) == MOD_ID_BAD && mod_slot_check(-1, &t2, 7, 0, 0, 0) == MOD_ID_BAD);
        CHECK(mod_slot_check(4, &t1, 0, 1, 1, 0x42393101u) == MOD_SLOT_BUSY);   /* uid'li kayıt, API 1 görüntü (uid yok) */
        CHECK(strcmp(mod_error(MOD_SLOT_BUSY), "ERR Y yuva dolu") == 0);
        CHECK(strcmp(mod_error(MOD_HEADER_BAD), "ERR Y HEADER") == 0 && strcmp(mod_error(MOD_OLD), "ERR Y OLD") == 0);
    }
    /* modül kaydı: 41 bayt eski, 45 bayt yeni */
    {
        uint8_t r[45]; ModRec o;
        memset(r, 0, sizeof r); wr32(r, 1234); wr32(r + 4, 4096);
        for (int i = 0; i < 32; i++) r[8 + i] = (uint8_t) (i + 1);
        r[40] = 1;
        CHECK(mod_rec_parse(r, 41, &o) == 1 && o.time == 1234 && o.size == 4096 && o.off == 1 && o.has_uid == 0 && o.uid == 0);
        CHECK(o.hash[0] == 1 && o.hash[31] == 32);
        wr32(r + 41, 0x42393104u);
        CHECK(mod_rec_parse(r, 45, &o) == 1 && o.has_uid == 1 && o.uid == 0x42393104u && o.time == 1234 && o.off == 1);
        r[44] = 0x80; CHECK(mod_rec_parse(r, 45, &o) == 1 && o.uid == 0x80393104u);       /* küçük sonlu */
        CHECK(mod_rec_parse(r, 40, &o) == 0 && mod_rec_parse(r, 42, &o) == 0 && mod_rec_parse(r, 44, &o) == 0 && mod_rec_parse(r, 46, &o) == 0);
        CHECK(mod_rec_parse(r, 0, &o) == 0 && mod_rec_parse(r, -1, &o) == 0 && mod_rec_parse(r, 45, 0) == 0 && mod_rec_parse(0, 45, &o) == 0);
        o.time = 77; CHECK(mod_rec_parse(r, 43, &o) == 0 && o.time == 77);     /* hata: out'a dokunulmaz */
    }
    /* kurulum biçimi (mod_bind): API 2 düzeltilir, başlığı yuvanın mutlak adresleriyle API 1 başlığına döner */
    {
        mk_img2(a); a[6] = MOD_F_BACKGROUND;
        memcpy(b, a, 72); CHECK(mod_relocate(b, 72, 9) == MOD_OK);        /* beklenen kod ve veri */
        CHECK(mod_bind(a, 72, 9) == MOD_OK);
        CHECK(a[4] == 9 && a[5] == 1 && a[6] == MOD_F_BACKGROUND && rd32(a + 8) == 72);
        CHECK(rd32(a + 12) == MOD_SLOT(9) + 49);                           /* giriş, Thumb biti korunur */
        CHECK(rd32(a + 16) == MOD_SLOT(9) + 60 && rd32(a + 20) == MOD_RAM(9) && rd32(a + 24) == 4);
        CHECK(rd32(a + 28) == MOD_RAM(9) + 4 && rd32(a + 32) == 8 && memcmp(a + 36, "TT\0\0", 4) == 0);
        CHECK(rd32(a + 40) == 64 && rd32(a + 44) == 0x42393199u);          /* reloc_off ve uid baytları yerinde */
        CHECK(memcmp(a + 48, b + 48, 24) == 0);                            /* kod, veri ve tablo mod_relocate ile aynı */
        CHECK(rd32(a + 52) == MOD_SLOT(9) + 0x30 && rd32(a + 60) == MOD_RAM(9) + 0x10);
        CHECK(mod_header_check(a, 72, 9) == MOD_OK && mod_header_check(a, 72, 3) == MOD_HEADER_BAD);
        /* bağlanmış görüntü API 1'dir: ikinci kez bağlamak değiştirmez (çift düzeltme yok), başka yuvaya bağlanmaz */
        memcpy(c, a, 72); CHECK(mod_bind(c, 72, 9) == MOD_OK && memcmp(a, c, 72) == 0);
        CHECK(mod_bind(c, 72, 3) == MOD_HEADER_BAD && memcmp(a, c, 72) == 0);
        /* yuva 0: tabanlar yine eklenir */
        mk_img2(c); CHECK(mod_bind(c, 72, 0) == MOD_OK && c[4] == 0 && rd32(c + 12) == MOD_SLOT(0) + 49 && rd32(c + 28) == MOD_RAM(0) + 4);
        /* hata: görüntüye dokunulmaz */
        mk_img2(b); wr16(b + 64, 0x4000 | 52 / 4); memcpy(c, b, 72);
        CHECK(mod_bind(c, 72, 9) == MOD_HEADER_BAD && memcmp(b, c, 72) == 0);   /* bozuk düzeltme girdisi */
        mk_img2(b); wr32(b + 12, 48); memcpy(c, b, 72);
        CHECK(mod_bind(c, 72, 9) == MOD_HEADER_BAD && memcmp(b, c, 72) == 0);   /* başlık denetimi */
        mk_img2(b); memcpy(c, b, 72);
        CHECK(mod_bind(c, 72, 16) == MOD_SIZE_BAD && mod_bind(c, 72, -1) == MOD_SIZE_BAD && memcmp(b, c, 72) == 0);
        CHECK(mod_bind(c, 5, 3) == MOD_SIZE_BAD && mod_bind(c, 68, 3) == MOD_SIZE_BAD && memcmp(b, c, 72) == 0);
    }
    /* yuvanın kalıcı anahtarlarını silme (mod_keys_wipe): yalnız hepsi gerçekten gittiyse 1 */
    {
        const uint8_t k0 = 0x80 + 5 * 8;
        memset(fkHas, 0, sizeof fkHas); fkDels = 0; fkFail = fkLie = -1;
        CHECK(mod_keys_wipe(k0, fk_has, fk_del) == 1 && fkDels == 0);                 /* hiç yok: silme yazması da yok */
        fkHas[k0] = fkHas[k0 + 3] = fkHas[k0 + 6] = 1; fkHas[k0 - 1] = fkHas[k0 + 7] = fkHas[k0 + 8] = 1;
        CHECK(mod_keys_wipe(k0, fk_has, fk_del) == 1 && fkDels == 3);
        CHECK(!fkHas[k0] && !fkHas[k0 + 3] && !fkHas[k0 + 6]);
        CHECK(fkHas[k0 - 1] && fkHas[k0 + 7] && fkHas[k0 + 8]);                       /* komşu yuva ve 7. bayt dokunulmaz */
        fkHas[k0 + 2] = fkHas[k0 + 4] = 1; fkFail = k0 + 2;                            /* depo dolu: silinemedi */
        CHECK(mod_keys_wipe(k0, fk_has, fk_del) == 0 && fkHas[k0 + 2] && !fkHas[k0 + 4]);   /* ötekiler yine silinir */
        fkFail = -1; fkLie = k0 + 2;                                                   /* "silindi" dedi ama duruyor */
        CHECK(mod_keys_wipe(k0, fk_has, fk_del) == 0);
        fkLie = -1; CHECK(mod_keys_wipe(k0, fk_has, fk_del) == 1 && !fkHas[k0 + 2]);
        fkHas[0xF8] = 1; CHECK(mod_keys_wipe(0xF8, fk_has, fk_del) == 1 && !fkHas[0xF8]);   /* yuva 15: 0xF8..0xFE */
    }
}

/* Ekran yazılarının düzeltmeleri ve doğrudan çizgi yakma */
static void test_texts(void)
{
    /* hane 1'de sağ üst dikey (b) istenince sağ alt (c) da yanar: aynı tel COM 1 / SEG 28 */
    wipe(); disp_mask(1, 1u << 1, rec);
    CHECK(pix[1][28] == 1 && lit() == 1);
    /* b ile c birlikte istense de tek tel; sonra c'nin "söndür"ü teli söndürmez */
    wipe(); disp_mask(1, (1u << 1) | (1u << 2), rec);
    CHECK(pix[1][28] == 1 && lit() == 1);
    /* hane 0'ın noktası (bit 8) COM 0 / SEG 8; hane 1'inki COM 0 / SEG 29 */
    wipe(); disp_mask(0, 0x100, rec); CHECK(pix[0][8] == 1 && lit() == 1);
    wipe(); disp_mask(1, 0x100, rec); CHECK(pix[0][29] == 1 && lit() == 1);
    /* disp_mask karakterle aynı telleri yakar: hane 4'te 8 = altı tel (üst ve alt tek tel) */
    wipe(); disp_mask(4, 0x7F, rec); int m = lit();
    wipe(); disp_char(4, '8', rec); CHECK(lit() == m && m == 6);
    /* önce yanmış teli söndürür */
    wipe(); disp_char(1, '8', rec); disp_mask(1, 0x01, rec); CHECK(pix[0][28] == 1 && lit() == 1);

    /* kayıt: Pazar "PZ" saat yüzü Türkçe, ikinci hane A (a, b, c, e, f, g) */
    const uint8_t pa[] = { TXT_CTX_TR, 0, 2, 'P', 'Z', 0x73, 0x00, 0x77, 0x00 };
    TxtRec r[TXT_SLOTS];
    CHECK(txt_parse(pa, sizeof pa, &r[3]));
    uint8_t o[TXT_REC]; CHECK(txt_pack(&r[3], o) == (int) sizeof pa && memcmp(o, pa, sizeof pa) == 0);
    uint16_t mk[10];
    CHECK(txt_apply(r, 1u << 3, TXT_CTX_TR, "PZ19123456", mk) == 3 && mk[0] == 0x73 && mk[1] == 0x77);
    CHECK(txt_apply(r, 1u << 3, TXT_CTX_EN, "PZ19123456", mk) == 0);       /* başka yer */
    CHECK(txt_apply(r, 1u << 3, TXT_CTX_TR, "PT19123456", mk) == 0);       /* başka yazı */
    { const uint8_t de[] = { TXT_CTX_DE, 0, 2, 'S', 'O', 0x6D, 0x00, 0x3F, 0x00 }; TxtRec d; CHECK(txt_parse(de, sizeof de, &d) && d.ctx == TXT_CTX_DE); }   /* Almanca gün adı yeri */
    CHECK(txt_apply(r, 0, TXT_CTX_TR, "PZ19123456", mk) == 0);             /* yer boş */
    /* modül yazısı: karar topu (0x14) ana satırda "   YES" */
    const uint8_t yes[] = { 0x14, 4, 6, ' ', ' ', ' ', 'Y', 'E', 'S', 0,0, 0,0, 0,0, 0x6E,0, 0x79,0, 0x6D,0 };
    CHECK(txt_parse(yes, sizeof yes, &r[0]));
    CHECK(txt_apply(r, 1u, 0x14, "8     YES ", mk) == 0);                  /* bir hane kaymış: eşleşmez */
    CHECK(txt_apply(r, 1u, 0x14, "8 ##   YES", mk) == 0x3F0);
    /* geçersiz kayıtlar */
    const uint8_t bad1[] = { 0x05, 0, 1, 'A', 0x77, 0 };                     /* bilinmeyen yer */
    const uint8_t bad2[] = { 0x00, 2, 1, 'A', 0x80, 0 };                     /* h yalnız hane 0'da */
    const uint8_t bad3[] = { 0x00, 4, 1, 'A', 0x00, 1 };                     /* nokta yalnız hane 0 ve 1'de */
    const uint8_t bad4[] = { 0x00, 8, 3, 'A', 'B', 'C', 0,0, 0,0, 0,0 };     /* 10. haneyi aşar */
    const uint8_t bad5[] = { 0x00, 0, 1, 0x01, 0, 0 };                       /* yazdırılamayan karakter */
    const uint8_t bad6[] = { 0x00, 0, 2, 'A', 'B', 0, 0 };                   /* kısa */
    CHECK(!txt_parse(bad1, sizeof bad1, &r[1]) && !txt_parse(bad2, sizeof bad2, &r[1]) && !txt_parse(bad3, sizeof bad3, &r[1]));
    CHECK(!txt_parse(bad4, sizeof bad4, &r[1]) && !txt_parse(bad5, sizeof bad5, &r[1]) && !txt_parse(bad6, sizeof bad6, &r[1]));
    CHECK(txt_parse(pa, sizeof pa - 1, &r[1]) == 0);
}

/* MPU bölge hesabı: RBAR/RASR değerleri (saf, donanıma yazılmaz) */
static void test_mpu(void)
{
    uint32_t rbar, rasr;
    /* 16 KB yuva, RO/RO, çalıştırılır */
    mpu_region_rbar_rasr(MPU_RG_SLOT, 0x08028000u, 0x4000u, MPU_AP_RO, 0, MPU_MEM_FLASH, &rbar, &rasr);
    CHECK((rbar & ~0x1Fu) == 0x08028000u);          /* taban */
    CHECK((rbar & 0x10u));                           /* VALID */
    CHECK((rbar & 0x0Fu) == MPU_RG_SLOT);            /* bölge no */
    CHECK(rasr & 1u);                                /* ENABLE */
    CHECK(((rasr >> 1) & 0x1Fu) == 13u);             /* SIZE: log2(16384)-1 = 13 */
    CHECK(((rasr >> 24) & 7u) == 6u);                /* AP = 0b110 RO/RO */
    CHECK(!((rasr >> 28) & 1u));                     /* XN = 0 */
    /* 1 KB RAM, RW/RW, çalıştırılmaz */
    mpu_region_rbar_rasr(MPU_RG_RAM, 0x20013000u, 0x400u, MPU_AP_RW, 1, MPU_MEM_SRAM, &rbar, &rasr);
    CHECK(((rasr >> 1) & 0x1Fu) == 9u);              /* log2(1024)-1 = 9 */
    CHECK(((rasr >> 24) & 7u) == 3u);                /* AP = 0b011 RW/RW */
    CHECK((rasr >> 28) & 1u);                         /* XN = 1 */
    /* bellek türü: flash = Normal write-through (TEX 000 C1 B0 S0), SRAM = Normal write-back (TEX 001 C1 B1 S0) */
    mpu_region_rbar_rasr(MPU_RG_SLOT, 0x08028000u, 0x4000u, MPU_AP_RO, 0, MPU_MEM_FLASH, &rbar, &rasr);
    CHECK(((rasr >> 19) & 7u) == 0u && !((rasr >> 18) & 1u) && ((rasr >> 17) & 1u) && !((rasr >> 16) & 1u));
    mpu_region_rbar_rasr(MPU_RG_RAM, 0x20013000u, 0x400u, MPU_AP_RW, 1, MPU_MEM_SRAM, &rbar, &rasr);
    CHECK(((rasr >> 19) & 7u) == 1u && !((rasr >> 18) & 1u) && ((rasr >> 17) & 1u) && ((rasr >> 16) & 1u));
    /* hizasız taban -> devre dışı */
    mpu_region_rbar_rasr(MPU_RG_SLOT, 0x08028001u, 0x4000u, MPU_AP_RO, 0, MPU_MEM_FLASH, &rbar, &rasr);
    CHECK(rasr == 0u);
}

/* mpu_set_module'ün yazdığı üç bölge: ilk ve son yuva için geçerli, kendi içinde ve birbiriyle çakışmayan */
static void test_mpu_module(void)
{
    const uint32_t shim = 0x08011C00u;
    const int ids[3] = { 0, 4, 15 };
    for (int k = 0; k < 3; k++)
    {
        int id = ids[k];
        uint32_t rbar[3], rasr[3], base[3], size[3];
        CHECK(mpu_module_regions(id, shim, rbar, rasr) == 3);
        for (int i = 0; i < 3; i++)
        {
            CHECK((rasr[i] & 1u) && (rbar[i] & 0xFu) == (uint32_t) i);
            base[i] = rbar[i] & ~0x1Fu;
            size[i] = 2u << ((rasr[i] >> 1) & 0x1Fu);
            CHECK((base[i] & (size[i] - 1u)) == 0);              /* tabana hizalı */
        }
        CHECK(((rasr[0] >> 16) & 0x3Fu) == 2u && ((rasr[2] >> 16) & 0x3Fu) == 2u);   /* flash: S0 C1 B0 TEX000 */
        CHECK(((rasr[1] >> 16) & 0x3Fu) == 0xBu);                                    /* SRAM: B1 C1 S0 TEX001 */
        CHECK(base[0] == MOD_SLOT(id) && size[0] == 0x4000u && ((rasr[0] >> 24) & 7u) == 6u && !((rasr[0] >> 28) & 1u));
        CHECK(base[1] == MOD_RAM(id) && size[1] == 0x400u && ((rasr[1] >> 24) & 7u) == 3u && ((rasr[1] >> 28) & 1u));
        CHECK(base[2] == shim && size[2] == 256u && ((rasr[2] >> 24) & 7u) == 6u && !((rasr[2] >> 28) & 1u));
        for (int i = 0; i < 3; i++)
            for (int j = i + 1; j < 3; j++)
                CHECK(base[i] + size[i] <= base[j] || base[j] + size[j] <= base[i]);   /* çakışma yok */
    }
    /* bozuk girdi bölgeyi açmaz: hizasız .modshim -> o bölge kapalı, diğerleri sürer; geçersiz kimlik -> hepsi kapalı */
    uint32_t rbar[3], rasr[3];
    CHECK(mpu_module_regions(2, shim + 4u, rbar, rasr) == 2 && rasr[2] == 0 && rasr[0] && rasr[1]);
    CHECK(mpu_module_regions(16, shim, rbar, rasr) == 0 && !rasr[0] && !rasr[1] && !rasr[2]);
    CHECK(mpu_module_regions(-1, shim, rbar, rasr) == 0);
    /* link.ld .modshim'i sayıyla (256) hizalar ve sınırlar; sabit tek başına değişirse burada yakalanır */
    CHECK(MPU_SHIM_SIZE == 256u);
    /* MPU_TYPE: STM32WB55 DREGION = 8; yok (0) ya da 3'ten az bölge -> kafes kurulamaz */
    CHECK(mpu_type_ok(0x00000800u) && mpu_type_ok(0x00000300u) && mpu_type_ok(0x0000FF00u));
    CHECK(!mpu_type_ok(0u) && !mpu_type_ok(0x00000200u) && !mpu_type_ok(0x00000001u) && !mpu_type_ok(0xFFFF00FFu));
}

/* SVC'de modülün verdiği işaretçiler: yazılacak yer yalnız kendi RAM penceresi, okunacak yer pencere ya da kendi yuvası */
static void test_modptr(void)
{
    uint32_t r = MOD_RAM(3), f = MOD_SLOT(3);
    CHECK(mod_ptr_ok(3, r, MOD_RAM_SIZE, 1));                    /* pencerenin tamamı */
    CHECK(mod_ptr_ok(3, r + 0x3FFu, 1, 1));                      /* son bayt */
    CHECK(!mod_ptr_ok(3, r + 0x3FFu, 2, 1));                     /* bir bayt taşar */
    CHECK(!mod_ptr_ok(3, r - 1u, 1, 1));                         /* hemen altı */
    CHECK(!mod_ptr_ok(3, r - 1u, 2, 1));                         /* alttan pencereye uzanır */
    CHECK(!mod_ptr_ok(3, MOD_RAM(4), 4, 1));                     /* başka modülün penceresi */
    CHECK(!mod_ptr_ok(3, MOD_RAM(2) + 0x3FCu, 4, 1));
    CHECK(!mod_ptr_ok(3, 0x20000100u, 4, 1));                    /* çekirdeğin RAM'i */
    CHECK(!mod_ptr_ok(3, f, 4, 1));                              /* yuvasına yazamaz */
    CHECK(mod_ptr_ok(3, f, 4, 0));                               /* yuvasından okur */
    CHECK(mod_ptr_ok(3, f, MOD_SLOT_SIZE, 0));
    CHECK(mod_ptr_ok(3, f + MOD_SLOT_SIZE - 4u, 4, 0));
    CHECK(!mod_ptr_ok(3, f + MOD_SLOT_SIZE - 4u, 5, 0));
    CHECK(!mod_ptr_ok(3, f + MOD_SLOT_SIZE, 1, 0));              /* sonraki yuva */
    CHECK(!mod_ptr_ok(3, MOD_SLOT(2), 4, 0));                    /* başka modülün yuvası */
    CHECK(!mod_ptr_ok(3, 0x08010000u, 4, 0));                    /* çekirdeğin flash'ı */
    CHECK(!mod_ptr_ok(3, 0x2001FFF8u, 4, 0));                    /* MOD_RUN işareti */
    CHECK(mod_ptr_ok(3, r + 0x100u, 64, 0));                     /* pencereden okur */
    CHECK(!mod_ptr_ok(3, r + 0x3F0u, 0x20u, 0));
    /* taşma: addr + len 32 biti aşarsa ya da len kocamansa */
    CHECK(!mod_ptr_ok(3, r + 4u, 0xFFFFFFFFu, 1));
    CHECK(!mod_ptr_ok(3, r + 0x10u, 0xFFFFFFF8u, 0));
    CHECK(!mod_ptr_ok(3, 0xFFFFFFF0u, 0x20u, 0));
    CHECK(!mod_ptr_ok(3, 0xFFFFFFFFu, 2u, 1));
    CHECK(!mod_ptr_ok(3, f + 8u, 0xFFFFFFFCu, 0));
    CHECK(!mod_ptr_ok(3, r, (uint32_t) -1, 1));                  /* n = -1 (int) */
    /* boş aralık hiçbir yere dokunmaz: set(anahtar, 0, 0) silmedir */
    CHECK(mod_ptr_ok(3, 0, 0, 1));
    CHECK(mod_ptr_ok(3, 0, 0, 0));
    /* geçersiz kimlik */
    CHECK(!mod_ptr_ok(-1, MOD_RAM(0), 4, 1));
    CHECK(!mod_ptr_ok(MOD_SLOTS, MOD_RAM(MOD_SLOTS), 4, 1));
    CHECK(!mod_ptr_ok(MOD_SLOTS, MOD_SLOT(MOD_SLOTS), 4, 0));
    CHECK(mod_ptr_ok(0, MOD_RAM(0), 4, 1) && mod_ptr_ok(MOD_SLOTS - 1, MOD_RAM(MOD_SLOTS - 1) + 0x3FCu, 4, 1));

    /* yığın planı: kopya pencerenin tepesinde, 8'e hizalı; altında 32 baytlık çerçeve; altında en az MOD_STACK_MIN */
    uint32_t top = MOD_RAM(4) + MOD_RAM_SIZE, copy = 1, psp = 1;
    CHECK(mod_psp_plan(4, MOD_RAM(4) + 100u, 0, &copy, &psp) && copy == top && psp == top - MOD_FRAME);
    CHECK(mod_psp_plan(4, MOD_RAM(4) + 100u, 12, &copy, &psp) && copy == top - 16u && psp == top - 16u - MOD_FRAME);
    CHECK(mod_psp_plan(4, MOD_RAM(4) + 100u, 168, &copy, &psp) && copy == top - 168u && psp == top - 168u - MOD_FRAME);
    CHECK(mod_psp_plan(4, MOD_RAM(4), 11, &copy, &psp) && copy == top - 16u && (copy & 7u) == 0 && (psp & 7u) == 0);
    CHECK(mod_psp_plan(4, top - MOD_FRAME - MOD_STACK_MIN, 0, &copy, &psp));   /* tam sığar */
    copy = psp = 1;
    CHECK(!mod_psp_plan(4, top - MOD_FRAME - MOD_STACK_MIN + 4u, 0, &copy, &psp) && copy == 1 && psp == 1);   /* sığmaz, dokunmaz */
    CHECK(mod_psp_plan(4, top - 168u - MOD_FRAME - MOD_STACK_MIN, 168, &copy, &psp));
    CHECK(!mod_psp_plan(4, top - 168u - MOD_FRAME - MOD_STACK_MIN + 1u, 168, &copy, &psp));
    CHECK(!mod_psp_plan(4, MOD_RAM(4), MOD_RAM_SIZE, &copy, &psp));
    CHECK(!mod_psp_plan(4, MOD_RAM(4), 0xFFFFFFF0u, &copy, &psp));      /* taşmaz */
    CHECK(!mod_psp_plan(4, MOD_RAM(4), 0xFFFFFFFFu, &copy, &psp));
    CHECK(!mod_psp_plan(4, top + 4u, 0, &copy, &psp));                  /* .data/.bss sonu pencerenin dışında */
    CHECK(!mod_psp_plan(4, MOD_RAM(4) - 4u, 0, &copy, &psp));
    CHECK(!mod_psp_plan(MOD_SLOTS, MOD_RAM(MOD_SLOTS), 0, &copy, &psp));
}

/* Modül çağrısının süre bütçesi: watchdog'dan (~5 sn) kısa, meşru tek olaydan uzun; saat sayacı taşsa da doğru */
static void test_mod_budget(void)
{
    CHECK(MOD_BUDGET_MS == 3000u);
    CHECK(!mod_over_budget(1000u, 1000u));                       /* hiç geçmedi */
    CHECK(!mod_over_budget(1000u, 1000u + MOD_BUDGET_MS));       /* tam sınır: aşmadı */
    CHECK(mod_over_budget(1000u, 1001u + MOD_BUDGET_MS));        /* 1 ms fazla */
    CHECK(mod_over_budget(0u, 4999u));                           /* watchdog'a yakın */
    /* 32 bit ms sayacı taşar (49,7 gün): fark taşmadan hesaplanır */
    CHECK(!mod_over_budget(0xFFFFFF00u, 0x00000100u));           /* 512 ms */
    CHECK(!mod_over_budget(0xFFFFF000u, 0xFFFFF000u + MOD_BUDGET_MS));
    CHECK(mod_over_budget(0xFFFFF000u, 0xFFFFF000u + MOD_BUDGET_MS + 1u));
    CHECK(mod_over_budget(0xFFFFFFFFu, MOD_BUDGET_MS));          /* taşarak 3001 ms */
    CHECK(!mod_over_budget(0xFFFFFFFFu, MOD_BUDGET_MS - 1u));
}

/* Faz 3: açık bilet (ROM2). OPEN_* vektörleri her çalıştırmada yeni anahtarlarla ota/open_vectors.py'den gelir. */
static void test_open_ticket(void)
{
    ModTicket t;
    uint8_t pk[32], b[MOD_OPEN_TICKET_LEN], h[32], tag[MOD_TAG_LEN];
    char fp[MOD_FP_LEN + 1];
    CHECK(MOD_OPEN_TICKET_LEN == 144 && sizeof OPEN_TICKET_A == 144 && MOD_FP_LEN == 12 && MOD_TAG_LEN == 8);
    CHECK(mod_ticket_open_check(OPEN_TICKET_A, 144, V0_PK, &t, pk, 0) == MOD_OK);
    CHECK(t.id == 3 && t.api == 2 && t.flags == 0 && t.time == 2000 && t.size == 72 && memcmp(pk, OPEN_PK_A, 32) == 0);
    sha256(h, OPEN_IMG, sizeof OPEN_IMG); CHECK(memcmp(h, t.hash, 32) == 0);
    CHECK(mod_header_check(OPEN_IMG, 72, 9) == MOD_OK);
    CHECK(mod_ticket_open_check(OPEN_TICKET_B, 144, V0_PK, &t, pk, 0) == MOD_OK && memcmp(pk, OPEN_PK_B, 32) == 0);
    /* ucuz denetimler */
    CHECK(mod_ticket_open_check(OPEN_TICKET_A, 143, V0_PK, &t, pk, 0) == MOD_LEN_BAD);
    CHECK(mod_ticket_open_check(MOD_TICKET, 112, V0_PK, &t, pk, 0) == MOD_LEN_BAD);
    CHECK(mod_ticket_check(OPEN_TICKET_A, 144, V0_PK, &t, 0) == MOD_LEN_BAD);                 /* eski yol açık bileti almaz */
    memcpy(b, OPEN_TICKET_A, 144); b[3] = '1'; CHECK(mod_ticket_open_check(b, 144, V0_PK, &t, pk, 0) == MOD_MAGIC_BAD);
    memcpy(b, OPEN_TICKET_A, 144); b[4] = 16; CHECK(mod_ticket_open_check(b, 144, V0_PK, &t, pk, 0) == MOD_ID_BAD);
    memcpy(b, OPEN_TICKET_A, 144); b[5] = 1; CHECK(mod_ticket_open_check(b, 144, V0_PK, &t, pk, 0) == MOD_API_BAD);   /* yalnız API 2 */
    memcpy(b, OPEN_TICKET_A, 144); b[5] = 3; CHECK(mod_ticket_open_check(b, 144, V0_PK, &t, pk, 0) == MOD_API_BAD);
    memcpy(b, OPEN_TICKET_A, 144); b[12] = 65; CHECK(mod_ticket_open_check(b, 144, V0_PK, &t, pk, 0) == MOD_SIZE_BAD);
    /* imza: gövde, anahtar ve imza değiştirilemez */
    memcpy(b, OPEN_TICKET_A, 144); b[4] = 5; CHECK(mod_ticket_open_check(b, 144, V0_PK, &t, pk, 0) == MOD_SIG_BAD);
    memcpy(b, OPEN_TICKET_A, 144); b[20] ^= 1; CHECK(mod_ticket_open_check(b, 144, V0_PK, &t, pk, 0) == MOD_SIG_BAD);
    memcpy(b, OPEN_TICKET_A, 144); memcpy(b + 48, OPEN_PK_B, 32); CHECK(mod_ticket_open_check(b, 144, V0_PK, &t, pk, 0) == MOD_SIG_BAD);
    memcpy(b, OPEN_TICKET_A, 144); b[80] ^= 1; CHECK(mod_ticket_open_check(b, 144, V0_PK, &t, pk, 0) == MOD_SIG_BAD);
    /* çekirdeğin anahtarı açık bilette olamaz */
    CHECK(mod_ticket_open_check(OPEN_TICKET_A, 144, OPEN_PK_A, &t, pk, 0) == MOD_KEY_BAD);
    /* zayıf anahtar: özdeşlik (y = 1), y = 0 (mertebe 4), y = -1 (mertebe 2), eğride olmayan (y = 2) */
    static const uint8_t PK_ID[32] = { 1 }, PK_ZERO[32] = { 0 }, PK_Y2[32] = { 2 };
    uint8_t neg1[32]; memset(neg1, 0xFF, 32); neg1[0] = 0xEC; neg1[31] = 0x7F;
    CHECK(!ed25519_pk_ok(PK_ID) && !ed25519_pk_ok(PK_ZERO) && !ed25519_pk_ok(neg1) && !ed25519_pk_ok(PK_Y2));
    CHECK(ed25519_pk_ok(V0_PK) && ed25519_pk_ok(V1_PK) && ed25519_pk_ok(V2_PK) && ed25519_pk_ok(OPEN_PK_A) && ed25519_pk_ok(OPEN_PK_B));
    /* ortak tablo (ota/open_vectors.py, sign.py pk_ok kararları): C ve Python aynı vektörlerde aynı sonucu vermeli */
    for (int i = 0; i < PK_EDGE_N; i++) CHECK(ed25519_pk_ok(PK_EDGE[i]) == PK_EDGE_OK[i]);
    printf("pk_edge: C %d vektör denetledi\n", PK_EDGE_N);
    memcpy(b, OPEN_TICKET_A, 144); memcpy(b + 48, PK_ID, 32); CHECK(mod_ticket_open_check(b, 144, V0_PK, &t, pk, 0) == MOD_KEY_BAD);
    /* hata: out ve pk_out'a dokunulmaz */
    t.id = 99; memset(pk, 0xAA, 32);
    memcpy(b, OPEN_TICKET_A, 144); b[20] ^= 1; mod_ticket_open_check(b, 144, V0_PK, &t, pk, 0);
    CHECK(t.id == 99 && pk[0] == 0xAA && pk[31] == 0xAA);
    /* parmak izi ve etiket: sabit vektör (RFC 8032 1. anahtar) + Python'un aynı anahtarlar için hesapladığı */
    CHECK(strcmp(MOD_FP_ALPHA, "012345689CEGHhnr") == 0);
    mod_fingerprint(V0_PK, fp); CHECK(strcmp(fp, "21rn31hrE154") == 0);
    static const uint8_t TAG0[8] = { 0x21, 0xfe, 0x31, 0xdf, 0xa1, 0x54, 0xa2, 0x61 };
    mod_author_tag(V0_PK, tag); CHECK(memcmp(tag, TAG0, 8) == 0);
    mod_fingerprint(OPEN_PK_A, fp); CHECK(strcmp(fp, OPEN_FP_A) == 0);
    mod_fingerprint(OPEN_PK_B, fp); CHECK(strcmp(fp, OPEN_FP_B) == 0);
    mod_author_tag(OPEN_PK_A, tag); CHECK(memcmp(tag, OPEN_TAG_A, 8) == 0);
    mod_author_tag(OPEN_PK_B, tag); CHECK(memcmp(tag, OPEN_TAG_B, 8) == 0 && memcmp(OPEN_TAG_A, OPEN_TAG_B, 8) != 0);
    CHECK(strcmp(mod_error(MOD_KEY_BAD), "ERR Y KEY") == 0);
}

/* Ortak vektörler (ota/app_vectors.py): sign.py, çekirdek ve uygulamanın Dart ayrıştırıcısı aynı dosyadan aynı sonucu vermeli.
   Burada çekirdek tarafı: bilet aşaması mod_ticket_open_check, geçerse 'Y' 'F' sırası (main.c): özet, mod_header_check, kimlik/API
   eşitliği, mod_uid_open_ok. Derin başlık denetimi (düzeltme tablosu, giriş adresi) vektörde yok. */
static const char *app_res_name(ModResult r)
{
    switch (r)
    {
    case MOD_OK: return "ok";
    case MOD_LEN_BAD: return "len";
    case MOD_MAGIC_BAD: return "magic";
    case MOD_ID_BAD: return "id";
    case MOD_API_BAD: return "api";
    case MOD_SIZE_BAD: return "size";
    case MOD_KEY_BAD: return "key";
    case MOD_SIG_BAD: return "sig";
    case MOD_HASH_BAD: return "hash";
    case MOD_HEADER_BAD: return "header";
    case MOD_UID_BAD: return "uid";
    default: return "?";
    }
}

static void test_open_app_vectors(void)
{
    CHECK(APPV_FP_LEN == MOD_FP_LEN);
    for (int i = 0; i < APPV_N; i++)
    {
        const AppVec *v = &APPV[i];
        ModTicket t;
        uint8_t pk[32], h[32], tag[MOD_TAG_LEN];
        char fp[MOD_FP_LEN + 1], hex[2 * MOD_TAG_LEN + 1];
        ModResult r = mod_ticket_open_check(v->file, v->len < 144 ? v->len : 144, SIGN_PUBKEY, &t, pk, 0);
        if (r == MOD_OK)
        {
            const uint8_t *img = v->file + 144;
            uint32_t ilen = (uint32_t) (v->len - 144);
            sha256(h, img, ilen);
            /* yükleme tam t.size bayt ister ('Y' 'D' ERR YD); ModResult'ı yok, vektörde "size" */
            r = ilen != t.size ? MOD_SIZE_BAD : memcmp(h, t.hash, 32) != 0 ? MOD_HASH_BAD : mod_header_check(img, ilen, 9);
            if (r == MOD_OK && (img[4] != t.id || img[5] != t.api)) r = MOD_HEADER_BAD;
            if (r == MOD_OK && !mod_uid_open_ok(t.api == 2 ? (uint32_t) img[44] | (uint32_t) img[45] << 8 | (uint32_t) img[46] << 16 | (uint32_t) img[47] << 24 : 0)) r = MOD_UID_BAD;
        }
        if (strcmp(app_res_name(r), v->result) != 0) printf("vektör %s: çekirdek %s, beklenen %s\n", v->name, app_res_name(r), v->result);
        CHECK(strcmp(app_res_name(r), v->result) == 0);
        if (r == MOD_OK)
        {
            mod_author_tag(pk, tag);
            for (int k = 0; k < MOD_TAG_LEN; k++) snprintf(hex + 2 * k, 3, "%02x", tag[k]);
            CHECK(v->tag && strcmp(hex, v->tag) == 0);
            mod_fingerprint(pk, fp);
            CHECK(v->fp && strcmp(fp, v->fp) == 0);
        }
        else CHECK(!v->tag && !v->fp);
    }
    for (int i = 0; i < APPV_PK_N; i++) CHECK(ed25519_pk_ok(APPV_PK[i]) == APPV_PK_OK[i]);
    printf("app vektörleri: %d dosya, %d anahtar denetlendi\n", APPV_N, APPV_PK_N);
}

/* Faz 3: yabancı modülün kaydı (53 bayt), yazar kuralı (mod_slot_check'ten önce), uid ad alanı */
static void test_author(void)
{
    uint8_t r[MOD_REC_OPEN];
    ModRec ours, foreign, legacy, o;
    memset(r, 0, sizeof r);
    wr32(r, 1234); wr32(r + 4, 4096); wr32(r + 41, 0x12345678u);
    for (int i = 0; i < 8; i++) r[45 + i] = (uint8_t) (0xA0 + i);
    CHECK(mod_rec_parse(r, 53, &foreign) == 1 && foreign.open == 1 && foreign.has_uid == 1 && foreign.uid == 0x12345678u
          && foreign.time == 1234 && foreign.tag[0] == 0xA0 && foreign.tag[7] == 0xA7);
    CHECK(mod_rec_parse(r, 45, &ours) == 1 && ours.open == 0 && ours.tag[0] == 0 && ours.tag[7] == 0);
    CHECK(mod_rec_parse(r, 41, &legacy) == 1 && legacy.open == 0 && legacy.has_uid == 0);
    CHECK(mod_rec_parse(r, 52, &o) == 0 && mod_rec_parse(r, 54, &o) == 0);
    CHECK(MOD_REC_MAX == 53 && MOD_REC_MAX <= STORE_MAX);
    static const uint8_t ta[8] = { 0xA0, 0xA1, 0xA2, 0xA3, 0xA4, 0xA5, 0xA6, 0xA7 }, tb[8] = { 0xA0, 0xA1, 0xA2, 0xA3, 0xA4, 0xA5, 0xA6, 0xA8 };
    CHECK(mod_author_check(0, 0, 0, 0) == MOD_OK && mod_author_check(1, ta, 0, 0) == MOD_OK);               /* boş yuva */
    CHECK(mod_author_check(0, 0, 1, &ours) == MOD_OK && mod_author_check(0, 0, 1, &legacy) == MOD_OK);      /* bizim -> bizim */
    CHECK(mod_author_check(1, ta, 1, &ours) == MOD_SLOT_BUSY && mod_author_check(1, ta, 1, &legacy) == MOD_SLOT_BUSY);   /* yabancı bizimkinin yerine geçemez */
    CHECK(mod_author_check(0, 0, 1, &foreign) == MOD_SLOT_BUSY);                                            /* bizim, yabancının verisini almaz */
    CHECK(mod_author_check(1, ta, 1, &foreign) == MOD_OK && mod_author_check(1, tb, 1, &foreign) == MOD_SLOT_BUSY);
    CHECK(mod_author_check(1, ta, 1, 0) == MOD_SLOT_BUSY && mod_author_check(1, 0, 1, &foreign) == MOD_SLOT_BUSY);
    /* aynı yazardan sonra uid kuralı (mod_slot_check) */
    ModTicket to = { 3, 2, 0, 2000, 72, { 0 } };
    CHECK(mod_slot_check(9, &to, 0x12345678u, 1, foreign.has_uid, foreign.uid) == MOD_OK);
    CHECK(mod_slot_check(9, &to, 0x12345679u, 1, foreign.has_uid, foreign.uid) == MOD_SLOT_BUSY);
    /* uid ad alanı */
    CHECK(!mod_uid_open_ok(0) && !mod_uid_open_ok(0x42390000u) && !mod_uid_open_ok(0x4239FFFFu));
    for (uint32_t id = 1; id <= 5; id++) CHECK(!mod_uid_open_ok(0x42393100u + id));       /* build.py MODULES uid'leri */
    CHECK(mod_uid_open_ok(0x42380000u) && mod_uid_open_ok(0x423A0000u) && mod_uid_open_ok(0x12345678u) && mod_uid_open_ok(0xFFFFFFFFu));
    CHECK(strcmp(mod_error(MOD_UID_BAD), "ERR Y UID") == 0);
    /* yuva 0-4 yabancı yazarlara da açık (dev20, karar 5): boş yuvada açık bilet her yuvada yazar ve yuva denetiminden geçer.
       Bizim kayıtlı yuvaya (1) açık bilet yine MOD_SLOT_BUSY: yazar kuralı yuvanın verisini korur. */
    ModTicket tfree = { 0, 2, 0, 2000, 72, { 0 } };
    CHECK(mod_author_check(1, ta, 0, 0) == MOD_OK);                            /* yazar kuralı yuvaya bağlı değil: boş kayıt, bir kez */
    for (int s = 0; s < MOD_SLOTS; s++)
        CHECK(mod_slot_check(s, &tfree, 0x12345678u, 0, 0, 0) == MOD_OK);
    CHECK(mod_author_check(1, ta, 1, &ours) == MOD_SLOT_BUSY);                 /* bizim kayıtlı yuva 1: açık bilet giremez */
    CHECK(strcmp(mod_error(MOD_STORE_DOWN), "ERR Y STORE") == 0);
    /* onay beklerken (pending) ya da kurulum sırada (ready) yükleme tamponuna ve yuvalara dokunan komutlar reddedilir */
    static const char *const cmdBusy = "TDFX", *const cmdFree = "LGEJ";   /* 'S' dev21'den beri meşgulde kapalı (test_dev21) */
    for (int i = 0; i < 4; i++)
    {
        CHECK(mod_cmd_allowed(0, 0, cmdBusy[i]) && mod_cmd_allowed(0, 0, cmdFree[i]));
        CHECK(!mod_cmd_allowed(1, 0, cmdBusy[i]) && !mod_cmd_allowed(0, 1, cmdBusy[i]) && !mod_cmd_allowed(1, 1, cmdBusy[i]));
        CHECK(mod_cmd_allowed(1, 0, cmdFree[i]) && mod_cmd_allowed(0, 1, cmdFree[i]));   /* 'L' (liste) ve öbürleri serbest */
    }
}

/* dev20: yabancı modül yayın yapamaz (mod_adv_ok) ve 'Y' 'I' cevabı (mod_info_format) */
static void test_info(void)
{
    CHECK(mod_adv_ok(0) == 1 && mod_adv_ok(1) == 0);
    char r[MOD_LIST_CAP + 8];
    ModRec ours = { 0 }, foreign = { 0 };
    ours.size = 1216; ours.has_uid = 1; ours.uid = 0x42393101u;
    foreign.size = 16384; foreign.open = 1; foreign.has_uid = 1; foreign.uid = 0x12345678u;
    for (int i = 0; i < 8; i++) foreign.tag[i] = (uint8_t) (0xA0 + i);
    static const uint8_t nm[4] = { 'b', 'a', 'l', 'l' };
    int n = mod_info_format(r, MOD_LIST_CAP, 3, 1, nm, 0x01, &ours);
    CHECK(n == (int) strlen(r) && !strcmp(r, "YI|3|62616c6c|-|1216|01|o"));
    n = mod_info_format(r, MOD_LIST_CAP, 12, 1, nm, 0x00, &foreign);
    CHECK(n == (int) strlen(r) && !strcmp(r, "YI|12|62616c6c|a0a1a2a3a4a5a6a7|16384|00|y"));
    CHECK(mod_info_format(r, MOD_LIST_CAP, 3, 0, nm, 0, &ours) == 6 && !strcmp(r, "ERR YI"));          /* boş yuva */
    CHECK(mod_info_format(r, MOD_LIST_CAP, 3, 1, nm, 0, 0) == 6 && !strcmp(r, "ERR YI"));              /* kayıt okunamadı */
    CHECK(mod_info_format(r, 20, 12, 1, nm, 0, &foreign) == 6 && !strcmp(r, "ERR YI"));                /* cap yetmez */
    CHECK(mod_info_format(r, 6, 12, 1, nm, 0, &foreign) == 0 && r[0] == 0);                             /* ERR YI de sığmaz */
    static const uint8_t odd[4] = { '|', 0x00, 0xFF, 0x7F };
    mod_info_format(r, MOD_LIST_CAP, 0, 1, odd, 0xFF, &ours);
    CHECK(!strcmp(r, "YI|0|7c00ff7f|-|1216|ff|o"));                                                     /* '|' ve 0x00 onaltılık */
    foreign.size = 0xFFFFFFFFu;
    for (int i = 0; i < 8; i++) foreign.tag[i] = 0xFF;
    n = mod_info_format(r, MOD_LIST_CAP, 15, 1, odd, 0xFF, &foreign);
    CHECK(n == (int) strlen(r) && n < MOD_LIST_CAP && !strcmp(r, "YI|15|7c00ff7f|ffffffffffffffff|4294967295|ff|y"));
    /* sınır: en uzun cevap 47 bayt, tampon 48 (+ sondaki 0) ister; 47 ile "ERR YI" */
    CHECK(strlen("YI|15|7c00ff7f|ffffffffffffffff|4294967295|ff|y") == 47);
    CHECK(mod_info_format(r, 47, 15, 1, odd, 0xFF, &foreign) == 6 && !strcmp(r, "ERR YI"));
    n = mod_info_format(r, 48, 15, 1, odd, 0xFF, &foreign);
    CHECK(n == 47 && !strcmp(r, "YI|15|7c00ff7f|ffffffffffffffff|4294967295|ff|y"));
}

/* Onay ekranı görünürken main.c'nin (Görev 3.11 ui_key) yaptığını yapar: tuş bitlerini keys_step'e verir, KE_A_DOWN'da
   approve_key_down, kısa / uzun olaylarda approve_key çağırır. Son WAIT olmayan sonucu döndürür. */
static ApproveResult appr_feed(Keys *k, Approve *a, int bits, uint32_t t)
{
    KeyEvent ev[6];
    ApproveResult r = APPROVE_WAIT;
    int ne = keys_step(k, bits, t, ev, 6);
    for (int i = 0; i < ne; i++)
    {
        KeyEvent e = ev[i];
        if (e == KE_A_DOWN) { approve_key_down(a, t); continue; }
        ApproveResult x = approve_key(a, e == KE_A ? MOD_KEY_A : e == KE_L ? MOD_KEY_L : e == KE_A_LONG ? MOD_KEY_A_LONG : 0, t);
        if (x != APPROVE_WAIT) r = x;
    }
    return r;
}

/* Onay başladı ve ekran aynı anda camda çizildi (main.c: show() lcd_commit'ten sonra approve_arm) */
static void appr_open(Approve *a, const char *fp, uint32_t t) { approve_start(a, fp, t); approve_arm(a, t); }

/* Faz 3: saatte onay. Ekran: '?', sayfa, parmak izinin yarısı; 1 sn tuş sayılmaz; 30 sn iptal; parmak izi alfabesi camda tek anlamlı */
static void test_approve(void)
{
    Approve a = { 0 };
    char s[11];
    CHECK(approve_tick(&a, 5) == APPROVE_WAIT && approve_key(&a, MOD_KEY_A, 5000) == APPROVE_WAIT);   /* etkin değil */
    appr_open(&a, "21rn31hrE154", 1000);
    CHECK(a.active && strcmp(a.fp, "21rn31hrE154") == 0);
    approve_text(&a, 1000, s); CHECK(strcmp(s, "?  121rn31") == 0);
    approve_text(&a, 2999, s); CHECK(strcmp(s, "?  121rn31") == 0);
    approve_text(&a, 3000, s); CHECK(strcmp(s, "?  2hrE154") == 0);
    approve_text(&a, 5000, s); CHECK(strcmp(s, "?  121rn31") == 0);
    CHECK(approve_key(&a, MOD_KEY_A, 1999) == APPROVE_WAIT && a.active);       /* ilk 1 sn sayılmaz */
    CHECK(approve_key(&a, MOD_KEY_L, 1500) == APPROVE_WAIT && a.active);
    CHECK(approve_key(&a, MOD_KEY_A_LONG, 2500) == APPROVE_WAIT && a.active);  /* yalnız kısa A ve kısa L */
    CHECK(approve_key(&a, 0, 2500) == APPROVE_WAIT && a.active);               /* M ve öbürleri */
    approve_key_down(&a, 2000);                                                /* basış anı bekleme bitince (inceleme 3.4-2) */
    CHECK(approve_key(&a, MOD_KEY_A, 2000) == APPROVE_YES && !a.active);
    CHECK(approve_key(&a, MOD_KEY_A, 2100) == APPROVE_WAIT);                   /* bitti: ikinci basış bir şey yapmaz */
    appr_open(&a, "21rn31hrE154", 1000);
    CHECK(approve_key(&a, MOD_KEY_L, 2000) == APPROVE_NO && !a.active);
    appr_open(&a, "21rn31hrE154", 1000);
    CHECK(approve_tick(&a, 1000 + APPROVE_TIMEOUT_MS) == APPROVE_WAIT && a.active);   /* tam sınır */
    CHECK(approve_tick(&a, 1001 + APPROVE_TIMEOUT_MS) == APPROVE_NO && !a.active);
    appr_open(&a, "21rn31hrE154", 0xFFFFF000u);                                   /* 32 bit ms sayacı taşar */
    CHECK(approve_tick(&a, 0xFFFFF000u + APPROVE_TIMEOUT_MS) == APPROVE_WAIT);
    approve_text(&a, 0x00000700u, s); CHECK(s[3] == '1');                            /* geçen 0x1700 = 5888 ms: sayfa 1 */
    CHECK(approve_tick(&a, 0xFFFFF001u + APPROVE_TIMEOUT_MS) == APPROVE_NO);
    appr_open(&a, "21rn", 0); approve_text(&a, 2000, s); CHECK(strcmp(s, "?  2      ") == 0);   /* kısa giriş boşlukla */
    CHECK(APPROVE_TIMEOUT_MS == 30000u && APPROVE_ARM_MS == 1000u && APPROVE_PAGE_MS == 2000u && APPROVE_COOL_MS == 60000u);
    /* M2: ekran yeniden görünür olunca (eşleşme ekranının arkasından çıkınca) 1 sn bekleme yeniden başlar; 30 sn ilk açılıştan */
    appr_open(&a, "21rn31hrE154", 1000);
    CHECK(a.armAt == 1000);
    approve_arm(&a, 20000);
    CHECK(a.since == 1000 && a.armAt == 20000);
    CHECK(approve_key(&a, MOD_KEY_A, 20999) == APPROVE_WAIT && a.active);
    CHECK(approve_key(&a, MOD_KEY_L, 20500) == APPROVE_WAIT && a.active);
    approve_key_down(&a, 21000);
    CHECK(approve_key(&a, MOD_KEY_A, 21000) == APPROVE_YES && !a.active);
    appr_open(&a, "21rn31hrE154", 1000);
    approve_arm(&a, 1000 + APPROVE_TIMEOUT_MS - 10u);
    CHECK(approve_tick(&a, 1001 + APPROVE_TIMEOUT_MS) == APPROVE_NO);              /* yeniden kurmak süreyi uzatmaz */
    Approve z = { 0 };
    approve_arm(&z, 5); CHECK(!z.active && z.armAt == 0 && !z.shown);                          /* etkin değilken bir şey yapmaz */
    appr_open(&a, "21rn31hrE154", 0xFFFFFF00u); approve_arm(&a, 0xFFFFFFF0u);  /* taşma */
    CHECK(approve_key(&a, MOD_KEY_A, 0x000003D7u) == APPROVE_WAIT);              /* geçen 999 ms */
    approve_key_down(&a, 0x000003D8u);
    CHECK(approve_key(&a, MOD_KEY_A, 0x000003D8u) == APPROVE_YES);
    /* İnceleme 3.4-1: bütün süre karşılaştırmaları işaretli farkla. now, armAt / since / coolAt'tan küçükse (çağıranın
       zaman sırası bozuk) süre geçmemiş sayılır: bekleme kapısı kapalı, zaman aşımı yok, soğuma sürüyor. */
    appr_open(&a, "21rn31hrE154", 5000);
    CHECK(approve_key(&a, MOD_KEY_A, 4999) == APPROVE_WAIT && a.active);       /* armAt - 1: kurulmadı */
    CHECK(approve_key(&a, MOD_KEY_L, 4999) == APPROVE_WAIT && a.active);
    CHECK(approve_tick(&a, 4999) == APPROVE_WAIT && a.active);                 /* since - 1: zaman aşımı değil */
    approve_text(&a, 4999, s); CHECK(strcmp(s, "?  121rn31") == 0);             /* since - 1: sayfa 1 */
    appr_open(&a, "21rn31hrE154", 0x00000010u); approve_arm(&a, 0x00000020u);   /* taşmanın öbür yanı: now 0x30 ms geride */
    CHECK(approve_key(&a, MOD_KEY_A, 0xFFFFFFF0u) == APPROVE_WAIT && a.active);
    CHECK(approve_key(&a, MOD_KEY_L, 0xFFFFFFF0u) == APPROVE_WAIT && a.active);
    CHECK(approve_tick(&a, 0xFFFFFFF0u) == APPROVE_WAIT && a.active);
    CHECK(approve_key(&a, MOD_KEY_L, 0x00000020u + APPROVE_ARM_MS) == APPROVE_NO);  /* taşmadan sonra sayaç ilerleyince çalışır */
    CHECK(!approve_open_ok(&a, 0x00000020u + APPROVE_ARM_MS - 1u));                 /* coolAt - 1: soğuma sürüyor */
    CHECK(!approve_open_ok(&a, 0xFFFFFFF0u));                                        /* taşmanın öbür yanı: soğuma sürüyor */
    CHECK(approve_open_ok(&a, 0x00000020u + APPROVE_ARM_MS + APPROVE_COOL_MS));
    /* M2: onay ekranı görünürken basılı olan A bozuk sayılır (main.c: keys.spoiled |= b, alarm susturmadaki gibi). Ekrandan
       0,3 sn önce basılmış, 1,5 sn sonra (uzun eşiğin altında) bırakılmış A, bırakışta KE_A üretmez. */
    for (int spoil = 0; spoil < 2; spoil++)
    {
        Keys k;
        KeyEvent ev[6];
        int ne, gotA = 0;
        keys_init(&k, 0);
        keys_step(&k, KEY_ALARM, 100, ev, 6);                                      /* A basıldı */
        keys_step(&k, KEY_ALARM, 400, ev, 6);                                      /* onay ekranı görünür oldu */
        if (spoil) k.spoiled |= KEY_ALARM;
        ne = keys_step(&k, 0, 1900, ev, 6);                                        /* bırakıldı */
        for (int i = 0; i < ne; i++) gotA |= ev[i] == KE_A;
        CHECK(gotA == !spoil);                                                     /* bozmadan KE_A gelirdi: test boş değil */
        keys_step(&k, KEY_ALARM, 3000, ev, 6);                                     /* sonraki yeni basış yine sayılır */
        ne = keys_step(&k, 0, 3200, ev, 6);
        gotA = 0;
        for (int i = 0; i < ne; i++) gotA |= ev[i] == KE_A;
        CHECK(gotA);
    }
    /* İnceleme 3.4-2: kısa A yalnız basış anı (KE_A_DOWN -> approve_key_down) bekleme bittikten sonraysa onaylar. Beklemede
       başlayıp bekleme bitince bırakılan A onay değildir: kullanıcı ekranı görmeden başlamış bir basış. */
    appr_open(&a, "21rn31hrE154", 1000);
    CHECK(a.downOk == 0);
    approve_key_down(&a, 1999);                                                /* bekleme bitmeden basıldı */
    CHECK(approve_key(&a, MOD_KEY_A, 2100) == APPROVE_WAIT && a.active);       /* bekleme bitince bırakıldı: onay değil */
    approve_key_down(&a, 2000);                                                /* yeni basış, tam 1 sn: sayılır */
    CHECK(approve_key(&a, MOD_KEY_A, 2200) == APPROVE_YES && !a.active);
    appr_open(&a, "21rn31hrE154", 1000);
    CHECK(approve_key(&a, MOD_KEY_A, 5000) == APPROVE_WAIT && a.active);       /* basış anı hiç görülmedi (susturma, birlikte basış) */
    approve_key_down(&a, 3000);
    approve_arm(&a, 3500);                                                     /* basılıyken ekran yeniden görünür oldu */
    CHECK(approve_key(&a, MOD_KEY_A, 4600) == APPROVE_WAIT && a.active);       /* eski basış sayılmaz */
    approve_key_down(&a, 4500);
    CHECK(approve_key(&a, MOD_KEY_A, 4600) == APPROVE_YES);
    appr_open(&a, "21rn31hrE154", 5000);
    approve_key_down(&a, 4999);                                                /* armAt - 1 (zaman sırası bozuk): sayılmaz */
    CHECK(approve_key(&a, MOD_KEY_A, 6500) == APPROVE_WAIT && a.active);
    appr_open(&a, "21rn31hrE154", 1000);
    approve_key_down(&a, 2500);
    CHECK(approve_key(&a, MOD_KEY_A_LONG, 4500) == APPROVE_WAIT && a.active);  /* uzun A onaylamaz */
    appr_open(&a, "21rn31hrE154", 0xFFFFFF00u);                            /* taşma: armAt + 1000 = 0x2E8 */
    approve_key_down(&a, 0x000002E7u);
    CHECK(approve_key(&a, MOD_KEY_A, 0x00000400u) == APPROVE_WAIT && a.active);
    approve_key_down(&a, 0x000002E8u);
    CHECK(approve_key(&a, MOD_KEY_A, 0x00000400u) == APPROVE_YES);
    appr_open(&a, "21rn31hrE154", 0x00000010u);                            /* taşmanın öbür yanında basış: sayılmaz */
    approve_key_down(&a, 0xFFFFFFF0u);
    CHECK(approve_key(&a, MOD_KEY_A, 0x00000010u + APPROVE_ARM_MS) == APPROVE_WAIT && a.active);
    Approve z2 = { 0 };
    approve_key_down(&z2, 5000); CHECK(!z2.active && z2.downOk == 0);          /* etkin değilken bir şey yapmaz */
    /* Tuş çözücüyle uçtan uca, main.c'nin Görev 3.11 bağlantısıyla aynı yol (appr_feed). Ekran 1000'de açılır, A tek başına. */
    {
        Keys k;
        keys_init(&k, 0);
        appr_open(&a, "21rn31hrE154", 1000);
        CHECK(appr_feed(&k, &a, KEY_ALARM, 1900) == APPROVE_WAIT);              /* beklemede basıldı */
        CHECK(appr_feed(&k, &a, 0, 2050) == APPROVE_WAIT && a.active);          /* bekleme bitince bırakıldı (KE_A geldi): onay yok */
        CHECK(appr_feed(&k, &a, KEY_ALARM, 2100) == APPROVE_WAIT);              /* bekleme bittikten sonra yeni basış */
        CHECK(appr_feed(&k, &a, 0, 2300) == APPROVE_YES && !a.active);          /* kısa bırakış: onay */
        appr_open(&a, "21rn31hrE154", 5000);
        CHECK(appr_feed(&k, &a, KEY_ALARM, 6100) == APPROVE_WAIT);
        CHECK(appr_feed(&k, &a, KEY_ALARM, 6100 + KEY_LONG_MS) == APPROVE_WAIT && a.active);   /* uzun eşik: KE_A_LONG */
        CHECK(appr_feed(&k, &a, 0, 8500) == APPROVE_WAIT && a.active);          /* uzun basışın bırakışı KE_A vermez */
        CHECK(appr_feed(&k, &a, KEY_ALARM, 8700) == APPROVE_WAIT);
        CHECK(appr_feed(&k, &a, 0, 8800) == APPROVE_YES);                       /* ardından kısa A yine onaylar */
    }
    /* S6: kısa L'den sonra 60 sn açık bilet yok (onay ekranı sağanağı); zaman aşımı ve kısa A bekleme başlatmaz */
    Approve cd = { 0 };
    CHECK(approve_open_ok(&cd, 0) && approve_open_ok(&cd, 0xFFFFFFFFu));
    appr_open(&cd, "21rn31hrE154", 1000);
    CHECK(approve_key(&cd, MOD_KEY_L, 2000) == APPROVE_NO);
    CHECK(!approve_open_ok(&cd, 2000) && !approve_open_ok(&cd, 1999u + APPROVE_COOL_MS));
    CHECK(approve_open_ok(&cd, 2000u + APPROVE_COOL_MS));
    CHECK(approve_open_ok(&cd, 2000));                                              /* bekleme bitti, sayaç geri gelse de yeniden başlamaz */
    appr_open(&cd, "21rn31hrE154", 5000);
    CHECK(approve_tick(&cd, 5001u + APPROVE_TIMEOUT_MS) == APPROVE_NO && approve_open_ok(&cd, 5002u + APPROVE_TIMEOUT_MS));
    appr_open(&cd, "21rn31hrE154", 5000);
    approve_key_down(&cd, 6000);
    CHECK(approve_key(&cd, MOD_KEY_A, 6000) == APPROVE_YES && approve_open_ok(&cd, 6001));
    appr_open(&cd, "21rn31hrE154", 0xFFFFF000u);                                /* taşma */
    CHECK(approve_key(&cd, MOD_KEY_L, 0xFFFFF3E8u) == APPROVE_NO);
    CHECK(!approve_open_ok(&cd, 0x00000100u) && approve_open_ok(&cd, 0xFFFFF3E8u + APPROVE_COOL_MS));
    /* Düzeltme 2: süresi dolmuş soğumayı ana döngünün her turda çağırdığı approve_tick siler (onay etkin olmasa da). Yoksa
       işaretli fark 2^31 ms (~24,9 gün) sonra negatife döner ve sonraki ~24,9 gün her açık bilet "ERR Y BUSY" alırdı. */
    Approve lc = { 0 };
    appr_open(&lc, "21rn31hrE154", 1000);
    CHECK(approve_key(&lc, MOD_KEY_L, 2000) == APPROVE_NO && lc.cool);          /* coolAt = 2000 */
    CHECK(approve_tick(&lc, 2000u + APPROVE_COOL_MS / 2u) == APPROVE_WAIT && lc.cool);
    CHECK(approve_tick(&lc, 1999u + APPROVE_COOL_MS) == APPROVE_WAIT && lc.cool);   /* pencere içinde silinmez */
    CHECK(!approve_open_ok(&lc, 1999u + APPROVE_COOL_MS));                       /* pencere içinde hâlâ ret */
    CHECK(approve_tick(&lc, 2000u + APPROVE_COOL_MS + 5u) == APPROVE_WAIT && !lc.cool);   /* 60 sn'den hemen sonra silinir */
    CHECK(approve_open_ok(&lc, 2000u + 0x80000000u));                            /* 2^31 ms sonra bilet: kabul */
    CHECK(approve_open_ok(&lc, 2000u + 0xF0000000u));
    appr_open(&lc, "21rn31hrE154", 0xFFFFFA00u);                             /* taşma: coolAt = 0xFFFFFF00 */
    CHECK(approve_key(&lc, MOD_KEY_L, 0xFFFFFF00u) == APPROVE_NO);
    CHECK(approve_tick(&lc, 0xFFFFFF00u + APPROVE_COOL_MS - 1u) == APPROVE_WAIT && lc.cool);
    CHECK(approve_tick(&lc, 0xFFFFFF00u + APPROVE_COOL_MS) == APPROVE_WAIT && !lc.cool);
    CHECK(approve_open_ok(&lc, 0xFFFFFF00u + 0x80000001u));
    appr_open(&lc, "21rn31hrE154", 5000);                                    /* etkinken de: zaman aşımıyla birlikte siler */
    lc.cool = 1; lc.coolAt = 1000;
    CHECK(approve_tick(&lc, 1000u + APPROVE_COOL_MS) == APPROVE_NO && !lc.active && !lc.cool);
        /* Düzeltme 1 (inceleme 3.11-1): bekleme ekranın camda ilk çizildiği anda başlar, onay durumuna girildiği anda değil.
       Çizimden önce (approve_arm'dan önce) hiçbir tuş sayılmaz: ana döngü 'Y' 'F' ile çizim arasında takılırsa (bozuk imzalı
       'U' bileti 1-3 sn, yavaş modül), o sırada eski yüz için başlamış A, çizimden sonra bırakılınca onay sayılmasın. */
    approve_start(&a, "21rn31hrE154", 1000);
    CHECK(a.active && !a.shown);                                               /* henüz camda değil */
    approve_key_down(&a, 5000);
    CHECK(a.downOk == 0);                                                      /* çizimden önceki basış sayılmaz */
    CHECK(approve_key(&a, MOD_KEY_A, 5100) == APPROVE_WAIT && a.active);
    CHECK(approve_key(&a, MOD_KEY_L, 5100) == APPROVE_WAIT && a.active);       /* görmediği ekranı iptal de edemez */
    CHECK(approve_tick(&a, 1001 + APPROVE_TIMEOUT_MS) == APPROVE_NO);          /* 30 sn yine açılıştan */
    approve_start(&a, "21rn31hrE154", 1000);
    approve_arm(&a, 4000);                                                     /* takılmadan sonra ilk çizim */
    CHECK(a.shown && a.armAt == 4000 && a.since == 1000);
    approve_key_down(&a, 4010);
    CHECK(approve_key(&a, MOD_KEY_A, 4600) == APPROVE_WAIT && a.active);       /* çizimden 1 sn içinde: onay yok */
    approve_key_down(&a, 5000);
    CHECK(approve_key(&a, MOD_KEY_A, 5100) == APPROVE_YES);
    /* gizlenince (eşleşme ekranı üstüne çizildi) basış sayılmaz; yeniden çizimle bekleme baştan */
    appr_open(&a, "21rn31hrE154", 1000);
    approve_key_down(&a, 2500);
    CHECK(a.downOk);
    approve_hide(&a);
    CHECK(a.active && !a.shown && a.downOk == 0);
    CHECK(approve_key(&a, MOD_KEY_A, 2600) == APPROVE_WAIT && a.active);
    approve_key_down(&a, 3000); CHECK(a.downOk == 0);                          /* gizliyken */
    CHECK(approve_key(&a, MOD_KEY_L, 3000) == APPROVE_WAIT && a.active);
    approve_arm(&a, 3200);
    approve_key_down(&a, 4199); CHECK(a.downOk == 0);
    approve_key_down(&a, 4200);
    CHECK(approve_key(&a, MOD_KEY_A, 4300) == APPROVE_YES);
    appr_open(&a, "21rn31hrE154", 1000);
    approve_start(&a, "21rn31hrE154", 9000);                                   /* yeni onay: yeniden çizilmeden sayılmaz */
    CHECK(!a.shown);
    Approve zh = { 0 };
    approve_hide(&zh); CHECK(!zh.active && !zh.shown);
    /* Tuş çözücüyle uçtan uca: A ana döngü takılırken basıldı (keys_step görmedi), çizimde basılıydı (main.c bozar) */
    for (int early = 0; early < 2; early++)
    {
        Keys k;
        keys_init(&k, 0);
        approve_start(&a, "21rn31hrE154", 1000);
        if (early) approve_arm(&a, 1000);                                      /* eski yol: durum açılınca kurulur (açık) */
        else { approve_arm(&a, 4000); k.spoiled |= KEY_ALARM; }                /* çizimden sonra kurulur, basılı A bozulur */
        CHECK(appr_feed(&k, &a, KEY_ALARM, 4010) == APPROVE_WAIT);              /* takılma bitti: basış ilk kez görüldü */
        CHECK(appr_feed(&k, &a, 0, 4600) == (early ? APPROVE_YES : APPROVE_WAIT));   /* eski yolda onay sayılırdı: test boş değil */
        if (!early)
        {
            CHECK(a.active);
            CHECK(appr_feed(&k, &a, KEY_ALARM, 5100) == APPROVE_WAIT);          /* ekranı gördükten sonra yeni basış */
            CHECK(appr_feed(&k, &a, 0, 5300) == APPROVE_YES);
        }
    }
/* alfabe: her karakter ana satırın 6 hanesinde (4-9) aynı segmentleri yakar, 16'sı birbirinden ayrı */
    for (int i = 0; i < 16; i++)
    {
        char c = MOD_FP_ALPHA[i];
        uint8_t s5 = disp_segments(5, c);
        CHECK(s5 != 0);
        for (int p = 4; p <= 9; p++) CHECK(disp_segments(p, c) == s5);
        for (int j = 0; j < i; j++) CHECK(disp_segments(4, MOD_FP_ALPHA[j]) != disp_segments(4, c));
    }
    CHECK(disp_segments(0, '?') == 0x53 && disp_segments(3, '1') == 0x06 && disp_segments(3, '2') == 0x5B);
}

/* dev23: kısa L'den sonraki 60 sn engelin kalan saniyesi ("ERR Y BUSY <sn>") */
static void test_cool_left(void)
{
    Approve a = { 0 };
    CHECK(approve_cool_left(&a, 1000u) == 0);                          /* L basılmadı */
    appr_open(&a, "21rn31hrE154", 1500u);
    CHECK(approve_key(&a, MOD_KEY_L, 2500u) == APPROVE_NO && a.cool && a.coolAt == 2500u);
    CHECK(approve_cool_left(&a, 2500u) == 60 && approve_cool_left(&a, 2501u) == 60);
    CHECK(approve_cool_left(&a, 3500u) == 59 && approve_cool_left(&a, 20000u) == 43);
    CHECK(approve_cool_left(&a, 2500u + 59999u) == 1);
    CHECK(approve_cool_left(&a, 2500u + 60000u) == 0);                 /* engel bitti */
    CHECK(approve_cool_left(&a, 2400u) == 60);                         /* saat geri gitti: bütün süre */
    CHECK(!approve_open_ok(&a, 20000u) && approve_cool_left(&a, 20000u) == 43);   /* ikisi aynı engeli görür */
    CHECK(approve_open_ok(&a, 2500u + 60000u) && approve_cool_left(&a, 2500u + 60000u) == 0 && !a.cool);
}

/* dev14: Ollee'ye dönüş (geri dönüş bileti) kişisel veriyi saatte bırakmamalı. Bootloader'ın tam silmesi depo ev
   sayfasını (0xBF) kapsamaz; bu yüzden plan depoyu çekirdeğe sildirir. Çekirdek bileti depoya ve modüllere dokunmaz. */
static void test_ota_plan(void)
{
    OtaPlan r = ota_plan(TICKET_F_RESTORE), k = ota_plan(0);
    CHECK(r.pages == OTA_PAGES_ALL && r.wipe_store == 1);
    CHECK(k.pages == OTA_PAGES_KERNEL && k.wipe_store == 0);
    CHECK(ota_plan(TICKET_F_RESTORE | 0x80u).wipe_store == 1);              /* öbür bayrak bitleri karar vermez */
    CHECK(ota_plan(0x02u).wipe_store == 0 && ota_plan(0x02u).pages == OTA_PAGES_KERNEL);
    /* bootloader aralığı: sayfa 7..0xBE; ev sayfası dışarıda kalır (dev13'teki hata), geçici içeride */
    CHECK(ota_erases_page(r, OTA_FIRST_PAGE) && !ota_erases_page(r, OTA_FIRST_PAGE - 1u));
    CHECK(ota_erases_page(r, STORE_PG_TEMP));
    CHECK(!ota_erases_page(r, STORE_PG_HOME));
    /* geri dönüşte her depo sayfası ya bootloader'ca ya çekirdekçe silinir */
    for (uint32_t pg = STORE_PG_TEMP; pg <= STORE_PG_HOME; pg++) CHECK(ota_erases_page(r, pg) || r.wipe_store);
    /* bütün alan 0x080C0000'a (yasak bölge) varmaz */
    CHECK(OTA_FIRST_PAGE + OTA_PAGES_ALL <= 0xC0u);
    /* çekirdek bileti: modül yuvaları (0x08028000 = sayfa 0x28) ve depo silinmez */
    CHECK(!ota_erases_page(k, 0x28u) && ota_erases_page(k, 0x26u));
    CHECK(!ota_erases_page(k, STORE_PG_TEMP) && !ota_erases_page(k, STORE_PG_HOME));
}

/* ---- eşleşmiş cihaz kayıtları (core/peers.h): depo 0x10..0x13, 44 bayt, en eskinin yerine yazma ---- */
static void peer_mk(uint8_t id[8], uint8_t k[32], int n) { for (int i = 0; i < 8; i++) id[i] = (uint8_t) (n * 16 + i); for (int i = 0; i < 32; i++) k[i] = (uint8_t) (n * 37 + i); }
static uint32_t peer_seq_at(int slot)                     /* -1: kayıt yok ya da 44 bayt değil */
{
    uint8_t r[STORE_MAX];
    if (store_get((uint8_t) (PEER_KEY0 + slot), r, sizeof r) != PEER_REC) return 0xFFFFFFFFu;
    return (uint32_t) r[40] | (uint32_t) r[41] << 8 | (uint32_t) r[42] << 16 | (uint32_t) r[43] << 24;
}
static int peer_id_at(int slot, int n)                    /* yuvada n. cihazın kaydı mı (ID ve K) */
{
    uint8_t r[STORE_MAX], id[8], k[32];
    peer_mk(id, k, n);
    return store_get((uint8_t) (PEER_KEY0 + slot), r, sizeof r) == PEER_REC && !memcmp(r, id, 8) && !memcmp(r + 8, k, 32);
}
static void test_peers(void)
{
    /* saf seçim */
    uint8_t u0[4] = { 0, 0, 0, 0 }, u2[4] = { 1, 1, 0, 0 }, u3[4] = { 1, 0, 1, 1 }, uf[4] = { 1, 1, 1, 1 };
    uint32_t s0[4] = { 0, 0, 0, 0 }, sf[4] = { 5, 3, 9, 7 }, st[4] = { 8, 2, 2, 9 }, sw[4] = { 1, 0xFFFFFFF0u, 6, 4 };
    CHECK(peer_pick(u0, s0) == 0);                            /* boş: ilk yuva */
    CHECK(peer_pick(u2, sf) == 2);                            /* ilk boş yuva, sıraya bakılmaz */
    CHECK(peer_pick(u3, sf) == 1);
    CHECK(peer_pick(uf, sf) == 1);                            /* dolu: en düşük sıralı */
    CHECK(peer_pick(uf, st) == 1);                            /* eşitse küçük numaralı */
    CHECK(peer_pick(uf, sw) == 0);

    memset(fl, 0xFF, sizeof fl); fl_budget = -1; fl_dead = 0; fl_illegal = 0;
    CHECK(store_init(&FL) == 0);
    CHECK(store_put(1, "ayar", 4) == 0 && store_put(PEER_KEY0 + PEER_SLOTS, "x", 1) == 0);   /* komşu anahtarlar: dokunulmamalı */
    uint8_t id[8][8], k[8][32], out[32], r[STORE_MAX];
    for (int n = 0; n < 8; n++) peer_mk(id[n], k[n], n + 1);

    /* boş depo: ilk yuva, sıra 1, uyarı yok */
    CHECK(peer_count() == 0 && peer_replace_slot() == -1);
    memset(out, 0xAA, sizeof out);
    CHECK(peer_find(id[0], out) == 0);
    for (int i = 0; i < 32; i++) CHECK(out[i] == 0xAA);       /* bulunamadı: çıktıya dokunulmaz */
    CHECK(peer_add(id[0], k[0]) == 1);
    CHECK(store_get(PEER_KEY0, r, sizeof r) == PEER_REC && !memcmp(r, id[0], 8) && !memcmp(r + 8, k[0], 32));
    CHECK(peer_seq_at(0) == 1 && peer_count() == 1 && peer_replace_slot() == -1);

    /* dört kayıt */
    CHECK(peer_add(id[1], k[1]) == 1 && peer_add(id[2], k[2]) == 1 && peer_add(id[3], k[3]) == 1);
    CHECK(peer_count() == 4);
    for (int s = 0; s < 4; s++) CHECK(peer_id_at(s, s + 1) && peer_seq_at(s) == (uint32_t) s + 1);
    CHECK(peer_replace_slot() == 0);                          /* en düşük sıralı: yuva 0 (ekranda 1) */

    /* peer_find: bilinen ID'de K, bilinmeyende 0 ve çıktı aynı */
    memset(out, 0, sizeof out);
    CHECK(peer_find(id[2], out) == 1 && !memcmp(out, k[2], 32));
    memset(out, 0xAA, sizeof out);
    CHECK(peer_find(id[6], out) == 0);
    for (int i = 0; i < 32; i++) CHECK(out[i] == 0xAA);

    /* K X: yalnız o kayıt; boşalan yuva doldurulur, sıra en büyük + 1 */
    CHECK(peer_forget(id[1]) == 1);
    CHECK(store_get(PEER_KEY0 + 1, r, sizeof r) == -1 && peer_count() == 3 && peer_replace_slot() == -1);
    CHECK(peer_id_at(0, 1) && peer_id_at(2, 3) && peer_id_at(3, 4));
    CHECK(peer_find(id[1], out) == 0 && peer_find(id[0], out) == 1 && peer_find(id[3], out) == 1);
    CHECK(peer_forget(id[1]) == 1);                           /* zaten yok: yine 1, başka kayıt değişmez */
    CHECK(peer_count() == 3);
    CHECK(peer_add(id[4], k[4]) == 1);                        /* boş yuva 1'e, sıra 5 */
    CHECK(peer_id_at(1, 5) && peer_seq_at(1) == 5);
    /* sıralar: 1, 5, 3, 4 -> yerine yazılacak yuva 0 */
    CHECK(peer_replace_slot() == 0);
    CHECK(peer_add(id[5], k[5]) == 1);
    CHECK(peer_id_at(0, 6) && peer_seq_at(0) == 6 && peer_find(id[0], out) == 0);
    /* sıralar: 6, 5, 3, 4 -> dört dolu kayıtta beşinci eşleşme en düşük sıralıyı (yuva 2) değiştirir, gösterilen yuva o */
    int shown = peer_replace_slot();
    CHECK(shown == 2);
    CHECK(peer_add(id[6], k[6]) == 1);
    CHECK(peer_id_at(shown, 7) && peer_seq_at(shown) == 7);
    CHECK(peer_find(id[2], out) == 0);                        /* eski kayıt gitti */
    CHECK(peer_id_at(0, 6) && peer_id_at(1, 5) && peer_id_at(3, 4) && peer_count() == 4);   /* ötekiler aynı */

    /* başka uzunluktaki kayıt boş yuva sayılır */
    CHECK(store_put(PEER_KEY0 + 3, "kisa", 4) == 0);
    CHECK(peer_count() == 3 && peer_replace_slot() == -1 && peer_find(id[3], out) == 0);
    CHECK(peer_add(id[7], k[7]) == 1 && peer_id_at(3, 8) && peer_seq_at(3) == 8);

    /* bütün cihazları unut: dört kayıt silinir, komşu anahtarlar kalır */
    CHECK(peer_forget_all() == 1);
    CHECK(peer_count() == 0);
    for (int s = 0; s < 4; s++) CHECK(store_get((uint8_t) (PEER_KEY0 + s), r, sizeof r) == -1);
    for (int n = 0; n < 8; n++) CHECK(peer_find(id[n], out) == 0);
    CHECK(store_get(1, r, sizeof r) == 4 && !memcmp(r, "ayar", 4));
    CHECK(store_get(PEER_KEY0 + PEER_SLOTS, r, sizeof r) == 1 && r[0] == 'x');
    CHECK(peer_forget_all() == 1);                            /* boşken de */
    CHECK(peer_add(id[0], k[0]) == 1 && peer_seq_at(0) == 1); /* sıra baştan */

    /* yeniden açılışta kayıtlar kalır */
    CHECK(store_init(&FL) == 0);
    memset(out, 0, sizeof out);
    CHECK(peer_find(id[0], out) == 1 && !memcmp(out, k[0], 32) && peer_count() == 1);
    CHECK(fl_illegal == 0);
}

/* dev17: oturumsuz bağlantı kuralları, yayın onarımı, LAP, tanı satırı (core/linkguard.h) */
static int lg_run(LinkGuard *g, int n, int conn, int sec, int win, int pair)   /* n saniye; ilk kesmenin saniyesi (1..n) ya da 0 */
{
    for (int i = 1; i <= n; i++) if (lg_unsec_second(g, conn, sec, win, pair)) return i;
    return 0;
}
static const uint8_t LG_A0[6] = { 0 }, LG_A1[6] = { 0xC3, 0xA1, 0x0F, 0x5E, 0x7B, 0x02 };   /* tanı satırının adresi (en anlamlı bayt önce) */
static void test_linkguard(void)
{
    LinkGuard g; char r[LG_FMT_MAX];
    lg_init(&g);
    /* pencere kapalı: 90 sn (dev16 ile aynı) */
    CHECK(lg_run(&g, 89, 1, 0, 0, 0) == 0 && g.rule == LG_RULE_UNSEC && g.secs == 89);
    CHECK(lg_unsec_second(&g, 1, 0, 0, 0) == LG_CUT_UNSEC && g.secs == 0 && g.cuts == 1 && g.lastCut == LG_CUT_UNSEC);
    CHECK(lg_run(&g, 90, 1, 0, 0, 0) == 90 && g.cuts == 2);   /* kopma olayı gelmeden süren bağlantı: yeniden 90 sn */
    /* pencere açık, deneme yok: 20 sn */
    lg_init(&g);
    CHECK(lg_run(&g, 19, 1, 0, 1, 0) == 0);
    CHECK(lg_unsec_second(&g, 1, 0, 1, 0) == LG_CUT_WINDOW && g.lastCut == LG_CUT_WINDOW && g.cuts == 1);
    /* 90 sn kuralında 85. saniyede pencere açıldı: 20 sn pencerenin açıldığı andan */
    lg_init(&g);
    CHECK(lg_run(&g, 85, 1, 0, 0, 0) == 0 && lg_run(&g, 20, 1, 0, 1, 0) == 20 && g.lastCut == LG_CUT_WINDOW);
    /* deneme sürerken tutulur; pencerenin kendi sınırı (120 sn) da aşılsa bekçi kesmez */
    lg_init(&g);
    CHECK(lg_run(&g, 10, 1, 0, 1, 0) == 0 && lg_run(&g, 500, 1, 0, 1, 1) == 0 && g.rule == LG_RULE_HOLD && g.secs == 0 && g.cuts == 0);
    /* deneme başarısız bitti, pencere kapandı: 90 sn baştan */
    CHECK(lg_run(&g, 90, 1, 0, 0, 0) == 90 && g.lastCut == LG_CUT_UNSEC);
    /* deneme bitti ama pencere hâlâ açık: 20 sn baştan */
    lg_init(&g);
    CHECK(lg_run(&g, 15, 1, 0, 1, 0) == 0 && lg_run(&g, 30, 1, 0, 1, 1) == 0 && lg_run(&g, 20, 1, 0, 1, 0) == 20);
    /* oturum ya da bağlantı yok: sayaç işlemez ve sıfırlanır */
    lg_init(&g);
    CHECK(lg_run(&g, 1000, 1, 1, 0, 0) == 0 && lg_run(&g, 1000, 1, 1, 1, 0) == 0 && lg_run(&g, 1000, 0, 0, 1, 0) == 0 && g.cuts == 0);
    CHECK(lg_run(&g, 15, 1, 0, 1, 0) == 0 && lg_run(&g, 1, 1, 1, 1, 0) == 0 && g.secs == 0 && lg_run(&g, 20, 1, 0, 1, 0) == 20);   /* oturum açıldı, kapandı */
    lg_init(&g);
    CHECK(lg_run(&g, 15, 1, 0, 1, 0) == 0 && lg_run(&g, 1, 0, 0, 1, 0) == 0 && lg_run(&g, 20, 1, 0, 1, 0) == 20);                  /* kopup yeniden bağlandı */
    /* aynı saniyede kopma + yeni bağlantı: bağlanma olayı (lg_new_link) süreyi baştan başlatır */
    lg_init(&g);
    CHECK(lg_run(&g, 15, 1, 0, 1, 0) == 0); lg_new_link(&g);
    CHECK(lg_run(&g, 19, 1, 0, 1, 0) == 0 && lg_unsec_second(&g, 1, 0, 1, 0) == LG_CUT_WINDOW);
    /* sayaç 65535'te durur */
    lg_init(&g); g.cuts = 65534;
    lg_run(&g, 20, 1, 0, 1, 0); lg_run(&g, 20, 1, 0, 1, 0); CHECK(g.cuts == 65535);

    /* yayın onarımı: bağlı değil, radyo açık, düğme yayını yokken 120 sn'de bir */
    lg_init(&g);
    int at = 0;
    for (int i = 1; i <= 400 && !at; i++) if (lg_adv_second(&g, 0, 0, 0)) at = i;
    CHECK(at == (int) LG_ADV_REPAIR_SECS);
    at = 0;
    for (int i = 1; i <= 400 && !at; i++) if (lg_adv_second(&g, 0, 0, 0)) at = i;
    CHECK(at == (int) LG_ADV_REPAIR_SECS);                    /* sonraki de 120 sn sonra */
    int any = 0;
    for (int i = 0; i < 1000; i++) any |= lg_adv_second(&g, 1, 0, 0) | lg_adv_second(&g, 0, 1, 0) | lg_adv_second(&g, 0, 0, 3);
    CHECK(!any && g.advSecs == 0);                            /* bağlıyken, radyo kapalıyken, düğme yayınında hiç */
    for (int i = 0; i < 100; i++) lg_adv_second(&g, 0, 0, 0);
    lg_adv_second(&g, 0, 0, 2);                               /* düğme yayını araya girdi: süre baştan */
    at = 0;
    for (int i = 1; i <= 400 && !at; i++) if (lg_adv_second(&g, 0, 0, 0)) at = i;
    CHECK(at == (int) LG_ADV_REPAIR_SECS);
    /* onarımın sonucu: bayrakla denetleyici uyuştu mu */
    lg_init(&g);
    lg_adv_result(&g, 1, 0, 0); CHECK(g.repairs == 1 && g.repairOdd == 0);           /* yayındaydı, yeniden kuruldu */
    lg_adv_result(&g, 0, 0x0C, 0); CHECK(g.repairs == 2 && g.repairOdd == 0);        /* bayrak 0, denetleyici de yayında değil */
    lg_adv_result(&g, 1, 0x0C, 0); CHECK(g.repairs == 3 && g.repairOdd == 1 && g.lastNd == 0x0C && g.lastSd == 0);   /* takılı yayın */
    lg_adv_result(&g, 0, 0, 0); CHECK(g.repairOdd == 2);                             /* bayrak 0 iken denetleyici yayındaydı */
    lg_adv_result(&g, 1, 0, 0x0C); CHECK(g.repairOdd == 3 && g.lastNd == 0 && g.lastSd == 0x0C);   /* kurulamadı (bağlanma olayı kaçmış olabilir) */

    /* LAP: oturumla hep, oturumsuz saniyede bir, bağlantı yokken ya da Bluetooth kapalıyken hiç */
    int on = 0, off = 0;
    for (int s = 0; s < 60; s++) { CHECK(lg_lap(1, 1, 1, s) == 1 && lg_lap(1, 0, 0, s) == 0 && lg_lap(0, 1, 1, s) == 0 && lg_lap(0, 1, 0, s) == 0); if (lg_lap(1, 1, 0, s)) on++; else off++; }
    CHECK(on == 30 && off == 30 && lg_lap(1, 1, 0, 1) != lg_lap(1, 1, 0, 2) && lg_lap(1, 1, 0, 59) != lg_lap(1, 1, 0, 0));   /* 59 -> 0'da da değişir */

    /* tanı satırı */
    lg_init(&g);
    CHECK(lg_format(r, &g, 0, 0, 1, 0, LG_A0) == 45 && !strcmp(r, "B|1|00|0|0|0|0|00|00|0|0|0|1|0|0|000000000000"));   /* Bluetooth açılmadan adres 0 */
    lg_run(&g, 20, 1, 0, 1, 0); lg_run(&g, 7, 1, 0, 0, 0);
    lg_adv_result(&g, 1, 0x0C, 0x12);
    lg_drop(&g, 0x13); lg_stray(&g);
    CHECK(lg_format(r, &g, 1, 0, 0, 2, LG_A1) > 0 && !strcmp(r, "B|1|13|2|1|1|1|0C|12|1|7|1|0|2|1|c3a10f5e7b02"));   /* adres: en anlamlı bayt önce, küçük harf, iki noktasız */
    /* son kopma bağlanmada sıfırlanmaz: 'B' yeni bağlantının içinden okununca önceki kopmayı gösterir (inceleme Önemli-1) */
    lg_new_link(&g); lg_run(&g, 1, 1, 1, 0, 0);
    CHECK(lg_format(r, &g, 1, 1, 0, 1, LG_A1) > 0 && !strncmp(r, "B|1|13|", 7));
    lg_drop(&g, 0x08); lg_new_link(&g);
    CHECK(lg_format(r, &g, 1, 1, 0, 1, LG_A1) > 0 && !strncmp(r, "B|1|08|", 7));
    /* bağlantı olaylarının sınıflaması (ikinci tur, inceleme Küçük-10); asıl tutamaç 0x41 */
    CHECK(lg_ev_connect(0, 0x41, 0x42) == LG_EV_MAIN);                /* bağlı değil: yeni bağlantı asıl */
    CHECK(lg_ev_connect(1, 0x41, 0x41) == LG_EV_MAIN);                /* tutamaç yeniden verildi */
    CHECK(lg_ev_connect(1, 0x41, 0x42) == LG_EV_PENDING);             /* bağlıyken ikinci: ble_poll ayırır */
    CHECK(lg_pending(1, 0) == LG_EV_KILL);                            /* asıl yaşıyor: yeni gelen ikinci merkez kesilir */
    CHECK(lg_pending(1, 0x02) == LG_EV_MAIN && lg_pending(0, 0) == LG_EV_MAIN);   /* asıl yok ya da arada koptu: benimse */
    CHECK(lg_ev_disconnect(1, 0x41, 0x41) == LG_EV_MAIN);             /* asıl koptu */
    CHECK(lg_ev_disconnect(1, 0x41, 0x42) == LG_EV_IGNORE);           /* yabancı koptu, asıl sürüyor */
    CHECK(lg_ev_disconnect(0, 0x41, 0x41) == LG_EV_ADV_SOON && lg_ev_disconnect(0, 0x41, 0x42) == LG_EV_ADV_SOON);   /* bağlı değilken: hayalet */
    CHECK(lg_ev_peer(1, 0x41, 0x41, 0) == LG_EV_MAIN && lg_ev_peer(1, 0x41, 0x41, 0x43) == LG_EV_MAIN);
    CHECK(lg_ev_peer(0, 0x41, 0x41, 0) == LG_EV_KILL);                /* bağlı değilken yazma: kaçmış bağlanma olayı (hayalet) */
    CHECK(lg_ev_peer(1, 0x41, 0x42, 0) == LG_EV_KILL);                /* asıl bağlantının yanında yabancı */
    CHECK(lg_ev_peer(1, 0x41, 0x42, 0x43) == LG_EV_DROP);             /* karar bekleyen ikincinin yazması: yutulur */
    CHECK(lg_ev_peer(1, 0x41, 0x44, 0x43) == LG_EV_KILL);             /* başka bir yabancı */
    CHECK(lg_ev_peer(0, 0x41, 0x42, 0x43) == LG_EV_DROP);             /* asıl arada koptu, karar bekleniyor */
    CHECK(lg_ev_peer(1, 0x41, 0x42, 0) == LG_EV_KILL);                /* eşleşme isteği (pending 0): bekleyen de kesilir, asıl korunur */
    CHECK(lg_ev_peer(1, 0x41, 0x000, 0) == LG_EV_KILL && lg_ev_peer(1, 0x000, 0x000, 0) == LG_EV_MAIN);   /* tutamaç 0 da geçerli */
    /* kaçmış kopma: kesme ya da yoklama 0x02 dönerse asıl bağlantı yok sayılır; başka hatalar değil */
    CHECK(lg_main_gone(0x02) && !lg_main_gone(0) && !lg_main_gone(0x0C) && !lg_main_gone(0x12));
    lg_init(&g);
    at = 0;
    for (int i = 1; i <= 100 && !at; i++) if (lg_probe_second(&g, 1)) at = i;
    CHECK(at == (int) LG_LINK_PROBE_SECS);                            /* bağlıyken 30 sn'de bir */
    for (int i = 0; i < 20; i++) lg_probe_second(&g, 1);
    CHECK(lg_probe_second(&g, 0) == 0 && g.probeSecs == 0);           /* bağlı değilken sayaç sıfırlanır */
    any = 0;
    for (int i = 0; i < 1000; i++) any |= lg_probe_second(&g, 0);
    CHECK(!any);                                                      /* bağlı değilken hiç yoklanmaz (pil) */

    /* yabancı bağlantı koptu: onarım bir sonraki saniyede; bağlıysa yine sıfırlanır */
    lg_init(&g); lg_adv_soon(&g); CHECK(lg_adv_second(&g, 0, 0, 0) == 1);
    lg_adv_soon(&g); CHECK(lg_adv_second(&g, 1, 0, 0) == 0 && g.advSecs == 0);
    g.strays = 65534; lg_stray(&g); lg_stray(&g); CHECK(g.strays == 65535);
    g.cuts = g.repairs = g.repairOdd = g.secs = 65535; g.lastCut = LG_CUT_WINDOW; g.rule = LG_RULE_HOLD; g.lastNd = g.lastSd = 0xFF; g.lastDrop = 0xFF;
    static const uint8_t LG_AF[6] = { 0xFF, 0xFF, 0xFF, 0xFF, 0xFF, 0xFF };
    int n = lg_format(r, &g, 1, 0, 1, 2, LG_AF);
    CHECK(n == (int) strlen(r) && n < LG_FMT_MAX && n + 21 <= 150 && n < 160 && !strcmp(r, "B|1|FF|2|65535|65535|65535|FF|FF|1|65535|3|1|2|65535|ffffffffffff"));   /* en uzun satır: mühürlü çerçeve tek bildirime, cevap tamponuna (160) sığar */   /* mühürlü çerçeve de tek bildirime sığar */
}

/* ---- 16 modül stres testi (23 Aralık 2026): 40 modlu katalog, 15-16 yüklü, çoğu Kapalı ----
   Depo anahtarları main.c'de tanımlı (statik); burada aynası tutulur. main.c değişirse bunlar da değişmeli:
   main.c:990 SK_ALARM..SK_WA = 1..9, core/owner.h OWN_KEY0 0x0A (3 alan, dev19), main.c SK_STEPS 0x0D (adım sayar, dev21),
   core/peers.h PEER_KEY0 0x10 (4 yer), main.c:1149 SK_MOD 0x20 + yuva,
   main.c:1011 SK_TXT 0x40 + yer (32), main.c:1150 SK_MOD_OWN 0x80 + yuva * 8 + anahtar (0..6).
   dev18'de B1-B7 düzeltildi, o denetimler düzeltilmiş davranışı doğrular; "BULGU" kalanı (B8) bugünkü davranıştır, düzeltilince
   tersine çevrilmeli. Rapor: .git/sdd/stres-16-modul-report.md, .git/sdd/gorev-dev18-b-report.md */
#define ST_SK_MOD     0x20u
#define ST_SK_TXT     0x40u
#define ST_SK_MOD_OWN 0x80u
#define ST_SK_STEPS   0x0Du
#define ST_OWN(id, k) ((uint8_t) (ST_SK_MOD_OWN + (id) * 8 + (k)))
static const struct { uint8_t key; int len; } ST_KERNEL[] = {     /* çekirdek ayarları en büyük boylarıyla: 184 bayt (dev20'de 168) */
    { 1, 4 }, { 2, 4 }, { 3, 3 }, { 4, 36 }, { 5, 28 }, { 6, 4 }, { 7, 2 + MENU_MAX_MAIN + MENU_MAX_SECOND }, { 8, ALARM_BYTES }, { 9, 1 },
    { ST_SK_STEPS, STEPS_REC } };                                 /* adım sayar (dev21): 4 + 8 = 16 bayt */
static int st_put(uint8_t key, int len, uint8_t fill) { uint8_t v[STORE_MAX]; memset(v, fill, sizeof v); return store_put(key, v, len); }
static void st_fresh(void) { memset(fl, 0xFF, sizeof fl); fl_budget = -1; fl_dead = 0; fl_illegal = 0; fl_erase_budget = -1; CHECK(store_init(&FL) == 0); }
/* çekirdeğin en kötü durumu: ayarlar + 4 eşleşme + 32 yazı düzeltmesi + 16 modül kaydı (53 bayt, yabancı) */
/* dev20: 1 = dev21'den önceki saat (SK_STEPS kaydı yok): eski saatin depo durumunu kuran senaryolar için */
static void st_kernel_put(uint8_t fill, int dev20)
{
    for (int i = 0; i < (int) (sizeof ST_KERNEL / sizeof ST_KERNEL[0]); i++)
        if (!(dev20 && ST_KERNEL[i].key == ST_SK_STEPS)) CHECK(st_put(ST_KERNEL[i].key, ST_KERNEL[i].len, fill) == 0);
    for (int s = 0; s < PEER_SLOTS; s++) CHECK(st_put((uint8_t) (PEER_KEY0 + s), PEER_REC, fill) == 0);
    for (int t = 0; t < TXT_SLOTS; t++) CHECK(st_put((uint8_t) (ST_SK_TXT + t), TXT_REC, fill) == 0);
    for (int id = 0; id < MOD_SLOTS; id++) CHECK(st_put((uint8_t) (ST_SK_MOD + id), MOD_REC_OPEN, fill) == 0);
}
static void st_kernel_worst(uint8_t fill) { st_kernel_put(fill, 0); }
static void st_kernel_worst_dev20(uint8_t fill) { st_kernel_put(fill, 1); }
/* sahip kartının en kötü durumu (dev19): üç alan da sınırında (40 + 60 + 24 bayt) */
static void st_owner_worst(uint8_t fill)
{
    for (int f = 0; f < OWN_FIELDS; f++) CHECK(st_put((uint8_t) (OWN_KEY0 + f), owner_max(f), fill) == 0);
}
/* modüller sırayla 60 baytlık anahtar yazar (yuva 0..15, anahtar 0..6) ta ki depo reddedene kadar; yazılan sayısı */
static int st_modules_fill(int len, uint8_t fill)
{
    int n = 0;
    for (int k = 0; k < MOD_KEYS; k++)
        for (int id = 0; id < MOD_SLOTS; id++)
            if (st_put(ST_OWN(id, k), len, fill) == 0) n++;
    return n;
}
static int st_has(uint8_t k) { uint8_t v[STORE_MAX]; return store_get(k, v, STORE_MAX) > 0; }   /* main.c own_has gibi */
static int st_len(uint8_t k) { uint8_t v[STORE_MAX]; int n = store_get(k, v, STORE_MAX); return n > 0 ? n : 0; }   /* main.c own_len gibi */
static uint32_t st_cost(int id) { uint32_t c = 0; for (int k = 0; k < MOD_KEYS; k++) c += mod_store_cost(st_len(ST_OWN(id, k))); return c; }
static uint8_t st_open[MOD_SLOTS];                                /* yuvadaki modül yabancı mı (main.c modOpen) */
/* main.c k_set'in pay yolu: karar gerçek mod_pool_ok'ta, maliyetler depodan (main.c mods_cost gibi). Reddedince -1. */
static int st_kset(int id, int key, int len, uint8_t fill)
{
    int own[MOD_KEYS];
    uint32_t oo = 0, oa = 0;
    for (int k = 0; k < MOD_KEYS; k++) own[k] = st_len(ST_OWN(id, k));
    for (int j = 0; j < MOD_SLOTS; j++) if (j != id) { uint32_t c = st_cost(j); oa += c; if (st_open[j]) oo += c; }
    if (!mod_pool_ok(own, key, len, st_open[id], oo, oa)) return -1;
    return st_put(ST_OWN(id, key), len, fill);
}
static int st_modules_kset(int len, uint8_t fill)                 /* st_modules_fill, k_set payıyla */
{
    int n = 0;
    for (int k = 0; k < MOD_KEYS; k++)
        for (int id = 0; id < MOD_SLOTS; id++)
            if (st_kset(id, k, len, fill) == 0) n++;
    return n;
}
static int st_del(uint8_t k) { return store_put(k, 0, 0) ? -1 : 0; }                          /* main.c own_del gibi */

static void test_stres_16_modul(void)
{
    /* 1. Bellek haritası: 16 yuva ve RAM penceresi çekirdeğe, depoya, korumalı alana değmez */
    {
        uint32_t kernel_top = 0x08007000u + OTA_PAGES_KERNEL * 4096u;           /* link.ld FLASH LENGTH 128K */
        uint32_t store_lo = 0x08000000u + STORE_PG_TEMP * 4096u, store_hi = 0x08000000u + (STORE_PG_HOME + 1u) * 4096u;
        CHECK(kernel_top == 0x08027000u && MOD_SLOT(0) >= kernel_top);
        CHECK(MOD_SLOT(MOD_SLOTS) == 0x08068000u && MOD_SLOT(MOD_SLOTS) <= store_lo);
        CHECK(store_lo == 0x080BE000u && store_hi == 0x080C0000u);               /* korumalı 0x080C0000'ın hemen altı */
        CHECK(0x08007000u + OTA_PAGES_ALL * 4096u == 0x080BF000u);               /* tam silme yuvaları da siler, ev sayfasını değil */
        for (int id = 0; id < MOD_SLOTS; id++) CHECK(MOD_SLOT(id) % MOD_SLOT_SIZE == 0 && MOD_RAM(id) % MOD_RAM_SIZE == 0);   /* MPU hizası */
        CHECK(MOD_RAM(0) == 0x20013000u && MOD_RAM(MOD_SLOTS) == 0x20017000u);    /* çekirdek RAM'i altında, NOINIT üstünde biter */
    }
    /* 2. Depo anahtar haritası: ad alanları çakışmaz, 0xFF hiç kullanılmaz */
    {
        uint8_t owner[256] = { 0 };
        int clash = 0;
        #define ST_MARK(k, who) do { if (owner[(k)]) clash++; owner[(k)] = (who); } while (0)
        for (int i = 1; i <= 9; i++) ST_MARK(i, 1);
        for (int f = 0; f < OWN_FIELDS; f++) ST_MARK(OWN_KEY0 + f, 6);           /* sahip kartı (dev19): 0x0A..0x0C */
        ST_MARK(ST_SK_STEPS, 7);                                                  /* adım sayar (dev21): 0x0D */
        for (int s = 0; s < PEER_SLOTS; s++) ST_MARK(PEER_KEY0 + s, 2);
        for (int id = 0; id < MOD_SLOTS; id++) ST_MARK(ST_SK_MOD + id, 3);
        for (int t = 0; t < TXT_SLOTS; t++) ST_MARK(ST_SK_TXT + t, 4);
        for (int id = 0; id < MOD_SLOTS; id++) for (int k = 0; k < MOD_KEYS; k++) ST_MARK(ST_OWN(id, k), 5);
        #undef ST_MARK
        CHECK(clash == 0 && owner[0xFF] == 0 && ST_OWN(MOD_SLOTS - 1, MOD_KEYS - 1) == 0xFE);
    }
    /* 3. Çekirdeğin en kötü durumu: 2432 bayt (onay ve adım sayar 16 dahil) + sahip kartı 144 (dev19) = 2576 (dev20'de 2560). Ham
          depo modüllere 1680 bayt bırakırdı ve modüller onu bitirince çekirdeğin yazmaları düşerdi (B2). Düzeltme: k_set payı
          (core/modlimit.c mod_pool_ok) modüllerin hepsini 1408 baytta (dev18'de 1536) durdurur; çekirdeğin bütün yazmaları, art arda
          güncellemeler de, sığar. dev21: sayfadaki pay 64'ten 48'e indi (MOD_KERNEL_RESERVE 2640). */
    st_fresh();
    st_kernel_worst(0x11);
    CHECK(store_used() == 8u + 184u + 4u * 48u + 32u * 32u + 16u * 64u && store_used() == 2432u);
    st_owner_worst(0x12);
    CHECK(OWN_STORE_WORST == mod_store_cost(OWN_NAME_MAX) + mod_store_cost(OWN_MAIL_MAX) + mod_store_cost(OWN_TEL_MAX) && OWN_STORE_WORST == 48u + 64u + 32u);
    CHECK(store_used() == 2432u + OWN_STORE_WORST && store_used() == 2576u && store_used() + 64u == MOD_KERNEL_RESERVE);
    CHECK(MOD_KERNEL_RESERVE + MOD_POOL_ALL + 48u == STORE_PAGE && MOD_POOL_ALL % 64u == 0);
    memset(st_open, 0, sizeof st_open);
    {
        int n = st_modules_kset(STORE_MAX, 0x22);
        CHECK(n == 22);                                                           /* 22 x 64 = 1408: havuz */
        CHECK(store_used() == 2576u + MOD_POOL_ALL);
        for (int id = 0; id < MOD_SLOTS; id++) CHECK(st_cost(id) <= MOD_QUOTA_OURS);
        CHECK(st_kset(15, 6, 1, 0x23) == -1);                                     /* havuz dolu: 1 bayt bile reddedilir (suç yok) */
        CHECK(st_kset(0, 0, 60, 0x24) == 0 && st_kset(0, 0, 4, 0x24) == 0);       /* büyümeyen güncelleme geçer */
        CHECK(st_kset(0, 0, 0, 0) == 0 && st_kset(0, 0, 60, 0x25) == 0);          /* sil, yeniden yaz: yer yine onun */
        /* çekirdek yazmaları (eskiden düşenler), her biri 20 kez art arda: sıkıştırmayla hep sığar */
        uint8_t menu2[13] = { 5, 0, 1, 2, 3, 0x15, 6, 0x13, 0x14, 0x16, 0x17, 0x18, 0x19 };
        int bad = 0;
        for (int i = 0; i < 20; i++)
        {
            menu2[12] = (uint8_t) (0x19 - (i & 1));
            bad += store_put(7, menu2, 13) != 0;                                  /* 'O' menü yerleşimi */
            bad += st_put(4, 36, (uint8_t) (0x30 + i)) != 0;                      /* kayıp numarası */
            bad += st_put((uint8_t) (PEER_KEY0 + (i & 3)), PEER_REC, (uint8_t) (0x40 + i)) != 0;   /* telefon eşleşmesi */
            bad += st_put((uint8_t) (ST_SK_TXT + (i & 31)), TXT_REC, (uint8_t) (0x50 + i)) != 0;   /* yazı düzeltmesi */
            bad += st_put((uint8_t) (ST_SK_MOD + (i & 15)), MOD_REC_OPEN, (uint8_t) (0x60 + i)) != 0;   /* modül kaydı */
            bad += st_put((uint8_t) (OWN_KEY0 + i % OWN_FIELDS), owner_max(i % OWN_FIELDS), (uint8_t) (0x70 + i)) != 0;   /* sahip kartı */
            bad += st_put(ST_SK_STEPS, STEPS_REC, (uint8_t) (0x80 + i)) != 0;     /* adım sayar (bayrak, güncelleme öncesi) */
        }
        CHECK(bad == 0 && !fl_illegal);
    }
    /* 3b. Yabancı modüller: modül başına 256, alt toplam 768; kalan havuzu bizimkiler kullanır */
    st_fresh();
    st_kernel_worst(0x11);
    st_owner_worst(0x12);
    memset(st_open, 0, sizeof st_open);
    for (int id = 5; id < MOD_SLOTS; id++) st_open[id] = 1;
    {
        int nOpen = 0, nOurs = 0;
        for (int k = 0; k < MOD_KEYS; k++)
            for (int id = MOD_SLOTS - 1; id >= 0; id--)                           /* yabancılar önce yazar */
                if (st_kset(id, k, STORE_MAX, 0x26) == 0) { if (st_open[id]) nOpen++; else nOurs++; }
        uint32_t open = 0, all = 0;
        for (int id = 0; id < MOD_SLOTS; id++) { all += st_cost(id); if (st_open[id]) open += st_cost(id); if (st_open[id]) CHECK(st_cost(id) <= MOD_QUOTA_EACH); }
        CHECK(nOpen == 12 && open == MOD_QUOTA_ALL);                              /* 768 / 64 */
        CHECK(nOurs == 10 && all == MOD_POOL_ALL);                                /* kalan 640 bizimkilere */
    }
    /* 4. Gerçekçi çekirdek, modüller önce: ayarlar + 1 telefon + 5 modül kaydı (45 bayt). Modüller payla durur; sonra ikinci
          telefon eşleşir, 16. modülün kaydı yazılır (eskiden ikisi de düşüyordu). */
    st_fresh();
    for (int i = 0; i < (int) (sizeof ST_KERNEL / sizeof ST_KERNEL[0]); i++) CHECK(st_put(ST_KERNEL[i].key, ST_KERNEL[i].len, 0x44) == 0);
    CHECK(st_put(PEER_KEY0, PEER_REC, 0x44) == 0);
    for (int id = 0; id < 5; id++) CHECK(st_put((uint8_t) (ST_SK_MOD + id), MOD_REC_LEN, 0x44) == 0);
    CHECK(store_used() == 8u + 184u + 48u + 5u * 56u);                           /* 520 (dev20'de 504) */
    memset(st_open, 0, sizeof st_open);
    {
        int n = st_modules_kset(STORE_MAX, 0x55);
        CHECK(n == 22 && store_used() == 520u + MOD_POOL_ALL);
        CHECK(st_put(PEER_KEY0 + 1, PEER_REC, 0x66) == 0);                        /* ikinci telefon eşleşir */
        CHECK(st_put(ST_SK_MOD + 15, MOD_REC_LEN, 0x66) == 0);                    /* yeni modülün kaydı yazılır */
        CHECK(store_fits(ST_SK_MOD + 14, MOD_REC_OPEN));
    }
    /* 5. Kaldırma yer açar (mod_keys_wipe + sıkıştırma). Eski saat: depo pay gelmeden modüllerce doldurulmuş (26 anahtar, paydan
          büyük; silinmez, yalnız yeni yazma reddedilir). Yuva 7'nin anahtarları silinir. Eski saatte SK_STEPS (dev21) yok. */
    st_fresh();
    st_kernel_worst_dev20(0x11);
    CHECK(st_modules_fill(STORE_MAX, 0x22) == 26);
    {
        int had = 0;
        for (int k = 0; k < MOD_KEYS; k++) had += st_has(ST_OWN(7, k));
        CHECK(had == 2);                                                          /* 26 anahtar: yuva 0..15 anahtar 0, yuva 0..9 anahtar 1 */
        uint32_t live0 = store_used();
        int e0 = fl_erases;
        CHECK(mod_keys_wipe(ST_OWN(7, 0), st_has, st_del) == 1);                  /* 16 bayt boş: 2 silme kaydı sığar */
        CHECK(store_used() == live0 + 16u && fl_erases == e0);
        CHECK(store_compact() == 0);
        CHECK(store_used() == live0 - 2u * 64u);                                  /* iki 64 baytlık kayıt ve silme kayıtları gitti */
        CHECK(st_put(PEER_KEY0, PEER_REC, 0x77) == 0);                            /* şimdi çekirdek yazabilir */
        for (int k = 0; k < MOD_KEYS; k++) CHECK(!st_has(ST_OWN(7, k)));
        for (int k = 0; k < 2; k++) CHECK(st_has(ST_OWN(6, k)));                  /* komşu yuvaya dokunulmadı */
        CHECK(!fl_illegal);
    }
    /* 5b. Sayfa canlı kayıtlarla tam doluyken kaldırma */
    st_fresh();
    for (int k = 0; k < MOD_KEYS; k++) CHECK(st_put(ST_OWN(3, k), STORE_MAX, 0x31) == 0);
    {
        int n = 0;
        while (st_put((uint8_t) (0xA0 + n), STORE_MAX, 0x32) == 0) n++;          /* başka yuvaların anahtarlarıyla doldur */
        CHECK(store_used() + 64u > STORE_PAGE);
        int key8 = 0;
        while (store_used() < STORE_PAGE && st_put((uint8_t) (0xE0 + key8), 4, 0x33) == 0) key8++;   /* son baytlara kadar 8'lik kayıt */
        CHECK(store_used() == STORE_PAGE);                                        /* sayfa canlı kayıtlarla TAM dolu */
        /* Düzeltme (B1): tam dolu sayfada silme, silme kaydı eklemeden o anahtarı atlayan bir sıkıştırmayla olur */
        CHECK(!store_fits(2, 4) && store_fits(ST_OWN(3, 0), 0));                 /* yazma sığmaz, silme her zaman */
        int e0 = fl_erases;
        CHECK(mod_keys_wipe(ST_OWN(3, 0), st_has, st_del) == 1);                  /* 7 anahtar gitti */
        for (int k = 0; k < MOD_KEYS; k++) CHECK(!st_has(ST_OWN(3, k)));
        CHECK(fl_erases - e0 == 2);                                               /* yalnız ilk silme sıkıştırdı; kalanlar açılan yere yazıldı */
        CHECK(store_used() == STORE_PAGE - 64u + 6u * 8u);
        CHECK(store_put(ST_SK_MOD + 3, 0, 0) == 0);                               /* kayıt yoksa silmek yazmaz (0) */
        CHECK(st_put(2, 4, 0x34) == 0);                                           /* ayar yeniden yazılabilir */
        for (int i = 0; i < n; i++) CHECK(st_has((uint8_t) (0xA0 + i)));          /* öteki yuvaların anahtarları yerinde */
        for (int i = 0; i < key8; i++) CHECK(st_has((uint8_t) (0xE0 + i)));
        CHECK(!fl_illegal);
        (void) n;
    }
    /* 5c. Aynı durum, bir 8'lik boşlukla: ilk silme boşluğa yazılır, ikincisi bir kez sıkıştırır (ilk silinenin 64 baytı
           açılır), kalan 5 silme o yere sığar. Bir kaldırma en çok 1 sıkıştırma (2 sayfa silme) ister. */
    st_fresh();
    for (int k = 0; k < MOD_KEYS; k++) CHECK(st_put(ST_OWN(3, k), STORE_MAX, 0x31) == 0);
    {
        int n = 0;
        while (st_put((uint8_t) (0xA0 + n), STORE_MAX, 0x32) == 0) n++;
        int key8 = 0;
        while (store_used() < STORE_PAGE - 8u && st_put((uint8_t) (0xE0 + key8), 4, 0x33) == 0) key8++;
        CHECK(store_used() == STORE_PAGE - 8u);
        int e0 = fl_erases;
        CHECK(mod_keys_wipe(ST_OWN(3, 0), st_has, st_del) == 1);
        CHECK(fl_erases - e0 == 2);                                               /* tek sıkıştırma */
        CHECK(store_compact() == 0 && store_used() == STORE_PAGE - 8u - 7u * 64u);
        CHECK(!fl_illegal);
    }
    /* 6. Yuva ve kimlik. Eski (41 baytlık, uid'siz) kayıtlı yuvaya tercih kimliği aynı olan BAŞKA bir API 2 modülü
          güncelleme sayılır: kayıt olduğu için anahtarlar silinmez, yeni modül eskisinin verisini okur. */
    {
        ModTicket t = { 0 };
        t.id = 1; t.api = 2; t.time = 100;
        CHECK(mod_slot_check(1, &t, 0x42390099u, 1, 0, 0) == MOD_OK);            /* BULGU (B8, sonraya kaldı): uid'siz eski kayıt, farklı uid kabul */
        CHECK(mod_slot_check(1, &t, 0x42390099u, 1, 1, 0x42393102u) == MOD_SLOT_BUSY);   /* uid'li kayıtta doğru: dolu */
        /* aynı uid iki yuvada: mod_slot_check yalnız hedefe bakar; 'Y' 'F' öbür yuvaları mod_uid_taken ile tarar (B5) */
        CHECK(mod_slot_check(5, &t, 0x42393102u, 0, 0, 0) == MOD_OK);
        {
            uint8_t has[MOD_SLOTS] = { 0 };
            uint32_t uids[MOD_SLOTS] = { 0 };
            has[1] = 1; uids[1] = 0x42393102u;                                    /* 2F yuva 1'de */
            has[7] = 1; uids[7] = 0x51000001u;
            CHECK(mod_uid_taken(0x42393102u, 5, has, uids) == 1);                 /* yuva 5'e ikinci kopya: "ERR Y UID 1" */
            CHECK(mod_uid_taken(0x42393102u, 1, has, uids) == -1);                /* yuva 1'in güncellemesi */
            CHECK(mod_uid_taken(0x51000001u, 3, has, uids) == 7 && mod_uid_taken(0x51000002u, 3, has, uids) == -1);
            CHECK(mod_uid_taken(0, 3, has, uids) == -1);                          /* API 1 (uid yok) eşleşmez */
            has[1] = 0;                                                           /* uid'siz eski kayıt: has 0, uid'i sayılmaz */
            CHECK(mod_uid_taken(0x42393102u, 5, has, uids) == -1);
        }
        /* 40 modlu katalog: tercih kimliği yalnız 0..15; aynı tercihli iki modül ancak başka yuvaya kurulabilir */
        t.api = 1;
        CHECK(mod_slot_check(5, &t, 0, 0, 0, 0) == MOD_ID_BAD);                  /* API 1 yalnız kendi yuvasına */
    }
    /* 7. 'Y' 'L' sayfalı (B4 + B5): gerçek biçimlendirici (core/module.c mod_list_format). 16 modül 3 sayfada, her girdi
          uid'li, "+" sonraki yuvayı söyler, yükleme işareti yalnız son sayfada. */
    {
        ModListEnt e[MOD_SLOTS];
        for (int id = 0; id < MOD_SLOTS; id++)
        {
            e[id].state = (uint8_t) (id == 4 ? 2 : id == 9 ? 3 : 1);
            e[id].open = (uint8_t) (id >= 12);
            e[id].time = 0x69500000u + (uint32_t) id;                             /* 10 haneli unix saniyesi (2026) */
            e[id].uid = id == 0 ? 0u : 0x42393100u + (uint32_t) id;               /* yuva 0: uid'siz eski kayıt */
        }
        char r[MOD_LIST_CAP + 8];
        memset(r, 0x5A, sizeof r);
        int start = 0, pages = 0, seen = 0, umarks = 0, last = -1;
        while (start >= 0 && pages < 10)
        {
            int len = mod_list_format(r, MOD_LIST_CAP, e, start, 15, 1);
            pages++;
            CHECK(len == (int) strlen(r) && len < MOD_LIST_CAP && (uint8_t) r[MOD_LIST_CAP] == 0x5A);   /* taşmaz */
            CHECK(r[0] == 'Y');
            const char *plus = strstr(r, "|+");
            if (strstr(r, "|U15W")) { umarks++; CHECK(!plus); }
            /* girdileri say ve biçimini denetle */
            for (const char *q = r + 1; *q == '|' && q[1] != '+' && q[1] != 'U'; )
            {
                int id = -1, st = -1; unsigned tm = 0, uid = 0; char k = 0; int used = 0;
                CHECK(sscanf(q, "|%d:%d:%8x:%8x:%c%n", &id, &st, &tm, &uid, &k, &used) == 5);
                CHECK(id > last && id < MOD_SLOTS && st == e[id].state && tm == e[id].time && uid == e[id].uid);
                CHECK(k == (e[id].open ? 'y' : 'o'));
                CHECK(used == (id >= 10 ? 25 : 24));                              /* sabit genişlik: zaman ve uid 8 hane */
                last = id; seen++; q += used;
            }
            if (plus) { int nx = atoi(plus + 2); CHECK(nx == last + 1); start = nx; } else start = -1;
        }
        CHECK(pages == 3 && seen == 16 && umarks == 1);                           /* 6 + 6 + 4 */
        CHECK(mod_list_format(r, MOD_LIST_CAP, e, 0, 15, 1) > 0 && strstr(r, "|0:1:69500000:00000000:o|") == r + 1);   /* uid'siz kayıt 00000000 */
        CHECK(strstr(r, "|4:2:69500004:42393104:o") != 0 && strstr(r, "|+6") != 0 && !strstr(r, "|U"));
        mod_list_format(r, MOD_LIST_CAP, e, 12, 15, 1);
        CHECK(!strcmp(r, "Y|12:1:6950000c:4239310c:y|13:1:6950000d:4239310d:y|14:1:6950000e:4239310e:y|15:1:6950000f:4239310f:y|U15W"));
        mod_list_format(r, MOD_LIST_CAP, e, 12, -1, 0);
        CHECK(!strstr(r, "|U"));                                                  /* yükleme yok */
        ModListEnt none[MOD_SLOTS];
        memset(none, 0, sizeof none);
        CHECK(mod_list_format(r, MOD_LIST_CAP, none, 0, 3, 0) == 4 && !strcmp(r, "Y|U3"));   /* boş saat, yükleme sürüyor */
        CHECK(mod_list_format(r, MOD_LIST_CAP, none, 0, -1, 0) == 1 && !strcmp(r, "Y"));
        /* en uzun sayfa: 6 iki haneli girdi + "|+15" ya da 6 girdi + "|U15W", 160'a sığar */
        for (int id = 0; id < MOD_SLOTS; id++) { e[id].state = id >= 10 ? 1 : 0; e[id].time = e[id].uid = 0xFFFFFFFFu; }
        int len = mod_list_format(r, MOD_LIST_CAP, e, 0, 15, 1);
        CHECK(len == 1 + 6 * 25 + 5 && len < MOD_LIST_CAP && strstr(r, "|U15W"));
        e[9].state = 1;
        len = mod_list_format(r, MOD_LIST_CAP, e, 0, 15, 1);
        CHECK(len == 1 + 24 + 5 * 25 + 4 && !strcmp(r + len - 4, "|+15") && !strstr(r, "|U"));
    }
}

/* dev18: B1 kesintiye dayanıklılık, store_fits, mod_pool_ok, menü baytları, Kapalı AL / ST */
static void test_dev18(void)
{
    uint8_t v[STORE_MAX];
    /* B1: tam dolu sayfada silme (anahtarı atlayan sıkıştırma) her işlem adımında kesilir: açılışta anahtar ya eski değeriyle
       durur ya yoktur, öteki bütün anahtarlar yerinde, silinmemiş yere yazma yok. */
    int b1done = 0;
    for (long cut = 0; cut < 3000 && !b1done; cut++)
    {
        st_fresh();
        int n = 0, key8 = 0;
        while (st_put((uint8_t) (0xA0 + n), STORE_MAX, (uint8_t) n) == 0) n++;
        while (store_used() < STORE_PAGE && st_put((uint8_t) (0xE0 + key8), 4, 0x33) == 0) key8++;
        CHECK(store_used() == STORE_PAGE);
        fl_budget = cut;
        int r = store_put(0xA5, 0, 0);
        int died = fl_dead;
        fl_budget = -1; fl_dead = 0;
        if (!died) CHECK(r == 0);
        CHECK(store_init(&FL) == 0);
        int got = store_get(0xA5, v, STORE_MAX);
        CHECK(died ? (got == -1 || (got == STORE_MAX && v[0] == 5)) : got == -1);
        for (int i = 0; i < n; i++) if (i != 5) CHECK(store_get((uint8_t) (0xA0 + i), v, STORE_MAX) == STORE_MAX && v[0] == (uint8_t) i);
        for (int i = 0; i < key8; i++) CHECK(st_has((uint8_t) (0xE0 + i)));
        CHECK(!fl_illegal);
        if (!died) { CHECK(cut > 0); b1done = 1; }                                /* kesilmeden bitti: bütün adımlar denendi */
    }
    CHECK(b1done);
    /* store_fits store_put'un kararıyla aynı (yer bakımından): rastgele boylarla doldur, sil, güncelle */
    st_fresh();
    {
        int agree = 1, full = 0;
        uint8_t cur[STORE_MAX];
        for (int i = 0; i < 4000; i++)
        {
            uint8_t k = (uint8_t) (0x20 + rnd() % 200);
            int len = (int) (rnd() % 8 == 0 ? 0 : rnd() % 2 ? STORE_MAX : rnd() % (STORE_MAX + 1));
            memset(v, (int) (i & 0xFF), sizeof v);
            int cn = store_get(k, cur, STORE_MAX);
            int noop = cn < 0 ? len == 0 : cn == len && !memcmp(cur, v, (size_t) len);   /* store_put yazmadan 0 döner */
            int f = store_fits(k, len);
            int r = store_put(k, v, len);
            if (!noop && f != (r == 0)) agree = 0;
            full += !f;
        }
        CHECK(agree && full > 0 && !fl_illegal);                                 /* sığmayan durumlar da denendi */
        CHECK(!store_fits(0xFF, 4) && !store_fits(1, STORE_MAX + 1) && !store_fits(1, -1));
    }
    /* B2: mod_pool_ok */
    {
        int own[MOD_KEYS] = { 0 };
        CHECK(mod_pool_ok(own, 0, 60, 0, 0, 0) && mod_pool_ok(own, 0, 60, 1, 0, 0));
        for (int k = 0; k < 6; k++) own[k] = 60;                                  /* 384 */
        CHECK(mod_pool_ok(own, 6, 60, 0, 0, 0));                                  /* bizim: 448 tam sınır */
        CHECK(!mod_pool_ok(own, 6, 60, 1, 0, 0));                                 /* yabancı: 256'yı aşar */
        own[6] = 60;
        CHECK(mod_pool_ok(own, 6, 60, 0, 0, 0) && mod_pool_ok(own, 6, 1, 0, 0, 0)); /* büyümüyor */
        int none[MOD_KEYS] = { 0 };
        CHECK(mod_pool_ok(none, 0, 60, 0, 0, MOD_POOL_ALL - 64u) && !mod_pool_ok(none, 0, 60, 0, 0, MOD_POOL_ALL - 63u));   /* havuz */
        CHECK(!mod_pool_ok(none, 0, 1, 0, 0, MOD_POOL_ALL) && !mod_pool_ok(none, 0, 1, 0, 0, 0xFFFFFFF0u));                 /* taşmaz */
        CHECK(mod_pool_ok(none, 0, 60, 1, MOD_QUOTA_ALL - 64u, MOD_QUOTA_ALL - 64u));                                       /* yabancı alt toplam */
        CHECK(!mod_pool_ok(none, 0, 60, 1, MOD_QUOTA_ALL - 63u, MOD_QUOTA_ALL - 63u));
        CHECK(mod_pool_ok(none, 0, 60, 0, MOD_QUOTA_ALL, MOD_QUOTA_ALL));         /* bizimkine yabancı alt toplamı uygulanmaz */
        /* eski saat: yabancı modül sınırdan büyük (6 x 64 + 8); silinmez, büyümeyen yazma geçer, büyüten değil */
        int big[MOD_KEYS] = { 60, 60, 60, 60, 60, 60, 4 };
        CHECK(mod_pool_ok(big, 0, 30, 1, 0, 0) && mod_pool_ok(big, 6, 4, 1, 0, 0) && !mod_pool_ok(big, 6, 5, 1, 0, 0));
        CHECK(mod_pool_ok(big, 0, 0, 1, 0xFFFFFFFFu, 0xFFFFFFFFu));               /* silme her zaman */
        CHECK(!mod_pool_ok(none, -1, 4, 0, 0, 0) && !mod_pool_ok(none, MOD_KEYS, 4, 0, 0, 0) && !mod_pool_ok(none, 0, 61, 0, 0, 0));
        CHECK(MOD_KERNEL_RESERVE == 2640u && MOD_POOL_ALL == 1408u && MOD_QUOTA_OURS == 448u && MOD_QUOTA_EACH == 256u && MOD_QUOTA_ALL == 768u);
    }
    /* B6: menü baytları */
    {
        uint8_t m[2 + 2 * MENU_MAX] = { 4, FACE_SAAT, 0x13, FACE_AL, FACE_00, 3, FACE_ST, 0x15, 0x17 };
        CHECK(menu_bytes_len(m) == 9 && menu_bytes_has(m, 0x13) && menu_bytes_has(m, 0x15) && !menu_bytes_has(m, 0x14));
        CHECK(menu_bytes_drop(m, 0x13) == 1 && menu_bytes_len(m) == 8 && !menu_bytes_has(m, 0x13));
        CHECK(m[0] == 3 && m[1] == FACE_SAAT && m[2] == FACE_AL && m[3] == FACE_00 && m[4] == 3 && m[5] == FACE_ST && m[6] == 0x15 && m[7] == 0x17);
        CHECK(menu_layout_ok(m + 1, m[0], m + 2 + m[0], m[1 + m[0]]));           /* hâlâ geçerli */
        CHECK(menu_bytes_drop(m, 0x17) == 1 && m[4] == 2 && menu_bytes_len(m) == 7);
        CHECK(menu_bytes_drop(m, 0x13) == 0 && menu_bytes_len(m) == 7);           /* yoksa dokunulmaz */
        uint8_t z[2 + 2 * MENU_MAX] = { 2, FACE_SAAT, FACE_00, 1, FACE_ST };      /* ikinci menünün sayısı (1 = AL'nin değeri) öğe sanılmaz */
        CHECK(!menu_bytes_has(z, FACE_AL) && menu_bytes_drop(z, FACE_AL) == 0 && z[3] == 1);
        CHECK(menu_bytes_drop(z, FACE_ST) == 1 && z[3] == 0 && menu_bytes_len(z) == 4);
    }
    /* Kapalı AL / ST susar */
    {
        CHECK(ring_gate(RING_ALARM, 0, 1) == RING_NONE && ring_gate(RING_CHIME, 0, 1) == RING_NONE && ring_gate(RING_TIMER, 0, 1) == RING_TIMER);
        CHECK(ring_gate(RING_TIMER, 1, 0) == RING_NONE && ring_gate(RING_ALARM, 1, 0) == RING_ALARM && ring_gate(RING_CHIME, 1, 0) == RING_CHIME);
        CHECK(ring_gate(RING_TEST, 0, 0) == RING_TEST && ring_gate(RING_NONE, 0, 0) == RING_NONE && ring_gate(RING_ALARM, 1, 1) == RING_ALARM);
        Stopwatch w; sw_init(&w);
        CHECK(sw_halt(&w, 100) == 0);
        sw_a(&w, 1000); sw_l(&w, 3000);                                           /* çalışıyor, tur donuk */
        CHECK(sw_halt(&w, 5000) == 1 && !w.running && sw_elapsed(&w, 9000) == 4000 && w.laps == 1);
        CHECK(sw_halt(&w, 6000) == 0 && sw_elapsed(&w, 99999) == 4000);           /* durdu, süre kalır */
        Countdown c; cd_init(&c);
        CHECK(cd_halt(&c, 0) == 0 && cd_fresh(&c));
        cd_a(&c, 1000);
        CHECK(cd_halt(&c, 61000) == 1 && !c.running && c.paused && cd_left(&c, 999999) == 240000u);   /* duraklar, bitmez */
        CHECK(cd_step(&c, 1000 + 300000u) == 0 && cd_step(&c, 9999999u) == 0);   /* bitiş hiç çalmaz */
        CHECK(c.h == 0 && c.m == 5 && c.s == 0);                                  /* ayarlanan süre yerinde */
        cd_reset(&c); cd_a(&c, 0);
        CHECK(cd_halt(&c, 400000u) == 1 && cd_fresh(&c) && cd_step(&c, 400001u) == 0);   /* süresi dolmuş ama görülmemiş: başa */
        /* Kapalı AL'de alarm_minute çağrılmaz (main.c ui_tick): tek seferlik alarm açık kalır, ayar yerinde */
        Alarm al; alarm_init(&al);
        al.s[1].h = 6; al.s[1].m = 30; al.s[1].days = 0; al.s[1].opt = AL_ON | AL_USED;
        uint8_t before[ALARM_BYTES], after[ALARM_BYTES];
        alarm_table(&al, before);
        int slot = 0, alOn = 0;
        Ring rr = alOn ? alarm_minute(&al, 6, 30, 1, &slot) : RING_NONE;
        CHECK(ring_gate(rr, alOn, 1) == RING_NONE);
        alarm_table(&al, after);
        CHECK(!memcmp(before, after, sizeof before) && (al.s[1].opt & AL_ON));
        CHECK(ring_gate(alarm_minute(&al, 6, 30, 1, &slot), 1, 1) == RING_ALARM && slot == 1);   /* AL menüye dönünce aynen çalar */
    }
}

/* ---- Sahip kartı (dev19, core/owner.h) ----
   Başvuru UTF-8 çözücüsü (Unicode 15 Tablo 3-7'nin tanımıyla, owner.c'den bağımsız yazıldı): kod noktalarını çözer, en kısa
   kodlama, vekil ve U+10FFFF sınırını kod noktası üzerinden denetler. owner_valid bununla karşılaştırılır. */
static int ref_utf8_ok(const uint8_t *v, int n)
{
    for (int i = 0; i < n; )
    {
        uint32_t c = v[i], cp; int k;
        if (c < 0x80) { if (c < 0x20 || c == 0x7F || c == '|') return 0; i++; continue; }
        if ((c & 0xE0) == 0xC0) { k = 1; cp = c & 0x1F; }
        else if ((c & 0xF0) == 0xE0) { k = 2; cp = c & 0x0F; }
        else if ((c & 0xF8) == 0xF0) { k = 3; cp = c & 0x07; }
        else return 0;
        if (i + k >= n) return 0;                                                /* yarım dizi */
        for (int j = 1; j <= k; j++) { if ((v[i + j] & 0xC0) != 0x80) return 0; cp = cp << 6 | (v[i + j] & 0x3Fu); }
        static const uint32_t MIN[4] = { 0, 0x80, 0x800, 0x10000 };
        if (cp < MIN[k] || cp > 0x10FFFF || (cp >= 0xD800 && cp <= 0xDFFF)) return 0;
        if (cp <= 0x9F || cp == 0x200E || cp == 0x200F || (cp >= 0x202A && cp <= 0x202E) || (cp >= 0x2066 && cp <= 0x2069)) return 0;   /* C1, yön/biçim */
        i += 1 + k;
    }
    return 1;
}
static int ow_out(const char *r, const char *want) { return !strcmp(r, want); }
static int ow_cmd(const OwnerHw *hw, int f, const char *v, int n, char *r)       /* 'O' 'W' f v */
{
    uint8_t b[80];
    b[0] = 'O'; b[1] = 'W'; b[2] = (uint8_t) f;
    if (n < 0) n = (int) strlen(v);
    memcpy(b + 3, v, (size_t) n);
    return owner_write(hw, b, 3 + n, r);
}
static int ow_changes;                                     /* main.c'de sıkıştırma isteği (storeCompactReq) */
static void ow_changed(void) { ow_changes++; }
static void test_owner(void)
{
    static const OwnerHw OHW = { store_get, store_put, store_fits, store_live, ow_changed };
    char r[200];
    /* 1. sınırlar */
    CHECK(owner_max(OWN_NAME) == 40 && owner_max(OWN_MAIL) == 60 && owner_max(OWN_TEL) == 24 && owner_max(3) == -1 && owner_max(-1) == -1);
    CHECK(OWN_MAIL_MAX <= STORE_MAX && OWN_NAME_MAX <= STORE_MAX && OWN_TEL_MAX <= STORE_MAX);
    CHECK(OWN_LINE_MAX == 128 && OWN_LINE_MAX <= 150 && OWN_LINE_MAX + 21 <= 150 && OWN_LINE_MAX < 140 && OWN_LINE_MAX < 160);
    CHECK(OWN_KEY0 == 0x0Au && OWN_KEY0 + OWN_FIELDS - 1 < PEER_KEY0 && OWN_KEY0 > 9);
    {
        uint8_t a[61]; memset(a, 'a', sizeof a);
        CHECK(owner_valid(OWN_NAME, a, 40) && !owner_valid(OWN_NAME, a, 41));
        CHECK(owner_valid(OWN_MAIL, a, 60) && !owner_valid(OWN_MAIL, a, 61));
        CHECK(owner_valid(OWN_TEL, a, 24) && !owner_valid(OWN_TEL, a, 25));
        CHECK(owner_valid(OWN_NAME, a, 0) && owner_valid(OWN_TEL, 0, 0) && !owner_valid(3, a, 1) && !owner_valid(OWN_NAME, a, -1));
        /* çok baytlı: sınır bayt olarak sayılır; sınırda yarım kalan karakter geçmez */
        uint8_t s[64]; for (int i = 0; i < 64; i += 2) { s[i] = 0xC5; s[i + 1] = 0x9F; }   /* "ş" x 32 */
        CHECK(owner_valid(OWN_NAME, s, 40) && !owner_valid(OWN_NAME, s, 39) && !owner_valid(OWN_NAME, s, 42));
    }
    /* 2. karakterler: örnekler */
    {
        static const struct { const char *s; int ok; } T[] = {
            { "Emek Suna", 1 }, { "me@ab.test", 1 }, { "+00 76 123 4567", 1 }, { "G\xC3\xBCl \xC5\x9E" "ahin", 1 },   /* Gül Şahin */
            { "\xE2\x82\xAC", 1 }, { "\xF0\x9F\x98\x80", 1 }, { " ~", 1 },
            { "a|b", 0 }, { "a\tb", 0 }, { "a\nb", 0 }, { "\x1F", 0 }, { "\x7F", 0 },
            { "\xC0\x80", 0 }, { "\xC1\xBF", 0 }, { "\xE0\x80\x80", 0 }, { "\xE0\x9F\xBF", 0 }, { "\xE0\xA0\x80", 1 },
            { "\xED\x9F\xBF", 1 }, { "\xED\xA0\x80", 0 }, { "\xED\xBF\xBF", 0 }, { "\xEF\xBF\xBF", 1 },
            { "\xF0\x80\x80\x80", 0 }, { "\xF0\x8F\xBF\xBF", 0 }, { "\xF0\x90\x80\x80", 1 }, { "\xF4\x8F\xBF\xBF", 1 },
            { "\xF4\x90\x80\x80", 0 }, { "\xF5\x80\x80\x80", 0 }, { "\xF8\x88\x80\x80\x80", 0 }, { "\xFF", 0 }, { "\xFE", 0 },
            { "\x80", 0 }, { "a\xBF", 0 }, { "\xC3", 0 }, { "\xE2\x82", 0 }, { "\xF0\x9F\x98", 0 }, { "\xC3\x28", 0 },
            { "\xE2\x28\xA1", 0 }, { "\xE2\x82\x28", 0 }, { "\xC3\xBC\xC3", 0 },
            /* C1 denetimleri ve yön/biçim karakterleri (düzeltme 3); komşuları serbest */
            { "a\xC2\x80", 0 }, { "\xC2\x9B[2J", 0 }, { "\xC2\x9F", 0 }, { "\xC2\xA0", 1 }, { "\xC2\x7F", 0 },
            { "\xE2\x80\x8D", 1 }, { "\xE2\x80\x8E", 0 }, { "\xE2\x80\x8F", 0 }, { "\xE2\x80\x90", 1 },
            { "\xE2\x80\xA9", 1 }, { "\xE2\x80\xAA", 0 }, { "\xE2\x80\xAB", 0 }, { "\xE2\x80\xAC", 0 }, { "\xE2\x80\xAD", 0 },
            { "moc.mp@liam\xE2\x80\xAE", 0 }, { "\xE2\x80\xAF", 1 }, { "\xE2\x81\xA5", 1 }, { "\xE2\x81\xA6", 0 },
            { "\xE2\x81\xA7", 0 }, { "\xE2\x81\xA8", 0 }, { "\xE2\x81\xA9", 0 }, { "\xE2\x81\xAA", 1 } };
        int bad = 0;
        for (unsigned i = 0; i < sizeof T / sizeof T[0]; i++)
        {
            int n = (int) strlen(T[i].s);
            if (owner_valid(OWN_NAME, (const uint8_t *) T[i].s, n) != T[i].ok) { bad++; printf("  sahip: %u. örnek\n", i); }
            if (ref_utf8_ok((const uint8_t *) T[i].s, n) != T[i].ok) { bad++; printf("  başvuru: %u. örnek\n", i); }
        }
        CHECK(bad == 0);
        const uint8_t nul[3] = { 'a', 0, 'b' };
        CHECK(!owner_valid(OWN_NAME, nul, 3) && owner_valid(OWN_NAME, nul, 1));     /* 0 bayt yasak (C dizesi değil, boyla) */
    }
    /* 3. bütün 1, 2 ve 3 baytlık diziler ile 4 baytlıkların ilk iki baytı (sonrakiler 4 değerle) başvuruyla aynı */
    {
        long diff = 0, okc = 0;
        uint8_t b[4];
        for (int x = 0; x < 256; x++) { b[0] = (uint8_t) x; diff += owner_valid(OWN_TEL, b, 1) != ref_utf8_ok(b, 1); }
        for (int x = 0; x < 65536; x++) { b[0] = (uint8_t) (x >> 8); b[1] = (uint8_t) x; int v = owner_valid(OWN_TEL, b, 2); okc += v; diff += v != ref_utf8_ok(b, 2); }
        for (int x = 0; x < (1 << 24); x++)
        {
            b[0] = (uint8_t) (x >> 16); b[1] = (uint8_t) (x >> 8); b[2] = (uint8_t) x;
            diff += owner_valid(OWN_TEL, b, 3) != ref_utf8_ok(b, 3);
        }
        static const uint8_t T4[] = { 0x00, 0x7F, 0x80, 0xBF };
        for (int x = 0; x < 65536; x++)
            for (int y = 0; y < 4; y++)
                for (int z = 0; z < 4; z++)
                {
                    b[0] = (uint8_t) (x >> 8); b[1] = (uint8_t) x; b[2] = T4[y]; b[3] = T4[z];
                    diff += owner_valid(OWN_TEL, b, 4) != ref_utf8_ok(b, 4);
                }
        CHECK(diff == 0);
        CHECK(okc == 94L * 94L + 1888L);                  /* 2 bayt: iki yazdırılabilir ASCII ('|' hariç 94) ya da U+00A0..07FF */
    }
    /* 4. okuma ve yazma, gerçek depo benzetimiyle */
    st_fresh();
    CHECK(owner_line(0, r, 200) == 4 && ow_out(r, "O|||"));                          /* depo açılmadı */
    CHECK(owner_line(&OHW, r, 200) == 4 && ow_out(r, "O|||"));                       /* boş depo */
    CHECK(owner_line(&OHW, r, OWN_LINE_MAX) == -1 && owner_line(&OHW, r, OWN_LINE_MAX + 1) == 4);
    CHECK(ow_cmd(&OHW, OWN_NAME, "Emek Suna", -1, r) == 5 && ow_out(r, "OK OW"));
    CHECK(owner_line(&OHW, r, 200) > 0 && ow_out(r, "O|Emek Suna||"));               /* yalnız ad */
    CHECK(ow_cmd(&OHW, OWN_MAIL, "me@ab.test", -1, r) > 0 && ow_out(r, "OK OW"));
    CHECK(ow_cmd(&OHW, OWN_TEL, "+00 76 123 4567", -1, r) > 0 && ow_out(r, "OK OW"));
    CHECK(owner_line(&OHW, r, 200) == 38 && ow_out(r, "O|Emek Suna|me@ab.test|+00 76 123 4567"));
    {
        int ops = fl_ops;
        CHECK(ow_cmd(&OHW, OWN_MAIL, "me@ab.test", -1, r) > 0 && ow_out(r, "OK OW") && fl_ops == ops);   /* aynı değer: flash'a dokunmaz */
    }
    CHECK(ow_cmd(&OHW, OWN_NAME, "", 0, r) > 0 && ow_out(r, "OK OW"));                /* boş: siler */
    CHECK(ow_cmd(&OHW, OWN_MAIL, "", 0, r) > 0 && ow_out(r, "OK OW"));
    CHECK(owner_line(&OHW, r, 200) > 0 && ow_out(r, "O|||+00 76 123 4567"));         /* yalnız telefon */
    { uint8_t t[STORE_MAX]; CHECK(store_get(OWN_KEY0 + OWN_NAME, t, STORE_MAX) == -1 && store_get(OWN_KEY0 + OWN_MAIL, t, STORE_MAX) == -1); }
    CHECK(ow_cmd(&OHW, OWN_NAME, "", 0, r) > 0 && ow_out(r, "OK OW"));                /* olmayanı silmek de OK */
    CHECK(ow_cmd(&OHW, OWN_TEL, "", 0, r) > 0 && ow_out(r, "OK OW") && owner_line(&OHW, r, 200) == 4 && ow_out(r, "O|||"));
    CHECK(ow_cmd(&OHW, OWN_MAIL, "me@ab.test", -1, r) > 0 && owner_line(&OHW, r, 200) > 0 && ow_out(r, "O||me@ab.test|"));   /* yalnız e-posta */
    /* reddedilenler: hiçbir şey değişmez */
    {
        uint8_t before[2][STORE_PAGE]; memcpy(before, fl, sizeof fl);
        uint8_t b[80];
        int bad = 0;
        bad += strcmp((owner_write(&OHW, (const uint8_t *) "O", 1, r), r), "ERR OW") != 0;
        bad += strcmp((owner_write(&OHW, (const uint8_t *) "OW", 2, r), r), "ERR OW") != 0;           /* alan yok */
        bad += strcmp((owner_write(&OHW, (const uint8_t *) "OX\x00" "a", 4, r), r), "ERR OW") != 0;   /* 'W' değil */
        bad += strcmp((ow_cmd(&OHW, 3, "a", -1, r), r), "ERR OW") != 0;                                /* alan dışı */
        bad += strcmp((ow_cmd(&OHW, 0xFF, "", 0, r), r), "ERR OW") != 0;                               /* alan dışı silme */
        memset(b, 'x', sizeof b);
        bad += strcmp((ow_cmd(&OHW, OWN_NAME, (const char *) b, 41, r), r), "ERR OW") != 0;
        bad += strcmp((ow_cmd(&OHW, OWN_MAIL, (const char *) b, 61, r), r), "ERR OW") != 0;
        bad += strcmp((ow_cmd(&OHW, OWN_TEL, (const char *) b, 25, r), r), "ERR OW") != 0;
        bad += strcmp((ow_cmd(&OHW, OWN_MAIL, "a|b", -1, r), r), "ERR OW") != 0;
        bad += strcmp((ow_cmd(&OHW, OWN_MAIL, "a\x01", -1, r), r), "ERR OW") != 0;
        bad += strcmp((ow_cmd(&OHW, OWN_MAIL, "x\x00y", 3, r), r), "ERR OW") != 0;
        bad += strcmp((ow_cmd(&OHW, OWN_NAME, "\xC3", -1, r), r), "ERR OW") != 0;
        bad += strcmp((ow_cmd(&OHW, OWN_NAME, "\xED\xA0\x80", -1, r), r), "ERR OW") != 0;
        bad += strcmp((ow_cmd(&OHW, OWN_NAME, "Emek\xC2\x9B", -1, r), r), "ERR OW") != 0;                   /* C1 CSI */
        bad += strcmp((ow_cmd(&OHW, OWN_MAIL, "\xE2\x80\xAE" "em.mp@liam", -1, r), r), "ERR OW") != 0;        /* U+202E */
        bad += strcmp((ow_cmd(&OHW, OWN_TEL, "\xE2\x81\xA6+00\xE2\x81\xA9", -1, r), r), "ERR OW") != 0;  /* U+2066/2069 */
        CHECK(bad == 0 && !memcmp(before, fl, sizeof fl));
        CHECK(owner_line(&OHW, r, 200) > 0 && ow_out(r, "O||me@ab.test|"));
    }
    /* 5. en uzun satır: 128 bayt; açık cevap ve mühürlü çerçeve tek bildirime, cevap tamponuna sığar */
    {
        char nm[41], ml[61], tl[25];
        memset(nm, 'N', 40); nm[40] = 0; memset(ml, 'M', 60); ml[60] = 0; memset(tl, '9', 24); tl[24] = 0;
        CHECK(!strcmp((ow_cmd(&OHW, OWN_NAME, nm, -1, r), r), "OK OW") && !strcmp((ow_cmd(&OHW, OWN_MAIL, ml, -1, r), r), "OK OW")
              && !strcmp((ow_cmd(&OHW, OWN_TEL, tl, -1, r), r), "OK OW"));
        int n = owner_line(&OHW, r, 200);
        CHECK(n == OWN_LINE_MAX && n == (int) strlen(r) && r[0] == 'O' && r[1] == '|' && r[42] == '|' && r[103] == '|');
        CHECK(n <= 150 && n + 21 <= 150 && n + 1 <= 160);
        char r2[OWN_LINE_MAX + 1];
        CHECK(owner_line(&OHW, r2, (int) sizeof r2) == OWN_LINE_MAX && !strcmp(r, r2));
        /* çok baytlı en uzun ad (20 x "ş") */
        char sh[41]; for (int i = 0; i < 40; i += 2) { sh[i] = (char) 0xC5; sh[i + 1] = (char) 0x9F; } sh[40] = 0;
        CHECK(!strcmp((ow_cmd(&OHW, OWN_NAME, sh, -1, r), r), "OK OW") && owner_line(&OHW, r, 200) == OWN_LINE_MAX && !memcmp(r + 2, sh, 40));
    }
    /* 6. depoda geçersiz kayıt (eski ya da bozuk yazma; CRC tutmuş): o alan boş gösterilir, öbürleri durur */
    st_fresh();
    CHECK(store_put(OWN_KEY0 + OWN_NAME, "a|b", 3) == 0 && store_put(OWN_KEY0 + OWN_MAIL, "m@x.y", 5) == 0);
    { uint8_t big[30]; memset(big, '1', sizeof big); CHECK(store_put(OWN_KEY0 + OWN_TEL, big, 30) == 0); }   /* telefon sınırı 24 */
    CHECK(owner_line(&OHW, r, 200) > 0 && ow_out(r, "O||m@x.y|"));
    /* 7. depo hatası: açılmamış depo, ölü flash, tam dolu sayfa. Silme her zaman olur (B1). */
    CHECK(!strcmp((ow_cmd(0, OWN_NAME, "a", -1, r), r), "ERR OW STORE") && !strcmp((ow_cmd(0, OWN_NAME, "", 0, r), r), "ERR OW STORE"));
    st_fresh();
    CHECK(!strcmp((ow_cmd(&OHW, OWN_TEL, "+00 76 123 4567", -1, r), r), "OK OW"));
    fl_dead = 1;
    CHECK(!strcmp((ow_cmd(&OHW, OWN_TEL, "+00 76 000 0000", -1, r), r), "ERR OW STORE"));
    fl_dead = 0;
    CHECK(store_init(&FL) == 0 && owner_line(&OHW, r, 200) > 0 && ow_out(r, "O|||+00 76 123 4567"));
    {
        int k = 0;
        while (st_put((uint8_t) (0xA0 + k), STORE_MAX, 0x32) == 0) k++;
        int k8 = 0;
        while (store_used() < STORE_PAGE && st_put((uint8_t) (0xE0 + k8), 4, 0x33) == 0) k8++;
        CHECK(store_used() == STORE_PAGE);                                        /* canlı kayıtlarla tam dolu */
        CHECK(!strcmp((ow_cmd(&OHW, OWN_NAME, "Emek Suna", -1, r), r), "ERR OW STORE"));
        CHECK(!strcmp((ow_cmd(&OHW, OWN_TEL, "+00 76 123 4568", -1, r), r), "ERR OW STORE"));   /* aynı boyda değiştirme de sığmaz */
        CHECK(owner_line(&OHW, r, 200) > 0 && ow_out(r, "O|||+00 76 123 4567"));
        CHECK(!strcmp((ow_cmd(&OHW, OWN_TEL, "", 0, r), r), "OK OW") && owner_line(&OHW, r, 200) == 4 && !fl_illegal);   /* silme sığar */
    }
    /* 8. "Bütün cihazları unut" (bL CLEAr, main.c forget_key -> peer_forget_all) sahip kartına dokunmaz */
    st_fresh();
    CHECK(!strcmp((ow_cmd(&OHW, OWN_NAME, "Emek Suna", -1, r), r), "OK OW") && !strcmp((ow_cmd(&OHW, OWN_MAIL, "me@ab.test", -1, r), r), "OK OW")
          && !strcmp((ow_cmd(&OHW, OWN_TEL, "+00 76 123 4567", -1, r), r), "OK OW"));
    {
        uint8_t id[8], k[32];
        for (int i = 0; i < PEER_SLOTS; i++) { memset(id, 0x10 + i, 8); memset(k, 0x20 + i, 32); CHECK(peer_add(id, k) == 1); }
        CHECK(peer_count() == PEER_SLOTS);
        CHECK(peer_forget_all() == 1 && peer_count() == 0);
        CHECK(store_compact() == 0);                                              /* main.c: storeCompactReq */
        CHECK(owner_line(&OHW, r, 200) > 0 && ow_out(r, "O|Emek Suna|me@ab.test|+00 76 123 4567"));
    }
    /* 9. Güncelleme: çekirdek biletinde (ota_plan(0)) depo sayfaları silinmez; yeniden açılışta (store_init) kart durur.
          Geri dönüş biletinde (resmi Ollee) depo silinir: kart da gider. */
    {
        OtaPlan k = ota_plan(0), back = ota_plan(TICKET_F_RESTORE);
        uint8_t keep[2][STORE_PAGE]; memcpy(keep, fl, sizeof fl);
        if (k.wipe_store) memset(fl, 0xFF, sizeof fl);
        if (ota_erases_page(k, STORE_PG_HOME)) memset(fl[0], 0xFF, STORE_PAGE);
        if (ota_erases_page(k, STORE_PG_TEMP)) memset(fl[1], 0xFF, STORE_PAGE);
        CHECK(store_init(&FL) == 0 && owner_line(&OHW, r, 200) > 0 && ow_out(r, "O|Emek Suna|me@ab.test|+00 76 123 4567"));
        CHECK(store_init(&FL) == 0 && owner_line(&OHW, r, 200) > 0 && ow_out(r, "O|Emek Suna|me@ab.test|+00 76 123 4567"));   /* ikinci açılış */
        memcpy(fl, keep, sizeof fl);
        CHECK(back.wipe_store == 1);
        if (back.wipe_store) memset(fl, 0xFF, sizeof fl);                         /* main.c store_wipe_pages */
        CHECK(store_init(&FL) == 0 && owner_line(&OHW, r, 200) == 4 && ow_out(r, "O|||"));
    }
    /* 10. Elektrik kesintisi: yazma sırasında kesilirse açılışta ya eski ya yeni değer görünür, karışık ya da bozuk asla */
    {
        int seen_old = 0, seen_new = 0, bad = 0;
        for (long cut = 0; cut < 40; cut++)
        {
            st_fresh();
            CHECK(!strcmp((ow_cmd(&OHW, OWN_NAME, "Emek Suna", -1, r), r), "OK OW"));
            fl_budget = cut;
            ow_cmd(&OHW, OWN_NAME, "Emek Suna Yildiz", -1, r);
            fl_budget = -1; fl_dead = 0;
            CHECK(store_init(&FL) == 0);
            owner_line(&OHW, r, 200);
            if (!strcmp(r, "O|Emek Suna||")) seen_old++;
            else if (!strcmp(r, "O|Emek Suna Yildiz||")) seen_new++;
            else bad++;
        }
        CHECK(bad == 0 && seen_old > 0 && seen_new > 0 && !fl_illegal);
    }
    /* 11. Sıkıştırma isteği (düzeltme 2): yalnız var olan kayıt silinince ya da değişince */
    st_fresh(); ow_changes = 0;
    CHECK(!strcmp((ow_cmd(&OHW, OWN_NAME, "Emek Suna", -1, r), r), "OK OW") && ow_changes == 0);           /* yeni kayıt */
    CHECK(!strcmp((ow_cmd(&OHW, OWN_NAME, "Emek Suna", -1, r), r), "OK OW") && ow_changes == 0);           /* aynı değer */
    CHECK(!strcmp((ow_cmd(&OHW, OWN_NAME, "Emek Suno", -1, r), r), "OK OW") && ow_changes == 1);           /* aynı boy, değişti */
    CHECK(!strcmp((ow_cmd(&OHW, OWN_NAME, "Emek", -1, r), r), "OK OW") && ow_changes == 2);                /* kısaldı */
    CHECK(!strcmp((ow_cmd(&OHW, OWN_NAME, "", 0, r), r), "OK OW") && ow_changes == 3);                     /* silindi */
    CHECK(!strcmp((ow_cmd(&OHW, OWN_NAME, "", 0, r), r), "OK OW") && ow_changes == 3);                     /* yoktu */
    CHECK(!strcmp((ow_cmd(&OHW, OWN_NAME, "a|b", -1, r), r), "ERR OW") && ow_changes == 3);                /* reddedilen */
    CHECK(!strcmp((ow_cmd(&OHW, OWN_TEL, "+00", -1, r), r), "OK OW") && ow_changes == 3);
    fl_dead = 1;
    CHECK(!strcmp((ow_cmd(&OHW, OWN_TEL, "", 0, r), r), "ERR OW STORE") && ow_changes == 3);              /* yazılamadı: istek yok */
    fl_dead = 0;
    {   /* sıkıştırmadan sonra eski değer sayfada yok */
        CHECK(store_init(&FL) == 0 && !strcmp((ow_cmd(&OHW, OWN_TEL, "+99", -1, r), r), "OK OW") && store_compact() == 0);
        int found = 0;
        for (uint32_t i = 0; i + 4 <= STORE_PAGE; i++) found += !memcmp(fl[0] + i, "+00", 3) || !memcmp(fl[0] + i, "Emek", 4);
        CHECK(found == 0 && owner_line(&OHW, r, 200) > 0 && ow_out(r, "O|||+99"));
    }
    /* 12. Boşluk kuralı (düzeltme 1). Eski saat: dev18'de modüller havuzu 1536'ya kadar doldurmuş (24 x 64, dev19 payından
           büyük; silinmez), çekirdek dev20'nin en kötü durumunda (2416, SK_STEPS yok): canlı 3952. Kart büyüten yazmada sayfada
           en az 64 bayt boş bırakır; çekirdeğin bütün yazmaları, dev21'e geçince ilk SK_STEPS kaydı da, sonra da sığar. Silme
           her zaman geçer. */
    st_fresh(); ow_changes = 0;
    st_kernel_worst_dev20(0x11);
    for (int k = 0; k < MOD_KEYS && store_live() < 2416u + 1536u; k++)
        for (int id = 0; id < MOD_SLOTS && store_live() < 2416u + 1536u; id++) CHECK(st_put(ST_OWN(id, k), STORE_MAX, 0x22) == 0);
    CHECK(store_live() == 3952u);
    {
        char nm[41], ml[61], tl[25];
        memset(nm, 'N', 40); nm[40] = 0; memset(ml, 'M', 60); ml[60] = 0; memset(tl, '9', 24); tl[24] = 0;
        CHECK(!strcmp((ow_cmd(&OHW, OWN_NAME, nm, -1, r), r), "OK OW") && store_live() == 4000u);          /* 4000 + 64 <= 4096 */
        CHECK(!strcmp((ow_cmd(&OHW, OWN_MAIL, ml, -1, r), r), "ERR OW STORE"));                             /* 4064 + 64 > 4096 */
        CHECK(!strcmp((ow_cmd(&OHW, OWN_TEL, tl, -1, r), r), "OK OW") && store_live() == 4032u);           /* tam 4096 - 64 */
        CHECK(!strcmp((ow_cmd(&OHW, OWN_MAIL, "m@test", -1, r), r), "ERR OW STORE"));                       /* 4048 + 64 > 4096 */
        CHECK(!strcmp((ow_cmd(&OHW, OWN_MAIL, "m", -1, r), r), "ERR OW STORE"));                            /* 8 bayt bile */
        CHECK(STORE_PAGE - store_live() >= OWN_SPARE);
        nm[0] = 'X';
        CHECK(!strcmp((ow_cmd(&OHW, OWN_NAME, nm, -1, r), r), "OK OW") && store_live() == 4032u);          /* büyümeyen değiştirme geçer */
        CHECK(!strcmp((ow_cmd(&OHW, OWN_NAME, "Emek", -1, r), r), "OK OW") && store_live() == 3992u);      /* küçülen de */
        CHECK(!strcmp((ow_cmd(&OHW, OWN_NAME, nm, -1, r), r), "OK OW") && store_live() == 4032u);          /* yeniden büyür: 64 kalır */
        /* çekirdek yazmaları her biri 20 kez: hepsi sığar */
        uint8_t menu2[13] = { 5, 0, 1, 2, 3, 0x15, 6, 0x13, 0x14, 0x16, 0x17, 0x18, 0x19 };
        int bad = 0;
        for (int i = 0; i < 20; i++)
        {
            menu2[12] = (uint8_t) (0x19 - (i & 1));
            bad += store_put(7, menu2, 13) != 0;
            bad += st_put(2, 4, (uint8_t) (0x30 + i)) != 0;
            bad += st_put((uint8_t) (PEER_KEY0 + (i & 3)), PEER_REC, (uint8_t) (0x40 + i)) != 0;
            bad += st_put((uint8_t) (ST_SK_MOD + (i & 15)), MOD_REC_OPEN, (uint8_t) (0x60 + i)) != 0;
            bad += st_put((uint8_t) (ST_SK_TXT + (i & 31)), TXT_REC, (uint8_t) (0x50 + i)) != 0;
        }
        CHECK(bad == 0 && !fl_illegal && store_live() == 4032u);
        /* dev21'e geçen bu saatte adım sayarın ilk kaydı (16 bayt) çekirdeğin 64 baytlık boşluğunu yerdi: kaydedilmez (steps_rec_fits),
           sayı yedek yazmaçta sürer; 64 baytlık kayıtların yeniden yazılması hep sığar. Kayıt varsa (aynı boy) her zaman yazılır. */
        CHECK(!steps_rec_fits(0, store_live()) && steps_rec_fits(1, store_live()));
        CHECK(!strcmp((ow_cmd(&OHW, OWN_TEL, "", 0, r), r), "OK OW") && !strcmp((ow_cmd(&OHW, OWN_NAME, "", 0, r), r), "OK OW"));   /* silme */
        CHECK(steps_rec_fits(0, store_live()) && st_put(ST_SK_STEPS, STEPS_REC, 0x81) == 0 && STORE_PAGE - store_live() >= 64u);   /* yer açılınca yazılır */
        CHECK(owner_line(&OHW, r, 200) == 4 && ow_out(r, "O|||"));
    }
    /* 12b. dev21 en kötü durumu (çekirdek 2432 + modüller payla 1408): üç alan sınırında owner_write ile yazılır, 112 boş kalır
           (dev19-20'de 128) */
    st_fresh();
    st_kernel_worst(0x11);
    memset(st_open, 0, sizeof st_open);
    CHECK(st_modules_kset(STORE_MAX, 0x22) == 22 && store_live() == 2432u + MOD_POOL_ALL);
    {
        char nm[41], ml[61], tl[25];
        memset(nm, 'N', 40); nm[40] = 0; memset(ml, 'M', 60); ml[60] = 0; memset(tl, '9', 24); tl[24] = 0;
        CHECK(!strcmp((ow_cmd(&OHW, OWN_NAME, nm, -1, r), r), "OK OW") && !strcmp((ow_cmd(&OHW, OWN_MAIL, ml, -1, r), r), "OK OW")
              && !strcmp((ow_cmd(&OHW, OWN_TEL, tl, -1, r), r), "OK OW"));
        CHECK(store_live() == 2576u + MOD_POOL_ALL && STORE_PAGE - store_live() == 112u && STORE_PAGE - store_live() >= OWN_SPARE);
    }
}

/* main.c 'Y' 'S' gövdesinin test kopyası: yuva durumu (ys_state: 0 yok, 1 çalışıyor, 2 durdu, 3 bozuk) ve st_open main.c'nin
   modState / modOpen'ı; karar gerçek mod_cmd_allowed + mod_ys_verdict'te, pay gerçek mod_quota_ok + mod_pool_ok'ta. */
static uint8_t ys_state[MOD_SLOTS];
static ModBucket ys_cfg[MOD_SLOTS];
static uint32_t ys_ev;                                            /* main.c modCfgEv */
static int ys_cmd(int slot, const uint8_t *v, int n, int pending, int ready, uint32_t now, char *r)
{
    int foreign = slot >= 0 && slot < MOD_SLOTS && st_open[slot] && (ys_state[slot] == 1 || ys_state[slot] == 2);
    if (!mod_cmd_allowed(pending, ready, 'S')) foreign = 0;
    int same = 0, room = 1;
    if (foreign && n >= 0 && n <= STORE_MAX)
    {
        uint8_t cur[STORE_MAX];
        int cn = store_get(ST_OWN(slot, MOD_KEY_SETTINGS), cur, STORE_MAX);
        same = (cn < 0 ? 0 : cn) == n && !memcmp(cur, v, (size_t) n);
        if (!same)
        {
            int own[MOD_KEYS];
            uint32_t oo = 0, oa = 0;
            for (int k = 0; k < MOD_KEYS; k++) own[k] = st_len(ST_OWN(slot, k));
            for (int j = 0; j < MOD_SLOTS; j++) if (j != slot) { uint32_t c = st_cost(j); oa += c; if (st_open[j]) oo += c; }
            room = mod_quota_ok(own, MOD_KEY_SETTINGS, n, oo) && mod_pool_ok(own, MOD_KEY_SETTINGS, n, 1, oo, oa);
        }
    }
    ModYsVerdict yv = mod_ys_verdict(foreign, n, same, room, foreign ? &ys_cfg[slot] : 0, now);
    if (yv == MOD_YS_WRITE)
    {
        if (store_put(ST_OWN(slot, MOD_KEY_SETTINGS), v, n)) { strcpy(r, mod_error(MOD_STORE_DOWN)); return 1; }
        ys_ev |= 1u << slot;
    }
    strcpy(r, mod_ys_reply(yv));
    return 1;
}

/* dev21 (Faz 8, Görev 8.1): 6. anahtar kilidi, ayar kovası, 'Y' 'S' / 'Y' 'G' / 'Y' 'M' kararları, MOD_EV_CONFIG teslimi */
static void test_dev21(void)
{
    /* Adım 1: arayüz sabitleri */
    CHECK(MOD_KEY_SETTINGS == 6 && MOD_KEY_SETTINGS == MOD_KEYS - 1);
    CHECK(MOD_EV_CONFIG == 9 && MOD_EV_CONFIG == MOD_EV_TIMER + 1);          /* olay listesinin sonunda */
    /* Adım 2: mod_key_writable tablosu: yabancıda (open = 1) yalnız 6 kapalı, bizim modülde 0..6 açık; aralık dışı 0 */
    for (int open = 0; open <= 1; open++)
    {
        for (int key = 0; key < MOD_KEYS; key++) CHECK(mod_key_writable(open, key) == (open && key == MOD_KEY_SETTINGS ? 0 : 1));
        CHECK(mod_key_writable(open, -1) == 0 && mod_key_writable(open, 7) == 0 && mod_key_writable(open, MOD_KEYS) == 0);
    }
    CHECK(mod_key_writable(2, 6) == 0 && mod_key_writable(2, 5) == 1);       /* sıfır olmayan her open yabancı sayılır */
    /* ayar kovası: modlimit'in yazma kovası işlevleri, ayrı sabitler */
    CHECK(MOD_CFG_CAP == 8u && MOD_CFG_PERIOD_MS == 600000u);
    {
        ModBucket c = { 0 };
        for (int i = 0; i < 8; i++) CHECK(mod_bucket_take(&c, 5000u, MOD_CFG_CAP, MOD_CFG_PERIOD_MS));
        CHECK(!mod_bucket_take(&c, 5000u, MOD_CFG_CAP, MOD_CFG_PERIOD_MS));                         /* 9. alım */
        CHECK(!mod_bucket_take(&c, 5000u + MOD_CFG_PERIOD_MS - 1u, MOD_CFG_CAP, MOD_CFG_PERIOD_MS));
        CHECK(mod_bucket_take(&c, 5000u + MOD_CFG_PERIOD_MS, MOD_CFG_CAP, MOD_CFG_PERIOD_MS));      /* 10 dk sonra 1 hak */
        CHECK(!mod_bucket_take(&c, 5000u + MOD_CFG_PERIOD_MS, MOD_CFG_CAP, MOD_CFG_PERIOD_MS));
    }
    /* Adım 3: k_set'in karar zinciri (main.c yalnız uygular): önce kilit, sonra (yabancıda) aynı değer, kota, kendi kova, ortak kova */
    {
        ModBucket m = { 0 }, all = { 0 };
        /* yabancı, 6. anahtar: her durumda REFUSE; kovalara dokunulmaz (init 0 kalır), suç yok */
        CHECK(mod_kset_verdict(1, MOD_KEY_SETTINGS, 0, 1, &m, &all, 1000u) == MOD_SET_REFUSE && !m.init && !all.init);
        CHECK(mod_kset_verdict(1, MOD_KEY_SETTINGS, 1, 1, &m, &all, 1000u) == MOD_SET_REFUSE && !m.init && !all.init);   /* aynı değer de */
        CHECK(mod_kset_verdict(1, MOD_KEY_SETTINGS, 0, 0, &m, &all, 1000u) == MOD_SET_REFUSE && !m.init && !all.init);
        for (int i = 0; i < 50; i++) CHECK(mod_kset_verdict(1, MOD_KEY_SETTINGS, 0, 1, &m, &all, 1000u) == MOD_SET_REFUSE);   /* sağanak: suç yok */
        CHECK(!m.init && !all.init);
        /* yabancı, öteki anahtarlar: bugünkü mod_set_verdict aynen (8 yazma, 9. BLAME) */
        for (int i = 0; i < 8; i++) CHECK(mod_kset_verdict(1, i % 6, 0, 1, &m, &all, 1000u) == MOD_SET_ALLOW);
        CHECK(mod_kset_verdict(1, 0, 1, 1, &m, &all, 1000u) == MOD_SET_SAME);
        CHECK(mod_kset_verdict(1, 0, 0, 0, &m, &all, 1000u) == MOD_SET_REFUSE);
        CHECK(mod_kset_verdict(1, 0, 0, 1, &m, &all, 1000u) == MOD_SET_BLAME);
        /* kovası boş yabancı 6. anahtara yazmaya kalkınca yine yalnız REFUSE: kilit kovadan önce */
        uint32_t tok = m.tokens, at = m.at;
        CHECK(mod_kset_verdict(1, MOD_KEY_SETTINGS, 0, 1, &m, &all, 1000u + MOD_SET_PERIOD_MS) == MOD_SET_REFUSE && m.tokens == tok && m.at == at);
        /* bizim modül: 6. anahtar dahil kova yok; aynı -> SAME, kota -> REFUSE, yoksa ALLOW */
        ModBucket o = { 0 }, oall = { 0 };
        for (int key = 0; key < MOD_KEYS; key++)
        {
            for (int i = 0; i < 20; i++) CHECK(mod_kset_verdict(0, key, 0, 1, &o, &oall, 1000u) == MOD_SET_ALLOW);
            CHECK(mod_kset_verdict(0, key, 1, 0, &o, &oall, 1000u) == MOD_SET_SAME);
            CHECK(mod_kset_verdict(0, key, 0, 0, &o, &oall, 1000u) == MOD_SET_REFUSE);
        }
        CHECK(!o.init && !oall.init);
        /* aralık dışı anahtar: REFUSE (main.c zaten önceden -1 döner) */
        CHECK(mod_kset_verdict(0, -1, 0, 1, &o, &oall, 1000u) == MOD_SET_REFUSE && mod_kset_verdict(1, 7, 0, 1, &m, &all, 1000u) == MOD_SET_REFUSE);
    }
    /* Adım 4: 'Y' 'G' cevabı "YG|<yuva>|<onaltılık ya da ->" */
    {
        char r[MOD_LIST_CAP + 8];
        uint8_t v[STORE_MAX + 4];
        for (int i = 0; i < (int) sizeof v; i++) v[i] = (uint8_t) (0xF0 ^ i);
        int n = mod_settings_format(r, MOD_LIST_CAP, 3, v, 0);
        CHECK(n == 6 && !strcmp(r, "YG|3|-"));                                          /* anahtar yok */
        CHECK(mod_settings_format(r, MOD_LIST_CAP, 12, v, -1) == 7 && !strcmp(r, "YG|12|-"));   /* store_get -1: yok */
        static const uint8_t one[1] = { 0x0A };
        CHECK(mod_settings_format(r, MOD_LIST_CAP, 0, one, 1) == 7 && !strcmp(r, "YG|0|0a"));
        static const uint8_t three[3] = { 0x01, 0xFF, 0x7C };
        CHECK(mod_settings_format(r, MOD_LIST_CAP, 15, three, 3) == 12 && !strcmp(r, "YG|15|01ff7c"));   /* '|' baytı da onaltılık */
        /* en uzun cevap: 15. yuva, 60 bayt: 3 + 2 + 1 + 120 = 126 (+ sondaki 0), cevap tamponunun altında */
        n = mod_settings_format(r, MOD_LIST_CAP, 15, v, STORE_MAX);
        CHECK(n == 126 && n == (int) strlen(r) && n < MOD_LIST_CAP && !strncmp(r, "YG|15|f0f1f2", 12) && !strcmp(r + 124, "cb"));
        CHECK(MOD_SETTINGS_REPLY_MAX == 127 && MOD_SETTINGS_REPLY_MAX <= MOD_LIST_CAP);
        CHECK(mod_settings_format(r, 127, 15, v, STORE_MAX) == 126);                   /* tam sığar */
        CHECK(mod_settings_format(r, 126, 15, v, STORE_MAX) == 6 && !strcmp(r, "ERR YG"));   /* bir bayt eksik */
        CHECK(mod_settings_format(r, 10, 3, one, 1) == 6 && !strcmp(r, "ERR YG"));     /* cap küçük: kısa cevap sığsa da kesin sınır */
        CHECK(mod_settings_format(r, 7, 3, one, 1) == 6 && !strcmp(r, "ERR YG"));
        r[0] = 'x';
        CHECK(mod_settings_format(r, 6, 3, one, 1) == 0 && r[0] == 0);                /* "ERR YG" de sığmaz */
        CHECK(mod_settings_format(r, MOD_LIST_CAP, 3, v, STORE_MAX + 1) == 6 && !strcmp(r, "ERR YG"));   /* 60'tan uzun değer olmaz */
        CHECK(mod_settings_format(r, MOD_LIST_CAP, 16, one, 1) == 6 && !strcmp(r, "ERR YG"));
        CHECK(mod_settings_format(r, MOD_LIST_CAP, -1, one, 1) == 6 && !strcmp(r, "ERR YG"));
        CHECK(mod_settings_format(r, MOD_LIST_CAP, 3, 0, 1) == 6 && !strcmp(r, "ERR YG"));
    }
    /* Adım 5: 'Y' 'S' kararı (main.c yalnız uygular) ve onay / kurulum beklerken kapalı olması */
    CHECK(!mod_cmd_allowed(1, 0, 'S') && !mod_cmd_allowed(0, 1, 'S') && !mod_cmd_allowed(1, 1, 'S') && mod_cmd_allowed(0, 0, 'S'));
    CHECK(mod_cmd_allowed(1, 0, 'G') && mod_cmd_allowed(0, 1, 'G') && mod_cmd_allowed(1, 1, 'M') && mod_cmd_allowed(0, 0, 'M'));   /* okumalar serbest */
    {
        ModBucket c = { 0 };
        /* sıra: yabancı değil -> BAD; boy -> BAD; aynı -> SAME; kova boş -> BUSY; kota/havuz -> FULL; yoksa WRITE */
        CHECK(mod_ys_verdict(0, 4, 0, 1, &c, 1000u) == MOD_YS_BAD && !c.init);                 /* bizim ya da boş yuva */
        CHECK(mod_ys_verdict(0, 4, 1, 1, &c, 1000u) == MOD_YS_BAD && !c.init);                 /* aynı değer de: yuva önce */
        CHECK(mod_ys_verdict(1, 61, 0, 1, &c, 1000u) == MOD_YS_BAD && mod_ys_verdict(1, -1, 0, 1, &c, 1000u) == MOD_YS_BAD && !c.init);
        CHECK(mod_ys_verdict(1, 61, 1, 1, &c, 1000u) == MOD_YS_BAD);                           /* boy aynı değerden önce */
        CHECK(mod_ys_verdict(1, 60, 1, 0, &c, 1000u) == MOD_YS_SAME && !c.init);               /* aynı: kova, kota, depo dokunulmaz */
        CHECK(mod_ys_verdict(1, 0, 1, 1, &c, 1000u) == MOD_YS_SAME && !c.init);                /* olmayan anahtarı silmek de aynı */
        CHECK(mod_ys_verdict(1, 60, 0, 0, &c, 1000u) == MOD_YS_FULL && c.init && c.tokens == MOD_CFG_CAP);   /* FULL hak harcamaz */
        for (int i = 0; i < 8; i++) CHECK(mod_ys_verdict(1, 1 + i, 0, 1, &c, 1000u) == MOD_YS_WRITE);
        CHECK(c.tokens == 0);
        CHECK(mod_ys_verdict(1, 4, 0, 1, &c, 1000u) == MOD_YS_BUSY);                           /* 9. yazma: BUSY, kimse suçlanmaz */
        CHECK(mod_ys_verdict(1, 4, 0, 0, &c, 1000u) == MOD_YS_BUSY);                           /* kova kotadan önce */
        CHECK(mod_ys_verdict(1, 4, 1, 1, &c, 1000u) == MOD_YS_SAME);                           /* aynı değer kova boşken de OK YS = */
        CHECK(mod_ys_verdict(1, 0, 0, 1, &c, 1000u + MOD_CFG_PERIOD_MS - 1u) == MOD_YS_BUSY);  /* silme de kovadan düşer */
        CHECK(mod_ys_verdict(1, 0, 0, 1, &c, 1000u + MOD_CFG_PERIOD_MS) == MOD_YS_WRITE);      /* 10 dk sonra 1 hak */
        CHECK(mod_ys_verdict(1, 4, 0, 1, &c, 1000u + MOD_CFG_PERIOD_MS) == MOD_YS_BUSY);
        CHECK(!strcmp(mod_ys_reply(MOD_YS_WRITE), "OK YS") && !strcmp(mod_ys_reply(MOD_YS_SAME), "OK YS =")
              && !strcmp(mod_ys_reply(MOD_YS_BAD), "ERR YS") && !strcmp(mod_ys_reply(MOD_YS_BUSY), "ERR YS BUSY")
              && !strcmp(mod_ys_reply(MOD_YS_FULL), "ERR YS FULL") && !strcmp(mod_ys_reply((ModYsVerdict) 99), "ERR YS"));
        /* kova ayrı: modülün yazma kovası (setMod) ve ortak kova 'Y' 'S' ile değişmez; ayar kovası k_set ile değişmez */
        ModBucket own = { 0 }, all = { 0 }, cfg = { 0 };
        for (int i = 0; i < 8; i++) CHECK(mod_ys_verdict(1, 4, 0, 1, &cfg, 2000u) == MOD_YS_WRITE);
        CHECK(!own.init && !all.init);
        for (int i = 0; i < 8; i++) CHECK(mod_kset_verdict(1, 0, 0, 1, &own, &all, 2000u) == MOD_SET_ALLOW);
        CHECK(cfg.tokens == 0 && mod_ys_verdict(1, 4, 0, 1, &cfg, 2000u) == MOD_YS_BUSY);
    }
    /* 'Y' 'S' komut gövdesinin bu sürümü (main.c mod_cmd ile aynı sıra): gerçek depo, gerçek pay işlevleri */
    {
        char r[MOD_LIST_CAP];
        uint8_t v[STORE_MAX + 1];
        st_fresh();
        memset(st_open, 0, sizeof st_open);
        memset(ys_state, 0, sizeof ys_state);
        memset(ys_cfg, 0, sizeof ys_cfg);
        ys_state[2] = 1; st_open[2] = 1;                             /* yabancı, çalışıyor */
        ys_state[3] = 2; st_open[3] = 1;                             /* yabancı, çöktüğü için durdu: yine yazılır */
        ys_state[4] = 1; st_open[4] = 0;                             /* bizim modül */
        ys_state[5] = 3; st_open[5] = 1;                             /* yabancı ama bozuk (flash kayıtla uyuşmuyor) */
        memset(v, 0x5A, sizeof v);
        CHECK(ys_cmd(2, v, 3, 0, 0, 1000u, r) && !strcmp(r, "OK YS") && st_len(ST_OWN(2, 6)) == 3 && ys_ev == 1u << 2);
        CHECK(ys_cmd(2, v, 3, 0, 0, 1000u, r) && !strcmp(r, "OK YS =") && ys_ev == 1u << 2 && ys_cfg[2].tokens == MOD_CFG_CAP - 1u);
        ys_ev = 0;
        CHECK(ys_cmd(3, v, 60, 0, 0, 1000u, r) && !strcmp(r, "OK YS") && st_len(ST_OWN(3, 6)) == 60 && ys_ev == 1u << 3);
        CHECK(ys_cmd(4, v, 3, 0, 0, 1000u, r) && !strcmp(r, "ERR YS") && st_len(ST_OWN(4, 6)) == 0);   /* bizim yuva */
        CHECK(ys_cmd(6, v, 3, 0, 0, 1000u, r) && !strcmp(r, "ERR YS") && st_len(ST_OWN(6, 6)) == 0);   /* boş yuva */
        CHECK(ys_cmd(5, v, 3, 0, 0, 1000u, r) && !strcmp(r, "ERR YS") && st_len(ST_OWN(5, 6)) == 0);   /* bozuk yuva */
        CHECK(ys_cmd(16, v, 3, 0, 0, 1000u, r) && !strcmp(r, "ERR YS"));                                 /* yuva aralık dışı */
        CHECK(ys_cmd(2, v, 61, 0, 0, 1000u, r) && !strcmp(r, "ERR YS") && st_len(ST_OWN(2, 6)) == 3);   /* boy */
        CHECK(ys_cmd(2, v, 4, 1, 0, 1000u, r) && !strcmp(r, "ERR YS") && st_len(ST_OWN(2, 6)) == 3);    /* onay beklerken */
        CHECK(ys_cmd(2, v, 4, 0, 1, 1000u, r) && !strcmp(r, "ERR YS") && st_len(ST_OWN(2, 6)) == 3);    /* kurulum beklerken */
        CHECK(ys_ev == 1u << 3);                                                                         /* reddedilenler olay bırakmaz */
        /* 0 bayt siler (varsayılanlara dönüş), olay bırakır; ikinci silme aynı */
        CHECK(ys_cmd(3, v, 0, 0, 0, 1000u, r) && !strcmp(r, "OK YS") && st_len(ST_OWN(3, 6)) == 0 && ys_ev == 1u << 3);
        CHECK(ys_cmd(3, v, 0, 0, 0, 1000u, r) && !strcmp(r, "OK YS ="));
        /* kova: 2. yuva bir hak harcadı, 7 daha; 9. yazma BUSY, değer değişmez */
        for (int i = 0; i < 7; i++) { v[0] = (uint8_t) i; CHECK(ys_cmd(2, v, 3, 0, 0, 1000u, r) && !strcmp(r, "OK YS")); }
        v[0] = 0x77;
        CHECK(ys_cmd(2, v, 3, 0, 0, 1000u, r) && !strcmp(r, "ERR YS BUSY"));
        { uint8_t g[STORE_MAX]; CHECK(store_get(ST_OWN(2, 6), g, STORE_MAX) == 3 && g[0] == 6); }
        CHECK(ys_cmd(2, v, 3, 0, 0, 1000u + MOD_CFG_PERIOD_MS, r) && !strcmp(r, "OK YS"));               /* 10 dk sonra */
        /* kota: yabancı modül kendi anahtarlarıyla 256'ya yakın; 6. anahtara 60 bayt sığmaz -> FULL, eski değer durur */
        CHECK(st_put(ST_OWN(3, 0), 60, 1) == 0 && st_put(ST_OWN(3, 1), 60, 1) == 0 && st_put(ST_OWN(3, 2), 60, 1) == 0);   /* 192 */
        CHECK(ys_cmd(3, v, 60, 0, 0, 2000u, r) && !strcmp(r, "OK YS") && st_cost(3) == 256u);           /* tam sınır */
        CHECK(st_put(ST_OWN(3, 6), 4, 2) == 0 && st_put(ST_OWN(3, 3), 52, 1) == 0);                     /* 6: 8, 3: 56 -> 64 */
        CHECK(st_cost(3) == 256u);
        CHECK(ys_cmd(3, v, 5, 0, 0, 2000u, r) && !strcmp(r, "ERR YS FULL") && st_len(ST_OWN(3, 6)) == 4);   /* 8 -> 16: 264 */
        CHECK(ys_cmd(3, v, 4, 0, 0, 2000u, r) && !strcmp(r, "OK YS"));                                    /* büyümeyen yazma geçer */
        /* yabancı alt toplamı (768): üç yabancı daha 256 doldurunca dördüncünün ayarı FULL */
        st_fresh(); memset(ys_cfg, 0, sizeof ys_cfg); ys_ev = 0;
        for (int id = 7; id <= 9; id++)
        {
            ys_state[id] = 1; st_open[id] = 1;
            for (int k = 0; k < 4; k++) CHECK(st_put(ST_OWN(id, k), 60, 3) == 0);
        }
        CHECK(ys_cmd(2, v, 1, 0, 0, 3000u, r) && !strcmp(r, "ERR YS FULL") && st_len(ST_OWN(2, 6)) == 0 && ys_ev == 0);
        CHECK(ys_cfg[2].tokens == MOD_CFG_CAP);                                                          /* FULL hak harcamaz */
        CHECK(ys_cmd(2, v, 0, 0, 0, 3000u, r) && !strcmp(r, "OK YS ="));                                /* olmayanı silmek: aynı */
        /* havuz (1408): bizim modüller havuzu doldurunca yabancının ayarı da FULL */
        st_fresh(); memset(ys_cfg, 0, sizeof ys_cfg);
        for (int id = 7; id <= 9; id++) st_open[id] = 0;
        CHECK(st_modules_kset(STORE_MAX, 0x22) == 22);
        CHECK(ys_cmd(2, v, 1, 0, 0, 4000u, r) && !strcmp(r, "ERR YS FULL"));
        memset(st_open, 0, sizeof st_open); memset(ys_state, 0, sizeof ys_state); ys_ev = 0;
    }
    /* Adım 6: manifest bloğu bulucusu ('Y' 'M'): modmanifest.py'nin images vektörleri (ota/app_vectors.py --c, MMV). Okuyucu
       (locate + layout_problems) ile aynı karar bağlanmamış görüntüde ve mod_bind'la bağlanmış halinde (saatteki yuva). */
    {
        static uint8_t buf[MOD_SLOT_SIZE] __attribute__((aligned(8)));
        int bound = 0, boundNeg = 0, need = 0;
        for (int i = 0; i < MMV_N; i++)
        {
            const MmVec *mv = &MMV[i];
            uint32_t st = 77, nn = 77;
            int f = mod_manifest_find(mv->img, (uint32_t) mv->len, -1, &st, &nn);
            CHECK(f == mv->found);
            if (f != mv->found) printf("  MMV %s: bulucu %d, okuyucu %d\n", mv->name, f, mv->found);
            if (mv->found) CHECK(st == (uint32_t) mv->start && nn == (uint32_t) mv->n);
            else CHECK(st == 77 && nn == 77);                                       /* bulamayınca dokunmaz */
            static const int slots[3] = { 0, 9, 15 };
            int here = 0;                                                            /* 9. yuvaya bağlandı */
            for (int k = 0; k < 3; k++)
            {
                memcpy(buf, mv->img, (size_t) mv->len);
                if (mod_bind(buf, (uint32_t) mv->len, slots[k]) != MOD_OK) continue;
                st = nn = 77;
                f = mod_manifest_find(buf, (uint32_t) mv->len, slots[k], &st, &nn);
                CHECK(f == mv->found);
                if (f != mv->found) printf("  MMV %s yuva %d: bulucu %d, okuyucu %d\n", mv->name, slots[k], f, mv->found);
                if (mv->found) CHECK(st == (uint32_t) mv->start && nn == (uint32_t) mv->n && !memcmp(buf + st, mv->img + st, nn));
                CHECK(mod_manifest_find(buf, (uint32_t) mv->len, -1, &st, &nn) == 0);   /* bağlanmış görüntü API 1 baytı taşır */
                if (slots[k] != 9) continue;
                bound++; here = 1;
                if (!mv->found) boundNeg++;
            }
            if (here && (!strcmp(mv->name, "good") || !strcmp(mv->name, "max_2048") || !strcmp(mv->name, "start_48_layout")
                || !strcmp(mv->name, "gap_after_data") || !strcmp(mv->name, "no_rsv_bit") || !strcmp(mv->name, "end_bmf2"))) need++;   /* yerleşim olumsuzları da yuvada */
        }
        CHECK(need == 6 && bound == 31 && boundNeg == 13);                           /* olumsuzlar da yuvada denendi (reloc_into_block kurulamaz: mod_relocate reddeder) */
        printf("manifest bulucusu: %d vektör, %d tanesi yuvaya bağlanıp denendi (%d bloksuz)\n", MMV_N, bound, boundNeg);
        /* başka yuvaya bağlanmış görüntü yanlış yuvayla okunmaz */
        memcpy(buf, MMV[0].img, (size_t) MMV[0].len);
        CHECK(mod_bind(buf, (uint32_t) MMV[0].len, 9) == MOD_OK);
        uint32_t st, nn;
        CHECK(mod_manifest_find(buf, (uint32_t) MMV[0].len, 8, &st, &nn) == 0 && mod_manifest_find(buf, (uint32_t) MMV[0].len, 16, &st, &nn) == 0);
        CHECK(mod_manifest_find(buf, 47, 9, &st, &nn) == 0 && mod_manifest_find(0, 100, 9, &st, &nn) == 0);
        /* 'Y' 'M' cevabı: "YM|<yuva>|<ofset>|<toplam>|<en çok 48 bayt onaltılık>"; ofset ve toplam JSON'a göre (onluk) */
        char r[MOD_LIST_CAP + 8], want[MOD_LIST_CAP + 8];
        const MmVec *g = &MMV[0];
        CHECK(!strcmp(g->name, "good") && g->found && g->n == 647);
        int pieces = 0;
        uint8_t got[2048];
        for (uint32_t off = 0; off < (uint32_t) g->n; off += MOD_MANIFEST_CHUNK)
        {
            int len = mod_manifest_format(r, MOD_LIST_CAP, 9, buf, (uint32_t) g->len, off);
            int head = snprintf(want, sizeof want, "YM|9|%u|%d|", off, g->n);
            uint32_t k = (uint32_t) g->n - off < MOD_MANIFEST_CHUNK ? (uint32_t) g->n - off : MOD_MANIFEST_CHUNK;
            for (uint32_t j = 0; j < k; j++) snprintf(want + head + 2 * j, 3, "%02x", g->img[g->start + off + j]);
            CHECK(len == (int) strlen(r) && !strcmp(r, want));
            for (uint32_t j = 0; j < k; j++) { unsigned x; sscanf(r + head + 2 * j, "%2x", &x); got[off + j] = (uint8_t) x; }
            pieces++;
        }
        CHECK(pieces == 14 && !memcmp(got, g->img + g->start, (size_t) g->n));       /* 647 bayt: 13 x 48 + 23 */
        CHECK(mod_manifest_format(r, MOD_LIST_CAP, 9, buf, (uint32_t) g->len, 646) == 15 && !strcmp(r, "YM|9|646|647|7d"));   /* son bayt "}" */
        CHECK(mod_manifest_format(r, MOD_LIST_CAP, 9, buf, (uint32_t) g->len, 647) == 6 && !strcmp(r, "ERR YM"));    /* ofset = toplam */
        CHECK(mod_manifest_format(r, MOD_LIST_CAP, 9, buf, (uint32_t) g->len, 65535) == 6 && !strcmp(r, "ERR YM"));
        CHECK(mod_manifest_format(r, MOD_LIST_CAP, 8, buf, (uint32_t) g->len, 0) == 6 && !strcmp(r, "YM|8|-"));     /* bu yuvanın bloğu değil */
        memcpy(buf, MMV[12].img, (size_t) MMV[12].len);                                  /* no_rsv_bit: blok yok sayılır */
        CHECK(!strcmp(MMV[12].name, "no_rsv_bit") && mod_bind(buf, (uint32_t) MMV[12].len, 15) == MOD_OK);
        CHECK(mod_manifest_format(r, MOD_LIST_CAP, 15, buf, (uint32_t) MMV[12].len, 0) == 7 && !strcmp(r, "YM|15|-"));
        CHECK(mod_manifest_format(r, MOD_LIST_CAP, 15, buf, (uint32_t) MMV[12].len, 5000) == 7 && !strcmp(r, "YM|15|-"));   /* blok yoksa ofsete bakılmaz */
        /* en uzun cevap: 15. yuva, 2048 baytlık JSON, ofset 1999 (4 hane): "YM|15|1999|2048|" + 96 = 112 (+ sondaki 0) */
        const MmVec *mx = &MMV[6];
        memcpy(buf, mx->img, (size_t) mx->len);
        CHECK(!strcmp(mx->name, "max_2048") && mod_bind(buf, (uint32_t) mx->len, 15) == MOD_OK);
        int len = mod_manifest_format(r, MOD_LIST_CAP, 15, buf, (uint32_t) mx->len, 1999);
        CHECK(len == 112 && len == (int) strlen(r) && !strncmp(r, "YM|15|1999|2048|", 16));
        CHECK(MOD_MANIFEST_REPLY_MAX == 113 && MOD_MANIFEST_REPLY_MAX <= MOD_LIST_CAP);
        CHECK(mod_manifest_format(r, MOD_MANIFEST_REPLY_MAX, 15, buf, (uint32_t) mx->len, 1999) == 112);
        CHECK(mod_manifest_format(r, MOD_MANIFEST_REPLY_MAX - 1, 15, buf, (uint32_t) mx->len, 0) == 6 && !strcmp(r, "ERR YM"));
        r[0] = 'x';
        CHECK(mod_manifest_format(r, 6, 15, buf, (uint32_t) mx->len, 0) == 0 && r[0] == 0);
        CHECK(mod_manifest_format(r, MOD_LIST_CAP, 42, buf, (uint32_t) mx->len, 0) == 6 && !strcmp(r, "ERR YM"));
        CHECK(mod_manifest_format(r, MOD_LIST_CAP, -1, buf, (uint32_t) mx->len, 0) == 6 && !strcmp(r, "ERR YM"));
        CHECK(mod_manifest_format(r, MOD_LIST_CAP, 16, buf, (uint32_t) mx->len, 0) == 6 && !strcmp(r, "ERR YM"));
        /* 2048 baytlık manifest kaç cevapta okunur: 43 (~45, plan) */
        int cnt = 0;
        for (uint32_t off = 0; mod_manifest_format(r, MOD_LIST_CAP, 15, buf, (uint32_t) mx->len, off) > 6; off += MOD_MANIFEST_CHUNK) cnt++;
        CHECK(cnt == 43);
    }
    /* Adım 7: MOD_EV_CONFIG teslimi. Ana döngü benzetimi: her turda yalnız MS_ON yuvaların bekleyen biti bir kez teslim edilip
       silinir; MS_ON olmayanınki bekler, açılınca (INIT'ten sonraki turda) teslim edilir. Komut içinde teslim yok. */
    {
        uint16_t pend = 0;
        CHECK(mod_cfg_take(&pend, 0xFFFFu) == -1 && pend == 0);
        pend = (uint16_t) (1u << 3 | 1u << 7 | 1u << 15);
        uint16_t on = (uint16_t) (1u << 3 | 1u << 15);                             /* 7 durmuş (MS_OFF) */
        CHECK(mod_cfg_take(&pend, on) == 3 && pend == (uint16_t) (1u << 7 | 1u << 15));
        CHECK(mod_cfg_take(&pend, on) == 15 && pend == (uint16_t) (1u << 7));
        CHECK(mod_cfg_take(&pend, on) == -1 && pend == (uint16_t) (1u << 7));      /* bekler */
        CHECK(mod_cfg_take(&pend, on) == -1 && pend == (uint16_t) (1u << 7));
        on |= (uint16_t) (1u << 7);                                                /* 'Y' 'E' ile açıldı */
        CHECK(mod_cfg_take(&pend, on) == 7 && pend == 0);
        CHECK(mod_cfg_take(&pend, on) == -1);                                     /* bir kez */
        /* döngü: 'Y' 'S' iki kez yazsa da (bit zaten kurulu) modül bir olay alır; teslimden sonra yeni yazma yeni olay */
        int calls[MOD_SLOTS] = { 0 };
        pend = 0;
        pend |= 1u << 2; pend |= 1u << 2;                                          /* iki yazma, tur arası */
        for (int turn = 0; turn < 5; turn++)
        {
            int id;
            while ((id = mod_cfg_take(&pend, (uint16_t) (1u << 2))) >= 0) calls[id]++;
            if (turn == 2) pend |= 1u << 2;
        }
        CHECK(calls[2] == 2 && pend == 0);
        for (int i = 0; i < MOD_SLOTS; i++) if (i != 2) CHECK(calls[i] == 0);
        CHECK(mod_cfg_take(0, 0xFFFFu) == -1);
    }
    /* 'Y' 'L' ve 'Y' 'I' biçimi dev21'de değişmedi (uygulamanın ayrıştırıcıları aynı kalır) */
    {
        char r[MOD_LIST_CAP];
        ModListEnt e[MOD_SLOTS];
        memset(e, 0, sizeof e);
        e[2] = (ModListEnt) { 1, 0, 0x11u, 0x42393101u };
        e[12] = (ModListEnt) { 2, 1, 0xA0B0C0D0u, 0x12345678u };
        int n = mod_list_format(r, MOD_LIST_CAP, e, 0, 12, 1);
        CHECK(n == (int) strlen(r) && !strcmp(r, "Y|2:1:00000011:42393101:o|12:2:a0b0c0d0:12345678:y|U12W"));
        ModRec fo = { 0 };
        fo.size = 2128; fo.open = 1; fo.has_uid = 1; fo.uid = 0x12345678u;
        for (int i = 0; i < 8; i++) fo.tag[i] = (uint8_t) (0x10 * i + 1);
        static const uint8_t nm[4] = { 'G', 'A', 0, 0 };
        n = mod_info_format(r, MOD_LIST_CAP, 9, 1, nm, 0x00, &fo);
        CHECK(n == (int) strlen(r) && !strcmp(r, "YI|9|47410000|0111213141516171|2128|00|y"));
    }
}

/* ---- adım sayar (dev21, core/steps.h) ---- */
/* k_clock'un dev20'deki gün hesabı (Howard Hinnant), değişmeden: yeni hesap (steps_day) bununla aynı unix vermeli */
static uint32_t old_unix(int yy, int mo, int d, int h, int mi, int sec)
{
    int y = 2000 + yy, m = mo;
    if (m <= 2) y--;
    int era = y / 400, yoe = y - era * 400, doy = (153 * (m + (m > 2 ? -3 : 9)) + 2) / 5 + d - 1;
    int days = era * 146097 + yoe * 365 + yoe / 4 - yoe / 100 + doy - 719468;
    return (uint32_t) days * 86400u + (uint32_t) (h * 3600 + mi * 60 + sec);
}
/* main.c k_clock'un yeni hesabı (aynı ifade) */
static uint32_t new_unix(int yy, int mo, int d, int h, int mi, int sec)
{
    return ((uint32_t) steps_day(2000 + yy, mo, d) - 1u + STEPS_DAY_1970) * 86400u + (uint32_t) (h * 3600 + mi * 60 + sec);
}
static void test_steps(void)
{
    /* steps_day: 2000'den gün + 1 */
    CHECK(steps_day(2000, 1, 1) == 1 && steps_day(2000, 1, 2) == 2 && steps_day(2000, 3, 1) == 61);   /* 2000 artık yıl */
    CHECK(steps_day(2026, 12, 23) == 9854 && steps_day(2026, 12, 24) == 9855);
    CHECK(steps_day(2028, 2, 29) == 10287 && steps_day(2028, 3, 1) == 10288);
    CHECK(steps_day(2099, 12, 31) == 36525 && steps_day(2099, 12, 31) < 65535u);                     /* u16'ya sığar */
    CHECK(steps_day(1999, 12, 31) == 0 && steps_day(2026, 0, 1) == 0 && steps_day(2026, 13, 1) == 0 && steps_day(2026, 1, 0) == 0 && steps_day(2026, 1, 32) == 0);
    /* k_clock'un unix değeri değişmedi: eski vektör ve 2000..2099'un her günü */
    CHECK(old_unix(26, 12, 23, 13, 45, 7) == 1798033507u && new_unix(26, 12, 23, 13, 45, 7) == 1798033507u);
    CHECK(new_unix(0, 1, 1, 0, 0, 0) == 946684800u && new_unix(99, 12, 31, 23, 59, 59) == 4102444799u && new_unix(28, 2, 29, 12, 0, 0) == 1835438400u);
    {
        static const uint8_t DM[12] = { 31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31 };
        int bad = 0, n = 0;
        uint16_t prev = 0;
        for (int y = 0; y <= 99; y++)
            for (int m = 1; m <= 12; m++)
                for (int d = 1; d <= DM[m - 1] + (m == 2 && y % 4 == 0); d++)
                {
                    uint16_t dd = steps_day(2000 + y, m, d);
                    bad += new_unix(y, m, d, 23, 59, 58) != old_unix(y, m, d, 23, 59, 58) || dd != (uint16_t) (prev + 1u);
                    prev = dd; n++;
                }
        CHECK(bad == 0 && n == 36525);
    }

    /* steps_init / steps_get */
    Steps s;
    memset(&s, 0x5A, sizeof s);
    steps_init(&s);
    CHECK(s.on == 1 && s.foreign == 1 && s.today == 0 && s.total == 0 && s.raw == 0 && s.day == 0);
    CHECK(steps_flags(&s) == (STEPS_F_ON | STEPS_F_FOREIGN));
    s.today = 1234; s.total = 99999;
    CHECK(steps_get(&s, STEPS_TODAY, 0, 1) == 1234 && steps_get(&s, STEPS_TOTAL, 0, 1) == 99999);
    CHECK(steps_get(&s, STEPS_TODAY, 1, 1) == 1234 && steps_get(&s, STEPS_TOTAL, 1, 1) == 99999);   /* yabancı okuyabilir (varsayılan) */
    CHECK(steps_get(&s, STEPS_TODAY, 0, 0) == -1 && steps_get(&s, STEPS_TOTAL, 1, 0) == -1);        /* çip yok */
    CHECK(steps_get(&s, 2, 0, 1) == -1 && steps_get(&s, -1, 0, 1) == -1 && steps_get(&s, 0x100, 0, 1) == -1);   /* bilinmeyen what */
    CHECK(steps_set_flags(&s, STEPS_F_ON) == 1 && s.on == 1 && s.foreign == 0);
    CHECK(steps_get(&s, STEPS_TODAY, 1, 1) == -1 && steps_get(&s, STEPS_TOTAL, 1, 1) == -1);        /* yabancı biti kapalı: yabancıya -1 */
    CHECK(steps_get(&s, STEPS_TODAY, 0, 1) == 1234);                                                 /* bizim modül okur */
    CHECK(steps_get(&s, STEPS_TODAY, 2, 1) == -1);                                                   /* sıfır olmayan her open yabancı */
    CHECK(steps_set_flags(&s, 0) == 1 && s.on == 0 && s.foreign == 0);
    CHECK(steps_get(&s, STEPS_TODAY, 0, 1) == -1 && steps_get(&s, STEPS_TOTAL, 0, 1) == -1);        /* kapalı */
    CHECK(steps_set_flags(&s, STEPS_F_FOREIGN) == 1 && steps_get(&s, STEPS_TODAY, 1, 1) == -1);      /* kapalıyken yabancı biti bir şey açmaz */
    CHECK(steps_set_flags(&s, 4) == 0 && steps_set_flags(&s, 0xFF) == 0 && steps_set_flags(&s, -1) == 0 && s.on == 0 && s.foreign == 1);   /* bilinmeyen bit: değişmez */
    CHECK(steps_set_flags(&s, STEPS_F_ALL) == 1 && s.on == 1 && s.foreign == 1);

    /* steps_feed: düz artış */
    steps_init(&s);
    steps_feed(&s, 10, 9854, 60);
    CHECK(s.today == 10 && s.total == 10 && s.raw == 10 && s.day == 9854);
    steps_feed(&s, 110, 9854, 60);
    CHECK(s.today == 110 && s.total == 110 && s.raw == 110);
    steps_feed(&s, 110, 9854, 60);
    CHECK(s.today == 110 && s.total == 110);                                                         /* adım yok */
    /* 16 bit sarma: 65530 -> 10 = 16 adım */
    steps_init(&s); s.raw = 65530; s.day = 9854;
    steps_feed(&s, 10, 9854, 60);
    CHECK(s.today == 16 && s.total == 16 && s.raw == 10);
    /* çipin sıfırlanması: 4000 -> 12, 60 sn: 12 adım */
    steps_init(&s); s.raw = 4000; s.today = 4000; s.total = 4000; s.day = 9854;
    steps_feed(&s, 12, 9854, 60);
    CHECK(s.today == 4012 && s.total == 4012 && s.raw == 12);
    /* hız sınırı: 60 sn'de 5 x 60 + 50 = 350 kabul, 351 sıfırlanma sayılır (d = ham) */
    steps_init(&s); s.raw = 1000; s.day = 9854;
    steps_feed(&s, 1350, 9854, 60);
    CHECK(s.today == 350 && s.total == 350 && s.raw == 1350);
    steps_init(&s); s.raw = 1000; s.day = 9854;
    steps_feed(&s, 1351, 9854, 60);
    CHECK(s.today == 1351 && s.total == 1351 && s.raw == 1351);
    steps_init(&s); s.raw = 0; s.day = 9854;
    steps_feed(&s, 55, 9854, 1);                                                                     /* saniyede bir okuma: 5 + 50 */
    CHECK(s.today == 55);
    steps_init(&s); s.raw = 100; s.day = 9854;
    steps_feed(&s, 160, 9854, 0);                                                                    /* 0 sn: yalnız pay (50); 60 sıfırlanma */
    CHECK(s.today == 160);
    steps_init(&s); s.raw = 100; s.day = 9854;
    steps_feed(&s, 99, 9854, 0xFFFFFFFFu);                                                           /* çok uzun ara: taşmaz, her fark kabul */
    CHECK(s.today == 65535u && s.raw == 99);
    steps_init(&s); s.raw = 100; s.day = 9854;
    steps_feed(&s, 99, 9854, 13100u);                                                                /* 13100 x 5 + 50 >= 65535 */
    CHECK(s.today == 65535u);
    /* steps_chip_reset: önceki ham 0, sayılar kalır */
    steps_init(&s); s.raw = 3000; s.today = 3000; s.total = 7000; s.day = 9854;
    steps_chip_reset(&s);
    CHECK(s.raw == 0 && s.today == 3000 && s.total == 7000 && s.day == 9854);
    steps_feed(&s, 25, 9854, 60);
    CHECK(s.today == 3025 && s.total == 7025);
    /* gece yarısı: 23:59'daki okumadan sonraki fark eski güne, sonra bugün 0; toplam sürer */
    steps_init(&s); s.day = 9854;
    steps_feed(&s, 500, 9854, 60);
    steps_feed(&s, 540, 9855, 60);                                                                   /* 00:00: 40 adım 23:59..00:00 */
    CHECK(s.today == 0 && s.total == 540 && s.day == 9855);
    steps_feed(&s, 560, 9855, 60);
    CHECK(s.today == 20 && s.total == 560);
    /* tarih geri (seyahat, saat dilimi): bugün 0 */
    steps_feed(&s, 600, 9850, 60);
    CHECK(s.today == 0 && s.total == 600 && s.day == 9850);
    steps_feed(&s, 610, 9850, 60);
    CHECK(s.today == 10 && s.total == 610);
    /* saat kurulu değil (gün 0): dönüm yok; sonra aynı gün: sürer */
    steps_init(&s); s.day = 9854; s.today = 300; s.total = 300;
    steps_feed(&s, 20, 0, 60);
    CHECK(s.today == 320 && s.total == 320 && s.day == 9854);                                        /* son bilinen gün tutulur */
    steps_feed(&s, 40, 0, 60);
    CHECK(s.today == 340 && s.day == 9854);
    steps_feed(&s, 50, 9854, 60);                                                                    /* saat kuruldu, aynı gün */
    CHECK(s.today == 350 && s.total == 350 && s.day == 9854);
    /* saat kurulu değil, sonra başka gün: 0 */
    steps_init(&s); s.day = 9854; s.today = 300; s.total = 300;
    steps_feed(&s, 20, 0, 60);
    steps_feed(&s, 30, 9856, 60);
    CHECK(s.today == 0 && s.total == 330 && s.day == 9856);
    /* hiç gün bilinmiyor (ilk açılış, kayıt yok): saat kurulunca o gün benimsenir, adımlar bugünde kalır */
    steps_init(&s);
    steps_feed(&s, 70, 0, 60);
    CHECK(s.today == 70 && s.day == 0);
    steps_feed(&s, 80, 9854, 60);
    CHECK(s.today == 80 && s.total == 80 && s.day == 9854);
    /* toplam 31 bitte sarılır, hiç negatif olmaz; bugün 31 bitte durur */
    steps_init(&s); s.day = 9854; s.total = STEPS_MAX - 5u; s.today = STEPS_MAX - 5u;
    steps_feed(&s, 10, 9854, 60);
    CHECK(s.total == 4u && s.today == STEPS_MAX);
    CHECK(steps_get(&s, STEPS_TOTAL, 0, 1) == 4 && steps_get(&s, STEPS_TODAY, 0, 1) == (int) STEPS_MAX);
    {
        int neg = 0;
        steps_init(&s); s.day = 1;
        for (uint32_t i = 0; i < 200000u; i++) { steps_feed(&s, (uint16_t) (i * 300u), 1, 60); neg |= steps_get(&s, STEPS_TOTAL, 0, 1) < 0 || steps_get(&s, STEPS_TODAY, 0, 1) < 0; }
        CHECK(!neg && s.total <= STEPS_MAX && s.today <= STEPS_MAX);
    }
    steps_init(&s); s.total = 0xFFFFFFFFu; s.today = 0xFFFFFFFFu; s.day = 9854;                     /* bozuk yazmaçtan gelse de */
    steps_feed(&s, 0, 9854, 60);
    CHECK(s.total <= STEPS_MAX && s.today <= STEPS_MAX && steps_get(&s, STEPS_TOTAL, 0, 1) >= 0);

    /* steps_pack / steps_unpack: gidiş dönüş */
    {
        uint8_t v[STEPS_REC + 1];
        Steps a, b;
        steps_init(&a); a.on = 1; a.foreign = 0; a.day = 9854; a.today = 0x01020304u; a.total = 777; a.raw = 55;
        memset(v, 0xEE, sizeof v);
        steps_pack(&a, v);
        CHECK(v[0] == STEPS_FORMAT && v[1] == STEPS_F_ON && v[2] == (9854 & 0xFF) && v[3] == (9854 >> 8)
              && v[4] == 0x04 && v[5] == 0x03 && v[6] == 0x02 && v[7] == 0x01 && v[8] == 0xEE);
        steps_init(&b); b.total = 31; b.raw = 7;
        CHECK(steps_unpack(&b, v, STEPS_REC) == 1);
        CHECK(b.on == 1 && b.foreign == 0 && b.day == 9854 && b.today == 0x01020304u && b.total == 31 && b.raw == 7);   /* toplam ve ham değişmez */
        a.on = 0; a.foreign = 1; a.day = 1; a.today = 0;
        steps_pack(&a, v);
        CHECK(v[1] == STEPS_F_FOREIGN && steps_unpack(&b, v, STEPS_REC) == 1 && b.on == 0 && b.foreign == 1 && b.day == 1 && b.today == 0);
        /* biçim 2 ve boy 7 reddedilir, s değişmez */
        Steps keep = b;
        v[0] = 2;
        CHECK(steps_unpack(&b, v, STEPS_REC) == 0 && !memcmp(&b, &keep, sizeof b));
        v[0] = STEPS_FORMAT;
        CHECK(steps_unpack(&b, v, 7) == 0 && steps_unpack(&b, v, 9) == 0 && steps_unpack(&b, v, 0) == 0 && steps_unpack(&b, v, -1) == 0 && !memcmp(&b, &keep, sizeof b));
        v[1] = 0x07;                                                                                 /* bilinmeyen bayrak biti */
        CHECK(steps_unpack(&b, v, STEPS_REC) == 0 && !memcmp(&b, &keep, sizeof b));
        v[1] = STEPS_F_ALL; v[4] = 0xFF; v[5] = 0xFF; v[6] = 0xFF; v[7] = 0xFF;                       /* bugün 31 bite kırpılır */
        CHECK(steps_unpack(&b, v, STEPS_REC) == 1 && b.today == STEPS_MAX && b.on == 1 && b.foreign == 1);
    }
    /* KApi (dev21): sonuna steps; KAPI_VER 1 kalır, ayrımı size yapar. Çekirdekte (32 bit) sizeof 64, steps 60'ta (svc.c
       _Static_assert); burada (Mac, 64 bit işaretçi) yerleşim aynı kuralla denetlenir. */
    CHECK(MOD_STEPS_TODAY == 0 && MOD_STEPS_TOTAL == 1 && MOD_STEPS_TODAY == STEPS_TODAY && MOD_STEPS_TOTAL == STEPS_TOTAL && KAPI_VER == 1u);
    CHECK(offsetof(KApi, steps) == offsetof(KApi, away) + sizeof(void (*)(void)) && sizeof(KApi) == offsetof(KApi, steps) + sizeof(void (*)(void)));
    if (sizeof(void (*)(void)) == 4) CHECK(sizeof(KApi) == 64 && offsetof(KApi, steps) == 60 && offsetof(KApi, away) == 56);
    {
        KApi k;
        memset(&k, 0, sizeof k);
        k.size = (uint16_t) offsetof(KApi, steps);                                                   /* dev6..dev20 çekirdeğinin tablosu (60 bayt) */
        CHECK(!KAPI_HAS(&k, steps) && KAPI_HAS(&k, away) && KAPI_HAS(&k, timer) && KAPI_HAS(&k, ms));
        k.size = (uint16_t) sizeof(KApi);                                                            /* dev21 */
        CHECK(KAPI_HAS(&k, steps) && KAPI_HAS(&k, away));
        k.size = (uint16_t) offsetof(KApi, away);                                                    /* dev6'dan eski (away yok) */
        CHECK(!KAPI_HAS(&k, away) && !KAPI_HAS(&k, steps) && KAPI_HAS(&k, timer));
        k.size = (uint16_t) (offsetof(KApi, steps) + 1u);                                            /* alanın yarısı yetmez */
        CHECK(!KAPI_HAS(&k, steps));
    }

    /* depoya yazma kararı: kayıt varsa (aynı boy, büyümez) her zaman; yoksa yazmadan sonra sayfada 64 bayt boş kalmalı */
    CHECK(STEPS_STORE_COST == 16u && STEPS_STORE_COST == mod_store_cost(STEPS_REC));
    CHECK(steps_rec_fits(1, STORE_PAGE) && steps_rec_fits(1, 0));
    CHECK(steps_rec_fits(0, STORE_PAGE - 64u - 16u) && !steps_rec_fits(0, STORE_PAGE - 64u - 15u) && !steps_rec_fits(0, 0xFFFFFFFFu));
    CHECK(steps_rec_fits(0, 2560u + MOD_POOL_ALL));                                                 /* dev21: kayıtsız en kötü durumda da sığar */

    /* yedek yazmaç işareti: 0xA5 << 24 | bayraklar << 16 | gün */
    {
        Steps a, b;
        steps_init(&a); a.day = 9854; a.today = 4321; a.total = 87654; a.raw = 12;
        CHECK(steps_bkp_word(&a) == (0xA5000000u | 3u << 16 | 9854u));
        a.foreign = 0;
        CHECK(steps_bkp_word(&a) == (0xA5000000u | 1u << 16 | 9854u));
        a.on = 0; a.foreign = 0; a.day = 0;
        CHECK(steps_bkp_word(&a) == 0xA5000000u);
        steps_init(&b); b.raw = 9;
        CHECK(steps_bkp_load(&b, 4321, 87654, 0xA5000000u | 2u << 16 | 9854u) == 1);
        CHECK(b.today == 4321 && b.total == 87654 && b.day == 9854 && b.on == 0 && b.foreign == 1 && b.raw == 9);
        Steps keep = b;
        CHECK(steps_bkp_load(&b, 1, 2, 0) == 0 && !memcmp(&b, &keep, sizeof b));                    /* silinmiş yazmaç (pil, güncelleme) */
        CHECK(steps_bkp_load(&b, 1, 2, 0xA4030001u) == 0 && !memcmp(&b, &keep, sizeof b));            /* yanlış işaret */
        CHECK(steps_bkp_load(&b, 1, 2, 0xA5040001u) == 0 && steps_bkp_load(&b, 1, 2, 0xA5FF0001u) == 0 && !memcmp(&b, &keep, sizeof b));   /* bilinmeyen bayrak */
        CHECK(steps_bkp_load(&b, 0xFFFFFFFFu, 0x80000005u, 0xA5010002u) == 1 && b.today == STEPS_MAX && b.total == 5u && b.on == 1 && b.foreign == 0 && b.day == 2);
        /* gidiş dönüş */
        steps_init(&a); a.foreign = 0; a.day = 36525; a.today = 9; a.total = 10;
        steps_init(&b);
        CHECK(steps_bkp_load(&b, a.today, a.total, steps_bkp_word(&a)) == 1 && b.day == 36525 && b.today == 9 && b.total == 10 && b.on == 1 && b.foreign == 0);
    }
}

/* Onay kapısı (dev22): açık modülde A'dan önce veri yok; onay 120 sn geçerli; yeni bilet onayı siler. */
static void test_upgate(void)
{
    UpGate g = { 0 };
    upgate_ticket(&g, 0); CHECK(upgate_data_ok(&g));                  /* bizim modül: onay beklenmez */
    upgate_yes(&g, 5u); CHECK(!g.approved);                           /* bizim modülde onay tutulmaz */
    upgate_ticket(&g, 1); CHECK(!upgate_data_ok(&g));                 /* açık: A'dan önce veri yok */
    CHECK(!upgate_expired(&g, 500000u));                              /* onaysızken süre işlemez */
    upgate_yes(&g, 1000u); CHECK(upgate_data_ok(&g));
    CHECK(!upgate_expired(&g, 1000u + UPGATE_DATA_MS - 1u));
    CHECK(upgate_expired(&g, 1000u + UPGATE_DATA_MS));                /* süre doldu: bir kez 1 */
    CHECK(!upgate_data_ok(&g) && !g.approved);                        /* açık kalır, onay gider */
    CHECK(!upgate_expired(&g, 1000u + 2u * UPGATE_DATA_MS));
    upgate_ticket(&g, 1); upgate_yes(&g, 0xFFFFFF00u);
    CHECK(!upgate_expired(&g, 0x00000100u));                          /* 32 bit taşmada işaretli fark */
    CHECK(upgate_expired(&g, 0xFFFFFF00u + UPGATE_DATA_MS));
    upgate_ticket(&g, 1); upgate_yes(&g, 7u); upgate_ticket(&g, 1);
    CHECK(!upgate_data_ok(&g));                                       /* yeni bilet eski onayı siler */
}

/* Saatin ışığı (dev22): 4 süre, 7 renk; varsayılan 2 sn beyaz (dev21 davranışı); bozuk kayıt yok sayılır. */
static void test_light(void)
{
    static const uint32_t MS[LIGHT_DURS] = { 1000u, 2000u, 3000u, 5000u };
    static const int BITS[LIGHT_COLORS] = { 2, 1, 4, 6, 3, 5, 7 };
    Light l;
    uint8_t v[LIGHT_LEN + 1];
    light_init(&l); CHECK(l.dur == 1 && l.color == 6 && light_ms(&l) == 2000u && light_bits(&l) == 7);
    for (int d = 0; d < LIGHT_DURS; d++)
        for (int c = 0; c < LIGHT_COLORS; c++)
        {
            Light m;
            CHECK(light_set(&l, (uint8_t) d, (uint8_t) c));
            CHECK(light_ms(&l) == MS[d] && light_bits(&l) == BITS[c]);
            light_pack(&l, v); CHECK(v[0] == d && v[1] == c);
            light_init(&m); CHECK(light_unpack(&m, v, LIGHT_LEN) && m.dur == d && m.color == c);
        }
    light_init(&l);
    CHECK(!light_set(&l, LIGHT_DURS, 0) && !light_set(&l, 0, LIGHT_COLORS) && l.dur == 1 && l.color == 6 && light_bits(&l) == 7);
    v[0] = 0; v[1] = LIGHT_COLORS; CHECK(!light_unpack(&l, v, LIGHT_LEN));
    v[0] = LIGHT_DURS; v[1] = 0;   CHECK(!light_unpack(&l, v, LIGHT_LEN));
    v[0] = 0; v[1] = 0; v[2] = 0;  CHECK(!light_unpack(&l, v, 1) && !light_unpack(&l, v, 3) && !light_unpack(&l, v, 0));
    CHECK(l.dur == 1 && l.color == 6 && light_bits(&l) == 7);                                /* bozuk kayıtlar değiştirmedi */

    CHECK(LIGHT_HOLD_MS == 120000u);
    LightHold h = { 0, 0, 0 };                               /* sabit ışık (M basılıyken L) */
    CHECK(!light_hold_step(&h, 0, 0, 0));
    CHECK(light_hold_toggle(&h, 1000) && h.on);
    CHECK(!light_hold_toggle(&h, 1100) && h.on);             /* tuş sekmesi hemen söndürmez */
    CHECK(light_hold_step(&h, 0, 0, LIGHT_HOLD_MS - 1));
    CHECK(light_hold_step(&h, 1, 0, 0));                     /* ilk menüden ikinciye: yanmaya devam */
    CHECK(!light_hold_step(&h, 0, 0, 0) && !h.on);           /* ikinciden ilk menüye: söner */
    CHECK(light_hold_toggle(&h, 5000) && light_hold_step(&h, 0, 0, 0));
    CHECK(!light_hold_step(&h, 0, 0, LIGHT_HOLD_MS));        /* saat ekranında da 2 dk tuşsuz söner */
    CHECK(light_hold_toggle(&h, 9000) && !light_hold_step(&h, 0, 1, 0));                     /* ekran uyudu: söner */
    CHECK(light_hold_toggle(&h, 12000) && light_hold_toggle(&h, 13000) && !h.on);            /* ikinci M + L söndürür */
    CHECK(light_hold_toggle(&h, 0xFFFFFFF0u) && !light_hold_toggle(&h, 0x10u) && light_hold_toggle(&h, 0x200u) && !h.on);   /* sayaç taşması */
}

int main(void)
{
    test_keys(); test_menu(); test_lost(); test_display(); test_faces(); test_stopwatch(); test_alarm();
    test_edit(); test_countdown(); test_sleep(); test_sign(); test_store(); test_store_salvage(); test_modlimit(); test_taps(); test_battery(); test_module(); test_module2(); test_open_ticket(); test_open_app_vectors(); test_author(); test_texts(); test_mpu(); test_mpu_module(); test_modptr(); test_mod_budget(); test_approve(); test_cool_left(); test_ota_plan(); test_peers(); test_linkguard(); test_stres_16_modul(); test_dev18(); test_owner(); test_info(); test_dev21(); test_steps(); test_upgate(); test_light();
    printf("%d kontrol, %d hata\n", checks, fails);
    return fails != 0;
}
