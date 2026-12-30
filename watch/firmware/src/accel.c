/*
 * LIS2DUX12 ivmeölçer: tek vuruş bildirimi ve (dev21) çipin gömülü adım sayacı.
 *
 * Kaynaklar:
 *  - Kimlik ve kesme pinleri resmi firmware 00.01.11'den okundu (19 Aralık 2026): sürücü kimliği 0x47
 *    ile karşılaştırıyor; aynı kurulum işlevi PA5 ve PA12'yi yükselen kenar kesmesi yapıyor (çekme yok).
 *    Hangisinin INT1, hangisinin INT2 olduğu bilinmiyor: vuruş ikisine de yönlendirilir, ikisi de dinlenir.
 *  - Yazmaç adresleri, bit yerleşimi ve kurulum sırası ST'nin açık sürücüsünden (lis2dux12-pid,
 *    lis2dux12_reg.h/.c) ve ST'nin vuruş örneğinden (lis2dux12_tap.c: 400 Hz, 8 g, Z ekseni).
 *  - Adım sayar (dev21): ST veri sayfası DS14071 Rev 9 (Mayıs 2026) bölüm 5.3, 5.4, 10.29..10.31, 11, 12.1.4, 12.1.5 ve ST'nin
 *    adım sayar örneği (STMems_Standard_C_drivers, lis2dux12_STdC/examples/lis2dux12_pedometer.c). Açma: CTRL4 EMB_FUNC_EN
 *    (bit 4), en az 5 ms bekleme; gömülü sayfaya FUNC_CFG_ACCESS (0x3F) bit 7 ile geçilir (sayfa açıkken 0x3F yalnız yazılır),
 *    orada EMB_FUNC_EN_A (0x04) PEDO_EN (bit 3), EMB_FUNC_SRC (0x2A) PEDO_RST_STEP (bit 7) sayacı sıfırlar; sayaç 16 bit,
 *    STEP_COUNTER_L/H (0x28, 0x29). Adım sayar 25 Hz'de, güç kipinden bağımsız çalışır (bölüm 5.3); 400 Hz bunun üstündedir.
 *    Vuruş ayarı (ODR, ölçek, kip, eşikler, pin yönlendirme) adım sayar için değişmez; yalnız CTRL4'e EMB_FUNC_EN eklenir.
 *    Debounce varsayılanda (10 adım) kalır: gelişmiş sayfaya yazılmaz. Adım olayı hiçbir pine yönlendirilmez: accel_poll pin
 *    yüksekken vuruş görmezse sayar ve 8. kezde o pini yok sayar (adım kesmesi vuruş hattını kapatırdı); her adımda işlemci de
 *    uyanırdı. Çekirdek sayacı yoklayarak okur (accel_steps).
 *
 * Kesme mandallı (LIR) kurulur: pin, ALL_INT_SRC okunana kadar yüksek kalır. Böylece Stop 2'den
 * olayla uyanan döngü pine bakıp vuruşu kaçırmadan görür.
 *
 * Koruma: bir pin yüksekken çip vuruş bildirmiyorsa ve bu üst üste 8 kez olursa o pin yok sayılır
 * (yanlış pin ya da takılı hat pili bitirmesin). I2C üst üste 8 kez cevap vermezse sürücü kapanır.
 * Gömülü sayfadan ana sayfaya dönüş yazması 3 denemede de olmazsa sürücü kapanır: çip gömülü sayfada kalırsa vuruş okuması yanlış
 * yazmacı okur. Sonraki kurulum, ilk iş ana sayfaya dönüşü yeniden yazar.
 *
 * DURUM: saatte çalışıyor (vuruşlar kullanıcıyla denendi). Pil takıldıktan sonraki kurulum dev21'de düzeltildi.
 * Adım sayar (dev21) saatte henüz denenmedi (Görev 8.10, madde 9..11): 8 g ölçeğin sayma doğruluğuna etkisi bilinmiyor.
 */
#include "accel.h"
#include "i2c.h"

#define REG(a) (*(volatile uint32_t *) (a))
#define RCC_AHB2ENR REG(0x5800004C)
#define GPIOA       0x48000000u
#define ADDR        0x18

#define R_WHO_AM_I      0x0F
#define R_CTRL1         0x10
#define R_CTRL4         0x13
#define R_CTRL5         0x14
#define R_INTERRUPT_CFG 0x17
#define R_MD1_CFG       0x1F
#define R_MD2_CFG       0x20
#define R_ALL_INT_SRC   0x24
#define R_EN_DEVICE_CFG 0x3E
#define R_FUNC_CFG_ACCESS 0x3F             /* bit 7: gömülü sayfa; o sayfa açıkken yalnız yazılır */
#define R_TAP_CFG0      0x6F
/* gömülü sayfa (FUNC_CFG_ACCESS bit 7 = 1) */
#define E_EMB_FUNC_EN_A   0x04
#define E_STEP_COUNTER_L  0x28
#define E_EMB_FUNC_SRC    0x2A
#define CTRL4_EMB_FUNC_EN 0x10

static int ok;
static uint8_t dead, stuck[2], errs;
static uint8_t stepsWant = 1, stepsOn, embStuck;  /* istenen; çipte çalışıyor; ana sayfaya dönülemedi */
static void (*delayFn)(int);                       /* accel_steps_on yeniden kurarken */

int accel_ok(void) { return ok; }
int accel_dead(void) { return dead; }
int accel_pins(void) { uint32_t v = REG(GPIOA + 0x10); return (int) (((v >> 5) & 1u) | (((v >> 12) & 1u) << 1)); }
int accel_reg_read(uint8_t reg, uint8_t *v, int n) { return i2c_read(ADDR, reg, v, n); }
int accel_reg_write(uint8_t reg, uint8_t v) { return i2c_write(ADDR, reg, &v, 1); }
int accel_steps_ok(void) { return ok && stepsOn; }

/* Gömülü sayfadan ana sayfaya: 3 deneme. Olmazsa embStuck kalır, çağıran sürücüyü kapatır. */
static int emb_leave(void)
{
    for (int i = 0; i < 3; i++)
        if (accel_reg_write(R_FUNC_CFG_ACCESS, 0x00)) { embStuck = 0; return 1; }
    embStuck = 1;
    return 0;
}

int accel_init(void (*delay_ms)(int))
{
    /* yazmaç, değer: ST'nin vuruş örneğindeki ayarlar, yalnız tek vuruş açık ve hemen bildirilir. Adım sayar açıkken CTRL4'e
       EMB_FUNC_EN (0x30) eklenir; gömülü işlevler CTRL5'ten (ODR) hemen önce kurulur, CTRL5 hep en sonda. */
    static const uint8_t cfg[][2] = {
        { R_CTRL4, 0x20 },                 /* BDU (adım sayar açıkken + EMB_FUNC_EN) */
        { R_CTRL1, 0x10 },                 /* adres kendiliğinden artsın */
        { R_TAP_CFG0 + 0, 0xC8 },          /* Z ekseni, ters tepe süresi 4 */
        { R_TAP_CFG0 + 1, 0x28 },          /* önceki durgunluk eşiği 2, sonraki durgunluk süresi 8 */
        { R_TAP_CFG0 + 2, 0x03 },          /* şok bekleme 3 */
        { R_TAP_CFG0 + 3, 0x84 },          /* sonraki durgunluk eşiği 8, gecikme 4 */
        { R_TAP_CFG0 + 4, 0x08 },          /* tepe eşiği 8 (500 mg), gecikmenin bitmesi beklenmez */
        { R_TAP_CFG0 + 5, 0x20 },          /* yalnız tek vuruş */
        { R_TAP_CFG0 + 6, 0x0A },          /* durgunluk örnek sayısı 10 */
        { R_MD1_CFG, 0x08 },               /* vuruş -> INT1 */
        { R_MD2_CFG, 0x08 },               /* vuruş -> INT2 */
        { R_INTERRUPT_CFG, 0x03 },         /* kesmeler açık, mandallı */
        { R_CTRL5, 0xA2 },                 /* 400 Hz düşük güç, 8 g */
    };
    /* gömülü sayfa: adım sayar (ST'nin lis2dux12_pedometer.c örneğindeki sıra); debounce varsayılanda (10 adım) */
    static const uint8_t emb[][2] = {
        { R_FUNC_CFG_ACCESS, 0x80 },       /* gömülü sayfaya geç */
        { E_EMB_FUNC_EN_A, 0x08 },         /* PEDO_EN */
        { E_EMB_FUNC_SRC, 0x80 },          /* PEDO_RST_STEP: sayaç 0 */
    };
    const unsigned last = sizeof cfg / sizeof cfg[0] - 1;   /* CTRL5 */
    uint8_t v = 0;
    ok = 0; dead = 0; stuck[0] = stuck[1] = 0; errs = 0; stepsOn = 0;
    delayFn = delay_ms;

    RCC_AHB2ENR |= 1u;                                     /* GPIOA */
    for (int pin = 5; pin <= 12; pin += 7)                 /* PA5, PA12: giriş, çekme yok */
    {
        REG(GPIOA + 0x0C) &= ~(3u << (2 * pin));
        REG(GPIOA + 0x00) &= ~(3u << (2 * pin));
    }
    i2c_init();
    if (embStuck) emb_leave();                             /* önceki okuma çipi gömülü sayfada bırakmış olabilir: kimlik ana sayfada */
    /* Pil takıldıktan sonra çip derin uykudadır ve uyandırma yazmasını onaylamayabilir (saatte görüldü,
       19 Aralık 2026: pil değişiminden sonra kurulum başarısız oldu). Yazmanın sonucuna bakılmaz;
       kimlik okunana kadar birkaç kez denenir. */
    int awake = 0;
    for (int i = 0; i < 4 && !awake; i++)
    {
        accel_reg_write(R_EN_DEVICE_CFG, 0x01);            /* derin uykudan çık */
        delay_ms(25);
        awake = accel_reg_read(R_WHO_AM_I, &v, 1) && v == 0x47;
    }
    if (!awake) return 0;
    if (!accel_reg_write(R_CTRL1, 0x20)) return 0;         /* yazılım sıfırlaması */
    int done = 0;
    for (int i = 0; i < 10 && !done; i++)
    {
        delay_ms(1);
        done = accel_reg_read(R_CTRL1, &v, 1) && !(v & 0x20);
    }
    if (!done) return 0;
    for (unsigned i = 0; i < last; i++)
        if (!accel_reg_write(cfg[i][0], (uint8_t) (cfg[i][1] | (cfg[i][0] == R_CTRL4 && stepsWant ? CTRL4_EMB_FUNC_EN : 0))))
            return 0;
    int steps = 0;
    if (stepsWant)
    {
        delay_ms(10);                                      /* EMB_FUNC_EN'den sonra en az 5 ms (veri sayfası) */
        steps = 1;
        for (unsigned i = 0; i < sizeof emb / sizeof emb[0] && steps; i++) steps = accel_reg_write(emb[i][0], emb[i][1]);
        if (!emb_leave()) return 0;                        /* ana sayfaya dönülemedi: vuruş yazmaçları okunamaz */
        if (!steps) accel_reg_write(R_CTRL4, 0x20);        /* adım sayar kurulamadı: vuruş bugünkü gibi sürer */
    }
    if (!accel_reg_write(cfg[last][0], cfg[last][1])) return 0;
    stepsOn = (uint8_t) steps;
    ok = 1;
    return 1;
}

int accel_steps_on(int on)
{
    stepsWant = on != 0;
    if (!ok || !delayFn || stepsOn == stepsWant) return 1; /* şimdi uygulanacak bir şey yok: sonraki accel_init istekle kurar */
    return accel_init(delayFn);                            /* yazılım sıfırlaması ve aynı vuruş ayarıyla yeniden kurulum */
}

int accel_steps(uint16_t *raw)
{
    if (!ok || !stepsOn) return 0;
    uint8_t v[2];
    int got = accel_reg_write(R_FUNC_CFG_ACCESS, 0x80) && accel_reg_read(E_STEP_COUNTER_L, v, 2);
    if (!emb_leave()) { ok = 0; stepsOn = 0; return 0; }   /* çip gömülü sayfada kalmış olabilir: sürücü kapanır, çekirdek yeniden kurar */
    if (!got) return 0;
    *raw = (uint16_t) (v[0] | v[1] << 8);
    return 1;
}

int accel_poll(void)
{
    if (!ok) return 0;
    int hi = accel_pins() & ~dead;
    if (!hi) return 0;
    uint8_t src = 0;
    if (!accel_reg_read(R_ALL_INT_SRC, &src, 1))           /* okumak mandalı bırakır */
    {
        if (++errs >= 8) ok = 0;
        return 0;
    }
    errs = 0;
    if (src & 0x04) { stuck[0] = stuck[1] = 0; return 1; } /* single_tap_all */
    for (int i = 0; i < 2; i++)
        if ((hi >> i) & 1) { if (++stuck[i] >= 8) dead |= (uint8_t) (1u << i); }
    return 0;
}
