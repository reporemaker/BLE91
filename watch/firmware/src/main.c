/*
 * BLE91 çekirdeği.
 *
 * Saat, uyku, pil ölçümü, watchdog ve Bluetooth bağlantısı ollee-mip'in main.c dosyasından
 * alındı (MIT, bkz. LICENSE.ollee-mip). MIP ekran kodu çıkarıldı; ekran lcd.c + core/display.c.
 *
 * DURUM: ana menünün Saat, AL, ST (CN dahil), 00 ve WA (kayıp) yüzleri var. 00'ın
 * 1. sayfasında kalan gün tahmini yok. Uykuda cam boşaltılır ama LCD denetleyicisi kapatılmaz.
 * Doğrulamalı güncelleme, kalıcı depo ve vuruş algılama henüz yok: günlük kullanıma uygun değil.
 *
 * Tuşlar (basılıyken yüksek): MODE PD0, LIGHT PD1, ALARM PE4. Ana menü özgün F-91W gibi (Casio modül 593
 * kılavuzu): L ve A basıldığı an çalışır, ayarda L alanı seçer, A artırır (basılı tutunca hızlı).
 *   M          sonraki yüz; ayardayken kaydet ve saate dön
 *   M uzun     öbür menü
 *   L + A 5 sn güncelleme modu (bootloader, STM_OTA)
 *   M basılıyken L  sabit ışığı açar / kapatır (core/light.h). İkinci menüde yalnız L ışık yakmaz, L modundur
 *   Saat   A 12 / 24 saat; L ışık (2 sn)
 *   AL     L ayar: saat -> dakika -> bitti; A alarm ve çan durumu (10 -> 01 -> 11 -> 00); A basılı deneme çalması
 *   ST     A başlat / durdur; L çalışırken tur, dururken sıfırla
 *   CN     geri sayım, ST'den sonraki yüz. A başlat / duraklat; L duraklamışsa başa al, baştaysa süre ayarı
 *   00     L uzun eşleşme penceresi (2 dk, "bL OPEn"; M kapatır). Kod görününce aynıysa A onaylar; 4 yuva doluysa
 *          sağ üstte yerine yazılacak yuva (1..4). Sonuç 2 sn: "bL On" ya da "bL Err"
 *   00     A sonraki sayfa; 1-2. sayfada L ışık; 3. sayfada L uyku modu, 4. sayfada L süre
 *   SET    ana menünün son yüzü, saat ayarı: saniye yanıp söner. L sıradaki alan: saniye, saat, dakika, ay, gün, yıl,
 *          gün adı dili; A artırır, saniyede sıfırlar (30 ve üstünde dakikayı da artırır)
 *   WA     (yalnız kayıp modunda) sayfalar kendi döner; A durdur / devam; L ışık
 *   Ayar 60 sn tuşsuz kalınca da kaydeder. Çalan alarmı ve geri sayım bitişini herhangi bir tuş susturur; ertelenebilir
 *   alarmda L erteler (5 dk). Uyuyan ekranı ilk tuş yalnız uyandırır.
 * Pil takılırken herhangi bir tuş 1 sn basılı tutulursa da güncelleme moduna geçilir (startup.c ve
 * aşağıdaki açılış penceresi).
 *
 * -DPROBE ile derlenince test firmware'i olur (make firmware-probe): ekran segmentlerini tek tek
 * yakar, I2C'yi tarar, çipin koruma ve flash sınırı yazmaçlarını okur, buzzer'ı dener. Ayrıntı aşağıda,
 * "test firmware'i" başlığında.
 *
 * Sahip kartı (dev19, core/owner.h): ad soyad, e-posta, telefon kalıcı depoda; her BLE91 uygulaması eşleşmeden okur
 * (açık komut 'O' '?', cevap her zaman şifresiz), yalnız oturumlu uygulama yazar/siler ('O' 'W'). Saatte gösterilmez.
 *
 * LED: açılış penceresinde mavi, ışık beyaz,
 * Bluetooth açılamadıysa saniyede bir kısa kırmızı.
 */
#include <stdint.h>
#include <stddef.h>
#include "keys.h"
#include "menu.h"

#include "lcd.h"
#include "display.h"
#include "faces.h"
#include "stopwatch.h"
#include "alarm.h"
#include "edit.h"
#include "countdown.h"
#include "sleepcfg.h"
#include "ticket.h"
#include "pubkey.h"
#include "store.h"
#include "taps.h"
#include "battery.h"
#include "modapi.h"
#include "module.h"
#include "modlimit.h"
#include "approve.h"
#include "upgate.h"
#include "light.h"
#include "svc.h"
#include "mpu.h"
#include "sha256.h"
#include "texts.h"
#include "accel.h"
#include "i2c.h"
#include "proto.h"
#include "peers.h"
#include "linkguard.h"
#include "owner.h"
#include "steps.h"
#ifdef PROBE
#define FW_VER "probe-4"
#else
#define FW_VER "0.9.2"
#endif

/* Derleme bilgisi: ota/sign.py görüntünün içinde bu işareti arar. Bilet bu zamanı ve kart sürümünü taşır. */
#define HW_MAJOR 1
#define HW_MINOR 5
#ifndef BUILD_TIME
#define BUILD_TIME 0u
#endif
/* Açık kapı: doğrulamasız komut/güncelleme içeren yapı (test). sign.py bunu --dev olmadan imzalamaz. */
#if defined(PROBE) || defined(DEV_OPEN_UPDATE)
#define BUILD_OPEN 1u
#else
#define BUILD_OPEN 0u
#endif
/* volatile: derleyici değeri koda gömüp tabloyu atmasın */
static const volatile struct { uint8_t magic[8]; uint32_t time; uint8_t hw[2], open, pad; } build_info =
    { { 'R', 'O', 'B', 'T', 0xA5, 0x5A, 0x01, 0x00 }, BUILD_TIME, { HW_MAJOR, HW_MINOR }, BUILD_OPEN, 0 };

void *memset(void *d, int c, size_t n) { uint8_t *p = d; while (n--) *p++ = (uint8_t) c; return d; }
void *memcpy(void *d, const void *s, size_t n) { uint8_t *p = d; const uint8_t *q = s; while (n--) *p++ = *q++; return d; }

/* startup.c */
void enter_ota(void);
void enter_ota_pages(uint8_t pages);                     /* startup.c: 0x20 yalnız çekirdek, başka her değer tam alan */
void app_restart(void);
void crash_ok(void);
int button_bits(void);   /* bit0 MODE(PD0), bit1 LIGHT(PD1), bit2 ALARM(PE4) */
extern uint32_t boot_csr;

#define REG(a) (*(volatile uint32_t *) (a))
/* RCC */
#define RCC_CR       REG(0x58000000)
#define RCC_CFGR     REG(0x58000008)
#define RCC_AHB2ENR  REG(0x5800004C)
#define RCC_APB1ENR1 REG(0x58000058)
#define RCC_BDCR     REG(0x58000090)
#define RCC_CSR      REG(0x58000094)
/* PWR */
#define PWR_CR1      REG(0x58000400)
#define PWR_C2CR1    REG(0x58000480)
/* RTC */
#define RTC_TR       REG(0x40002800)
#define RTC_DR       REG(0x40002804)
#define RTC_CR       REG(0x40002808)
#define RTC_ISR      REG(0x4000280C)
#define RTC_PRER     REG(0x40002810)
#define RTC_WUTR     REG(0x40002814)
#define RTC_WPR      REG(0x40002824)
#define RTC_SSR      REG(0x40002828)
#define RTC_BKP0R    REG(0x40002850)
#define RTC_BKP2R    REG(0x40002858)          /* Bluetooth başlatma denemeleri: BT_TRIES | sayı */
#define RTC_BKP5R    REG(0x40002864)          /* pil defteri: kullanılan µA·s */
#define RTC_BKP6R    REG(0x40002868)          /* pil defteri: saniye */
#define RTC_BKP7R    REG(0x4000286C)          /* pil defteri: başlangıçta eksik sayılan */
#define RTC_BKP8R    REG(0x40002870)          /* pil defteri işareti | başlangıç alındı */
#define RTC_BKP9R    REG(0x40002874)          /* pil defteri: son günlerin ortalaması */
#define RTC_BKP10R   REG(0x40002878)          /* pil defteri: bugün sayılan */
#define RTC_BKP11R   REG(0x4000287C)          /* pil defteri: bugünün saniyesi */
#define RTC_BKP4R    REG(0x40002860)          /* uyku modu, süresi ve gün adı dili (settings_pack) */
#define RTC_BKP3R    REG(0x4000285C)          /* alarm saati ve durumu (alarm_pack): yeniden başlatmada kalır, pil çıkınca silinir */
#define RTC_BKP12R   REG(0x40002880)          /* adım sayar (dev21, core/steps.h): bugün */
#define RTC_BKP13R   REG(0x40002884)          /* adım sayar: çekirdeğin toplamı */
#define RTC_BKP14R   REG(0x40002888)          /* adım sayar: 0xA5 << 24 | bayraklar << 16 | gün (steps_bkp_word) */
#define RTC_BKP15R   REG(0x4000288C)          /* pil defteri (dev23): son 4 tam gün, h0 | h1 << 16 (batt_hist_pack) */
#define RTC_BKP16R   REG(0x40002890)          /* pil defteri (dev23): h2 | h3 << 16 */
#define BT_TRIES     0xB7000100u
#define BT_TRY_LIMIT 3u
#define CRASHES_NOW  REG(0x2001FFF4)          /* startup.c'nin çökme sayacı */
/* EXTI / SYSCFG */
#define EXTI_RTSR1   REG(0x58000800)
#define EXTI_FTSR1   REG(0x58000804)
#define EXTI_PR1     REG(0x5800080C)
#define EXTI_IMR1    REG(0x58000880)
#define EXTI_EMR1    REG(0x58000884)
#define SYSCFG_EXTICR1 REG(0x40010008)
#define SYSCFG_EXTICR2 REG(0x4001000C)
#define SYSCFG_EXTICR4 REG(0x40010014)
/* IWDG */
#define IWDG_KR      REG(0x40003000)
#define IWDG_PR      REG(0x40003004)
#define IWDG_RLR     REG(0x40003008)
#define IWDG_SR      REG(0x4000300C)
/* ADC1 */
#define ADC_ISR      REG(0x50040000)
#define ADC_CR       REG(0x50040008)
#define ADC_SMPR1    REG(0x50040014)
#define ADC_SQR1     REG(0x50040030)
#define ADC_DR       REG(0x50040040)
#define ADC_CCR      REG(0x50040308)
#define VREFINT_CAL  (*(volatile uint16_t *) 0x1FFF75AA)   /* 3.6 V'taki ham okuma */
/* core */
#define SCB_SCR      REG(0xE000ED10)
#define SYST_CSR     REG(0xE000E010)
#define SYST_RVR     REG(0xE000E014)
#define SYST_CVR     REG(0xE000E018)
/* GPIO */
#define GPIO(p)      (0x48000000u + 0x400u * (p))
#define MODER(p)     REG(GPIO(p) + 0x00)
#define OTYPER(p)    REG(GPIO(p) + 0x04)
#define OSPEEDR(p)   REG(GPIO(p) + 0x08)
#define PUPDR(p)     REG(GPIO(p) + 0x0C)
#define BSRR(p)      REG(GPIO(p) + 0x18)
#define PA 0

#define BKP_MAGIC 0x32F2u          /* resmi firmware'in "takvim ayarlı" işareti */

static void out(int port, int pin, int level)
{
    BSRR(port) = level ? 1u << pin : 1u << (pin + 16);   /* pin sürmeye başlamadan önce seviye */
    OTYPER(port) &= ~(1u << pin);
    OSPEEDR(port) &= ~(3u << (2 * pin));
    PUPDR(port) &= ~(3u << (2 * pin));
    MODER(port) = (MODER(port) & ~(3u << (2 * pin))) | (1u << (2 * pin));
}

/* ---------------------------------------------------------------- uyanıkken ms saati (SysTick: 16 MHz, Bluetooth açıkken 32 MHz) */
static uint32_t lastCvr, rem, msNow, tpm = 16000u;
static uint32_t nowMs(void)
{
    uint32_t c = SYST_CVR;
    uint32_t d = (lastCvr - c) & 0xFFFFFFu;
    lastCvr = c;
    rem += d;
    msNow += rem / tpm;
    rem %= tpm;
    return msNow;
}
static inline void feed(void) { IWDG_KR = 0xAAAA; }
/* "…e kadar" zamanlayıcıları: 0 = kapalı (kurulunca en düşük bit 1). Süresi dolunca 0'a döner: aksi halde
   ms sayacı 2^31'i (24,8 gün) geçince eski değer yeniden "ilerde" görünür, ışık ya da bip 24,8 gün sürerdi. */
#define UNTIL(x) ((x) | 1u)
static int until_on(uint32_t *u, uint32_t t)
{
    if (*u && (int32_t) (*u - t) > 0) return 1;
    *u = 0;
    return 0;
}

/* (reg & mask) == want olana kadar en çok `loops` yoklama; başarıda 1 */
static int waitFor(volatile uint32_t *reg, uint32_t mask, uint32_t want, uint32_t loops)
{
    while (loops--) { if ((*reg & mask) == want) return 1; }
    return 0;
}

/* ---------------------------------------------------------------- watchdog */
static void iwdg_init(void)
{
    IWDG_KR = 0xCCCC;
    IWDG_KR = 0x5555;
    IWDG_PR = 4;                           /* /64 -> ~500 Hz */
    IWDG_RLR = 2500;                       /* ~5 sn, resmi firmware'deki gibi */
    waitFor(&IWDG_SR, 7u, 0u, 200000);
    feed();
}

/* ---------------------------------------------------------------- RTC */
typedef struct { int h, m, s, y, mo, d, wd; } Time;     /* y 0..99, mo 1..12, wd 0 = Pazar */
static int rtcFresh;                                     /* takvim çalışmıyordu: saat telefondan istenir */
static uint32_t secsSinceBoot;
const char *clockSrc = "LSE";                            /* ble_app.c okur */

static int bcd(uint32_t v) { return (int) ((v >> 4) * 10 + (v & 15)); }
static uint32_t tobcd(int v) { return (uint32_t) ((v / 10) << 4 | (v % 10)); }
static int weekday(int y, int m, int d)                 /* Sakamoto, 0 = Pazar, y = tam yıl */
{
    static const int t[12] = { 0, 3, 2, 5, 0, 3, 5, 1, 4, 6, 2, 4 };
    if (m < 3) y -= 1;
    return (y + y / 4 - y / 100 + y / 400 + t[m - 1] + d) % 7;
}
static void rtc_unlock(void) { RTC_WPR = 0xCA; RTC_WPR = 0x53; }
static void rtc_lock(void) { RTC_WPR = 0xFF; }

static void rtc_set(const Time *t)
{
    int wd = weekday(2000 + t->y, t->mo, t->d);
    rtc_unlock();
    RTC_ISR = RTC_ISR | (1u << 7);                       /* INIT */
    if (waitFor(&RTC_ISR, 1u << 6, 1u << 6, 400000))     /* INITF */
    {
        RTC_TR = tobcd(t->h) << 16 | tobcd(t->m) << 8 | tobcd(t->s);
        RTC_DR = tobcd(t->y) << 16 | (uint32_t) (wd ? wd : 7) << 13 | tobcd(t->mo) << 8 | tobcd(t->d);
        RTC_CR &= ~(1u << 6);                            /* 24 saat biçimi */
    }
    RTC_ISR = RTC_ISR & ~(1u << 7);
    rtc_lock();
    RTC_BKP0R = BKP_MAGIC;
}

static void rtc_read(Time *t)
{
    rtc_unlock();
    RTC_ISR = 0x0001FF5Fu;                               /* RSF temizle: Stop'tan sonra gölge yazmaçlar eski */
    rtc_lock();
    waitFor(&RTC_ISR, 1u << 5, 1u << 5, 20000);
    uint32_t tr = RTC_TR, dr = RTC_DR;                   /* önce TR: DR okunana kadar kilitlenir */
    t->h = bcd((tr >> 16) & 0x3F); t->m = bcd((tr >> 8) & 0x7F); t->s = bcd(tr & 0x7F);
    t->y = bcd((dr >> 16) & 0xFF); t->mo = bcd((dr >> 8) & 0x1F); t->d = bcd(dr & 0x3F);
    t->wd = (int) ((dr >> 13) & 7) % 7;
    if (t->mo < 1 || t->mo > 12) t->mo = 1;
    if (t->d < 1 || t->d > 31) t->d = 1;
    if (t->h > 23) t->h = 0;
    if (t->m > 59) t->m = 0;
    if (t->s > 59) t->s = 0;
}

static void rtc_clear_wakeup(void)
{
    RTC_ISR = ~((1u << 10) | (1u << 7)) | (RTC_ISR & (1u << 7));   /* WUTF */
    EXTI_PR1 = 1u << 19;
}

static void rtc_init(void)
{
    RCC_APB1ENR1 |= 1u << 10;                            /* RTCAPB saati */
    (void) RCC_APB1ENR1;
    PWR_CR1 |= 1u << 8;                                  /* DBP: yedek alan yazılabilir */
    for (volatile int i = 0; i < 1000; i++) {}

    uint32_t bd = RCC_BDCR;
    int sel = (int) ((bd >> 8) & 3u);
    int running = (bd & (1u << 15)) && sel == 1 && (bd & (1u << 1)) && (RTC_ISR & (1u << 4));
    if (!running && (bd & (1u << 15)) && sel == 2 && (RTC_ISR & (1u << 4)))
    {
        RCC_CSR |= 1u;                                   /* önceki LSI yedeği: o takvimi koru */
        waitFor(&RCC_CSR, 2u, 2u, 400000);
        clockSrc = "LSI";
        running = 1;
    }
    if (!running)
    {
        rtcFresh = 1;
        if (sel != 0)                                    /* yanlış ya da durmuş kaynak: yedek alanı sıfırla */
        {
            RCC_BDCR = bd | (1u << 16);
            RCC_BDCR = bd & ~(1u << 16) & ~(3u << 8) & ~(1u << 15);
        }
        RCC_BDCR = (RCC_BDCR & ~(3u << 3)) | (1u << 0);  /* LSE açık, düşük sürüş (resmi firmware gibi) */
        uint32_t t0 = nowMs();
        int ok = 0;
        while (nowMs() - t0 < 3000)
        {
            feed();
            if (RCC_BDCR & (1u << 1)) { ok = 1; break; }
        }
        if (ok)
        {
            RCC_BDCR = (RCC_BDCR & ~(3u << 8)) | (1u << 8);   /* RTC saati = LSE */
            RCC_BDCR |= 1u << 15;
            rtc_unlock();
            RTC_ISR = RTC_ISR | (1u << 7);
            if (waitFor(&RTC_ISR, 1u << 6, 1u << 6, 400000)) RTC_PRER = (15u << 16) | 2047u;   /* 1 Hz */
            RTC_ISR = RTC_ISR & ~(1u << 7);
            rtc_lock();
        }
        else
        {
            RCC_BDCR &= ~1u;                             /* kristal yok: iç ~32 kHz osilatör (günde birkaç dakika kayar) */
            RCC_CSR |= 1u;
            waitFor(&RCC_CSR, 2u, 2u, 400000);
            RCC_BDCR = (RCC_BDCR & ~(3u << 8)) | (2u << 8);
            RCC_BDCR |= 1u << 15;
            clockSrc = "LSI";
            rtc_unlock();
            RTC_ISR = RTC_ISR | (1u << 7);
            if (waitFor(&RTC_ISR, 1u << 6, 1u << 6, 400000)) RTC_PRER = (127u << 16) | 249u;
            RTC_ISR = RTC_ISR & ~(1u << 7);
            rtc_lock();
        }
        Time t = { 0, 0, 0, 27, 1, 1, 0 };           /* takvim kurulmamışsa 1 Ocak 2027 00:00:00 */
        rtc_set(&t);
    }

    rtc_unlock();                                        /* ck_spre üzerinde 1 Hz uyandırma */
    RTC_CR &= ~((1u << 10) | (1u << 14));
    waitFor(&RTC_ISR, 1u << 2, 1u << 2, 400000);
    RTC_WUTR = 0;
    RTC_CR = (RTC_CR & ~7u & ~(1u << 5)) | 4u;           /* WUCKSEL = ck_spre; BYPSHAD kapalı (bootloader açıyor) */
    RTC_CR |= (1u << 10) | (1u << 14);
    rtc_lock();
    rtc_clear_wakeup();
}

/* ---------------------------------------------------------------- uyandırma kaynakları ve Stop 2 */
static void wake_init(void)
{
    SYSCFG_EXTICR1 = (SYSCFG_EXTICR1 & ~0x77u) | 0x33u;  /* EXTI0, EXTI1 <- port D */
    SYSCFG_EXTICR2 = (SYSCFG_EXTICR2 & ~0x7u) | 0x4u;    /* EXTI4 <- port E */
    uint32_t lines = (1u << 0) | (1u << 1) | (1u << 4) | (1u << 19);
#ifndef PROBE
    SYSCFG_EXTICR2 &= ~0x70u;                            /* EXTI5 <- PA5 (ivmeölçer kesmesi) */
    SYSCFG_EXTICR4 &= ~0x7u;                             /* EXTI12 <- PA12 (ivmeölçer kesmesi) */
    lines |= (1u << 5) | (1u << 12);
#endif
    EXTI_IMR1 &= ~lines;                                 /* kesme yok: yalnız olay (WFE) */
    EXTI_RTSR1 |= lines;
    EXTI_FTSR1 &= ~lines;
    EXTI_EMR1 |= lines;
    EXTI_PR1 = lines;
    RCC_CFGR |= 1u << 15;                                /* STOPWUCK: HSI16 ile uyan */
}

/* Bluetooth açıkken CPU1 olaylar arasında yine durur (ST örneklerindeki gibi): bağlantıyı kablosuz
   çekirdek tutar, posta kutusu (IPCC, EXTI 36) CPU1'i uyandırır. Durmadan önce iki çekirdek saat
   üzerinde donanım semaforları 3 (RCC) ve 4 (durma girişi) ile anlaşır. Her bekleme sınırlıdır. */
#define HSEM_R(n)    REG(0x58001400u + 4u * (n))
#define HSEM_RLR(n)  REG(0x58001480u + 4u * (n))
#define PWR_EXTSCR   REG(0x58000488)
#define RCC_SMPSCR   REG(0x58000024)
#define EXTI_IMR2    REG(0x58000890)
#define NVIC_ICPR1   REG(0xE000E284)
#define FLASH_ACR    REG(0x58004000)
static int hsemTake(int n) { return HSEM_RLR(n) == 0x80000400u; }
static void hsemGive(int n) { HSEM_R(n) = 0x400u; }
static int hsemWait(int n) { for (int i = 0; i < 200000; i++) if (hsemTake(n)) return 1; return 0; }
static void toHSI(void)
{
    RCC_CR |= 1u << 8;
    waitFor(&RCC_CR, 1u << 10, 1u << 10, 200000);
    RCC_CFGR = (RCC_CFGR & ~3u) | 1u;
    RCC_SMPSCR &= ~3u;
    waitFor(&RCC_CFGR, 0xCu, 0x4u, 200000);
    FLASH_ACR = FLASH_ACR & ~7u;
}
void ble_clock_changed(uint32_t hz)
{
    nowMs(); tpm = hz / 1000u;
    i2c_clock_changed(hz);
}
__attribute__((noinline)) static void cpu_sleep(int radio)
{
    if (!radio) PWR_C2CR1 = (PWR_C2CR1 & ~7u) | 2u;      /* CPU2 (kullanılmıyor) Stop 2'ye izin verir */
    else
    {
        if (!hsemWait(3)) return;                        /* çekirdek saatlerle meşgul: sonra dene */
        if (hsemTake(4)) { if (PWR_EXTSCR & ((1u << 15) | (1u << 10))) { hsemGive(4); toHSI(); } }
        else toHSI();
        hsemGive(3);
        NVIC_ICPR1 = 1u << 12;                           /* IPCC RX: yeni mesaj yeniden bekletir ve uyandırır */
    }
    PWR_CR1 = (PWR_CR1 & ~7u) | 2u;                      /* derin uykuda Stop 2 */
    SCB_SCR |= 1u << 2;
    __asm volatile("dsb\n wfe\n nop");
    SCB_SCR &= ~(1u << 2);
    if (radio)
    {
        hsemGive(4);
        if (hsemWait(3))
        {
            if ((RCC_CFGR & 0xCu) != 0x8u)               /* HSI16 ile uyandı: 32 MHz kristale dön */
            {
                RCC_CR |= 1u << 16;
                FLASH_ACR = (FLASH_ACR & ~7u) | 1u;
                if (waitFor(&RCC_CR, 1u << 17, 1u << 17, 400000))
                {
                    RCC_CFGR = (RCC_CFGR & ~3u) | 2u;
                    waitFor(&RCC_CFGR, 0xCu, 0x8u, 200000);
                }
            }
            hsemGive(3);
        }
        ble_clock_changed((RCC_CFGR & 0xCu) == 0x8u ? 32000000u : 16000000u);
    }
}

/* Kısa uykular: bir tuş basılıyken ya da ışık yanarken döngü 20 ms'de bir döner, arada Stop 2'de
   bekler. RTC uyandırma zamanlayıcısı kısa döneme (RTCCLK / 16 = 2048 Hz) alınır, iş bitince 1 Hz'e
   döner. SysTick Stop 2'de durduğu için geçen süre RTC'nin alt saniyesinden okunur. */
static int wutTicks;
static void wut_mode(int ticks)
{
    rtc_unlock();
    RTC_CR &= ~((1u << 10) | (1u << 14));
    waitFor(&RTC_ISR, 1u << 2, 1u << 2, 400000);
    if (ticks) { RTC_WUTR = (uint32_t) (ticks - 1); RTC_CR = RTC_CR & ~7u; }
    else { RTC_WUTR = 0; RTC_CR = (RTC_CR & ~7u) | 4u; }
    RTC_CR |= (1u << 10) | (1u << 14);
    rtc_lock();
    rtc_clear_wakeup();
    wutTicks = ticks;
}
static int rtcSubMs(void)                                /* içinde bulunulan dakikanın ms'si */
{
    rtc_unlock();
    RTC_ISR = 0x0001FF5Fu;
    rtc_lock();
    waitFor(&RTC_ISR, 1u << 5, 1u << 5, 20000);
    uint32_t ss = RTC_SSR, tr = RTC_TR;
    (void) RTC_DR;
    int pre = (int) (RTC_PRER & 0x7FFFu);
    return bcd(tr & 0x7F) * 1000 + (pre - (int) (ss & 0xFFFFu)) * 1000 / (pre + 1);
}
/* Duvar saati ms'si: RTC'nin alt saniyesinden, uykuda da ilerler. Tuşlar, menü, kronometre ve
   alarm bunu kullanır. nowMs() yalnız uyanıkken sayar (Bluetooth katmanı ve açılış için). */
static uint32_t wallMs;
static int wallLast = -1;
static uint32_t wall_now(void)
{
    int v = rtcSubMs();
    if (wallLast >= 0) { int d = v - wallLast; if (d < 0) d += 60000; wallMs += (uint32_t) d; }
    wallLast = v;
    return wallMs;
}
__attribute__((unused)) static void delay_ms(int ms)                             /* uyanık bekleme (açılışta, kısa) */
{
    uint32_t t0 = nowMs();
    while (nowMs() - t0 < (uint32_t) ms) feed();
}
static void shortSleep(int ms, int radio)
{
    if (ms < 2) ms = 2;
    int ticks = ms * 2048 / 1000;
    wut_mode(ticks < 2 ? 2 : ticks);
    int a = rtcSubMs();
    cpu_sleep(radio);
    int el = rtcSubMs() - a;
    if (el < 0) el += 60000;
    if (el > 2000) el = ms;
    msNow += (uint32_t) el;
}

/* ---------------------------------------------------------------- pil (iç referanstan VDD) */
static int battMv, battery;
__attribute__((unused)) static Batt bl;                                          /* pil defteri (core/battery.h) */
#define BL_MAGIC 0xBA770000u
static int batt_read(void)
{
    int mv = 0;
    RCC_AHB2ENR |= 1u << 13;
    (void) RCC_AHB2ENR;
    ADC_CCR = (ADC_CCR & ~(3u << 16)) | (1u << 16) | (1u << 22);   /* HCLK/1, VREFINT açık */
    ADC_CR = 0;
    ADC_CR = 1u << 28;
    for (volatile int i = 0; i < 2000; i++) {}
    ADC_CR = (1u << 28) | (1u << 31);                    /* kalibrasyon */
    if (waitFor(&ADC_CR, 1u << 31, 0, 400000))
    {
        for (volatile int i = 0; i < 200; i++) {}
        ADC_ISR = 1u;
        ADC_CR = (1u << 28) | 1u;
        if (waitFor(&ADC_ISR, 1u, 1u, 400000))
        {
            ADC_SMPR1 = 7u;
            ADC_SQR1 = 0;
            uint32_t sum = 0, n = 0;
            for (int k = 0; k < 4; k++)
            {
                ADC_ISR = 1u << 2;
                ADC_CR = (1u << 28) | 1u | (1u << 2);
                if (!waitFor(&ADC_ISR, 1u << 2, 1u << 2, 400000)) break;
                sum += ADC_DR & 0xFFFu; n++;
            }
            if (n && sum) mv = (int) ((uint32_t) VREFINT_CAL * 3600u * n / sum);
            ADC_CR = (1u << 28) | 1u | (1u << 1);
            waitFor(&ADC_CR, 1u, 0, 400000);
        }
    }
    ADC_CR = 0;
    ADC_CR = 1u << 29;
    ADC_CCR &= ~(1u << 22);
    RCC_AHB2ENR &= ~(1u << 13);
    if (mv < 1500 || mv > 3700) mv = 0;
    return mv;
}
/* Pil, radyo ya da işlemci çalışırken çöker, dinlenince toparlar. Son bir saatin okumalarından
   (10 dakikada bir) en yükseği alınır: dinlenmiş pil. Yüzde, CR20xx boşalma eğrisini izler. */
static int battHist[6], battN;
static int battPct(int mv)
{
    static const int16_t V[6] = { 2500, 2600, 2700, 2800, 2900, 3000 }, P[6] = { 0, 8, 25, 50, 80, 100 };
    if (mv <= V[0]) return 0;
    for (int i = 1; i < 6; i++) if (mv <= V[i]) return P[i - 1] + (P[i] - P[i - 1]) * (mv - V[i - 1]) / (V[i] - V[i - 1]);
    return 100;
}
static void batt_update(void)
{
    int mv = batt_read();
    if (!mv) return;
    battHist[battN++ % 6] = mv;
    int rest = 0;
    for (int i = 0; i < 6; i++) if (battHist[i] > rest) rest = battHist[i];
    battMv = rest;
#ifdef PROBE
    battery = battPct(rest);
#else
    if (!bl.cap) { battery = battPct(rest); return; }    /* defter henüz açılmadı (açılışın ilk okuması) */
    batt_seed(&bl, battPct(rest));                       /* yalnız defterin ilk saatinde etkili */
    battery = batt_pct(&bl);                             /* yüzde defterden: gerilim ömrün ortasında bilgi vermez */
#endif
}

/* ---------------------------------------------------------------- LED (aktif düşük: PA0 kırmızı, PA1 yeşil, PA2 mavi) */
#ifdef PROBE
#define LED_ON_COLOR 2                                   /* yeşil kalp atışı */
#else
static Light lit;                                        /* saatin ışığı (dev22, core/light.h) */
static LightHold litHold;                                /* sabit ışık: M basılıyken L */
#define LED_ON_COLOR light_bits(&lit)                    /* seçilen renk (dev22, varsayılan beyaz) */
#endif
static void led(int c)                                   /* bitler: 4 kırmızı, 2 yeşil, 1 mavi; 0 = kapalı */
{
    uint32_t v = 0;                                      /* üç pin tek yazmada */
    v |= (c & 4) ? 1u << 16 : 1u << 0;
    v |= (c & 2) ? 1u << 17 : 1u << 1;
    v |= (c & 1) ? 1u << 18 : 1u << 2;
    BSRR(PA) = v;
}

/* ---------------------------------------------------------------- ekran */
static void px(int com, int seg, int on) { lcd_set(com, seg, on); }

/* ---------------------------------------------------------------- buzzer (PB2 = LPTIM1_OUT, PB0 düşükte tutulur)
   LPTIM1 işlemci saatinden beslenir, Stop 2'de durur: ses varken işlemci uyumaz. */
#define LPTIM_ISR    REG(0x40007C00)
#define LPTIM_ICR    REG(0x40007C04)
#define LPTIM_CFGR   REG(0x40007C0C)
#define LPTIM_CR     REG(0x40007C10)
#define LPTIM_CMP    REG(0x40007C14)
#define LPTIM_ARR    REG(0x40007C18)
static void tone_on(uint32_t hz)
{
    REG(0x58000058) |= 1u << 31;                         /* RCC_APB1ENR1: LPTIM1 */
    (void) REG(0x58000058);
    RCC_AHB2ENR |= 1u << 1;                              /* GPIOB */
    REG(0x48000420) = (REG(0x48000420) & ~(0xFu << 8)) | (1u << 8);     /* PB2: AF1 = LPTIM1_OUT */
    REG(0x48000400) = (REG(0x48000400) & ~(3u << 4)) | (2u << 4);
    REG(0x48000418) = 1u << 16;                          /* PB0 düşük: piezonun öbür ucu */
    REG(0x48000400) = (REG(0x48000400) & ~3u) | 1u;      /* PB0 çıkış */
    uint32_t arr = tpm * 1000u / hz;                     /* PCLK1 = işlemci saati, bölücüsüz */
    if (arr > 0xFFFFu) arr = 0xFFFFu;
    LPTIM_CFGR = 0;
    LPTIM_CR = 1u;                                       /* ENABLE: ARR ve CMP ancak açıkken yazılır */
    LPTIM_ICR = 0x7Fu;
    LPTIM_ARR = arr - 1u;
    waitFor(&LPTIM_ISR, 1u << 4, 1u << 4, 200000);       /* ARROK */
    LPTIM_CMP = arr / 2u;
    waitFor(&LPTIM_ISR, 1u << 3, 1u << 3, 200000);       /* CMPOK */
    LPTIM_CR = 1u | (1u << 2);                           /* CNTSTRT: sürekli */
}
static void tone_off(void)
{
    LPTIM_CR = 0;
    REG(0x48000400) &= ~((3u << 4) | 3u);                /* PB2 ve PB0 yeniden giriş */
    REG(0x58000058) &= ~(1u << 31);
}

#ifdef PROBE
/* ---------------------------------------------------------------- test firmware'i
 * Amaç: camdaki her parçanın hangi (COM, SEG) çiftine bağlı olduğunu, ivmeölçerin kimliğini,
 * buzzer pinini ve çipin koruma / flash sınırı ayarlarını öğrenmek. Hiçbir ayarı değiştirmez,
 * I2C'de yalnız okur.
 *
 * Saatte:  açılışta test yazısı görünür: sol üst "MO", sağ üst "19", ana satır "123456".
 *          M / A: tabloda olmayan 8 ek parçayı (simgeler, iki nokta) sırayla yakar; hangi adımda
 *          olunduğu sağ alttaki rakamdan (1..8) okunur. L: test yazısı <-> hepsi açık.
 *          LED yalnız L basılıyken yeşil yanar.
 * Bluetooth (NUS RX'e yazılır, cevap NUS TX'te; araç: ota/probe.py):
 *   'I'             -> "I|OPTR|SFR|SRRVR|paket|flashKB|IDCODE|LCD_SR|lcdOk"   (onaltılık)
 *   'C'             -> "C|18,..."            cevap veren I2C adresleri (onaltılık)
 *   'R' adr yzm n   -> "R|adr|yzm|b0 b1 .."  n bayt oku (n <= 16)
 *   'L' com seg     -> "L|com|seg"           yalnız o segmenti yak (com 0..2, seg 0..31)
 *   'L' 0xFF        -> hepsi açık;  'L' 0xFE -> hepsi kapalı
 *   'N' / 'P'       -> sonraki / önceki segment, "L|com|seg"
 *   'T' 10 karakter -> "OK T"                haneleri 0..9'a yaz (2 gün adı, 2 gün, 6 ana satır)
 *   'X' k           -> "X|k|com|seg"         k. ek parçayı yak (0..7), sağ altta k+1 görünür
 *   'Z' hz_hi hz_lo -> "OK Z"                PB2'de (LPTIM1_OUT) 300 ms kare dalga: buzzer
 */
#define FLASH_OPTR   REG(0x58004020)          /* bit 7:0 RDP: AA = seviye 0, CC = seviye 2, diğeri seviye 1 */
#define FLASH_SFR    REG(0x58004080)          /* bit 7:0 SFSA: kablosuz yığının başladığı sayfa */
#define FLASH_SRRVR  REG(0x58004084)
#define PKG_DATA     (*(volatile uint16_t *) 0x1FFF7500)
#define FLASH_SIZE   (*(volatile uint16_t *) 0x1FFF75E0)
#define DBG_IDCODE   REG(0xE0042000)

static int put(char *r, const char *s);
static char *putNum(char *r, int v);
enum { P_TEXT, P_ALL, P_ONE, P_EXTRA };
static int lcdOk, pMode = P_TEXT, pCom, pSeg, pExtra;
static char pText[11] = "MO19123456";
static void probe_show(void)
{
    lcd_clear();
    if (pMode == P_ALL) lcd_fill();
    else if (pMode == P_TEXT) disp_text(pText, px);
    else if (pMode == P_ONE) lcd_set(pCom, pSeg, 1);
    else
    {
        disp_char(9, (char) ('1' + pExtra), px);          /* adım numarası sağ altta */
        lcd_set(disp_extra[pExtra] >> 6, disp_extra[pExtra] & 0x3F, 1);
    }
    lcd_commit();
}
static void probe_extra(int dir)
{
    pExtra = pMode == P_EXTRA ? (pExtra + dir + DISP_EXTRA_COUNT) % DISP_EXTRA_COUNT : 0;
    pMode = P_EXTRA;
    probe_show();
}
static void probe_step(int dir)
{
    int i = pCom * LCD_SEGS + pSeg + dir, n = LCD_COMS * LCD_SEGS;
    i = (i % n + n) % n;
    pCom = i / LCD_SEGS; pSeg = i % LCD_SEGS; pMode = P_ONE;
    probe_show();
}
static char *putHex(char *r, uint32_t v, int digits)
{
    for (int i = digits - 1; i >= 0; i--) *r++ = "0123456789ABCDEF"[(v >> (4 * i)) & 15];
    *r = 0;
    return r;
}
static void buzz(uint32_t hz)                             /* 300 ms; işlemci uyanık kalır */
{
    if (hz < 200 || hz > 8000) return;
    tone_on(hz);
    for (uint32_t t0 = nowMs(); nowMs() - t0 < 300; ) feed();
    tone_off();
}
static int probe_cmd(const uint8_t *b, int n, char *r)
{
    char *e;
    switch (b[0])
    {
    case 'I':
        e = r + put(r, "I|");
        e = putHex(e, FLASH_OPTR, 8); *e++ = '|';
        e = putHex(e, FLASH_SFR, 8); *e++ = '|';
        e = putHex(e, FLASH_SRRVR, 8); *e++ = '|';
        e = putHex(e, PKG_DATA, 4); *e++ = '|';
        e = putNum(e, FLASH_SIZE); *e++ = '|';
        e = putHex(e, DBG_IDCODE, 8); *e++ = '|';
        e = putHex(e, lcd_status(), 2); *e++ = '|';
        putNum(e, lcdOk);
        return 1;
    case 'C':
        e = r + put(r, "C|");
        for (int a = 0x08; a < 0x78; a++)
        {
            feed();
            if (i2c_probe((uint8_t) a)) { if (e[-1] != '|') *e++ = ','; e = putHex(e, (uint32_t) a, 2); }
            if (e - r > 120) break;
        }
        *e = 0;
        return 1;
    case 'R':
    {
        uint8_t v[16];
        if (n < 4 || b[3] < 1 || b[3] > 16 || !i2c_read(b[1], b[2], v, b[3])) return put(r, "ERR R");
        e = r + put(r, "R|");
        e = putHex(e, b[1], 2); *e++ = '|';
        e = putHex(e, b[2], 2); *e++ = '|';
        for (int i = 0; i < b[3]; i++) { if (i) *e++ = ' '; e = putHex(e, v[i], 2); }
        return 1;
    }
    case 'L':
        if (n >= 2 && b[1] == 0xFF) { pMode = P_ALL; probe_show(); return put(r, "L|ALL"); }
        if (n >= 2 && b[1] == 0xFE) { lcd_clear(); lcd_commit(); return put(r, "L|NONE"); }
        if (n < 3 || b[1] >= LCD_COMS || b[2] >= LCD_SEGS) return put(r, "ERR L");
        pCom = b[1]; pSeg = b[2]; pMode = P_ONE;
        probe_show();
        break;
    case 'T':
        for (int i = 0; i < 10; i++) pText[i] = i + 1 < n ? (char) b[i + 1] : ' ';
        pMode = P_TEXT;
        probe_show();
        return put(r, "OK T");
    case 'X':
        if (n < 2 || b[1] >= DISP_EXTRA_COUNT) return put(r, "ERR X");
        pExtra = b[1]; pMode = P_EXTRA;
        probe_show();
        e = r + put(r, "X|");
        e = putNum(e, pExtra); *e++ = '|';
        e = putNum(e, disp_extra[pExtra] >> 6); *e++ = '|';
        putNum(e, disp_extra[pExtra] & 0x3F);
        return 1;
    case 'N': probe_step(+1); break;
    case 'P': probe_step(-1); break;
    case 'Z':
        if (n < 3) return put(r, "ERR Z");
        buzz((uint32_t) b[1] << 8 | b[2]);
        return put(r, "OK Z");
    default:
        return 0;
    }
    e = r + put(r, "L|");
    e = putNum(e, pCom); *e++ = '|';
    putNum(e, pSeg);
    return 1;
}
#endif

/* ---------------------------------------------------------------- durum */
static Time now_t;
static int lastSec = -1;
static Keys keys;
static Menu menu;
static Lost lost;
#ifndef PROBE
static Stopwatch sw;
static Countdown cd;
static Alarm alarm;
static Settings set;
static Edit ed;
enum { ED_NONE, ED_ALARM, ED_TIMER, ED_TIME };
static int edWhat, edChanged;
static uint8_t eT[6];                                    /* saat ayarının çalışma kopyası: saat, dakika, (saniye), gün, ay, yıl */
static const uint8_t eOrd[6] = { 2, 0, 1, 4, 3, 5 };     /* ayar sırası (özgün Casio): saniye, saat, dakika, ay, gün, yıl -> eT yeri.
                                                            Gün adının dili dev23'ten beri SET'te yok: uygulamanın dilinden gelir */
static int page00 = 1;
static int asleep, showForce;
static int waPage, waPause;                              /* kayıp ekranı: sayfalar 1,6 sn'de bir döner, A durdurur */
static uint32_t waAt;
static Ring ring;
static uint32_t ringAt, ledUntil;
static int ringTune;                                     /* çalan alarmın (ya da denemenin) ritmi */
static Snooze snz;
static uint32_t clickUntil;                              /* başlat / durdur onay bibi */
#endif

/* ---------------------------------------------------------------- Bluetooth (ble_app.c) */
int ble_start(void);
void ble_radio(int on);
int ble_power_state(void);
void ble_poll(void);
void ble_second(void);
int ble_idle(void);
void ble_uid(uint8_t uid[8]);                       /* çip kimliği (adres ve wid bundan) */
int ble_rand(uint8_t *out, size_t n);               /* ProtoHw.rand */
Proto *ble_proto(void);                             /* eşleşme ve oturum motoru (core/proto.h) */
void ble_proto_setup(const ProtoHw *hw, const uint8_t wid[8], const char *ver);
void ble_drop_link(void);                           /* bağlıysa bağlantıyı keser; kopma yolu oturumu düşürür */
int ble_diag(char *r);                              /* 'B' tanı satırı (core/linkguard.h lg_format) */
extern int ble_connected, ble_secure, ble_drop_reason;               /* ble_secure: oturum kuruldu (proto_session) */
enum { BT_OFF, BT_ON, BT_FAILED };
static int bt = BT_OFF;
static uint32_t btSince;
static int btOta;
uint32_t ble_now_ms(void) { return nowMs(); }
void ble_feed(void) { feed(); }
void ble_on_time(int y, int mo, int d, int h, int m, int s)
{
    static const uint8_t DM[12] = { 31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31 };
    if (mo < 1 || mo > 12 || h > 23 || m > 59 || s > 59 || y > 99) return;
    if (d < 1 || d > DM[mo - 1] + (mo == 2 && y % 4 == 0)) return;   /* 31 Şubat olmaz (yıl 2000-2099: 4'e bölünen artık) */
    Time t = { h, m, s, y, mo, d, 0 };
    rtc_set(&t);
    rtcFresh = 0;
    rtc_read(&now_t);
    lastSec = -1;
    wallLast = -1;                                       /* saat sıçradı: duvar saati ms'si bundan etkilenmesin */
}
void ble_on_ota(void) { btOta = 1; }
/* Eşleşme yalnız saatten açılan pencerede başlar: 00 yüzünde L uzun, ekranda "bL OPEn" (kullanıcı kararı, 19 Aralık
   2026). Uygulama katmanında (core/proto.h): pencere tek deneme hakkı verir; kod (P2'den sonra) ekranda görünür, aynıysa
   saatte A onaylar. Pencere eşleşme bitince, M'de, hatada, deneme sürerken bağlantı kopunca, 00'dan çıkınca, Bluetooth
   kapanınca ve açıldıktan 120 sn sonra kapanır. Sonuç 2 sn: "On" ya da "Err". Kayıtlar depoda (core/peers.h).
   PAIR_ASK: "bütün cihazları unut" onayı (A siler, başka tuş iptal). PROBE yapısı eski Bluetooth eşleşmesini kullanır. */
enum { PAIR_NONE, PAIR_OPEN, PAIR_CODE, PAIR_OK, PAIR_FAIL, PAIR_ASK };
/* Bluetooth anahtarı: cama 3 vuruş açar, 5 vuruş kapatır (kullanıcı kararı, 10 Aralık 2026). Ekranda
   2 sn "bL On" / "bL OFF". Açılışta hep açıktır (kapalı kalıp saate ulaşılamaz olmasın diye saklanmaz). */
__attribute__((unused)) static int radioOn = 1;
/* Telefon 2 saat görünmezse Bluetooth kendiliğinden kapanır (kullanıcı kararı, 20 Aralık 2026: pil). 3 vuruş
   yeniden açar. Kendiliğinden kapalıyken kayıp sayacı sürer (kullanıcı 5 vuruşla kapattıysa durur). */
#define AWAY_OFF_SEC (2u * 3600u)
__attribute__((unused)) static int radioAuto;
__attribute__((unused)) static uint32_t awaySecs;
#ifndef PROBE
static int btMsg;                           /* btMsg: 0 yok, 1 On, 2 OFF */
static uint32_t btMsgAt;
static Taps taps;
static int tapCount, tapSeqLast;                         /* deneme sayaçları ('A' komutu) */
#endif
static int pairState;
__attribute__((unused)) static uint32_t pairAt;          /* duvar saati: pencerenin açıldığı ya da sonucun gösterildiği an */
#ifdef PROBE
/* Test yapısı: Bluetooth eşleşmesi (ble_app.c PROBE yolu), bugünkü gibi */
static uint32_t pairKey;
static int pairNew;
void ble_on_passkey(uint32_t key) { pairKey = key; pairState = PAIR_CODE; pairNew = 1; }
int ble_pair_allowed(void) { return 1; }
void ble_on_pair_done(int ok)
{
    if (pairState != PAIR_CODE) return;
    pairState = ok > 0 ? PAIR_OK : ok == 0 ? PAIR_FAIL : PAIR_NONE;
    pairNew = 1;
}
#else
static int pairSlot;                                     /* dört yuva doluyken kodun yanında: yerine yazılacak yuva (0..3), değilse -1 */
int main_pair_window(void) { return pairState == PAIR_OPEN || pairState == PAIR_CODE; }   /* ble_app.c: proto_open'a pencere */
#endif
static uint32_t otaAt;
static OtaPlan otaPlan = { OTA_PAGES_ALL, 0 };          /* core/ticket.h ota_plan: çekirdek bileti 32 sayfa (modüller kalır); geri dönüş bileti hepsi + depo */                                   /* bilet kabul edildi: cevap gittikten sonra güncelleme moduna geç */
static void verify_tick(void) { feed(); nowMs(); }
#ifndef PROBE
/* Eşleşme motorunun donanımı (core/proto.h ProtoHw). Kayıtlar depoda, anahtar 0x10..0x13 (core/peers.h).
   ms: wall_now (RTC'den, uykuda da ilerler, saat ayarında sıçramaz). nowMs uykuda durur: kod ekrandayken saat Stop 2'de
   bekler, 1 sn / 2 sn kuralları duvar saatinde dakikalara uzardı (inceleme 3.2, Critical-1).
   tick: X25519 süresince watchdog; nowMs'i de okur (Bluetooth katmanının sayacı taşmasın). */
static int peer_add_hw(const uint8_t id[8], const uint8_t key[32]);
static int owner_reply(char *r, int rmax);               /* 'O' '?': açık yolda proto_open çağırır (sahip kartı, dev19) */
static const ProtoHw PROTO_HW = { ble_rand, wall_now, peer_find, peer_add_hw, verify_tick, owner_reply };
#endif

#ifndef PROBE
/* ---------------------------------------------------------------- kalıcı depo (core/store.c) ve flash sürücüsü
 * Yalnız şu sayfalara yazılır, başka hiçbir yere (fl_page_ok):
 *   0x080BF000 ev: bootloader güncelleme modunda silmez (0x08007000'den 184 sayfa siler, bu 185.)
 *   0x080BE000 geçici: güncellemede silinir; veri orada yalnız sıkıştırma süresince durur
 *   0x08028000..0x08067FFF modül yuvaları (core/modapi.h); yalnız imzası ve özeti doğrulanmış görüntü yazılır
 * 0x080C0000..0x080CDFFF resmi firmware'in kendi veri alanıdır, dokunulmaz. Eşleşme kayıtları bizim depomuzdadır
 * (core/peers.h, anahtar 0x10..0x13); kablosuz çekirdeğin ortak eşleşme tablosu kullanılmaz.
 * Kablosuz çekirdekle paylaşım ST'nin tarifine göre: flash semaforu (2), silmeden önce yığına haber,
 * her işlemden önce PESD'nin inmesini bekle ve semafor 7'yi al. */
void ble_flash_erase_activity(int on);
#define FLASH_KEYR   REG(0x58004008)
#define FLASH_SR     REG(0x58004010)
#define FLASH_CR     REG(0x58004014)
#define FL_ERRORS    0xC3FAu                             /* OPERR, PROGERR, WRPERR, PGAERR, SIZERR, PGSERR, MISERR, FASTERR, RDERR, OPTVERR */
#define STORE_HOME   STORE_PG_HOME
#define STORE_TEMP   STORE_PG_TEMP
#define MOD_PG_FIRST ((MOD_SLOT_BASE - 0x08000000u) / 4096u)
#define MOD_PG_END   ((MOD_SLOT(MOD_SLOTS) - 0x08000000u) / 4096u)
static int fl_page_ok(uint32_t pg) { return pg == STORE_HOME || pg == STORE_TEMP || (pg >= MOD_PG_FIRST && pg < MOD_PG_END); }
static uint32_t fl_page(int i) { return i == 0 ? STORE_HOME : STORE_TEMP; }
static const uint8_t *fl_base(int i) { return (const uint8_t *) (0x08000000u + fl_page(i) * 4096u); }
static int fl_begin(void)
{
    if (!hsemWait(2)) return 0;
    if (FLASH_CR & (1u << 31)) { FLASH_KEYR = 0x45670123u; FLASH_KEYR = 0xCDEF89ABu; }
    if (FLASH_CR & (1u << 31)) { hsemGive(2); return 0; }
    FLASH_SR = FL_ERRORS | 1u;                           /* eski hata bayraklarını temizle */
    return 1;
}
static void fl_end(void) { FLASH_CR |= 1u << 31; hsemGive(2); }
static int fl_gate(void)                                 /* radyo izin verene kadar bekle */
{
    for (uint32_t i = 0; i < 2000000u; i++)
    {
        if (!(FLASH_SR & (1u << 19)) && hsemTake(7)) return 1;
        if ((i & 0xFFFu) == 0) feed();
    }
    return 0;
}
static int fl_wait(void)
{
    for (uint32_t i = 0; i < 4000000u; i++)
    {
        if (!(FLASH_SR & ((1u << 16) | (1u << 18)))) return !(FLASH_SR & FL_ERRORS);
        if ((i & 0xFFFu) == 0) feed();
    }
    return 0;
}
static int fl_erase_pg(uint32_t pg)
{
    if (!fl_page_ok(pg)) return -1;
    if (!fl_begin()) return -1;
    ble_flash_erase_activity(1);
    int ok = 0;
    if (fl_gate())
    {
        FLASH_CR = (FLASH_CR & ~((0xFFu << 3) | 7u)) | (1u << 1) | (pg << 3);   /* PER + sayfa */
        FLASH_CR |= 1u << 16;                            /* STRT */
        ok = fl_wait();
        FLASH_CR &= ~((1u << 1) | (0xFFu << 3));
        hsemGive(7);
    }
    ble_flash_erase_activity(0);
    fl_end();
    return ok ? 0 : -1;
}
/* Geri dönüşten hemen önce: iki depo sayfası silinir ve hepsinin FF olduğu okunarak doğrulanır (3 deneme).
   Ardından yalnız güncelleme moduna geçilir; depo RAM'de bir daha okunmaz. 1 başarılı. */
static int store_wipe_pages(void)
{
    static const uint32_t pg[2] = { STORE_HOME, STORE_TEMP };
    for (int i = 0; i < 2; i++)
    {
        int ok = 0;
        for (int k = 0; k < 3 && !ok; k++)
        {
            if (fl_erase_pg(pg[i])) continue;
            const volatile uint32_t *w = (const volatile uint32_t *) (0x08000000u + pg[i] * 4096u);
            ok = 1;
            for (int j = 0; j < 1024 && ok; j++) ok = w[j] == 0xFFFFFFFFu;
        }
        if (!ok) return 0;
    }
    return 1;
}
static int fl_prog_at(uint32_t addr, const uint8_t dw[8])
{
    if ((addr & 7u) || addr < 0x08000000u || !fl_page_ok((addr - 0x08000000u) / 4096u)) return -1;
    if (!fl_begin()) return -1;
    int ok = 0;
    if (fl_gate())
    {
        volatile uint32_t *p = (volatile uint32_t *) addr;
        FLASH_CR |= 1u;                                  /* PG */
        p[0] = (uint32_t) dw[0] | (uint32_t) dw[1] << 8 | (uint32_t) dw[2] << 16 | (uint32_t) dw[3] << 24;
        p[1] = (uint32_t) dw[4] | (uint32_t) dw[5] << 8 | (uint32_t) dw[6] << 16 | (uint32_t) dw[7] << 24;
        ok = fl_wait();
        FLASH_CR &= ~1u;
        hsemGive(7);
    }
    fl_end();
    return ok ? 0 : -1;
}
static int fl_erase(int i) { return fl_erase_pg(fl_page(i)); }
static int fl_prog(int i, uint32_t off, const uint8_t dw[8])
{
    if ((off & 7u) || off + 8u > 4096u) return -1;
    return fl_prog_at(0x08000000u + fl_page(i) * 4096u + off, dw);
}
static const StoreHw STORE_HW = { fl_base, fl_erase, fl_prog };
static int storeOk, storeErrs, storeCompactReq;
#ifndef PROBE
/* Silinen ya da yerine yazılan kaydın K'si ev sayfasında sıkıştırmaya kadar durur: unut, K X ve en eskinin yerine
   yazılmasından sonra ana döngü sıkıştırır (silinmiş kayıt kopyalanmaz; geçici sayfa önce silinir). */
static int peer_add_hw(const uint8_t id[8], const uint8_t key[32])
{
    int full = peer_replace_slot() >= 0;
    int ok = peer_add(id, key);
    if (ok && full) storeCompactReq = 1;
    return ok;
}
#endif
enum { SK_ALARM = 1, SK_SETTINGS = 2, SK_COUNTDOWN = 3, SK_LOSTNUM = 4, SK_BATT = 5, SK_BATTCAP = 6, SK_MENU = 7, SK_ALARMS = 8, SK_WA = 9,
       SK_STEPS = 0x0D,                                  /* adım sayar (dev21, core/steps.h steps_pack, 8 bayt) */
       SK_BATTH = 0x0F,                                  /* pil defterinin son 4 tam günü (dev23, batt_hist_pack, 8 bayt); SK_BATT 28 bayt kalır */
       SK_LIGHT = 0x0E };                                /* 0x0E: saatin ışığı (dev22, core/light.h, 2 bayt) */
/* 0x0A..0x0C: sahip kartı (core/owner.h OWN_KEY0: ad, e-posta, telefon). 0x10..0x13: eşleşmiş cihazlar (core/peers.h PEER_KEY0) */
static char lostNum[37];                                 /* kayıp ekranındaki numara; telefondan gelir, geri okunamaz */
static char lostNumNew[37];
static int lostNumPending, lostSoon;
static int waOn = 1;                                     /* kayıp modu ayarı; depoda yoksa açık (geriye uyum) */
static int waPending, waNew;                             /* 'W' 0/1: depoya ana döngü yazar */
/* Telefondan gelen ayarlar ('E') ve menü yerleşimi ('O'): komut yalnız denetler, depoya ana döngü yazar. */
static uint8_t setNew[11], menuNew[2 + 2 * MENU_MAX], menuSaved[2 + 2 * MENU_MAX];
static uint8_t alNew[ALARM_BYTES];                       /* 'C' 'A': bütün alarm yerleri */
static int setPending, menuPending, alPending, tunePending;   /* tunePending: çalınacak ritim + 1 */
static void sput(uint8_t key, const void *v, int n) { if (storeOk && store_put(key, v, n)) storeErrs++; }
/* Yazılabildiyse 1: depo yoksa ya da yazılamadıysa RAM'deki kopya da değişmez (açılışta geri dönmesin). */
static int sput_ok(uint8_t key, const void *v, int n)
{
    if (!storeOk) return 0;
    if (store_put(key, v, n)) { storeErrs++; return 0; }
    return 1;
}
/* Sahip kartı (dev19, core/owner.h): depoda OWN_KEY0 + alan (0x0A..0x0C). Okuma ('O' '?') açık yoldan (proto_open, PROTO_HW.owner)
   ve oturumdan; yazma ('O' 'W') yalnız oturumdan, komutun içinde (K X gibi: cevap gerçeği söylesin, ERR OW STORE).
   Var olan kayıt silinir ya da değişirse sıkıştırma istenir (K X ve bL CLEAr gibi): eski değer ev sayfasında kalmasın. */
static int owner_put(uint8_t key, const void *v, int n) { int e = store_put(key, v, n); if (e) storeErrs++; return e; }
static void owner_changed(void) { storeCompactReq = 1; }
static const OwnerHw OWNER_HW = { store_get, owner_put, store_fits, store_live, owner_changed };
static const OwnerHw *owner_hw(void) { return storeOk ? &OWNER_HW : 0; }
static int owner_reply(char *r, int rmax) { return owner_line(owner_hw(), r, rmax); }
_Static_assert(OWN_LINE_MAX + 1 <= PROTO_REPLY_MAX && PROTO_REPLY_MAX >= 140, "sahip kartı satırı cevap tamponuna sığmalı");
/* Ekran yazılarının düzeltmeleri (core/texts.h): depoda SK_TXT + yer (0..31), RAM'de kopyası. 'V' komutu yalnız
   denetler, depoya ana döngü yazar. */
#define SK_TXT 0x40u
static TxtRec txt[TXT_SLOTS];
static uint32_t txtUsed;
static uint8_t txtNew[TXT_REC];
static int txtNewLen, txtNewSlot, txtPending;            /* txtNewLen 0: o yeri sil */
/* Ham segment ('Q'): saniye boyunca ekranda yalnız istenen teller yanar (düzenleyicinin saatteki önizlemesi
   ve camı tek tek denemek için). Bit (com << 5) | seg. */
static uint8_t rawBits[12];
static uint32_t rawUntil, rawSecs;                     /* rawUntil: ilk çizimde konur (duvar saati) */
static int rawOn, rawNew;
/* Adım sayar (dev21, core/steps.h). Çip sayacı accel_steps ile dakikada bir okunur (bir modül k->steps sorduysa sonraki 2 sn
   saniyede bir: stepsFast), ana döngüde accel_poll ile aynı akışta. Sayılar her okumada yedek yazmaçlara (RTC_BKP12R..14R) yazılır:
   yeniden başlatmada ve çökmede kalır, pil çıkınca ve güncelleme modunda (startup.c ota_handback) silinir. Kalıcı depoya (SK_STEPS)
   yalnız bayrak değişince ('A' 'S') ve batt_keep(1) yerlerinde (güncelleme moduna geçmeden önce, günde bir, yeni pilde): flash
   yıpranmaz. Bedeli: pil değişince o günün adımı gider (saat de gider). */
static Steps stp;
static uint32_t stepsAge;                                /* son okumadan (ya da çipin sıfırlanmasından) beri saniye */
static int stepsFast;                                    /* k->steps sordu: bu kadar saniye daha her saniye oku */
static int stepsReinit;                                  /* okuma sürücüyü kapattı: sonraki dakikada bir kez yeniden kur */
static int stepsRetried;                                 /* adım sayar kurulamadığında yapılan tek yeniden deneme kullanıldı */
static uint16_t steps_today(void) { return rtcFresh ? 0 : steps_day(2000 + now_t.y, now_t.mo, now_t.d); }   /* 0: saat kurulu değil */
/* SK_STEPS'i yazar; yazıldıysa (ya da aynıysa) 1. Kayıt yoksa ve yazınca sayfada 64 bayt boş kalmayacaksa yazılmaz (steps_rec_fits). */
static int steps_store(void)
{
    uint8_t v[STEPS_REC], o[STEPS_REC + 1];
    if (!storeOk) return 0;
    if (!steps_rec_fits(store_get(SK_STEPS, o, (int) sizeof o) == STEPS_REC, store_live())) return 0;   /* hata değil: yer yok */
    steps_pack(&stp, v);
    return sput_ok(SK_STEPS, v, STEPS_REC);
}
static void steps_keep(int toStore)
{
    RTC_BKP12R = stp.today; RTC_BKP13R = stp.total; RTC_BKP14R = steps_bkp_word(&stp);
    if (toStore) steps_store();
}
/* Açılış: yedek yazmaç işareti tutarsa oradan; tutmazsa depodan bayraklar, gün ve bugün (saat kurulunca gün aynı değilse bugün 0
   olur: steps_feed); kayıt da yoksa açık, yabancı okuyabilir, 0. accel_init'ten önce: sürücü isteği kurulumda uygular. */
static void steps_boot(void)
{
    steps_init(&stp);
    if (!steps_bkp_load(&stp, RTC_BKP12R, RTC_BKP13R, RTC_BKP14R))
    {
        uint8_t v[STEPS_REC + 1];
        int n = storeOk ? store_get(SK_STEPS, v, (int) sizeof v) : -1;
        if (n > 0) steps_unpack(&stp, v, n);
    }
    accel_steps_on(stp.on);                              /* sürücü henüz kurulmadı: yalnız istek */
    steps_keep(0);
}
/* Bütün accel_init çağrıları buradan: başarılı kurulum çipin sayacını sıfırlar (yazılım sıfırlaması). */
static int accel_setup(void)
{
    int r = accel_init(delay_ms);
    if (r) { steps_chip_reset(&stp); stepsAge = 0; }
    stepsReinit = 0;
    if (r && stp.on && !accel_steps_ok() && !stepsRetried)   /* vuruş kuruldu ama adım sayar kurulamadı (geçici I2C hatası): */
    {                                                        /* açılıştan beri bir kez, sonraki dakikada yeniden denenir */
        stepsRetried = 1;
        stepsReinit = 1;
    }
    return r;
}
/* Saniyede bir (ana döngü). */
static void steps_second(void)
{
    if (stepsAge != 0xFFFFFFFFu) stepsAge++;
    int due = now_t.s == 0 || stepsFast;
    if (stepsFast) stepsFast--;
    if (stepsReinit) { if (now_t.s == 0) accel_setup(); return; }
    if (!due || !stp.on || !accel_steps_ok()) return;
    uint16_t raw;
    if (accel_steps(&raw)) { steps_feed(&stp, raw, steps_today(), stepsAge); stepsAge = 0; steps_keep(0); }
    else if (!accel_ok()) stepsReinit = 1;               /* ana sayfaya dönülemedi: sürücü kapandı */
}
/* 'A' 'S' <bayraklar>: önce depo, sonra RAM ve sürücü. Depo yazılamazsa hiçbir şey değişmez. */
static int steps_set_cmd(int flags)
{
    Steps old = stp;
    if (!steps_set_flags(&stp, flags)) return 0;
    if (!steps_store()) { stp = old; return 0; }
    if (stp.on != old.on)
    {
        int was = accel_steps_ok();
        if (!accel_steps_on(stp.on)) stepsReinit = 1;    /* yeniden kurulum olmadı: sonraki dakikada bir kez daha */
        else if (accel_steps_ok() != was) { steps_chip_reset(&stp); stepsAge = 0; }   /* çip yeniden kuruldu, sayaç 0 */
    }
    steps_keep(0);
    return 1;
}

/* Pil defteri yedek yazmaçlarda yaşar (pil çıkınca silinir = yeni pil). Günde bir kez depoya da
   kopyalanır: pil değişince eski defterden kapasite öğrenilir (core/battery.h). Adım sayarın sayıları da burada yedek
   yazmaca, toStore'da depoya (SK_STEPS) yazılır: güncelleme modu yedek yazmaçları siler. */
static void batt_keep(int toStore)
{
    uint32_t h[2];
    batt_hist_pack(&bl, h);
    RTC_BKP5R = bl.used; RTC_BKP6R = bl.secs; RTC_BKP7R = bl.seed; RTC_BKP8R = BL_MAGIC | bl.seeded;
    RTC_BKP9R = bl.rate; RTC_BKP10R = bl.dayUsed; RTC_BKP11R = bl.daySecs; RTC_BKP15R = h[0]; RTC_BKP16R = h[1];
    if (toStore)
    {
        uint32_t v[7] = { bl.used, bl.secs, bl.seed, (uint32_t) battMv << 8 | bl.seeded, bl.rate, bl.dayUsed, bl.daySecs };
        sput(SK_BATT, v, 28);
        sput(SK_BATTH, h, 8);
    }
    steps_keep(toStore);
}
static void batt_boot(void)
{
    uint32_t cap = 0, v[7] = { 0 };
    if (!storeOk || store_get(SK_BATTCAP, &cap, 4) != 4 || cap < 30u * BATT_UAS_PER_MAH || cap > 150u * BATT_UAS_PER_MAH) cap = BATT_CAP_DEFAULT;
    batt_new(&bl, cap);
    if ((RTC_BKP8R & 0xFFFF0000u) == BL_MAGIC)           /* aynı pil: kaldığı yerden */
    {
        bl.used = RTC_BKP5R; bl.secs = RTC_BKP6R; bl.seed = RTC_BKP7R; bl.seeded = RTC_BKP8R & 1u;
        bl.rate = RTC_BKP9R; bl.dayUsed = RTC_BKP10R; bl.daySecs = RTC_BKP11R;
        uint32_t h[2] = { RTC_BKP15R, RTC_BKP16R };    /* dev22 ve öncesi yazmadı: pil takılınca 0, güncelleme zaten siler */
        batt_hist_unpack(&bl, h);
        if (bl.daySecs >= 86400u || bl.rate > 100000u)   /* dev18'den kalan boş yazmaçlar */
        {
            bl.rate = bl.dayUsed = bl.daySecs = 0;
            h[0] = h[1] = 0; batt_hist_unpack(&bl, h);
        }
        return;
    }
    int sn = storeOk ? store_get(SK_BATT, v, 28) : -1;
    if (sn == 16 || sn == 28)                            /* 16: dev18-19'un kısa kaydı */
    {
        Batt old;
        batt_new(&old, cap);
        old.used = v[0]; old.secs = v[1]; old.seed = v[2]; old.seeded = (uint8_t) (v[3] & 1u);
        if (sn == 28 && v[6] < 86400u && v[4] <= 100000u)
        {
            uint32_t h[2];
            old.rate = v[4]; old.dayUsed = v[5]; old.daySecs = v[6];
            if (store_get(SK_BATTH, h, 8) == 8) batt_hist_unpack(&old, h);
        }
        if (batt_same_cell((boot_csr >> 27) & 1u, battMv, (int) (v[3] >> 8)))   /* güncelleme yazmaçları siler: depodan sürdür */
        {
            bl = old;
            if (!((boot_csr >> 27) & 1u)) batt_charge(&bl, BATT_OTA_COST);   /* güncellemeden dönüş: bootloader'ın harcadığı sayılamaz */
            batt_keep(0);
            return;
        }
        /* yeni pil: biten pilden kapasite öğren */
        uint32_t learned = batt_learn(&old, (int) (v[3] >> 8));
        if (learned) { sput(SK_BATTCAP, &learned, 4); batt_new(&bl, learned); }
    }
    batt_keep(1);
}
/* Ayarlar hem depoya (pil çıksa da kalır) hem yedek yazmaca (depo açılmazsa) yazılır. */
/* 0. yerin saati, durumu ve çan eski kayıtta (SK_ALARM) durur; bütün yerler SK_ALARMS'ta. */
static void save_alarm(void)
{
    uint32_t v = alarm_pack(&alarm);
    uint8_t t[ALARM_BYTES];
    RTC_BKP3R = v;
    sput(SK_ALARM, &v, 4);
    alarm_table(&alarm, t);
    sput(SK_ALARMS, t, ALARM_BYTES);
}
static void save_settings(void) { uint32_t v = settings_pack(&set); RTC_BKP4R = v; sput(SK_SETTINGS, &v, 4); }
static void save_countdown(void) { uint8_t v[3] = { cd.h, cd.m, cd.s }; sput(SK_COUNTDOWN, v, 3); }
/* Modül durumu (aşağıda, modüller). Yalnız çalışan modül menüde görünür; yüklü olmayan öğe atlanır. */
enum { MS_NONE = 0, MS_ON, MS_OFF, MS_BAD };         /* yok, çalışıyor, kapalı (çöktü), bozuk (flash kayıtla uyuşmuyor) */
static uint8_t modState[MOD_SLOTS];
static uint32_t modTimerAt[MOD_SLOTS];                   /* KApi.timer: 0 yok. Yalnız menüdeki modülün (Kapalı modül uyanmaz, dev18) */
static int mod_installed(int item) { return item >= (int) MENU_MOD_FIRST && item <= (int) MENU_MOD_LAST && modState[item - MENU_MOD_FIRST] == MS_ON; }

/* Saklanan yerleşim: [nm, ana öğeler…, ns, ikinci öğeler…]. Yüklü olmayan modüller atlanarak uygulanır. */
static int menu_bytes_ok(const uint8_t *v, int len)
{
    if (len < 2 || v[0] > MENU_MAX || len != 2 + v[0] + v[1 + v[0]]) return 0;
    return menu_layout_ok(v + 1, v[0], v + 2 + v[0], v[1 + v[0]]);
}

static void menu_apply(const uint8_t *v)
{
    uint8_t a[MENU_MAX], b[MENU_MAX];
    int na = 0, nb = 0, nm = v[0], ns = v[1 + nm];
    for (int i = 0; i < nm; i++) if (v[1 + i] < MENU_MOD_FIRST || mod_installed(v[1 + i])) a[na++] = v[1 + i];
    for (int i = 0; i < ns; i++) if (v[2 + nm + i] < MENU_MOD_FIRST || mod_installed(v[2 + nm + i])) b[nb++] = v[2 + nm + i];
    menu_layout(&menu, a, na, b, nb);
    for (int id = 0; id < MOD_SLOTS; id++)               /* menüden çıkan (Kapalı) modülün bekleyen zamanlayıcısı düşer */
        if (modTimerAt[id] && !menu_bytes_has(v, (int) MENU_MOD_FIRST + id)) modTimerAt[id] = 0;
    for (int i = 0; i < 2 + nm + ns; i++) menuSaved[i] = v[i];
}

static void load_saved(void)
{
    uint32_t v;
    uint8_t c[3];
    storeOk = store_init(&STORE_HW) == 0;
    uint8_t at[ALARM_BYTES];
    alarm_init(&alarm);
    if (storeOk && store_get(SK_ALARMS, at, ALARM_BYTES) == ALARM_BYTES) alarm_table_set(&alarm, at);
    int have = storeOk && store_get(SK_ALARM, &v, 4) == 4 && alarm_unpack(&alarm, v);
    if (!have && alarm_unpack(&alarm, RTC_BKP3R)) save_alarm();
    have = storeOk && store_get(SK_SETTINGS, &v, 4) == 4 && settings_unpack(&set, v);
    if (!have) { if (!settings_unpack(&set, RTC_BKP4R)) settings_init(&set); else save_settings(); }
    /* takvim durmuşsa pil çıkmıştır: gün adları İngilizce başlar, uygulama bağlanınca kendi dilini yazar */
    if (rtcFresh && set.lang != DAY_EN) { set.lang = DAY_EN; save_settings(); }
    light_init(&lit);                                    /* bozuk ya da yok kayıtta varsayılan: 2 sn beyaz (dev21 davranışı) */
    { uint8_t lv[LIGHT_LEN + 1]; int ll = storeOk ? store_get(SK_LIGHT, lv, (int) sizeof lv) : -1; if (ll > 0) (void) light_unpack(&lit, lv, ll); }
    cd_init(&cd);
    int ln = storeOk ? store_get(SK_LOSTNUM, lostNum, 36) : -1;
    lostNum[ln > 0 && wa_number_ok(lostNum, ln) ? ln : 0] = 0;
    { uint8_t wv; if (storeOk && store_get(SK_WA, &wv, 1) == 1) waOn = wv != 0; }
    if (storeOk && store_get(SK_COUNTDOWN, c, 3) == 3 && c[0] < 24 && c[1] < 60 && c[2] < 60) { cd.h = c[0]; cd.m = c[1]; cd.s = c[2]; }
    uint8_t mv[2 + 2 * MENU_MAX];
    int ml = storeOk ? store_get(SK_MENU, mv, (int) sizeof mv) : -1;
    if (ml > 0 && menu_bytes_ok(mv, ml)) menu_apply(mv);
    else { static const uint8_t def[] = { 4, FACE_SAAT, FACE_AL, FACE_ST, FACE_00, 0 }; menu_apply(def); }
    for (int k = 0; k < TXT_SLOTS && storeOk; k++)
    {
        uint8_t b[TXT_REC + 1];
        int len = store_get((uint8_t) (SK_TXT + k), b, (int) sizeof b);
        if (len > 0 && txt_parse(b, len, &txt[k])) txtUsed |= 1u << k;
    }
}


/* ---------------------------------------------------------------- modüller (core/modapi.h, core/module.h)
 * Yükleme: 'Y' 'T' + bilet [+ hedef yuva] (imza burada denetlenir) -> 'Y' 'D' ofset + parçalar RAM'e -> 'Y' 'F': özet,
 * başlık ve yuva kuralları tutarsa görüntü RAM'de hedef yuvaya bağlanır (core/module.c mod_bind: API 2 düzeltilir,
 * başlığı mutlak adresli API 1 başlığına döner), ana döngü yuvayı siler, yazar, flash'tan yeniden özetler, kaydı
 * depoya yazar, modülü başlatır. Yuva, görüntünün tamamı RAM'de doğrulanmadan silinmez. Açılışta her kayıtlı
 * modülün flash'taki özeti yeniden hesaplanır: güncellemede silinmiş ya da bozulmuş modül çalıştırılmaz (MS_BAD).
 * Kimlik burada yuvadır (menü öğesi 0x10 + yuva); API 2 modülü tercih ettiğinden başka bir yuvada olabilir.
 * Kayıt (SK_MOD + yuva, core/module.h ModRec): zaman, boyut, flash'taki (bağlanmış) görüntünün SHA-256'sı, kapalı
 * [, uid]. API 1 görüntüsü bugünkü gibi 41 bayt yazılır (uid yok), API 2 görüntüsü 45 bayt; ikisi de okunur. Faz 3'ün
 * 53 baytlık kaydı (yabancı modül, + yazar etiketi) da okunur ve yazılır: okuma tamponları MOD_REC_MAX.
 * Açık bilet (Faz 3, 144 bayt, başka bir yazarın anahtarı): dev22'den beri 'Y' 'T' bileti doğrulayınca saatte onay ekranını
 * açar (core/approve.h); veri ('Y' 'D', 'Y' 'F') ancak kısa A'dan sonra ve 120 sn içinde kabul edilir (core/upgate.h).
 * 'Y' 'F' görüntüyü bugünkü gibi denetler; ana döngü yazmadan önce yuvayı ve bağlanmış görüntünün özetini yeniden denetler
 * (mod_install). */
static int put(char *r, const char *s);
static char *putNum(char *r, int v);
int ble_send(const char *s);
#define MOD_RUN      REG(0x2001FFF8)                     /* startup.c ile aynı */
#define MOD_CRASH    REG(0x2001FFFC)
#define MOD_MARK     0x4D4F5200u
#define MOD_MARKED(v) (((v) & 0xFFFFFFF0u) == MOD_MARK)
#define SK_MOD       0x20u                               /* 0x20 + kimlik */
#define SK_MOD_OWN   0x80u                               /* 0x80 + kimlik * 8 + anahtar (0..6); 0xFF hiç kullanılmaz */
static uint32_t modTime[MOD_SLOTS];
static uint8_t modOpen[MOD_SLOTS];                       /* yuvadaki modül yabancı (53 baytlık kayıt): kota ve yazma sınırı (core/modlimit.h) */
static ModBucket setMod[MOD_SLOTS], setAll;              /* yazma hakları: modül başına ve bütün yabancılar; RAM'de, açılışta dolu */
static ModBucket cfgMod[MOD_SLOTS];                      /* 'Y' 'S' hakları (dev21, core/modlimit.h MOD_CFG_*): yuva başına, RAM'de, açılışta dolu */
static uint16_t modCfgEv;                                /* MOD_EV_CONFIG bekleyen yuvalar (bit = yuva): ana döngü MS_ON'da bir kez verir */
_Static_assert(MOD_SLOTS <= 16, "modCfgEv yuva başına bir bit");
static uint8_t upBuf[MOD_SLOT_SIZE] __attribute__((aligned(8)));
static ModTicket upT;
static uint32_t upUid;                                   /* 'Y' 'F'de görüntünün başlığından (API 1'de 0) */
static int upSlot;                                       /* hedef yuva ('Y' 'T'); yükleme boyunca geçerli */
static int upOpen;                                       /* Faz 3: yükleme açık biletle (yabancı yazar); veri saatte onaydan sonra (dev22) */
static uint8_t upTag[MOD_TAG_LEN];                       /* açık biletin yazar etiketi (53 baytlık kayda girer); bizim bilette 0 */
static char upFp[MOD_FP_LEN + 1];                        /* yazar parmak izi (onay ekranı) */
static uint8_t upHash[32];                               /* açık yol: 'Y' 'F'de bağlanmış görüntünün SHA-256'sı; mod_install yazmadan karşılaştırır */
static Approve modAppr;                                  /* core/approve.h: etkinken açık bilet 'Y' 'T'de kabul edildi, kısa A bekleniyor (dev22) */
static int upLen = -1, upReady, modDel = -1, modOn = -1, modCrashed = -1, modCur = -1, modRedraw;
static UpGate upGate;                          /* açık yüklemede onay kapısı (dev22, core/upgate.h) */
static uint8_t jBuf[160];
_Static_assert(sizeof jBuf <= SVC_PHONE_MAX, "jBuf, MOD_EV_PHONE kopyasından (svc.c) büyük olamaz");
static int jLen = -1, jId;
static uint32_t modBeepUntil, rnd = 0x9E3779B9u;

static uint32_t rd32(const uint8_t *p) { return (uint32_t) p[0] | (uint32_t) p[1] << 8 | (uint32_t) p[2] << 16 | (uint32_t) p[3] << 24; }
static void wr32(uint8_t *p, uint32_t v) { p[0] = (uint8_t) v; p[1] = (uint8_t) (v >> 8); p[2] = (uint8_t) (v >> 16); p[3] = (uint8_t) (v >> 24); }
static int same(const uint8_t *a, const uint8_t *b, int n) { while (n--) if (*a++ != *b++) return 0; return 1; }

uint32_t k_ms(void) { return wall_now(); }
void k_clock(ModClock *c)
{
    c->h = now_t.h; c->m = now_t.m; c->s = now_t.s; c->d = now_t.d; c->mo = now_t.mo; c->y = now_t.y; c->wd = now_t.wd;
    uint32_t days = (uint32_t) steps_day(2000 + now_t.y, now_t.mo, now_t.d) - 1u + STEPS_DAY_1970;   /* 1970'ten gün (core/steps.c) */
    c->unix = days * 86400u + (uint32_t) (now_t.h * 3600 + now_t.m * 60 + now_t.s);
    c->set = !rtcFresh;
}
void k_redraw(void) { modRedraw = 1; }
void k_beep(uint32_t ms) { modBeepUntil = UNTIL(wall_now() + (ms > 5000u ? 5000u : ms)); }
void k_light(uint32_t ms) { ledUntil = UNTIL(wall_now() + (ms > 5000u ? 5000u : ms)); }
uint32_t k_random(void)                           /* xorshift32, saat sayaçlarıyla karılır */
{
    rnd ^= SYST_CVR ^ wall_now() << 7;
    rnd ^= rnd << 13; rnd ^= rnd >> 17; rnd ^= rnd << 5;
    return rnd;
}
int k_linked(void) { return bt == BT_ON && ble_connected && ble_secure; }
/* Telefon uzaklaştı: bağlantı denetim süresi (0x08) ya da LL cevap süresi (0x22) dolduğu için koptu. Telefon
   bağlantıyı kendi kapattıysa (uygulama yeniden başladı, Bluetooth kapandı: 0x13, 0x16) ya da saat Bluetooth'u
   kapattıysa 0: geride kaldı uyarısı yalnız gerçekten uzaklaşan telefon için çalar. */
int k_away(void) { return bt == BT_ON && !ble_connected && (ble_drop_reason == 0x08 || ble_drop_reason == 0x22); }
/* svc 14 (KApi.steps, dev21): adım sayarın önbelleğinden (steps_second doldurur), I2C yok, SVC içinde bekleme yok. Yabancı modül yalnız yabancı biti açıksa okur. */
int k_steps(int what)
{
    int v = steps_get(&stp, what, modCur < 0 || modOpen[modCur], accel_steps_ok());
    if (v >= 0) stepsFast = 2;
    return v;
}
int k_send(const uint8_t *b, int n)
{
    static const char hx[] = "0123456789abcdef";
    char m[8 + 2 * 64];
    if (n < 0 || n > 64 || modCur < 0 || !k_linked()) return 0;
    int k = 0;
    m[k++] = 'J'; m[k++] = '|'; m[k++] = hx[modCur >> 4]; m[k++] = hx[modCur & 15]; m[k++] = '|';
    for (int i = 0; i < n; i++) { m[k++] = hx[b[i] >> 4]; m[k++] = hx[b[i] & 15]; }
    m[k] = 0;
    return ble_send(m);
}
int k_get(int key, void *v, int max) { return storeOk && modCur >= 0 && key >= 0 && key < MOD_KEYS ? store_get((uint8_t) (SK_MOD_OWN + modCur * 8 + key), v, max) : -1; }
void Fault_Handler(void);                                /* startup.c: MOD_RUN işaretliyken modülü suçlar, saat yeniden başlar */
static int own_len(uint8_t k) { uint8_t v[STORE_MAX]; int n = storeOk ? store_get(k, v, STORE_MAX) : -1; return n > 0 ? n : 0; }
/* Öteki modüllerin depo maliyeti (core/modlimit.h): *open yalnız yabancılarınki, *all hepsininki. Her yuvanın anahtarları sayılır
   (boş yuvadan kalan anahtar da depoda yer tutar); modülün kendisi sayılmaz. */
static void mods_cost(int except, uint32_t *open, uint32_t *all)
{
    *open = *all = 0;
    for (int id = 0; id < MOD_SLOTS; id++)
    {
        if (id == except) continue;
        uint32_t c = 0;
        for (int k = 0; k < MOD_KEYS; k++) c += mod_store_cost(own_len((uint8_t) (SK_MOD_OWN + id * 8 + k)));
        *all += c;
        if (modOpen[id]) *open += c;
    }
}
/* Depo payı her modüle (dev18, core/modlimit.c mod_pool_ok): havuz 1408 (dev19; dev18'de 1536), modül başına bizimkilerde 448, yabancıda 256, yabancı alt
   toplamı 768; aşılınca -1, modül suçlanmaz. Çekirdeğin kendi yazmaları paydan etkilenmez. Yabancı modülde karar core/modlimit.c
   mod_set_verdict'tedir (host'ta test edilir), burada yalnız uygulanır: değişmeyen değer yazılmaz (hak harcanmaz); pay dolarsa -1;
   kendi yazma hakkı bitmişken yazmaya kalkan modül suçlanır (döngüde yazıp depo sayfalarını yıpratamasın); ortak hak bitmişse -1.
   "Aynı" store_put'un flash'a dokunmadığı durumla birebir: boy ve baytlar aynı, ya da olmayan anahtar silinmek isteniyor
   (n = 0; depoda 0 baytlık kayıt yoktur). Zaman wall_now: RTC alt saniyesinden biriken, saat ayarında sıçramayan
   (wallLast = -1) sürekli artan ms sayacı; telefonun ayarladığı saat/tarih kovaları dolduramaz.
   dev21: yabancı modül 6. anahtarına (MOD_KEY_SETTINGS, ayarlar) yazamaz: depoya ve kovalara bakılmadan -1, suç yok
   (core/modlimit.c mod_key_writable; zincirin tamamı mod_kset_verdict). Okuması (k_get) serbest. */
int k_set(int key, const void *v, int n)
{
    if (!storeOk || modCur < 0 || key < 0 || key >= MOD_KEYS || n < 0 || n > STORE_MAX) return -1;
    if (!mod_key_writable(modOpen[modCur], key)) return -1;             /* kilit: depo taranmaz, kovaya ve suça dokunulmaz */
    uint8_t sk = (uint8_t) (SK_MOD_OWN + modCur * 8 + key);
    uint8_t cur[STORE_MAX];
    int cn = store_get(sk, cur, STORE_MAX);
    int eq = (cn < 0 ? 0 : cn) == n && same(cur, (const uint8_t *) v, n);
    int qok = 1;
    if (!eq)                                             /* pay yalnız gerçekten yazılacaksa hesaplanır (depoyu tarar) */
    {
        int own[MOD_KEYS];
        uint32_t oo, oa;
        for (int k = 0; k < MOD_KEYS; k++) own[k] = own_len((uint8_t) (SK_MOD_OWN + modCur * 8 + k));
        mods_cost(modCur, &oo, &oa);
        qok = mod_pool_ok(own, key, n, modOpen[modCur], oo, oa);
    }
    ModSetVerdict sv = mod_kset_verdict(modOpen[modCur], key, eq, qok, &setMod[modCur], &setAll, wall_now());
    if (sv == MOD_SET_SAME) return 0;
    if (sv == MOD_SET_BLAME) Fault_Handler();
    if (sv != MOD_SET_ALLOW) return -1;
    return store_put(sk, v, n) ? -1 : 0;
}
int ble_adv_burst(const uint8_t *d, int n, int strong);             /* ble_app.c */
/* radioOn'a bakılmaz: basış kullanıcının açık isteğidir, telefon ve Bluetooth anahtarı gerekmez. Zayıf pilde güç
   artırılmaz (darbe gerilimi çökertip saati yeniden başlatabilir). */
int k_adv(const uint8_t *d, int n) { if (modCur >= 0 && !mod_adv_ok(modOpen[modCur])) return 0; return bt == BT_ON && ble_adv_burst(d, n, battMv >= 2700); }
/* Kapalı modül (yerleşimde yok) zamanlayıcı kuramaz: INIT'te ya da 'J'de kurup TIMER'da yenileyerek sonsuza kadar uyanamaz (dev18,
   stres raporu B7). Yerleşim menuSaved'den okunur: açılışta mod_boot'un INIT'leri sırasında ekrandaki menü modülleri henüz göstermez. */
void k_timer(uint32_t ms)
{
    if (modCur >= 0 && menu_bytes_has(menuSaved, (int) MENU_MOD_FIRST + modCur))
        modTimerAt[modCur] = (wall_now() + (ms > 10000u ? 10000u : ms)) | 1u;
}
/* KAPI ve SVC saplamaları svc.c'de (.modshim): modül bu işlevlere yalnız SVC ile, ayrıcalıksız ulaşır. */
static int mod_timer_pending(void) { for (int i = 0; i < MOD_SLOTS; i++) if (modTimerAt[i]) return 1; return 0; }

/* Modülü çağırır. Çalışırken MOD_RUN işaretlidir: çökerse startup.c modülü suçlar, çekirdeği değil.
   Modül ayrıcalıksız, kendi yığınında çalışır (svc.c mod_run); olay yığınına sığmazsa verilmez, 0 döner.
   Watchdog hemen önce ve hemen sonra beslenir: her çağrı tam bir pencere alır (takılan modül işaretliyken
   suçlanır), çekirdek de dönüşte taze bir pencereyle sürer (modülün harcadığı süre çekirdeğe yazılmaz). */
static int mod_call(int id, int ev, void *arg)
{
    if (id < 0 || id >= MOD_SLOTS || modState[id] != MS_ON || modCur >= 0) return 0;   /* iç içe çağrı yok */
    modCur = id;
    MOD_RUN = MOD_MARK | (uint32_t) id;
    feed();
    int r = mod_run(id, ev, arg);
    feed();
    MOD_RUN = 0;
    modCur = -1;
    return r;
}
/* Yuva yabancı kayıtlı (53 bayt) ve modülü flash'ta doğrulanmış mı: çalışıyor ya da çöküp durmuş, bozuk (MS_BAD) değil.
   'Y' 'S', 'Y' 'G' ve 'Y' 'M' (dev21) yalnız böyle yuvada çalışır. */
static int mod_foreign_ok(int id) { return id >= 0 && id < MOD_SLOTS && modOpen[id] && (modState[id] == MS_ON || modState[id] == MS_OFF); }
/* Yuvanın kaydı: ham baytlar r'ye, ayrıştırılmışı *o'ya. Boyu döner (41, 45 ya da 53); kayıt yoksa 0, *o değişmez. */
static int mod_rec_get(int id, uint8_t r[MOD_REC_MAX], ModRec *o)
{
    int n = storeOk ? store_get((uint8_t) (SK_MOD + id), r, MOD_REC_MAX) : -1;
    return mod_rec_parse(r, n, o) ? n : 0;
}
static int mod_flash_ok(int id, const uint8_t *rec)      /* rec: 41, 45 ya da 53 baytlık kayıt; boy ve özet ilk 40 baytta */
{
    uint32_t size = rd32(rec + 4);
    uint8_t h[32];
    if (mod_header_check((const uint8_t *) MOD_SLOT(id), size, id) != MOD_OK) return 0;
    sha256(h, (const uint8_t *) MOD_SLOT(id), size);
    return same(h, rec + 8, 32);
}
/* RAM penceresini kurar, MOD_EV_INIT. Yuvadaki başlık her zaman mutlak adreslidir (API 1 ya da mod_bind'la bağlanmış
   API 2); svc.c mod_run girişi ve yığın sınırını aynı başlıktan okur. */
static void mod_start(int id)
{
    const ModHeader *h = (const ModHeader *) MOD_SLOT(id);
    uint32_t *w = (uint32_t *) MOD_RAM(id);
    for (uint32_t i = 0; i < MOD_RAM_SIZE / 4u; i++) w[i] = 0;
    const uint32_t *src = (const uint32_t *) h->data_lma;
    uint32_t *dst = (uint32_t *) h->data_vma;
    for (uint32_t i = 0; i < h->data_size / 4u; i++) dst[i] = src[i];
    modState[id] = MS_ON;
    mod_call(id, MOD_EV_INIT, 0);
}
static void mod_boot(void)                               /* load_saved'dan sonra */
{
    int crashed = MOD_MARKED(MOD_CRASH) ? (int) (MOD_CRASH & 0xFu) : -1;
    MOD_CRASH = 0;
    for (int id = 0; id < MOD_SLOTS; id++)
    {
        uint8_t r[MOD_REC_MAX];
        ModRec o;
        int n = mod_rec_get(id, r, &o);
        if (!n) continue;
        /* kapalı bayrağı aynı boyla geri yazılır: 45 baytlık kaydın uid'i, 53 baytlığın yazar etiketi kesilmez */
        if (id == crashed && !o.off) { r[40] = o.off = 1; sput((uint8_t) (SK_MOD + id), r, n); modCrashed = id; }
        modTime[id] = o.time;
        modOpen[id] = (uint8_t) o.open;
        if (!mod_flash_ok(id, r)) modState[id] = MS_BAD;
        else if (o.off) modState[id] = MS_OFF;
        else mod_start(id);
    }
    menu_apply(menuSaved);
}
static int mod_erase(int id)
{
    for (uint32_t p = 0; p < MOD_SLOT_SIZE / 4096u; p++)
        if (fl_erase_pg((MOD_SLOT(id) - 0x08000000u) / 4096u + p)) return 0;
    return 1;
}
static int own_has(uint8_t k) { uint8_t v[STORE_MAX]; return storeOk && store_get(k, v, STORE_MAX) > 0; }
static int own_del(uint8_t k) { return sput_ok(k, 0, 0) ? 0 : -1; }
/* Modülün kendi kalıcı verisi (SK_MOD_OWN): silinir ve yeniden okunur (core/module.c mod_keys_wipe). Hepsi gittiyse 1. */
static int mod_keys_clear(int id) { return mod_keys_wipe((uint8_t) (SK_MOD_OWN + id * 8), own_has, own_del); }
static ModResult mod_target_ok(int target, const ModTicket *t, int open, const uint8_t *tag, int know_uid, uint32_t uid);
/* Yuvanın menü yeri silinir (dev18, B6): boş yuvaya kurulan modül Kapalı başlar, kaldırılan modülün yeri bir sonraki kurulana
   kalmaz. Bekleyen 'O' yerleşiminden de çıkar (sonra uygulanınca geri gelmesin). Çöken (MS_OFF) ya da bozuk (MS_BAD) modülün
   yeri durur: uygulama 'Y' 'L' durumundan bilip silik gösterir. */
static int menuRetry;                                    /* menü kaydını yeniden yazma hakkı (en çok 3, ana döngü tüketir) */
static void mod_menu_drop(int id)
{
    if (menuPending) menu_bytes_drop(menuNew, (int) MENU_MOD_FIRST + id);
    /* yazılamazsa (B10) açılışta eski kayıt kaldırılan modülün yerini geri getirirdi: ana döngü sonraki turlarda yeniden dener */
    if (menu_bytes_drop(menuSaved, (int) MENU_MOD_FIRST + id) && !sput_ok(SK_MENU, menuSaved, menu_bytes_len(menuSaved)) && storeOk) menuRetry = 3;
}
static int mod_rec_len(int open, int api) { return open ? MOD_REC_OPEN : api == 2 ? MOD_REC_LEN : MOD_REC_OLD; }
/* 'Y' 'F' kabul edildi (açık bilette kısa A 'Y' 'T'den sonra verildi, dev22): ana döngüde. upBuf zaten upSlot'a bağlı (mod_bind); imzalı özet
   bağlanmamış görüntünündü, kayda flash'a yazılanın özeti girer (açılışta mod_flash_ok buna karşı denetler). */
static void mod_install(void)
{
    int id = upSlot, ok, n = mod_rec_len(upOpen, upT.api);
    uint8_t r[MOD_REC_MAX], h[32];
    ModRec o;
    upReady = 0;
    upLen = -1;
    sha256(h, upBuf, upT.size);                          /* bağlanmış görüntünün özeti: kayda girer */
    /* açık yol: yazmadan önce görüntü 'Y' 'F'deki mi, yuva hâlâ bu yazara açık mı? Değilse yuvaya ve
       kayda hiç dokunulmaz (kurulum beklerken upBuf'a ve yuvalara dokunan komutlar kapalı; bu denetim o listeye dayanmamak için) */
    if (upOpen && (!same(h, upHash, 32) || mod_target_ok(id, &upT, 1, upTag, 1, upUid) != MOD_OK)) { menu_apply(menuSaved); return; }
    int had = mod_rec_get(id, r, &o) > 0;
    /* boş yuva: önceki sahibinden kalan veri yeni modüle geçmez. Silinemeyen kaldıysa (flash hatası; depo doluyken de silme olur,
       core/store.c) kurulmaz: yuvaya ve kayda dokunulmadan bozuk sayılır (yeniden açılışta yok olur), telefon 'Y' 'L'de 3 görür. */
    if (!had && !mod_keys_clear(id)) { modState[id] = MS_BAD; modTimerAt[id] = 0; modOpen[id] = 0; storeErrs++; menu_apply(menuSaved); return; }
    /* kayıt sığmayacaksa yuva silinmez (B3): güncellenen modül eskisiyle çalışmayı sürdürür. 'Y' 'T' ve 'Y' 'F' aynısını önceden
       denetleyip "ERR Y STORE" der; bu, aradaki yazmalara karşı son denetim. */
    if (!store_fits((uint8_t) (SK_MOD + id), n)) { storeErrs++; menu_apply(menuSaved); return; }
    modState[id] = MS_NONE;
    modTimerAt[id] = 0;
    modOpen[id] = 0;                                     /* kurulum bitince yeniden (upOpen) */
    if (!had) mod_menu_drop(id);                         /* yeni modül Kapalı başlar: menüye uygulama 'O' ile koyar */
    if (!had) modCfgEv &= (uint16_t) ~(1u << id);        /* önceki sahibin bekleyen MOD_EV_CONFIG'i yeni modüle gitmez */
    ok = mod_erase(id);
    for (uint32_t off = 0; off < upT.size && ok; off += 8) ok = fl_prog_at(MOD_SLOT(id) + off, upBuf + off) == 0;
    wr32(r, upT.time); wr32(r + 4, upT.size);
    for (int i = 0; i < 32; i++) r[8 + i] = h[i];
    r[40] = 0;
    wr32(r + 41, upUid);                                 /* 45 ve 53 baytlık kayıtta */
    for (int i = 0; i < MOD_TAG_LEN; i++) r[45 + i] = upTag[i];   /* yalnız 53 baytlık kayıtta yazılır */
    ok = ok && mod_flash_ok(id, r) && storeOk && store_put((uint8_t) (SK_MOD + id), r, n) == 0;
    if (ok)
    {
        modOpen[id] = (uint8_t) upOpen;                  /* INIT'ten önce: modül INIT'te set çağırabilir */
        setMod[id] = (ModBucket) { 0 };                  /* yeni kurulum dolu kovayla başlar (her kurulum kullanıcı onaylı) */
        if (!had) cfgMod[id] = (ModBucket) { 0 };        /* yuvaya yeni modül: önceki sahibin boşalttığı 'Y' 'S' kovası devralınmaz */
        modTime[id] = upT.time;
        if (modCrashed == id) modCrashed = -1;
        mod_start(id);
    }
    else { modState[id] = MS_BAD; storeErrs++; }
    menu_apply(menuSaved);
}
static void mod_delete(int id)                           /* yuva, kayıt ve modülün kendi verisi silinir */
{
    modState[id] = MS_NONE;
    modCfgEv &= (uint16_t) ~(1u << id);                  /* ayar anahtarı da gidiyor: bekleyen MOD_EV_CONFIG düşer */
    modTimerAt[id] = 0;
    modTime[id] = 0;
    modOpen[id] = 0;
    if (!mod_erase(id)) storeErrs++;
    sput((uint8_t) (SK_MOD + id), 0, 0);
    if (!mod_keys_clear(id)) storeErrs++;                /* kalan anahtar sonraki boş yuva kurulumunda yeniden denenir */
    if (modCrashed == id) modCrashed = -1;
    mod_menu_drop(id);
    menu_apply(menuSaved);
}
static void mod_enable(int id)                           /* çöküp kapanmış modülü telefondan yeniden aç */
{
    uint8_t r[MOD_REC_MAX];
    ModRec o;
    int n = modState[id] == MS_OFF ? mod_rec_get(id, r, &o) : 0;
    if (!n) return;
    r[40] = 0;
    sput((uint8_t) (SK_MOD + id), r, n);                 /* aynı boy: uid ve yazar etiketi kesilmez */
    if (modCrashed == id) modCrashed = -1;
    if (mod_flash_ok(id, r)) mod_start(id); else modState[id] = MS_BAD;
    menu_apply(menuSaved);
}
/* Ana döngüde her turda: bekleyen yükleme, silme, açma ve telefondan gelen veri; yüz değişimi ve saniye olayı. */
static void mod_tick(int face, int newSec, int *dirty)
{
    static int lastFace = -1;
    if (approve_tick(&modAppr, wall_now()) == APPROVE_NO) { upLen = -1; *dirty = 1; }   /* 30 sn: iptal. Her turda, onay etkin olmasa da: süresi dolmuş soğumayı siler */
    if (upgate_expired(&upGate, wall_now())) { upLen = -1; *dirty = 1; }   /* onaydan sonra 120 sn veri gelmedi */
    if (upReady) { mod_install(); *dirty = 1; }
    if (modDel >= 0) { mod_delete(modDel); modDel = -1; *dirty = 1; }
    if (modOn >= 0) { mod_enable(modOn); modOn = -1; *dirty = 1; }
    face = menu_face(&menu);                             /* yukarıdakiler menüyü değiştirmiş olabilir */
    if (jLen >= 0) { ModPhone p = { jBuf, jLen }; mod_call(jId, MOD_EV_PHONE, &p); jLen = -1; }
    if (modCfgEv)                                        /* 'Y' 'S' yazdı (dev21): çalışan modüle bir kez; durmuşunki açılınca (INIT'ten sonra) */
    {
        uint16_t on = 0;
        for (int id = 0; id < MOD_SLOTS; id++) if (modState[id] == MS_ON) on |= (uint16_t) (1u << id);
        for (int id; (id = mod_cfg_take(&modCfgEv, on)) >= 0; )
        {
            mod_call(id, MOD_EV_CONFIG, 0);
            if (face == (int) MENU_MOD_FIRST + id) *dirty = 1;
        }
    }
    uint32_t now = wall_now();
    for (int id = 0; id < MOD_SLOTS; id++)
        if (modTimerAt[id] && (int32_t) (now - modTimerAt[id]) >= 0)
        {
            modTimerAt[id] = 0;
            if (!menu_has(&menu, (int) MENU_MOD_FIRST + id)) continue;   /* Kapalı modül uyanmaz (menu_apply zaten siler) */
            mod_call(id, MOD_EV_TIMER, 0);
            if (face == (int) MENU_MOD_FIRST + id) *dirty = 1;
        }
    if (face != lastFace)
    {
        if (lastFace >= (int) MENU_MOD_FIRST) mod_call(lastFace - (int) MENU_MOD_FIRST, MOD_EV_HIDE, 0);
        if (face >= (int) MENU_MOD_FIRST) mod_call(face - (int) MENU_MOD_FIRST, MOD_EV_SHOW, 0);
        lastFace = face;
    }
    if (newSec)
        for (int id = 0; id < MOD_SLOTS; id++)
        {
            int mine = face == (int) MENU_MOD_FIRST + id;
            /* MOD_F_BACKGROUND yalnız menüdeki modül için. Kapalı (yüklü ama menüde değil) modül saniye olayı, zamanlayıcı, tuş ve çizim
               almaz, zamanlayıcı kuramaz; yalnız açılışta ve kurulumda bir kez INIT, telefondan 'J' (yapılandırma) gelince PHONE alır.
               Ayarları depoda durur (dev18) */
            if (modState[id] == MS_ON && (mine || ((((const ModHeader *) MOD_SLOT(id))->flags & MOD_F_BACKGROUND) && menu_has(&menu, (int) MENU_MOD_FIRST + id))))
            {
                mod_call(id, MOD_EV_SECOND, 0);
                if (mine) *dirty = 1;
            }
        }
    if (modRedraw) { modRedraw = 0; *dirty = 1; }
}
/* Hedef yuvaya kurulabilir mi (core/module.c mod_slot_check, o yuvanın kaydına göre) ve eski sürüme dönülmüyor mu (hedefin
   zamanı). 'Y' 'T'de görüntü henüz gelmediği için uid bilinmez (know_uid = 0): uid'li kayıtta hem uid karşılaştırması hem
   geri dönüş denetimi 'Y' 'F'ye kalır (orada önce yuva, sonra zaman), yoksa başka bir modülün daha yeni zamanı "yuva dolu"
   yerine "OLD" gösterirdi. Eski kayıtta (uid yok) modülü kimlik belirler, iki denetim 'Y' 'T'de de doğru sırada yapılır.
   Yazar kuralı (core/module.c mod_author_check) 'Y' 'T'de de tam yapılır: yazar etiketi biletten bilinir. Yuva 0..15
   yabancıya da açık (dev20); bizim kayıtlı yuvayı yazar kuralı korur. */
static ModResult mod_target_ok(int target, const ModTicket *t, int open, const uint8_t *tag, int know_uid, uint32_t uid)
{
    if (target < 0 || target >= MOD_SLOTS) return MOD_ID_BAD;
    uint8_t r[MOD_REC_MAX];
    ModRec o = { 0 };
    int used = mod_rec_get(target, r, &o) > 0;
    ModResult res = mod_author_check(open, tag, used, &o);          /* önce yazar: başka yazarın yuvası uid'e bakılmadan dolu */
    if (res == MOD_OK) res = mod_slot_check(target, t, know_uid ? uid : o.uid, used, o.has_uid, o.uid);
    if (res == MOD_OK && used && (know_uid || !o.has_uid) && t->time < o.time) res = MOD_OLD;   /* eski sürüme dönülmez */
    return res;
}
static int mod_cmd(const uint8_t *b, int n, char *r)     /* 'Y' ve 'J' komutları; ble_on_cmd'den */
{
    if (b[0] == 'J')
    {
        if (n < 2 || b[1] >= MOD_SLOTS || modState[b[1]] != MS_ON || n - 2 > (int) sizeof jBuf) return put(r, "ERR J");
        if (jLen >= 0) return put(r, "ERR J BUSY");
        for (int i = 2; i < n; i++) jBuf[i - 2] = b[i];
        jId = b[1];
        jLen = n - 2;
        return put(r, "OK J");
    }
    if (n < 2) return put(r, "ERR Y");
    if (b[1] == 'T')
    {
        if (!mod_cmd_allowed(modAppr.active, upReady, 'T')) return put(r, "ERR Y BUSY W");   /* dev23: onay ya da kurulum bekleniyor */
        if (!storeOk) { upLen = -1; return put(r, mod_error(MOD_STORE_DOWN)); }   /* kayıt okunamazken her yuva boş görünürdü */
        ModTicket t;
        uint8_t pk[32];
        int body = n - 2;
        int open = body == MOD_OPEN_TICKET_LEN || body == MOD_OPEN_TICKET_LEN + 1;   /* 144/145: açık bilet [+ hedef yuva] */
        uint32_t nowMs = wall_now();
        if (open && !approve_open_ok(&modAppr, nowMs))   /* kısa L'den sonra 60 sn: onay sağanağı yok; kalan saniye (dev23) */
        {
            upLen = -1;
            return (int) (putNum(r + put(r, "ERR Y BUSY "), (int) approve_cool_left(&modAppr, nowMs)) - r);
        }
        int tn = open ? MOD_OPEN_TICKET_LEN : body == MOD_TICKET_LEN + 1 ? MOD_TICKET_LEN : body;   /* 115 bayt: biletin ardından hedef yuva */
        ModResult res = open ? mod_ticket_open_check(b + 2, tn, SIGN_PUBKEY, &t, pk, verify_tick)
                             : mod_ticket_check(b + 2, tn, SIGN_PUBKEY, &t, verify_tick);
        int target = -1;
        if (res == MOD_OK)
        {
            target = tn < body ? b[n - 1] : t.id;                                  /* yoksa bilet kimliği (eski uygulama) */
            upOpen = open;
            for (int i = 0; i < MOD_TAG_LEN; i++) upTag[i] = 0;
            upFp[0] = 0;
            if (open) { mod_author_tag(pk, upTag); mod_fingerprint(pk, upFp); }
            res = mod_target_ok(target, &t, upOpen, upTag, 0, 0);
            if (res == MOD_OK && !store_fits((uint8_t) (SK_MOD + target), mod_rec_len(open, t.api))) res = MOD_STORE_DOWN;   /* "ERR Y STORE" */
        }
        if (res == MOD_OK)
        {
            upT = t; upSlot = target; upLen = 0;
            upgate_ticket(&upGate, open);
            if (open)                                                          /* dev22: önce saatte onay, sonra veri */
            {
                approve_start(&modAppr, upFp, wall_now());
                return put(r, "OK YT ONAY");
            }
        }
        else upLen = -1;
        return put(r, mod_error(res));
    }
    if (b[1] == 'D' && n >= 4)
    {
        uint32_t off = (uint32_t) b[2] << 8 | b[3], len = (uint32_t) (n - 4);
        /* onay ya da kurulum bekleniyor: görüntü RAM'de bağlı, dokunulmaz; açık bilette A'dan önce veri yok (dev22) */
        if (!mod_cmd_allowed(modAppr.active, upReady, 'D') || !upgate_data_ok(&upGate)) return put(r, "ERR YD");
        if (upLen < 0 || off != (uint32_t) upLen || len > upT.size - off) { upLen = -1; return put(r, "ERR YD"); }
        for (uint32_t i = 0; i < len; i++) upBuf[off + i] = b[4 + i];
        upLen += (int) len;
        putNum(r + put(r, "OK YD "), upLen);
        return 1;
    }
    if (b[1] == 'F')
    {
        if (!mod_cmd_allowed(modAppr.active, upReady, 'F') || !upgate_data_ok(&upGate) || upLen < 0 || (uint32_t) upLen != upT.size) return put(r, "ERR YF");
        uint8_t h[32];
        sha256(h, upBuf, upT.size);
        ModResult res = !same(h, upT.hash, 32) ? MOD_HASH_BAD : mod_header_check(upBuf, upT.size, upSlot);
        /* özet tuttu: başlık imzalı. Bilet görüntünün kimlik ve API baytlarını taşır (ota/sign.py); yuva kuralları biletin
           API'sine bakar, ikisi ayrışırsa kurulmaz. Yuva 'Y' 'T'den beri değişmiş olabilir ('Y' 'X'): kurallar uid'le yeniden. */
        if (res == MOD_OK && (upBuf[4] != upT.id || upBuf[5] != upT.api)) res = MOD_HEADER_BAD;
        upUid = upT.api == 2 ? rd32(upBuf + 44) : 0;
        if (res == MOD_OK && upOpen && !mod_uid_open_ok(upUid)) res = MOD_UID_BAD;    /* uid 0 ya da bizim ad alanı */
        if (res == MOD_OK) res = mod_target_ok(upSlot, &upT, upOpen, upTag, 1, upUid);
        if (res == MOD_OK && !store_fits((uint8_t) (SK_MOD + upSlot), mod_rec_len(upOpen, upT.api))) res = MOD_STORE_DOWN;
        if (res == MOD_OK)                                                     /* aynı uid başka yuvada: ikinci kopya kurulmaz (B5) */
        {
            uint8_t has[MOD_SLOTS], rr[MOD_REC_MAX];
            uint32_t uids[MOD_SLOTS];
            for (int id = 0; id < MOD_SLOTS; id++) { ModRec o = { 0 }; has[id] = mod_rec_get(id, rr, &o) && o.has_uid; uids[id] = o.uid; }
            int dup = mod_uid_taken(upUid, upSlot, has, uids);
            if (dup >= 0) { upLen = -1; putNum(r + put(r, "ERR Y UID "), dup); return 1; }
        }
        if (res == MOD_OK) res = mod_bind(upBuf, upT.size, upSlot);           /* düzeltme tablosu bozuksa MOD_HEADER_BAD */
        if (res != MOD_OK) { upLen = -1; return put(r, mod_error(res)); }
        if (upOpen) sha256(upHash, upBuf, upT.size);                           /* bağlanmış görüntü: mod_install yazmadan karşılaştırır */
        upReady = 1;                                                           /* açık modül A'yı 'Y' 'T'de verdi (dev22) */
        return put(r, "OK YF");
    }
    if (b[1] == 'L')                                     /* sayfalı liste, biçim core/module.h mod_list_format (dev18, B4 + B5) */
    {
        if (n > 3 || (n == 3 && b[2] >= MOD_SLOTS)) return put(r, "ERR Y");
        ModListEnt e[MOD_SLOTS];
        uint8_t rr[MOD_REC_MAX];
        for (int id = 0; id < MOD_SLOTS; id++)
        {
            ModRec o = { 0 };
            e[id].state = modState[id]; e[id].open = modOpen[id]; e[id].time = modTime[id]; e[id].uid = 0;
            if (modState[id] != MS_NONE && mod_rec_get(id, rr, &o) && o.has_uid) e[id].uid = o.uid;
        }
        /* yükleme sürüyor: hedef yuva (W: saatte onay bekliyor), yalnız son sayfada */
        mod_list_format(r, MOD_LIST_CAP, e, n == 3 ? b[2] : 0, upReady || upLen >= 0 ? upSlot : -1, modAppr.active);
        return 1;
    }
    if (b[1] == 'I' && n == 3 && b[2] < MOD_SLOTS)       /* yuvanın kaydı ve başlığı (dev20, core/module.h mod_info_format) */
    {
        uint8_t rr[MOD_REC_MAX];
        ModRec o = { 0 };
        int id = b[2], used = modState[id] != MS_NONE;
        const uint8_t *h = (const uint8_t *) MOD_SLOT(id);   /* bozuk (MS_BAD) yuvada da ham baytlar yazılır */
        if (used && mod_rec_get(id, rr, &o) <= 0) used = 0;
        mod_info_format(r, MOD_LIST_CAP, id, used, h + 36, h[6], &o);
        return 1;
    }
    if (b[1] == 'S')                                     /* yabancı modülün ayarı (dev21): 6. anahtara yaz, karar core/modlimit.c mod_ys_verdict */
    {
        int id = n >= 3 ? b[2] : MOD_SLOTS, len = n - 3;
        int fo = n >= 3 && mod_cmd_allowed(modAppr.active, upReady, 'S') && mod_foreign_ok(id);
        if (fo && !storeOk) return put(r, mod_error(MOD_STORE_DOWN));
        uint8_t sk = (uint8_t) (SK_MOD_OWN + (fo ? id : 0) * 8 + MOD_KEY_SETTINGS);
        int eq = 0, room = 1;
        if (fo && len <= STORE_MAX)
        {
            uint8_t cur[STORE_MAX];
            int cn = store_get(sk, cur, STORE_MAX);
            eq = (cn < 0 ? 0 : cn) == len && same(cur, b + 3, len);   /* k_set gibi: olmayanı silmek de aynı, flash'a dokunmaz */
            if (!eq)                                     /* pay yalnız gerçekten yazılacaksa (depoyu tarar) */
            {
                int own[MOD_KEYS];
                uint32_t oo, oa;
                for (int k = 0; k < MOD_KEYS; k++) own[k] = own_len((uint8_t) (SK_MOD_OWN + id * 8 + k));
                mods_cost(id, &oo, &oa);
                room = mod_quota_ok(own, MOD_KEY_SETTINGS, len, oo) && mod_pool_ok(own, MOD_KEY_SETTINGS, len, 1, oo, oa);
            }
        }
        ModYsVerdict yv = mod_ys_verdict(fo, len, eq, room, fo ? &cfgMod[id] : 0, wall_now());
        if (yv == MOD_YS_WRITE)
        {
            if (store_put(sk, b + 3, len)) { storeErrs++; return put(r, mod_error(MOD_STORE_DOWN)); }
            modCfgEv |= (uint16_t) (1u << id);           /* modüle komut içinde değil, ana döngüde (mod_tick) */
        }
        return put(r, mod_ys_reply(yv));
    }
    if (b[1] == 'G')                                     /* yabancı modülün ayarını oku (dev21): gizlisiz, yalnız uygulamanın yazdığı */
    {
        if (n != 3 || !mod_cmd_allowed(modAppr.active, upReady, 'G') || !mod_foreign_ok(b[2])) return put(r, "ERR YG");
        if (!storeOk) return put(r, mod_error(MOD_STORE_DOWN));
        uint8_t v[STORE_MAX];
        int len = store_get((uint8_t) (SK_MOD_OWN + b[2] * 8 + MOD_KEY_SETTINGS), v, STORE_MAX);
        mod_settings_format(r, MOD_LIST_CAP, b[2], v, len);
        return 1;
    }
    if (b[1] == 'M')                                     /* yabancı modülün manifest bloğu (dev21): ofset u16 LE, en çok 48 bayt JSON */
    {
        uint8_t rr[MOD_REC_MAX];
        ModRec o;
        if (n != 5 || !mod_cmd_allowed(modAppr.active, upReady, 'M') || !mod_foreign_ok(b[2]) || !mod_rec_get(b[2], rr, &o)
            || o.size > MOD_SLOT_SIZE) return put(r, "ERR YM");
        mod_manifest_format(r, MOD_LIST_CAP, b[2], (const uint8_t *) MOD_SLOT(b[2]), o.size, (uint32_t) b[3] | (uint32_t) b[4] << 8);
        return 1;
    }
    if (b[1] == 'X' && n >= 3 && b[2] < MOD_SLOTS && mod_cmd_allowed(modAppr.active, upReady, 'X')) { modDel = b[2]; return put(r, "OK YX"); }
    if (b[1] == 'E' && n >= 3 && b[2] < MOD_SLOTS && modState[b[2]] == MS_OFF) { modOn = b[2]; return put(r, "OK YE"); }
    return put(r, "ERR Y");
}

/* ---------------------------------------------------------------- yüzler ve tuşlar */
static MainFace face_now(void) { return (MainFace) menu_face(&menu); }

/* Onay ekranının camda olup olmadığını izler. show() her çizimden sonra çağırır; v: çizilen kare onay ekranı mı, drawn: kare
   cama geçti mi (lcd_commit ve lcd_wait döndü). Onay ekranı camda değilken cama geçtiyse (ilk açılış ya da eşleşme ekranının
   arkasından çıkış): 1 sn tuş beklemesi o andan başlar (approve_arm; zaman lcd_wait'ten sonra okunur, turun başındaki t
   değil) ve o an basılı tuşlar bozuk sayılır. KE_A bırakışta geldiği için ekrandan önce basılıp sonra bırakılan A onay
   saymasın (alarm susturmadaki hush gibi; keys_step yeni basışta bozuk bitini siler, burada kalan basılı tuşlar işaretlenir).
   Başka bir kare çizildiyse approve_hide: yeniden çizilene kadar hiçbir tuş sayılmaz. Düzeltme 1: bekleme durum açılınca
   değil çizimde kurulur; ana döngü 'Y' 'T' ile çizim arasında saniyelerce takılabilir (bozuk imzalı 'U' bileti, yavaş
   modül), o sırada eski yüz için başlamış A onay sayılmasın. approve_start'tan ilk çizime kadar da tuş sayılmaz. */
static void appr_visible(int v, int drawn)
{
    if (v && drawn && !modAppr.shown) { approve_arm(&modAppr, wall_now()); keys.spoiled |= (uint8_t) button_bits(); }
    else if (!v && modAppr.shown) approve_hide(&modAppr);
}

/* Menünün gösterdiği yüzü çizer; değişen bir şey yoksa cama dokunmaz. İkinci menü 0.1'de boş. */
static void show(uint32_t t)
{
    static char last[11];
    static int lastInd = -1;
    char s[11];
    if (rawOn && (pairState != PAIR_NONE || btMsg || modAppr.active)) { rawOn = 0; showForce = 1; }   /* eşleşme kodu, Bluetooth onayı ve modül onayı gizlenmez */
    if (rawOn && !rawNew && (int32_t) (t - rawUntil) >= 0) { rawOn = 0; showForce = 1; }
    if (rawOn)                                           /* ham segment: yalnız istenen teller */
    {
        if (!rawNew) return;
        rawNew = 0;
        rawUntil = t + rawSecs * 1000u;                  /* süre duvar saatiyle (RTC): SysTick uykuda durur */
        lcd_clear();
        for (int b = 0; b < 96; b++) if (rawBits[b >> 3] & (1u << (b & 7))) px(b >> 5, b & 31, 1);
        lcd_commit();
        lastInd = -1;                                    /* bitince yüz yeniden çizilir */
        return;
    }
    MainFace f = face_now(), df = f == FACE_GE ? FACE_ST : f == FACE_SET ? FACE_SAAT : f;   /* df: çizilen yüz */
    int blink = ed.active && edit_blank(&ed, t) ? 1 + (edWhat == ED_TIME ? eOrd[ed.field] : ed.field) : 0;
    FaceCtx c = { 0 };
    c.h = now_t.h; c.m = now_t.m; c.s = now_t.s; c.d = now_t.d; c.mo = now_t.mo; c.y = now_t.y; c.wd = now_t.wd;
    c.lang = set.lang; c.h12 = set.h12;
    char wa[7]; int waPart;
    wa_page(lostNum, waPage, wa, &waPart);
    c.wa = wa; c.wa_part = waPart;
    c.al_h = alarm.s[0].h; c.al_m = alarm.s[0].m;
    c.ge = f == FACE_GE; c.sw_ms = sw_shown(&sw, t); c.sw_laps = sw.laps; c.cd_ms = cd_left(&cd, t);
    c.page = page00; c.batt_mv = battMv; c.batt_days = batt_days(&bl, battMv); c.sleep_mode = set.mode; c.sleep_secs = sleep_secs(&set);
    if (ed.active && ((edWhat == ED_TIME && f == FACE_SET) || (edWhat == ED_ALARM && f == FACE_AL) || (edWhat == ED_TIMER && f == FACE_GE)))
        c.blank = blink;
    if (ed.active && edWhat == ED_TIME)
    {
        c.h = eT[0]; c.m = eT[1]; c.d = eT[3]; c.mo = eT[4]; c.y = eT[5];
        c.date = eOrd[ed.field] >= 3 && eOrd[ed.field] <= 5;
    }
    int modColon = 0;
    if ((int) f >= (int) MENU_MOD_FIRST)                 /* modül yüzü: yazıyı modül verir */
    {
        ModDraw d;
        for (int i = 0; i < 10; i++) d.text[i] = ' ';
        d.text[10] = 0; d.colon = 0;
        mod_call((int) f - (int) MENU_MOD_FIRST, MOD_EV_DRAW, &d);
        for (int i = 0; i < 10; i++) s[i] = d.text[i] >= ' ' && d.text[i] < 0x7F ? d.text[i] : ' ';
        s[10] = 0;
        modColon = d.colon != 0;
    }
    else face_text(df, &c, s);
    /* LAP: oturumla bağlı sürekli yanar; bağlı ama oturum yok (eşleşme sürüyor ya da bir cihaz bağlantıyı boşa tutuyor)
       saniyede bir yanıp söner (dev17: önce oturumsuz bağlantı camda görünmüyordu, 23 Aralık). Çizim yalnız değişince
       yapıldığından her saniye yeniden çizim yalnız oturumsuz bağlantı sürerken olur; uykuda ekran zaten çizilmez. */
    int alOn = menu_has(&menu, FACE_AL);                 /* Kapalı AL (dev18): alarm ve çan çalmaz, simgeleri de yanmaz */
    int ind = (face_colon(df) && !c.date) | modColon | (df == FACE_SAAT && !set.h12) << 1 | lg_lap(bt == BT_ON, ble_connected, ble_secure, now_t.s) << 2
            | ((alarm_any(&alarm) || snz.on) && alOn) << 3 | (alarm.chime_on && alOn) << 4 | (df == FACE_SAAT && set.h12 && c.h >= 12 && !c.date) << 5;
    if (pairState != PAIR_NONE)                          /* eşleşme ekranı yüzün üstüne çıkar */
    {
        for (int i = 0; i < 10; i++) s[i] = ' ';
        s[0] = 'b'; s[1] = 'L';
        if (pairState == PAIR_CODE)                      /* kod ana satırda (6 hane; 1. ve 3. hane 7 olmaz, core/proto.c S9) */
        {
            const char *code = proto_code(ble_proto());
            if (code) for (int i = 0; i < 6; i++) s[4 + i] = code[i];
            if (pairSlot >= 0) s[3] = (char) ('1' + pairSlot);   /* dört yuva dolu: sağ üstte yerine yazılacak yuva (1..4) */
        }
        else if (pairState == PAIR_OPEN) { s[6] = 'O'; s[7] = 'P'; s[8] = 'E'; s[9] = 'n'; }
        else if (pairState == PAIR_OK) { s[8] = 'O'; s[9] = 'n'; }
        else if (pairState == PAIR_ASK) { s[4] = 'C'; s[5] = 'L'; s[6] = 'E'; s[7] = 'A'; s[8] = 'r'; }   /* bütün cihazları unut? */
        else { s[6] = 'E'; s[7] = 'r'; s[8] = 'r'; }
        ind &= ~(3 | 32);                                /* iki nokta, 24H ve PM yok */
    }
    else if (modAppr.active)                             /* yabancı modül onayı (core/approve.h): yüzün üstüne çıkar */
    {
        approve_text(&modAppr, t, s);
        ind &= ~(3 | 32);                                /* iki nokta, 24H ve PM yok */
    }
    else if (btMsg)                                      /* 3 / 5 vuruşun onayı */
    {
        for (int i = 0; i < 10; i++) s[i] = ' ';
        s[0] = 'b'; s[1] = 'L';
        if (btMsg == 1) { s[8] = 'O'; s[9] = 'n'; } else { s[7] = 'O'; s[8] = 'F'; s[9] = 'F'; }
        ind &= ~(3 | 32);
    }
    int appr = modAppr.active && pairState == PAIR_NONE; /* bu kare onay ekranı */
    if (appr && !modAppr.shown) showForce = 1;           /* camda değil: aynı yazı olsa da çizilir, bekleme çizimde kurulur */
    int same = ind == lastInd && !showForce;
    for (int i = 0; i < 10 && same; i++) same = s[i] == last[i];
    if (same) return;
    showForce = 0;
    for (int i = 0; i < 11; i++) last[i] = s[i];
    lastInd = ind;
    /* düzeltmenin yeri: Bluetooth ekranları her yüzde aynı; saat yüzünde gün adlarının dili de yerin parçası */
    uint8_t ctx = (pairState != PAIR_NONE || btMsg) ? TXT_CTX_BT : df == FACE_SAAT ? (set.lang == DAY_DE ? TXT_CTX_DE : set.lang == DAY_EN ? TXT_CTX_EN : TXT_CTX_TR) : (uint8_t) df;
    uint16_t masks[10];
    /* onay ekranına telefonun yazı düzeltmeleri uygulanmaz: parmak izi boyanamaz */
    uint16_t fixed = txtUsed && !appr ? txt_apply(txt, txtUsed, ctx, s, masks) : 0;
    lcd_clear();
    disp_text(s, px);
    for (int p = 0; p < 10; p++) if (fixed & (1u << p)) disp_mask(p, masks[p], px);
    disp_ind(IND_COLON, ind & 1, px);
    disp_ind(IND_24H, ind & 2, px);
    disp_ind(IND_LAP, ind & 4, px);                      /* LAP: telefon bağlı; yanıp sönüyorsa bir cihaz bağlı ama oturum yok (dev17) */
    disp_ind(IND_BELL, ind & 8, px);
    disp_ind(IND_CHIME, ind & 16, px);
    disp_ind(IND_PM, ind & 32, px);
    int drawn = lcd_commit() && (!appr || modAppr.shown || lcd_wait());   /* onayın ilk karesi: cama geçmesi beklenir */
    appr_visible(appr, drawn);                           /* Düzeltme 1: bekleme cama geçtikten sonra */
}

static int month_days(int y, int mo)
{
    static const uint8_t d[12] = { 31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31 };
    return mo == 2 && y % 4 == 0 ? 29 : d[(mo - 1) % 12];   /* 2000..2099 */
}
/* Saat ayarını RTC'ye yazar. Saniye korunur (zero ise sıfırlanır); yazma alt saniyeyi sıfırlar. */
static uint8_t eTouched;                                 /* saat ayarında elle değiştirilen alanlar (bit = eT yeri) */
static void time_commit(int zero)
{
    rtc_read(&now_t);
    /* Dokunulmayan alanlar canlı saatten alınır: ayar açıkken dakika dönmüş olabilir (yalnız dil ya da tarih
       değiştirilince saat geri gitmesin). */
    uint8_t m = eTouched;
    Time t = { m & 1 ? eT[0] : (uint8_t) now_t.h, m & 2 ? eT[1] : (uint8_t) now_t.m, zero ? 0 : now_t.s,
               m & 32 ? eT[5] : (uint8_t) now_t.y, m & 16 ? eT[4] : (uint8_t) now_t.mo, m & 8 ? eT[3] : (uint8_t) now_t.d, 0 };
    if (t.d > month_days(t.y, t.mo)) t.d = month_days(t.y, t.mo);
    if (zero && now_t.s >= 30 && ++t.m > 59)             /* 30-59. saniyede sıfırlamak dakikayı da artırır */
    {
        t.m = 0;
        if (++t.h > 23)
        {
            t.h = 0;
            if (++t.d > month_days(t.y, t.mo)) { t.d = 1; if (++t.mo > 12) { t.mo = 1; t.y = (t.y + 1) % 100; } }
        }
    }
    eT[0] = (uint8_t) t.h; eT[1] = (uint8_t) t.m; eT[3] = (uint8_t) t.d; eT[4] = (uint8_t) t.mo; eT[5] = (uint8_t) t.y;
    rtc_set(&t);
    rtcFresh = 0;
    rtc_read(&now_t);
    lastSec = -1;
    wallLast = -1;
    edChanged = 0;
    eTouched = 0;                                        /* yazıldı: sonraki yazma yine canlı saatten başlar */
}
/* Elle değiştirilmemiş alanlar ayar açıkken canlı saati izler. */
static void time_live(void)
{
    const uint8_t v[6] = { (uint8_t) now_t.h, (uint8_t) now_t.m, 0, (uint8_t) now_t.d, (uint8_t) now_t.mo, (uint8_t) now_t.y };
    for (int i = 0; i < 6; i++) if (!(eTouched & (1u << i))) eT[i] = v[i];
}
static void ed_open(int what, uint32_t t)
{
    edit_clear(&ed);
    edWhat = what; edChanged = 0; eTouched = 0;
    if (what == ED_ALARM) { edit_add(&ed, &alarm.s[0].h, 0, 23); edit_add(&ed, &alarm.s[0].m, 0, 59); }
    else if (what == ED_TIMER)
    {
        cd_reset(&cd);
        edit_add(&ed, &cd.h, 0, 23); edit_add(&ed, &cd.m, 0, 59); edit_add(&ed, &cd.s, 0, 59);
    }
    else
    {
        static uint8_t none;                             /* saniye alanı: A artırmaz, sıfırlar */
        static const uint8_t LO[6] = { 0, 0, 0, 1, 1, 0 }, HI[6] = { 23, 59, 0, 31, 12, 99 };
        time_live();
        none = 0;
        for (int i = 0; i < 6; i++)
        {
            int k = eOrd[i];
            edit_add(&ed, k == 2 ? &none : &eT[k], LO[k], HI[k]);
        }
    }
    edit_begin(&ed, t);
}
static void ed_save(void)                                /* ayar kapandı: kalıcı yere yaz */
{
    ed.active = 0;
    if (edWhat == ED_ALARM) save_alarm();
    else if (edWhat == ED_TIMER)
    {
        /* 0:00:00 saklanmaz ('E' de kabul etmez): önceki süreye dönülür, o da yoksa 1 dakika. */
        uint8_t c[3];
        if (!cd.h && !cd.m && !cd.s)
        {
            if (storeOk && store_get(SK_COUNTDOWN, c, 3) == 3 && c[0] < 24 && c[1] < 60 && c[2] < 60 && (c[0] | c[1] | c[2])) { cd.h = c[0]; cd.m = c[1]; cd.s = c[2]; }
            else cd.m = 1;
            cd_reset(&cd);
        }
        save_countdown();
    }
    else if (edWhat == ED_TIME)
    {
        if (eTouched) time_commit(0);
        save_settings();
    }
    edWhat = ED_NONE;
}
static void ed_mark(void)                                /* açık alan değişti */
{
    edChanged = 1;
    if (edWhat == ED_TIME && eOrd[ed.field] != 2) eTouched |= (uint8_t) (1u << eOrd[ed.field]);
}
static void ed_plus(uint32_t t)
{
    if (edWhat == ED_TIME && eOrd[ed.field] == 2) { time_commit(1); ed.lastMs = t; }   /* saniyeyi sıfırla */
    else { ed_mark(); edit_plus(&ed, t); }
}
/* L: sıradaki alan. Alarm ve geri sayımda son alandan sonra ayar biter; saat ayarı başa döner. */
static void ed_next(uint32_t t)
{
    if (edWhat != ED_TIME && ed.field + 1 >= ed.n) ed_save();
    else edit_next(&ed, t);
}
static void click(uint32_t t) { clickUntil = UNTIL(t + 60u); }
static int page00Was = -1;                               /* 00'da A'nın basış anından önceki sayfa; -1: geri alınacak basış yok */

/* L ve A, basıldığı an (özgün Casio gibi). 00'da L'nin uzun basışı var: orada bırakınca çalışır (ui_key). */
static void ui_down(KeyEvent e, uint32_t t)
{
    MainFace f = face_now();
    int a = e == KE_A_DOWN;
    if (ed.active) { if (a) ed_plus(t); else ed_next(t); return; }
    switch (f)
    {
    case FACE_SAAT: if (a) { set.h12 = !set.h12; save_settings(); } break;
    case FACE_AL:
        if (a) { alarm_cycle(&alarm); snooze_stop(&snz); }
        else { alarm_set_on(&alarm, 1); ed_open(ED_ALARM, t); }     /* ayar alarmı da açar */
        save_alarm();
        break;
    case FACE_ST: if (a) { sw_a(&sw, t); click(t); } else sw_l(&sw, t); break;
    case FACE_GE:
        if (a) { cd_a(&cd, t); click(t); }
        else if (cd_fresh(&cd)) ed_open(ED_TIMER, t);
        else if (!cd.running) cd_reset(&cd);
        break;
    case FACE_00:
        if (!a) break;
        page00Was = page00;                              /* A uzun (unut) yalnız bu basışı geri alır */
        page00 = page00 % 4 + 1;
        if (page00 == 4 && set.mode == SLEEP_NO) page00 = 1;   /* uyku yokken süre sayfası atlanır */
        break;
    case FACE_WA: if (a) waPause = !waPause; break;
    default: break;
    }
}

/* ---- eşleşme penceresi (core/proto.h): motorun olayları her döngüde pair_step'te okunur */
static void pair_result(int st, uint32_t t) { pairState = st; pairAt = t; }
/* Pencereyi saat kapatır (M, 120 sn, 00'dan çıkış, Bluetooth kapandı). Döngünün henüz okumadığı PE_PAIRED varsa (P3 bu
   tuştan hemen önce bitti) sonuç gösterilir; kendi proto_cancel'ımızın PE_FAILED'ı atılır: kullanıcı kapattı, "Err" yok. */
static void pair_close(uint32_t t)
{
    Proto *p = ble_proto();
    int e = proto_take_event(p);
    proto_cancel(p);
    (void) proto_take_event(p);
    pairSlot = -1;
    if (e == PE_PAIRED) pair_result(PAIR_OK, t);
    else pairState = PAIR_NONE;
}
static void pair_open(uint32_t t)                        /* 00 yüzünde L uzun */
{
    proto_window_open(ble_proto());                      /* tek deneme hakkı (N1) */
    (void) proto_take_event(ble_proto());                /* önceki pencereden kalan olay yeni pencereyi kapatmasın */
    pairSlot = -1;
    pairState = PAIR_OPEN; pairAt = t;
}
/* Her döngüde, ble_poll'dan sonra ve çizimden önce. Ekran değiştiyse 1. */
static int pair_step(uint32_t t)
{
    Proto *p = ble_proto();
    int e = proto_take_event(p), was = pairState;
    if (pairState == PAIR_OPEN || pairState == PAIR_CODE)
    {
        if (e == PE_PAIRED) { pairSlot = -1; pair_result(PAIR_OK, t); }
        else if (e == PE_FAILED) { proto_cancel(p); (void) proto_take_event(p); pairSlot = -1; pair_result(PAIR_FAIL, t); }
        else if (face_now() != FACE_00 || bt != BT_ON || !radioOn || t - pairAt >= 120000u) pair_close(t);
        else if (pairState == PAIR_OPEN && proto_code(p)) { pairSlot = peer_replace_slot(); pairState = PAIR_CODE; }
    }
    else if ((pairState == PAIR_OK || pairState == PAIR_FAIL) && t - pairAt >= 2000u) pairState = PAIR_NONE;
    else if (pairState == PAIR_ASK && (face_now() != FACE_00 || t - pairAt >= 30000u)) pairState = PAIR_NONE;
    return pairState != was;
}
/* Bütün cihazları unut: 00 yüzünde A uzun (kullanıcı kararı, 23 Aralık 2026), ekranda "bL CLEAr"; kısa A onaylar, başka
   tuş ya da 30 sn iptal eder. Uzun basıştan sonraki bırakış KE_A üretmez (keys.c longDone): bırakış kazara silmez.
   Yalnız eşleşme kayıtları (0x10..0x13) gider; sahip kartı (0x0A..0x0C, dev19) kalır: aidiyet eşleşme değildir. */
static void forget_ask(uint32_t t) { if (pairState == PAIR_NONE && face_now() == FACE_00) { pairState = PAIR_ASK; pairAt = t; } }
static void forget_key(KeyEvent e, uint32_t t)
{
    if (e == KE_A_DOWN || e == KE_L_DOWN) return;        /* basış anı: karar bırakınca */
    if (e != KE_A) { pairState = PAIR_NONE; return; }    /* başka tuş: iptal */
    if (!peer_forget_all()) { pair_result(PAIR_FAIL, t); return; }   /* depo yazılamadı: "Err" */
    pairState = PAIR_NONE;
    storeCompactReq = 1;                                 /* silinen K'ler sayfadan da gitsin */
    ble_drop_link();                                     /* bağlı cihaz (kaybolan telefon) oturumu sürdürmesin */
}

static void ui_key(KeyEvent e, uint32_t t)
{
    MainFace f = face_now();
    if (e == KE_A) page00Was = -1;                       /* kısa A bitti: geri alınacak basış kalmaz (inceleme 3.2r, Minor-1) */
    /* onay ekranı: yalnız kısa A (onayla) ve kısa L (iptal); öbür tuşlar bir şey yapmaz. Ekran cama geçmeden (show, appr_visible)
       A ve L de sayılmaz (approve.c shown) */
    if (modAppr.active && pairState == PAIR_NONE)
    {
        if (e == KE_A_DOWN) { approve_key_down(&modAppr, t); return; }   /* A'nın basış anı: bekleme bittiyse bu basış onaylayabilir (inceleme 3.4-2) */
        ApproveResult ar = approve_key(&modAppr, e == KE_A ? MOD_KEY_A : e == KE_L ? MOD_KEY_L : 0, t);
        if (ar == APPROVE_YES) upgate_yes(&upGate, wall_now());   /* onaylandı (kurmaz): veri artık kabul edilir, kurulum 'Y' 'F'den sonra */
        else if (ar == APPROVE_NO) upLen = -1;            /* kısa L: 60 sn açık bilet yok (approve_open_ok) */
        showForce = 1;
        return;
    }
    if (pairState == PAIR_ASK) { forget_key(e, t); return; }
    if ((pairState == PAIR_OPEN || pairState == PAIR_CODE) && e != KE_M_LONG)   /* M uzun: menü değişir, pair_step kapatır */
    {
        if (e == KE_M) pair_close(t);                    /* M pencereyi kapatır, menü ilerlemez */
        else if (e == KE_A_DOWN && pairState == PAIR_CODE) (void) proto_confirm(ble_proto());   /* A: kod aynı (1 sn kuralı motorda). Bip yok (kullanıcı kararı, 23 Aralık 2026) */
        return;                                          /* öbür tuşlar pencere açıkken bir şey yapmaz */
    }
    if ((int) f >= (int) MENU_MOD_FIRST && !ed.active && pairState == PAIR_NONE)   /* M ve M uzun çekirdekte kalır */
    {
        int id = (int) f - (int) MENU_MOD_FIRST;
        /* MOD_F_PRESS: modül kısa A ve L'yi basıldığı an alır, bırakınca bir daha almaz. */
        int press = modState[id] == MS_ON && (((const ModHeader *) MOD_SLOT(id))->flags & MOD_F_PRESS);
        if (press) e = e == KE_A || e == KE_L ? KE_NONE : e == KE_A_DOWN ? KE_A : e == KE_L_DOWN ? KE_L : e;
        int k = e == KE_A ? MOD_KEY_A : e == KE_L ? MOD_KEY_L : e == KE_A_LONG ? MOD_KEY_A_LONG : e == KE_L_LONG ? MOD_KEY_L_LONG : 0;
        if (k) { mod_call(id, MOD_EV_KEY, (void *) (intptr_t) k); modRedraw = 1; return; }
    }
    switch (e)
    {
    case KE_A_DOWN: case KE_L_DOWN: ui_down(e, t); break;
    case KE_L_LONG:
        if (!ed.active && f == FACE_00 && pairState == PAIR_NONE && bt == BT_ON && radioOn) pair_open(t);
        break;
    case KE_M:
        if (ed.active) { ed_save(); menu_show(&menu, FACE_SAAT); }       /* ayar biter, saate dönülür */
        else menu_next(&menu, t);
        page00 = 1;
        break;
    case KE_M_LONG: if (ed.active) ed_save(); menu_other(&menu, t); break;
    case KE_A_LONG:                                      /* AL'de A basılı: deneme çalması; basışın değiştirdiği durum geri alınır */
        if (f == FACE_00 && !ed.active) { if (page00Was > 0) page00 = page00Was; page00Was = -1; forget_ask(t); break; }   /* 00'da: bütün cihazları unut */
        if (f != FACE_AL || ed.active) break;
        for (int i = 0; i < 3; i++) alarm_cycle(&alarm);
        save_alarm();
        ring = RING_TEST; ringTune = alarm.s[0].opt & AL_TUNE; ringAt = t;
        break;
    case KE_L:
        if (ed.active || f != FACE_00) break;
        if (page00 == 3) { sleep_cycle_mode(&set); save_settings(); }
        else if (page00 == 4) { sleep_cycle_dur(&set); save_settings(); }
        break;
    default: break;
    }
}

/* Kapalı AL / ST susar (kullanıcı kararı, dev18): AL hiçbir menüde değilse alarmlar ve saat başı çan çalmaz, erteleme iptal;
   ST hiçbir menüde değilse kronometre ve geri sayım (CN) durur, geri sayım bitişi çalmaz. Ayarlar (alarm saatleri, açık/kapalı,
   çan, geri sayım süresi) yerinde kalır, menüye dönünce aynen çalışır. Mantık core/'da (ring_gate, sw_halt, cd_halt). Her
   turda, menü değişebilecek işlerden ('O', modül kurulumu) sonra da çağrılır; çalmakta olan alarm/çan/bitiş de susar. */
static void closed_faces(uint32_t t)
{
    int al = menu_has(&menu, FACE_AL), st = menu_has(&menu, FACE_ST);
    if (!st) { sw_halt(&sw, t); cd_halt(&cd, t); }
    if (!al && snz.on) snooze_stop(&snz);
    ring = ring_gate(ring, al, st);
}

/* Tuş olaylarından sonra her döngüde. Tuş basılıyken ya da ekran sık yenilenecekken 1 döner. */
static int ui_tick(int b, int pressed, uint32_t t, int newSec, int *dirty)
{
    static int toneOn, setShown, apprShown;
    MainFace f = face_now();
    closed_faces(t);

    if (newSec)
    {
        /* Dakika değişince bakılır (yalnız 0. saniyeye değil): o saniye uzun bir işle (imza, modül yükleme)
           geçerse alarm kaçmasın. Dakikanın ilk 5 saniyesi: saat elle ileri alınınca rastgele çalmasın. */
        static int lastMin = -1;
        int mm = now_t.h * 60 + now_t.m;
        Ring r = RING_NONE;
        if (mm != lastMin)
        {
            int slot = 0;
            /* Kapalı AL'de hiç bakılmaz: tek seferlik alarm da kapanmaz (ayar yerinde kalır) */
            if (lastMin >= 0 && now_t.s < 5 && menu_has(&menu, FACE_AL)) r = alarm_minute(&alarm, now_t.h, now_t.m, now_t.wd, &slot);
            if (r == RING_ALARM)
            {
                snooze_begin(&snz, &alarm.s[slot]);
                ringTune = alarm.s[slot].opt & AL_TUNE;
                if (alarm_fired(&alarm, now_t.h, now_t.m, now_t.wd)) { save_alarm(); showForce = 1; }   /* tek seferlik: kapandı */
            }
            lastMin = mm;
        }
        if (r == RING_CHIME && sleep_window(&set, now_t.h)) r = RING_NONE;    /* çan uyku penceresinde susar */
        if (snooze_due(&snz, t)) { r = RING_ALARM; ringTune = snz.tune; }
        r = ring_gate(r, menu_has(&menu, FACE_AL), menu_has(&menu, FACE_ST));
        if (r > ring) { ring = r; ringAt = t; }
    }
    if (tunePending) { if (ring <= RING_TEST) { ring = RING_TEST; ringTune = tunePending - 1; ringAt = t; } tunePending = 0; }
    if (lostNumPending)                                  /* 'N' komutu: depoya burada yazılır (ble_poll'un dışında) */
    {
        lostNumPending = 0;
        int k = 0;
        while (lostNumNew[k]) { lostNum[k] = lostNumNew[k]; k++; }
        lostNum[k] = 0;
        sput(SK_LOSTNUM, lostNum, k);
    }
    if (waPending) { waPending = 0; waOn = waNew; uint8_t wv = (uint8_t) waNew; sput(SK_WA, &wv, 1); }   /* 'W' 0/1 */
    if (txtPending)                                      /* 'V' 'W' / 'V' 'X': yazının düzeltmesi */
    {
        txtPending = 0;
        int k = txtNewSlot;
        TxtRec tr;
        if (txtNewLen) { if (txt_parse(txtNew, txtNewLen, &tr) && sput_ok((uint8_t) (SK_TXT + k), txtNew, txtNewLen)) { txt[k] = tr; txtUsed |= 1u << k; } }
        else if (sput_ok((uint8_t) (SK_TXT + k), 0, 0)) txtUsed &= ~(1u << k);
        showForce = 1;
    }
    if (setPending && !ed.active)                       /* 'E': saatte düzenleyici açıksa kapanınca uygulanır */
    {
        setPending = 0;
        alarm.s[0].h = setNew[0]; alarm.s[0].m = setNew[1]; alarm_set_on(&alarm, setNew[2]); alarm.chime_on = setNew[3];
        set.mode = setNew[4]; set.dur = setNew[5]; set.lang = setNew[6]; set.h12 = setNew[7];
        cd.h = setNew[8]; cd.m = setNew[9]; cd.s = setNew[10];
        save_alarm(); save_settings(); save_countdown();
        *dirty = 1;
    }
    if (alPending && !ed.active)                        /* 'C' 'A': bütün alarmlar */
    {
        alPending = 0;
        if (alarm_table_set(&alarm, alNew)) { snooze_stop(&snz); save_alarm(); }
        *dirty = 1;
    }
    if (menuPending && !ed.active)                      /* 'O': menü yerleşimi */
    {
        menuPending = 0;
        int len = 2 + menuNew[0] + menuNew[1 + menuNew[0]];
        menu_apply(menuNew);
        sput(SK_MENU, menuNew, len);
        f = face_now();
        *dirty = 1;
    }
    if (modAppr.active && !apprShown) { apprShown = 1; if (ed.active) ed_save(); modBeepUntil = UNTIL(t + 150u); *dirty = 1; }   /* onay açıldı: düzenleyici kapanır, kısa bip */
    if (!modAppr.active) apprShown = 0;
    mod_tick(f, newSec, dirty);
    f = face_now();
    if (lostSoon) { lostSoon = 0; if (waOn && lostNum[0]) lost.secs = LOST_AFTER_SEC - 20u; }        /* 'W' denemesi */
    if (f != FACE_WA) { waPage = 0; waAt = t; waPause = 0; }
    else if (!waPause && t - waAt >= 1600u) { waAt = t; waPage = (waPage + 1) % wa_pages(lostNum); }
    if (menuRetry)                                       /* mod_menu_drop yazamadıydı (B10): menuSaved'in şimdiki hali yazılır */
    {
        menuRetry--;
        if (sput_ok(SK_MENU, menuSaved, menu_bytes_len(menuSaved))) menuRetry = 0;
    }
    if (storeCompactReq) { storeCompactReq = 0; if (!storeOk || store_compact()) storeErrs++; }   /* 'K' 'C' denemesi */
    closed_faces(t);                                     /* 'O' ST'yi ya da AL'yi bu turda kapatmış olabilir: bitiş çalmasın */
    if (cd_step(&cd, t))                                 /* geri sayım bitti: ekranı al, bip ve ışık */
    {
        if (ed.active) ed_save();
        if (menu_show(&menu, FACE_GE)) f = FACE_GE;      /* ST kapalıyken geri sayım durdurulmuştur (closed_faces): buraya gelinmez */
        if (ring < RING_TIMER) { ring = RING_TIMER; ringAt = t; ledUntil = UNTIL(t + 10000); }
    }

    if (ed.active && edWhat == ED_TIME) time_live();
    if (f == FACE_SET && !ed.active)                     /* yüze gelince ayar açılır (saniye yanıp söner); boşta kapanınca saate dönülür */
    {
        if (!setShown) { ed_open(ED_TIME, t); setShown = 1; }
        else { menu_show(&menu, FACE_SAAT); f = FACE_SAAT; }
    }
    if (f != FACE_SET) setShown = 0;

    if (ed.active)
    {
        int mine = (edWhat == ED_TIME && f == FACE_SET) || (edWhat == ED_ALARM && f == FACE_AL) || (edWhat == ED_TIMER && f == FACE_GE);
        if (!mine) ed_save();                            /* yüz değişti (boşta saate dönüş) */
        else if (edit_step(&ed, (b & KEY_ALARM) && !(keys.spoiled & KEY_ALARM), t))
        {
            if (!ed.active) ed_save();                   /* 60 sn boşta */
            else ed_mark();
        }
    }

    int free = !(keys.spoiled & KEY_LIGHT) && !ed.active, first = !menu_is_second(&menu);   /* ikinci menüde L ışık yakmaz */
    if ((b & KEY_LIGHT) && first && free && (f == FACE_SAAT || f == FACE_WA || (f == FACE_00 && page00 <= 2))) ledUntil = UNTIL(t + light_ms(&lit));
    else if ((b & KEY_LIGHT) && first && !(keys.spoiled & KEY_LIGHT) && (f == FACE_AL || f == FACE_ST || f == FACE_GE || f == FACE_SET)
             && !(until_on(&ledUntil, t) && ledUntil - t > 100u)) ledUntil = UNTIL(t + 100);   /* L öbür yüzlerde de basılıyken yakar */

    int tone = ring != RING_NONE ? ring_tone(ring, ringTune, t - ringAt) : 0;
    if (tone < 0)
    {
        if (ring == RING_ALARM) snooze_later(&snz, t);   /* kimse susturmadı: ertelenebilirse 5 dk sonra yeniden */
        ring = RING_NONE; tone = 0;
    }
    if (!tone && (until_on(&modBeepUntil, t) || until_on(&clickUntil, t))) tone = 1;   /* modülün bibi (KApi.beep) */
    if (tone != toneOn) { toneOn = tone; if (tone) tone_on(4000); else tone_off(); }

    if (btMsg && t - btMsgAt >= 2000u) { btMsg = 0; *dirty = 1; }

    /* ekran uykusu */
    int moving = (f == FACE_ST && sw_moving(&sw)) || (f == FACE_GE && cd.running);
    int keep = lost.lost || ring != RING_NONE || ed.active || moving || pairState != PAIR_NONE || btMsg || rawOn || modAppr.active;
    if (asleep && (pressed || keep)) { asleep = 0; showForce = 1; lcd_power(1); }
    else if (!asleep && !keep && !b && sleep_window(&set, now_t.h)
             && t - menu.lastKeyMs >= (uint32_t) sleep_secs(&set) * 1000u)
    {
        asleep = 1;
        lcd_clear();
        lcd_commit();
        lcd_power(0);                                    /* sürücü de kapanır: yalnız boşaltmak akım çeker */
    }
    if (asleep) { *dirty = 0; return 0; }
    *dirty = 1;                                          /* show() değişmeyeni çizmez */
    return ed.active || moving || mod_timer_pending() || modAppr.active;   /* WA sayfaları saniye tikiyle döner: sık uyanmak gerekmez */
}
#endif

static int put(char *r, const char *s) { int n = 0; while (s[n]) { r[n] = s[n]; n++; } r[n] = 0; return n; }
static char *putNum(char *r, int v) { char t[12]; int n = 0; if (v < 0) { *r++ = '-'; v = -v; } do t[n++] = (char) ('0' + v % 10); while (v /= 10); while (n) *r++ = t[--n]; *r = 0; return r; }
/* ble_app.c 'T' (saat) ve geliştirme yapısındaki güncelleme komutunu kendisi işler; kalanı buraya gelir.
 *   'S'   durum -> "S|sürüm|mV|yüzde|menü|yüz|kayıp|çökme|saat kaynağı|derleme zamanı" (alan sayısı sabit: uygulama tam 10 alan bekler)
 *   'B'   Bluetooth tanısı (dev17, tek bayt) -> "B|1|kopma|son kesme|kesme sayısı|onarım|farklı|son nd|son sd|bağlantı|sayaç|kural|yayın|kademe|yabancı|adres"
 *         (core/linkguard.h lg_format; test firmware'inde de var; eski çekirdek "ERR ?" der). adres (dev18): saatin rastgele-statik
 *         Bluetooth adresi, 12 küçük onaltılık hane, en anlamlı bayt önce, iki noktasız (Shelly betikleri için; macOS adresi göstermez)
 *   'N' metin  kayıp ekranındaki numara -> "OK N"; saatten geri okunamaz
 *   'W'   (tek bayt) deneme: 20 sn sonra kayıp modu -> "OK W"; WA kapalıyken ya da numara yokken "ERR W"
 *   'W' 0|1 (ham bayt 0x00 / 0x01) WA kayıp modu kapalı / açık (kalıcı, SK_WA; depoda yoksa açık) -> "OK W"; başka değer "ERR W"
 *   'W' '?'  -> "W|<0|1 ayar>|<0|1 numara var>"
 *   'G'   ayarlar -> "G|alarm sa|dk|açık|çan|uyku modu|süre|gün dili|12 saat|geri sayım sa|dk|sn|ana menü|ikinci menü"
 *         (menüler öğe başına iki onaltılık hane: 00 Saat, 01 AL, 02 ST, 03 00, 10.. modüller)
 *   'E' + 11 bayt  aynı sırayla ayarları yazar -> "OK E" / "ERR E" (sınır dışı değer, sıfır süreli geri sayım)
 *   'O' + nm + ana öğeler + ns + ikinci öğeler  menü yerleşimi -> "OK O" / "ERR O" (core/menu.h: menu_layout_ok)
 *   'O' '?'   sahip kartı (dev19, core/owner.h) -> "O|ad soyad|e-posta|telefon" (UTF-8; boş alan boş, hiç veri yoksa "O|||").
 *         Açık komut da: eşleşmesiz, oturumsuz bağlantıda şifresiz cevaplanır (core/proto.c proto_open); oturumda şifreli de
 *         çalışır. En çok 128 bayt: açık cevap ve mühürlü çerçeve (149) tek bildirime sığar
 *   'O' 'W' alan + bayt…  sahip kartı alanını yazar (alan 0 ad ≤ 40, 1 e-posta ≤ 60, 2 telefon ≤ 24 UTF-8 bayt; bayt yoksa
 *         alanı siler) -> "OK OW"; kesin UTF-8 değil, '|' ya da denetim karakteri (0x00..0x1F, 0x7F) var, sınır ya da alan
 *         dışı, C1 denetimi (U+0080..009F) ya da yön/biçim karakteri (U+200E/F, U+202A..202E, U+2066..2069) -> "ERR OW";
 *         depo açılmadı, sığmıyor, büyüten yazmadan sonra sayfada 64 bayt boş kalmıyor ya da yazılamadı -> "ERR OW STORE"
 *         (silme her zaman sığar). Kayıt silinir ya da değişirse ana döngü depoyu sıkıştırır. Yalnız
 *         oturumdan: açık yolda "ERR AUTH". 'O' '?' ve 'O' 'W' menü yerleşimiyle karışmaz: menünün ilk baytı nm 1..5
 *         ("?" 0x3F, "W" 0x57 değil). OTA'da ve "bL CLEAr"da korunur, Ollee'ye dönüşte silinir
 *   'C' 'L'   alarmlar -> "C|48 onaltılık hane": 6 yer x (saat, dakika, günler, seçenekler) (core/alarm.h)
 *   'C' 'A' + 24 bayt  bütün alarm yerlerini yazar -> "OK C" / "ERR C";  'C' 'T' ritim  2 sn deneme çalması
 *   'X'   kronometre ve geri sayım -> "X|kr. çalışıyor|kr. ms|tur|gs durumu (0 başta, 1 çalışıyor, 2 duraklatıldı)|gs kalan ms"
 *   'X' 'S' n  kronometre, 'X' 'G' n  geri sayım: 0 sıfırla, 1 başlat, 2 durdur; cevap aynı durum satırı, ya da "ERR X"
 *         (ST hiçbir menüde değilken başlatma da "ERR X": Kapalı ST'de ikisi de durur, dev18)
 *   'W'   deneme: kayıp sayacını son 20 saniyesine alır (bağlantı kesilince kayıp modu; kapalıyken ya da numara yokken "ERR W") -> "OK W"
 *   'A'   ivmeölçer -> "A|çalışıyor|pinler|yok sayılan|vuruş sayısı|son dizi|bluetooth açık";
 *         'A' 'R' yazmaç adet -> "AR|değerler"; 'A' 'W' yazmaç değer (vuruş ayarını denemek için)
 *   'A' 'S'   adım sayar (dev21, core/steps.h) -> "AS|<açık>|<yabancı>|<bugün>|<toplam>|<ham>|<gün>|<çip>" (açık, yabancı: 0/1 bayraklar;
 *         bugün: yerel günün adımı; toplam: çekirdeğin toplamı, 31 bit; ham: çipin son okunan 16 bitlik sayacı; gün: 2000'den gün + 1,
 *         0 bilinmiyor; çip 1: ivmeölçer kurulu ve adım sayar çalışıyor). dev20 'A' 'S'yi tanımaz, "A|…" durum satırını döner
 *   'A' 'S' <bayraklar 1 bayt>  bit 0 açık, bit 1 yabancı modüller okuyabilir -> "OK AS" (depoya SK_STEPS yazılır; açık biti değişince
 *         ivmeölçer yeniden kurulur, vuruş ayarı aynı); bilinmeyen bit, depo açılmadı, yazılamadı ya da sayfada 64 bayt boş
 *         kalmayacak -> "ERR AS" (hiçbir şey değişmez). Bütün 'A' komutları gibi yalnız oturumdan
 *   'G' 'L'   saatin ışığı (dev22, core/light.h) -> "GL|<süre 0..3>|<renk 0..6>" (süre 1, 2, 3, 5 sn; renk yeşil, mavi, kırmızı,
 *         sarı, turkuaz, mor, beyaz; varsayılan 1 ve 6 = 2 sn beyaz). dev21 ve öncesi 'G' 'L'yi tanımaz, ayar satırını ("G|...") döner
 *   'E' 'L' <süre> <renk>  saatin ışığını yazar -> "OK EL"; süre ya da renk sınır dışı, depo açılmadı, kayıt sığmaz ya da yazılamadı
 *         -> "ERR EL" (hiçbir şey değişmez). Aynı değer de "OK EL". Yalnız oturumdan; OTA'da korunur, Ollee'ye dönüşte silinir (SK_LIGHT)
 *         Boyu 4 olmayan 'E' 'L' ayar komutu ('E') sayılır ve "ERR E" döner.
 *   'D'   pil defteri -> "D|kalan gün|yüzde|kullanılan|başlangıçta eksik|kapasite (mAh x100)|saniye|ortalama µA"
 *         ortalama µA: dev23'ten beri 4 tam gün sayıldıysa son 4 tam günün düz ortalaması, öncesi her gün yarı yarıya yenilenen
 *   'K'   kalıcı depo -> "K|çalışıyor|dolu bayt|sıkıştırma sayısı|hata sayısı"; 'K' 'C' sıkıştırmayı dener
 *   'K' 'X'   kendini unutma: bu oturumun cihaz kaydını siler, başkasına dokunmaz -> "OK KX" / "ERR KX" (depo yazılamadı) (N3)
 *   'F' sayfa  flash haritası -> "F|39|..##.." çekirdeğin üstündeki sayfalar boş mu dolu mu (içerik gönderilmez)
 *   Komutlar yalnız oturumdan (şifreli çerçeve, core/proto.h; anahtar saatte kodla onaylanmış eşleşmeden) kabul edilir;
 *   test firmware'i hariç.
 *   'Y' 'T' + 112 baytlık modül bileti [+ hedef yuva (1 bayt, yalnız API 2; yoksa bilet kimliği)], ya da 144 baytlık açık bilet
 *         (Faz 3, başka bir yazarın anahtarıyla) [+ hedef yuva] -> "OK YT" (bizim bilet) / "OK YT ONAY" (açık bilet, dev22:
 *         saatte biletteki yazar anahtarının parmak izi görünür; kısa A veriyi açar, kısa L ya da 30 sn veriden önce iptal
 *         eder) / "ERR Y …" (core/module.h; "ERR Y yuva dolu":
 *         başka yazarın ya da başka uid'in yuvası, "ERR Y KEY": açık
 *         bilette çekirdeğin ya da zayıf anahtar; "ERR Y STORE": depo açılamadı ya da yuvanın kaydı depoya sığmaz, yuvaya
 *         dokunulmaz); saatte onay beklenirken (A bekleniyor) ya da kurulum beklenirken (upReady) yeni 'Y' 'T' "ERR Y BUSY W"
 *         alır (dev23; öncesi "ERR Y BUSY"); açık bilette kısa L'den sonraki 60 sn'de "ERR Y BUSY <kalan saniye 1..60>"
 *         (dev23; öncesi yalın "ERR Y BUSY"). Onaydan sonra veri beklenirken (upReady henüz yok)
 *         yeni bilet kabul edilir, yükleme ona geçer ve eski onayı siler (upgate_ticket); imza 1-3 sn. Uzun komutla ('+'/'=') gelebilir
 *   'Y' 'D' ofset (2 bayt, büyük uçlu) + parça -> "OK YD toplam" (parçalar sırayla, RAM'e); açık bilette kısa A'dan önce
 *         "ERR YD" (dev22)
 *   'Y' 'F'   özet, başlık, uid ve yuva denetlenir -> "OK YF" (yuvaya ana döngü yazar; açık bilette A 'Y' 'T'den sonra
 *         verildi, yeniden sorulmaz; dev22) / "ERR YF" (açık bilette kısa A'dan önce) / "ERR Y UID" (açık modülde uid 0
 *         ya da 0x4239xxxx) / "ERR Y UID <yuva>" (aynı uid o yuvada kurulu, hedefin güncellemesi değil; dev18) / "ERR Y STORE"
 *         (kayıt depoya sığmaz, yuvaya dokunulmaz); sonucu 'Y' 'L' gösterir. Boş yuvaya kurulan modül Kapalı başlar (menüde değil).
 *         Açık bilette onaydan sonra 120 sn içinde 'Y' 'F' kabul edilmezse yükleme düşer (core/upgate.h UPGATE_DATA_MS)
 *   'Y' 'L' [başlangıç yuvası (1 bayt, yoksa 0)]  modüller (dev18, core/module.h mod_list_format) ->
 *         "Y|<yuva>:<durum>:<zaman 8 onaltılık>:<uid 8 onaltılık>:<o|y>|…" (durum 1 çalışıyor, 2 çöktüğü için durdu, 3 bozuk;
 *         o bizim imzalı, y yabancı; uid'siz eski kayıtta uid 00000000). 160 baytlık cevaba sığmayınca kesilir, sonda
 *         "|+<sonraki yuva onluk>": uygulama 'Y' 'L' <o yuva> ile sürer (16 modül 3 sayfa). "|U4" yükleniyor (açık bilette
 *         onaylandı, veri bekleniyor ya da kuruluyor), "|U4W" saatte onay bekliyor: yalnız son sayfada ("+" ile bitmeyen)
 *   'Y' 'I' yuva  yuvanın kaydı ve başlığı (dev20, core/module.h mod_info_format) -> "YI|<yuva>|<ad 8 onaltılık>|<etiket 16 onaltılık ya
 *         da ->|<boyut onluk>|<bayraklar 2 onaltılık>|<o|y>"; boş yuva ya da okunamayan kayıt "ERR YI"
 *   'Y' 'S' yuva + değerler (0..60 bayt)  yabancı modülün ayarı (dev21): 6. anahtara (MOD_KEY_SETTINGS) yazar, modüle ana döngüde
 *         bir kez MOD_EV_CONFIG (çalışıyorsa; durmuşsa açılınca). Çekirdek değerleri yorumlamaz; 0 bayt siler (varsayılanlar).
 *         Yalnız yabancı kayıtlı, çalışan ya da durmuş (bozuk değil) yuvaya; onay ya da kurulum beklerken kapalı. Karar
 *         core/modlimit.c mod_ys_verdict: "OK YS" / "OK YS =" (aynı değer, yazılmaz) / "ERR YS BUSY" (yuvanın ayar kovası boş:
 *         art arda 8, 10 dakikada bir hak; kimse suçlanmaz) / "ERR YS FULL" (modülün kotası, yabancı alt toplamı ya da havuz)
 *         / "ERR YS" (yuva boş, bizim, bozuk, boy, onay sırasında) / "ERR Y STORE" (depo)
 *   'Y' 'G' yuva  yabancı modülün ayarı (dev21, core/module.h mod_settings_format) -> "YG|<yuva>|<onaltılık ya da ->"; "ERR YG"
 *   'Y' 'M' yuva + ofset (2 bayt, küçük uçlu)  yabancı modülün manifest bloğu (dev21, core/module.h mod_manifest_format) ->
 *         "YM|<yuva>|<ofset>|<JSON boyu>|<en çok 48 bayt onaltılık>" (ofset ve boy onluk, JSON başından); blok yoksa ya da yerleşim
 *         kuralı tutmuyorsa "YM|<yuva>|-"; ofset >= boy, yuva yabancı değil ya da bozuksa "ERR YM"
 *   'Y' 'X' kimlik  modülü, kaydını, kendi verisini ve menü yerini siler -> "OK YX";  'Y' 'E' kimlik  kapalıyı açar -> "OK YE"
 *   'J' kimlik + veri  modüle (MOD_EV_PHONE) -> "OK J"; modül telefona "J|kimlik|onaltılık" gönderir
 *   'Q' saniye (1..60) + 12 bayt  ham segment: o süre ekranda yalnız istenen teller yanar, bit (com << 5) | seg
 *         -> "OK Q"; 'Q' 0 hemen bitirir
 *   'V' 'L'   ekran yazılarının düzeltmeleri -> "V|dolu yerlerin bitleri (8 onaltılık hane)"
 *   'V' 'R' yer  -> "V|yer|kayıt onaltılık" (boş yer: kayıt yok); 'V' 'W' yer + kayıt (core/texts.h) -> "OK VW";
 *   'V' 'X' yer  siler -> "OK VX". Önceki yazma bitmeden gelen yazma -> "ERR V BUSY"
 *   'U' + 112 baytlık bilet -> "OK U" ve güncelleme modu, ya da "ERR U ..." (core/ticket.h). İmza
 *         doğrulaması 1-3 sn sürer. Güncelleme moduna Bluetooth'tan geçmenin tek yolu budur.
 * Her komut NUS TX'te cevaplanır. */
int ble_on_cmd(const uint8_t *b, int n, char *r)
{
#ifdef PROBE
    if (probe_cmd(b, n, r)) return 1;
#endif
    if (b[0] == 'S')
    {
        char *e = r + put(r, "S|" FW_VER "|");
        e = putNum(e, battMv); *e++ = '|';
        e = putNum(e, battery); *e++ = '|';
        e = putNum(e, menu_is_second(&menu)); *e++ = '|';
        e = putNum(e, menu_face(&menu)); *e++ = '|';
        e = putNum(e, lost.lost); *e++ = '|';
        e = putNum(e, (int) CRASHES_NOW); *e++ = '|';
        *e++ = clockSrc[2]; *e++ = '|';
        putNum(e, (int) build_info.time);
        return 1;
    }
    if (b[0] == 'B' && n == 1) { ble_diag(r); return 1; }   /* Bluetooth tanısı: yalnız okur (cevap tipik 45, en çok 65 bayt: core/linkguard.h lg_format, test_core.c en uzun satır); 'B' + bayt başka komuta ayrılır */
    if (b[0] == 'F')                                     /* flash haritası: yalnız okur, içerik göndermez */
    {
        /* 'F' sayfa -> "F|ilk sayfa|" + sayfa başına bir harf: '.' boş (hep FF), '#' dolu. En çok 100
           sayfa, kablosuz yığının başına (SFSA) kadar. Çekirdeğin tavanı sayfa 0x27. */
        uint32_t sfsa = REG(0x58004080) & 0xFFu, from = n >= 2 && b[1] >= 0x27 ? b[1] : 0x27;
        char *e = r + put(r, "F|");
        e = putNum(e, (int) from); *e++ = '|';
        for (uint32_t pg = from; pg < sfsa && pg < from + 100; pg++)
        {
            const uint32_t *w = (const uint32_t *) (0x08000000u + pg * 4096u);
            int used = 0;
            for (int i = 0; i < 1024 && !used; i++) used = w[i] != 0xFFFFFFFFu;
            *e++ = used ? '#' : '.';
            if ((pg & 15) == 0) feed();
        }
        *e = 0;
        return 1;
    }
#ifndef PROBE
    if (b[0] == 'N')                                     /* kayıp numarası: 'N' + metin (rakam, +, boşluk, tire; en çok 36) */
    {
        if (!wa_number_ok((const char *) b + 1, n - 1)) return put(r, "ERR N");
        for (int i = 0; i < n - 1; i++) lostNumNew[i] = (char) b[i + 1];
        lostNumNew[n - 1] = 0;
        lostNumPending = 1;
        return put(r, "OK N");
    }
    if (b[0] == 'A')                                     /* ivmeölçer: durum; 'A' 'R' yazmaç adet; 'A' 'W' yazmaç değer (ayar denemesi) */
    {
        char *e = r;
        if (n >= 4 && b[1] == 'W') return put(r, accel_reg_write(b[2], b[3]) ? "OK AW" : "ERR AW");
        if (n == 3 && b[1] == 'S') return put(r, steps_set_cmd(b[2]) ? "OK AS" : "ERR AS");
        if (n == 2 && b[1] == 'S')                       /* adım sayar (dev21) */
        {
            e += put(e, "AS|");
            e = putNum(e, stp.on); *e++ = '|';
            e = putNum(e, stp.foreign); *e++ = '|';
            e = putNum(e, (int) (stp.today & STEPS_MAX)); *e++ = '|';
            e = putNum(e, (int) (stp.total & STEPS_MAX)); *e++ = '|';
            e = putNum(e, stp.raw); *e++ = '|';
            e = putNum(e, stp.day); *e++ = '|';
            putNum(e, accel_steps_ok());
            return 1;
        }
        if (n >= 4 && b[1] == 'R')
        {
            uint8_t v[16];
            if (b[3] < 1 || b[3] > 16 || !accel_reg_read(b[2], v, b[3])) return put(r, "ERR AR");
            e += put(e, "AR");
            for (int i = 0; i < b[3]; i++) { *e++ = '|'; e = putNum(e, v[i]); }
            return 1;
        }
        e += put(e, "A|");
        e = putNum(e, accel_ok()); *e++ = '|';
        e = putNum(e, accel_pins()); *e++ = '|';
        e = putNum(e, accel_dead()); *e++ = '|';
        e = putNum(e, tapCount); *e++ = '|';
        e = putNum(e, tapSeqLast); *e++ = '|';
        putNum(e, radioOn);
        return 1;
    }
    if (b[0] == 'D')                                     /* pil defteri */
    {
        char *e = r + put(r, "D|");
        e = putNum(e, batt_days(&bl, battMv)); *e++ = '|';
        e = putNum(e, batt_pct(&bl)); *e++ = '|';
        e = putNum(e, (int) (bl.used / (BATT_UAS_PER_MAH / 100u))); *e++ = '|';
        e = putNum(e, (int) (bl.seed / (BATT_UAS_PER_MAH / 100u))); *e++ = '|';
        e = putNum(e, (int) (bl.cap / (BATT_UAS_PER_MAH / 100u))); *e++ = '|';
        e = putNum(e, (int) bl.secs); *e++ = '|';
        putNum(e, (int) batt_rate(&bl));
        return 1;
    }
    if (b[0] == 'G' && n == 2 && b[1] == 'L')            /* saatin ışığı (dev22) -> "GL|süre|renk" */
    {
        char *e = r + put(r, "GL|");
        e = putNum(e, lit.dur); *e++ = '|';
        putNum(e, lit.color);
        return 1;
    }
    if (b[0] == 'G')                                     /* ayarlar ve menü yerleşimi */
    {
        static const char H[] = "0123456789ABCDEF";
        const uint8_t v[] = { alarm.s[0].h, alarm.s[0].m, (uint8_t) alarm_on(&alarm), alarm.chime_on, set.mode, set.dur, set.lang, set.h12, cd.h, cd.m, cd.s };
        char *e = r + put(r, "G");
        for (unsigned i = 0; i < sizeof v; i++) { *e++ = '|'; e = putNum(e, v[i]); }
        const uint8_t *mv = menuPending ? menuNew : menuSaved;
        for (int w = 0, at = 0; w < 2; w++)
        {
            int k = mv[at];
            *e++ = '|';
            for (int i = 0; i < k; i++) { uint8_t x = mv[at + 1 + i]; *e++ = H[x >> 4]; *e++ = H[x & 15]; }
            at += 1 + k;
        }
        *e = 0;
        return 1;
    }
    if (b[0] == 'E' && n == 4 && b[1] == 'L')            /* saatin ışığı yaz (dev22): süre 0..3, renk 0..6 */
    {
        Light nl = lit;
        uint8_t v[LIGHT_LEN];
        if (!light_set(&nl, b[2], b[3])) return put(r, "ERR EL");
        light_pack(&nl, v);
        if (!store_fits(SK_LIGHT, LIGHT_LEN) || !sput_ok(SK_LIGHT, v, LIGHT_LEN)) return put(r, "ERR EL");
        lit = nl;
        return put(r, "OK EL");
    }
    if (b[0] == 'E')                                     /* ayarları yaz: 11 bayt (alarm, uyku, dil, 12/24, geri sayım) */
    {
        const uint8_t *v = b + 1;
        static const uint8_t MAX[11] = { 23, 59, 1, 1, 2, 3, DAY_LANGS - 1, 1, 23, 59, 59 };   /* geri sayım saati: saatteki ayar gibi 0..23 */
        if (n != 12) return put(r, "ERR E");
        for (int i = 0; i < 11; i++) if (v[i] > MAX[i]) return put(r, "ERR E");
        if (!v[8] && !v[9] && !v[10]) return put(r, "ERR E");   /* sıfır süreli geri sayım olmaz */
        for (int i = 0; i < 11; i++) setNew[i] = v[i];
        setPending = 1;
        return put(r, "OK E");
    }
    if (b[0] == 'O' && n == 2 && b[1] == '?') return owner_reply(r, PROTO_REPLY_MAX);   /* sahip kartı (ble_app.c run_cmd: r PROTO_REPLY_MAX) */
    if (b[0] == 'O' && n >= 2 && b[1] == 'W') return owner_write(owner_hw(), b, n, r);   /* sahip kartı yaz/sil (yalnız oturum) */
    if (b[0] == 'O')                                     /* menü yerleşimi: nm, ana öğeler, ns, ikinci öğeler */
    {
        if (n < 3 || n - 1 > (int) sizeof menuNew || !menu_bytes_ok(b + 1, n - 1)) return put(r, "ERR O");
        for (int i = 0; i < n - 1; i++) menuNew[i] = b[1 + i];
        menuPending = 1;
        return put(r, "OK O");
    }
    if (b[0] == 'Y' || b[0] == 'J') return mod_cmd(b, n, r);
    if (b[0] == 'Q')                                     /* ham segment: saniye (0 biter) + 12 bayt tel biti */
    {
        if (n == 2 && b[1] == 0) { rawOn = 0; showForce = 1; return put(r, "OK Q"); }
        if (n != 14 || b[1] < 1 || b[1] > 60) return put(r, "ERR Q");
        for (int i = 0; i < 12; i++) rawBits[i] = b[2 + i];
        rawSecs = b[1]; rawOn = 1; rawNew = 1;
        return put(r, "OK Q");
    }
    if (b[0] == 'V')                                     /* ekran yazılarının düzeltmeleri (core/texts.h) */
    {
        if (n == 2 && b[1] == 'L')
        {
            static const char hx[] = "0123456789abcdef";
            char *e = r + put(r, "V|");
            for (int i = 7; i >= 0; i--) *e++ = hx[(txtUsed >> (4 * i)) & 15];
            *e = 0;
            return 1;
        }
        if (n == 3 && b[1] == 'R' && b[2] < TXT_SLOTS)
        {
            static const char hx[] = "0123456789abcdef";
            char *e = r + put(r, "V|");
            e = putNum(e, b[2]); *e++ = '|';
            if (txtUsed & (1u << b[2]))
            {
                uint8_t o[TXT_REC];
                int len = txt_pack(&txt[b[2]], o);
                for (int i = 0; i < len; i++) { *e++ = hx[o[i] >> 4]; *e++ = hx[o[i] & 15]; }
            }
            *e = 0;
            return 1;
        }
        if (txtPending) return put(r, "ERR V BUSY");
        TxtRec tr;
        if (n >= 3 && b[1] == 'W' && b[2] < TXT_SLOTS && n - 3 <= TXT_REC && txt_parse(b + 3, n - 3, &tr))
        {
            for (int i = 0; i < n - 3; i++) txtNew[i] = b[3 + i];
            txtNewLen = n - 3; txtNewSlot = b[2]; txtPending = 1;
            return put(r, "OK VW");
        }
        if (n == 3 && b[1] == 'X' && b[2] < TXT_SLOTS) { txtNewLen = 0; txtNewSlot = b[2]; txtPending = 1; return put(r, "OK VX"); }
        return put(r, "ERR V");
    }
    if (b[0] == 'C')                                     /* alarmlar */
    {
        static const char hx[] = "0123456789abcdef";
        if (n == 2 && b[1] == 'L')
        {
            uint8_t v[ALARM_BYTES];
            alarm_table(&alarm, v);
            const uint8_t *q = alPending ? alNew : v;
            char *e = r + put(r, "C|");
            for (int i = 0; i < ALARM_BYTES; i++) { *e++ = hx[q[i] >> 4]; *e++ = hx[q[i] & 15]; }
            *e = 0;
            return 1;
        }
        if (n == 2 + ALARM_BYTES && b[1] == 'A')
        {
            Alarm tmp;
            if (!alarm_table_set(&tmp, b + 2)) return put(r, "ERR C");
            for (int i = 0; i < ALARM_BYTES; i++) alNew[i] = b[2 + i];
            alPending = 1;
            return put(r, "OK C");
        }
        if (n == 3 && b[1] == 'T' && b[2] <= AL_TUNE) { tunePending = b[2] + 1; return put(r, "OK C"); }
        return put(r, "ERR C");
    }
    if (b[0] == 'X')                                     /* kronometre ve geri sayım, telefondan */
    {
        uint32_t t = wall_now();
        int ok = n == 1, stOn = menu_has(&menu, FACE_ST);   /* Kapalı ST (dev18): başlatılamaz ("ERR X"), durdurma ve sıfırlama olur */
        if (n == 3 && b[1] == 'S' && b[2] <= 2 && (b[2] != 1 || stOn))
        {
            ok = 1;
            if (b[2] == 0) sw_init(&sw);
            else if ((b[2] == 1) != sw.running) sw_a(&sw, t);
        }
        if (n == 3 && b[1] == 'G' && b[2] <= 2 && (b[2] != 1 || stOn) && !(ed.active && edWhat == ED_TIMER) && !setPending)
        {
            ok = 1;
            if (b[2] == 0) cd_reset(&cd);
            else if ((b[2] == 1) != cd.running) cd_a(&cd, t);
        }
        if (!ok) return put(r, "ERR X");
        char *e = r + put(r, "X|");
        e = putNum(e, sw.running); *e++ = '|';
        e = putNum(e, (int) (sw_elapsed(&sw, t) & 0x7FFFFFFFu)); *e++ = '|';
        e = putNum(e, sw.laps); *e++ = '|';
        e = putNum(e, cd.running ? 1 : cd.paused ? 2 : 0); *e++ = '|';
        putNum(e, (int) cd_left(&cd, t));
        return 1;
    }
    if (b[0] == 'W')
    {
        if (n == 1)                                      /* deneme: bağlantı kesildikten 20 sn sonra kayıp modu; kapalıyken ya da numara yokken girmez */
        {
            if (!waOn || !lostNum[0]) return put(r, "ERR W");
            lostSoon = 1; return put(r, "OK W");
        }
        if (n == 2 && b[1] == '?')                       /* "W|ayar|numara var" */
        {
            char *e = r + put(r, "W|");
            e = putNum(e, waPending ? waNew : waOn); *e++ = '|';   /* bekleyen yazma varsa o (B9): hemen sorulunca eski değer dönmesin */
            putNum(e, lostNum[0] ? 1 : 0);
            return 1;
        }
        if (n == 2 && b[1] <= 1) { waNew = b[1]; waPending = 1; return put(r, "OK W"); }   /* 0 kapalı, 1 açık */
        return put(r, "ERR W");
    }
    if (b[0] == 'K')                                     /* depo durumu; 'K' 'C' sıkıştırmayı dener (sonuç sonraki 'K'de) */
    {
        if (n == 2 && b[1] == 'X')                       /* kendini unutma: yalnız oturumun ID'li kaydı (N3) */
        {
            /* "Komut denetler, ana döngü yazar" kuralından bilinçli sapma: silme komutun içinde (P3'teki peer_add gibi),
               cevap gerçeği söylesin. Depo yazımı ble_poll içinden güvenli: ble_flash_erase_activity kaçış noktasını saklar.
               Oturum sürer; uygulama ardından kendi kaydını siler. */
            Proto *p = ble_proto();
            int ok = proto_session(p) && peer_forget(proto_session_id(p));
            if (ok) storeCompactReq = 1;
            return put(r, ok ? "OK KX" : "ERR KX");
        }
        if (n >= 2 && b[1] == 'C') storeCompactReq = 1;
        char *e = r + put(r, "K|");
        e = putNum(e, storeOk); *e++ = '|';
        e = putNum(e, (int) store_used()); *e++ = '|';
        e = putNum(e, (int) store_compactions()); *e++ = '|';
        putNum(e, storeErrs);
        return 1;
    }
#endif
    if (b[0] == 'U')
    {
        TicketResult res = ticket_check(b + 1, n - 1, SIGN_PUBKEY, build_info.time, HW_MAJOR, HW_MINOR, verify_tick);
        if (res == TICKET_OK) { otaAt = wall_now() + 500u; otaPlan = ota_plan(b[1 + 6]); }   /* geri dönüş bileti (bayrak 1): tam silme, depo da */
        return put(r, ticket_error(res));
    }
    return put(r, "ERR ?");
}

/* Bluetooth açılamazsa kablosuz çekirdeği temiz durdurmanın tek yolu yeniden başlatmaktır. Deneme
   sayısı yedek yazmaçta tutulur: üst üste BT_TRY_LIMIT başarısızlıktan sonra bir sonraki pil
   takılışına ya da güncellemeye kadar Bluetooth denenmez, saat onsuz çalışır. */
static uint32_t bt_tries(void) { return (RTC_BKP2R & 0xFFFFFF00u) == BT_TRIES ? RTC_BKP2R & 0xFFu : 0; }
static void bt_on(void)
{
    if (bt != BT_OFF) return;
    if (ble_start())
    {
        bt = BT_ON;
        RTC_BKP2R = BT_TRIES;
        SCB_SCR |= 1u << 4;                              /* SEVONPEND: radyo mesajı WFE'yi uyandırır */
        EXTI_IMR2 |= 1u << 4;                            /* EXTI 36 (IPCC CPU1 RX) Stop 2'den uyandırır */
    }
    else
    {
        bt = BT_FAILED;
        btSince = nowMs();
        RTC_BKP2R = BT_TRIES | (bt_tries() + 1u);
    }
}
static void restart_released(void)                       /* basılı tuşla yeniden başlamak güncelleme modunu açar: bırakılmasını bekle */
{
    led(0);
    for (uint32_t t0 = nowMs(); button_bits() && nowMs() - t0 < 10000; ) feed();
    app_restart();
}

int main(void)
{
    /* HSI16, AHB /1 (bootloader HSE/PLL'i açık bırakmış olabilir; onlara dokunulmaz) */
    RCC_CR |= 1u << 8;
    waitFor(&RCC_CR, 1u << 10, 1u << 10, 400000);
    RCC_CFGR &= ~(0xFu << 4);
    RCC_CFGR = (RCC_CFGR & ~3u) | 1u;
    waitFor(&RCC_CFGR, 0xCu, 0x4u, 400000);
    SYST_RVR = 0xFFFFFF;
    SYST_CVR = 0;
    SYST_CSR = 5;                                        /* işlemci saati, kesmesiz */
    lastCvr = SYST_CVR;
    RCC_AHB2ENR |= 1u;                                   /* GPIOA (LED). Ekran pinlerine dokunulmaz. */
    out(PA, 0, 1); out(PA, 1, 1); out(PA, 2, 1);         /* LED kapalı */

    /* Açılış penceresi: pil takıldıktan sonraki 3 sn içinde bir tuş 1 sn basılı tutulursa güncelleme
       modu. Watchdog, RTC ve uyku ayarından önce çalışır; bootloader temiz bir çip alır. */
    if (boot_csr & (1u << 27))                           /* pil takıldı (yeniden başlatma değil) */
    {
        led(1);
        uint32_t t0 = nowMs(), held = 0, heldFrom = 0;
        while (nowMs() - t0 < 3000)
        {
            if (button_bits())
            {
                if (!held) { held = 1; heldFrom = nowMs(); }
                if (nowMs() - heldFrom >= 1000) { led(0); enter_ota(); }
            }
            else held = 0;
        }
        led(0);
    }

    mpu_init();                                          /* kafes: bölgeler modül çalışırken (mod_run) açılır */
    iwdg_init();
    rtc_init();
    wake_init();
    batt_update();
    rtc_read(&now_t);

#ifdef PROBE
    lcdOk = lcd_init();                                  /* RTC saatinden sonra: LCD onu kullanır */
    i2c_init();
    probe_show();                                        /* test yazısı */
#else
    lcd_init();
#endif
    keys_init(&keys, button_bits());                     /* o an basılı olan yok sayılır */
    menu_init(&menu, wall_now());
    lost_init(&lost);
#ifndef PROBE
    sw_init(&sw);
    {
        extern uint32_t ecc_bad_addr(void);                /* startup.c: ECC hatası veren depo/modül yeri */
        uint32_t a = ecc_bad_addr(), pg = a / 4096u;
        /* Ev sayfası: hatalı yerin altındaki sağlam kayıtlar geçiciye kurtarılır, store_init evi ondan kurar.
           Olmazsa ya da geçici/modül sayfasıysa sayfa silinir (geçici yedektir; modülün özeti tutmaz, uygulama yeniden yükler). */
        if (a && (pg != STORE_HOME || store_salvage(&STORE_HW, a % 4096u))) fl_erase_pg(pg);
    }
    load_saved();                                        /* alarm, uyku ve dil ayarı, geri sayım süresi */
    mod_boot();                                          /* kayıtlı modüller: özet tutarsa başlar, çökmüş olan kapanır */
    steps_boot();                                        /* adım sayar: yedek yazmaçtan ya da depodan; sürücüden önce */
#endif

#ifndef PROBE
    if (CRASHES_NOW == 0) accel_setup();                 /* işlemci saati 16 MHz iken; başarısızsa vuruş özelliği kapalı kalır */
#endif
#ifndef PROBE
    int btAfterCrash = CRASHES_NOW != 0 && bt_tries() < BT_TRY_LIMIT;   /* 2 sağlıklı dakikadan sonra açılır */
#endif
#ifndef PROBE
    {
        uint8_t uid[8], wid[8];                          /* motor Bluetooth'tan önce kurulur */
        ble_uid(uid);
        proto_wid(wid, uid);
        ble_proto_setup(&PROTO_HW, wid, FW_VER);
    }
#endif
    if (CRASHES_NOW == 0 && bt_tries() < BT_TRY_LIMIT) bt_on();   /* çökmeden sonra Bluetooth'suz açıl */

#ifdef PROBE
    uint32_t ledUntil = 0;
#endif
    int ledOn = 0, dirty = 1, busy = 0, prevB = 0;
#ifndef PROBE
    batt_boot();
    batt_update();                                       /* ilk okuma deftere başlangıç verir */
#endif
#ifndef PROBE
    uint32_t lastBtnAt = 0;
#endif

    for (;;)
    {
        feed();
        nowMs();                                         /* SysTick sayacı taşmadan okunmalı */
        uint32_t t = wall_now();
        rtc_read(&now_t);
        rtc_clear_wakeup();
        int newSec = now_t.s != lastSec;
        if (newSec)
        {
            lastSec = now_t.s;
            if (secsSinceBoot < 1000000u) secsSinceBoot++;
            if (secsSinceBoot == 120)
            {
                crash_ok();
                { extern void ecc_healthy(void); ecc_healthy(); }
#ifndef PROBE
                /* Çökmeden sonra kapalı açılan Bluetooth ve ivmeölçer: 2 dakika sorunsuz geçti, şimdi açılır. */
                if (btAfterCrash && bt == BT_OFF) bt_on();
                if (!accel_ok()) accel_setup();
                btAfterCrash = 0;
#endif
            }
#ifndef PROBE
            if ((secsSinceBoot == 5 || secsSinceBoot == 60) && !accel_ok() && CRASHES_NOW == 0) accel_setup();   /* açılışta kurulamadıysa yeniden dene */
#endif        /* 2 sağlıklı dakika: önceki çökmeleri unut */
            if (now_t.s == 30 && now_t.m % 10 == 0) batt_update();
#ifndef PROBE
            if (storeOk && !store_mounted()) restart_released();   /* sıkıştırma ev sayfasını kuramadı: açılış onarır */
#endif
#ifndef PROBE
            {
                int ps = bt == BT_ON ? ble_power_state() : 0;
                steps_second();                          /* adım sayar: dakikada bir (k->steps sorduysa her saniye) okur; batt_keep'ten önce */
                batt_tick(&bl, (accel_ok() ? BP_ACCEL : 0) | (ps == 1 ? BP_ADV_FAST : ps == 2 ? BP_ADV_SLOW : ps == 4 ? BP_ADV_SLOWER : ps == 3 ? BP_CONN : ps == 5 ? BP_CONN_FAST : 0)
                               | (ledOn ? BP_LED : 0) | (ring != RING_NONE ? BP_RING : 0) | (busy || prevB ? BP_AWAKE : 0)
                               | (stp.on && accel_steps_ok() ? BP_STEPS : 0));
                if (now_t.s == 0) batt_keep(now_t.m == 0 && now_t.h == 4);    /* dakikada bir yazmaca, günde bir depoya */
                if (now_t.s == 0 && now_t.m % 10 == 0 && menu_face(&menu) == FACE_00) dirty = 1;
            }
#endif
            {
                int linked = bt == BT_ON && ble_connected && ble_secure;
                if (linked) awaySecs = 0;
                else if (awaySecs < 0xFFFFFFFFu) awaySecs++;
                if (bt == BT_ON && radioOn && !linked && awaySecs >= AWAY_OFF_SEC && pairState == PAIR_NONE)
                {
                    radioOn = 0; radioAuto = 1;
                    ble_radio(0);
                }
#ifdef PROBE
                if (lost_second(&lost, linked, bt == BT_ON && (radioOn || radioAuto)))
#else
                if (lost_second_armed(&lost, linked, bt == BT_ON && (radioOn || radioAuto), waOn && lostNum[0]))
#endif
                { menu_set_lost(&menu, lost.lost); dirty = 1; }
            }
            if (menu_tick(&menu, t)) dirty = 1;
            if (!menu_is_second(&menu) && face_ticks((MainFace) menu_face(&menu))) dirty = 1;
        }

        int b = button_bits();
        KeyEvent ev[6];
        int pressed = b & ~prevB;
        prevB = b;
        int hush = 0;
#ifndef PROBE
        if (pressed && (ring != RING_NONE || asleep))    /* çalarken ya da uykuda basılan tuş yalnız susturur / uyandırır */
        {
            if (ring != RING_NONE)
            {
                if (ring == RING_ALARM && !((pressed & KEY_LIGHT) && snooze_later(&snz, t))) snooze_stop(&snz);   /* L erteler, öbürleri bitirir */
                ring = RING_NONE; ledUntil = 0;
            }
            hush = 1;
        }
#endif
        int n = keys_step(&keys, b, t, ev, 6);
        /* keys_step yeni basılan tuşun 'spoiled' bitini siler: bastırma ondan sonra konur. Bu adımın basış anı
           olayları (KE_L_DOWN, KE_A_DOWN) aşağıda atlanır; kısa ve uzun olaylar zaten sonra gelir. */
        if (hush) keys.spoiled |= (uint8_t) b;
        if (b) menu_touch(&menu, t);
        for (int i = 0; i < n; i++)
        {
            if (hush && (ev[i] == KE_L_DOWN || ev[i] == KE_A_DOWN || ev[i] == KE_M_L)) continue;
            switch (ev[i])
            {
#ifdef PROBE
            case KE_M:      probe_extra(+1); break;
            case KE_A:      probe_extra(-1); break;
            case KE_L:      pMode = pMode == P_TEXT ? P_ALL : P_TEXT; probe_show(); break;
#endif
            case KE_UPDATE:
#ifndef PROBE
                batt_keep(1);                            /* güncelleme modu yedek yazmaçları siler */
#endif
                led(0); enter_ota(); break;
#ifdef PROBE
            default: break;
#else
            case KE_M_L: if (light_hold_toggle(&litHold, t) && !litHold.on) ledUntil = 0; break;
            default: ui_key(ev[i], t); dirty = 1; break;
#endif
            }
        }
#ifndef PROBE
        /* Vuruşlar: tuşa basmak ve buzzer da kasayı sarsar, o sırada gelenler sayılmaz. */
        if (b) lastBtnAt = t;
        if (accel_poll())
        {
            if (b || ring != RING_NONE || t - lastBtnAt < 500u) taps_reset(&taps);
            else { taps_tap(&taps, t); tapCount++; }
        }
        if (accel_dead()) EXTI_EMR1 &= ~(((uint32_t) accel_dead() & 1u) << 5 | ((uint32_t) accel_dead() & 2u) << 11);   /* yok sayılan hat uyandırmasın */
        int seq = taps_step(&taps, t);
        if (seq && bt == BT_ON)
        {
            tapSeqLast = seq;
            radioOn = seq == 3;
            radioAuto = 0;                               /* kullanıcı karar verdi */
            if (radioOn) awaySecs = 0;                   /* yeniden 2 saat */
            ble_radio(radioOn);
            if (!radioOn && (pairState == PAIR_OPEN || pairState == PAIR_CODE)) pair_close(t);   /* sessizce: "Err" değil "bL OFF" */
            btMsg = radioOn ? 1 : 2; btMsgAt = t;
            dirty = 1;
        }
        busy = ui_tick(b, pressed, t, newSec, &dirty) || taps_open(&taps);
#else
        (void) pressed;
        if (b & KEY_LIGHT) ledUntil = UNTIL(t + 300);           /* L basılıyken yeşil; sürekli yanıp sönme yok */
#endif
        int steady = 0;                                          /* yalnız sabit ışık: 20 ms döngü gerekmez */
        int wantLed = until_on(&ledUntil, t) ? (LED_ON_COLOR) : 0;
#ifndef PROBE
        if (light_hold_step(&litHold, menu_is_second(&menu), asleep, t - menu.lastKeyMs) && !wantLed) { wantLed = LED_ON_COLOR; steady = 1; }
#endif
        if (!wantLed && bt == BT_FAILED && newSec) wantLed = 4;        /* Bluetooth açılamadı: kısa kırmızı */
        if (wantLed != ledOn) { ledOn = wantLed; led(ledOn); }

        if (bt == BT_ON)
        {
            ble_poll();
            if (otaAt && (int32_t) (t - otaAt) >= 0) btOta = 1;
#ifndef PROBE
            if (btOta) batt_keep(1);
#endif
            if (btOta)
            {
                led(0);
                /* geri dönüş: kişisel veri (2F, HA anahtarı, numara, ayarlar, eşleşme kayıtları) Ollee yazılımının altında
                   kalmasın: yalnız bizim depomuz silinir (ikinci çekirdeğin ortak eşleşme tablosuna dokunulmaz). Silinemezse
                   güncelleme moduna geçilmez, yeniden başlanır (telefon dönüşün olmadığını görür). */
#ifndef PROBE                                            /* deneme yapısında depo yok */
                if (otaPlan.wipe_store && !store_wipe_pages()) app_restart();
#endif
                enter_ota_pages(otaPlan.pages);
            }
            if (newSec) ble_second();
        }
        else if (bt == BT_FAILED && (int32_t) (nowMs() - btSince) > 3000) restart_released();

#ifndef PROBE
        if (pair_step(t) && !asleep) dirty = 1;          /* eşleşme olayları (proto_take_event), pencere süreleri */
        if (dirty) { show(t); dirty = 0; }
#else
        (void) dirty;
#endif

#ifndef PROBE
        if (ring != RING_NONE) continue;                 /* ses işlemci saatinden üretilir: uyuma */
        if (until_on(&modBeepUntil, t) || until_on(&clickUntil, t)) continue;  /* modülün bibi de (KApi.beep): uyursa yalnız tık duyulur */
#endif
        int blink = ledOn && !steady;
        if (b || blink || busy)
        {
            int ms = (b || blink) ? 20 : 40;
            if (bt == BT_ON) { ble_poll(); if (ble_idle()) shortSleep(ms, 1); }
            else shortSleep(ms, 0);
        }
        else
        {
            if (wutTicks) wut_mode(0);                   /* 1 Hz tike dön */
            if (bt == BT_ON) { ble_poll(); if (ble_idle()) cpu_sleep(1); }   /* saniyeye, tuşa ya da radyoya kadar Stop 2 */
            else cpu_sleep(0);
        }
    }
}
