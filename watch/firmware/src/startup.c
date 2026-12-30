/*
 * BLE91 çekirdeğinin açılış kodu. ollee-mip'in startup.c dosyasından alındı (MIT, bkz. LICENSE.ollee-mip).
 * Kaçış yolları burada ve her şeyden önce çalışır; hiçbir sürümde çıkarılmaz.
 *
 * Startup for Ollee custom firmware v1, loaded by the ST BLE_Ota bootloader at 0x08007000.
 *
 * v1 is for daily wear, so a single glitch must not wipe the app (entering OTA erases it).
 * Ways back to the bootloader (STM_OTA, flash with the Ollee OTA app):
 *   - any button held while power comes on (checked first, before anything else runs)
 *   - LIGHT + ALARM held 5 s while running (handled in main.c)
 *   - 3 crashes in a row (fault or watchdog reset) without 2 healthy minutes in between
 * A single fault or watchdog reset just restarts the watch.
 */
#include <stdint.h>

#define REG(a) (*(volatile uint32_t *) (a))
#define RCC_AHB2ENR  REG(0x5800004C)
#define RCC_CSR      REG(0x58000094)
#define SCB_AIRCR    REG(0xE000ED0C)
#define SCB_VTOR     REG(0xE000ED08)
#define SCB_CPACR    REG(0xE000ED88)
#define GPIOD_MODER  REG(0x48000C00)
#define GPIOD_PUPDR  REG(0x48000C0C)
#define GPIOD_IDR    REG(0x48000C10)
#define GPIOE_MODER  REG(0x48001000)
#define GPIOE_PUPDR  REG(0x48001000 + 0x0C)
#define GPIOE_IDR    REG(0x48001000 + 0x10)

#define RCC_APB1ENR1 REG(0x58000058)
#define PWR_CR1      REG(0x58000400)
#define RTC_CR       REG(0x40002808)
#define RTC_ISR      REG(0x4000280C)
#define RTC_WUTR     REG(0x40002814)
#define RTC_WPR      REG(0x40002824)

#define OTA_REQ      ((volatile uint8_t *) 0x20000000)
#define OTA_ALL      0xB8u
#define OTA_KERNEL   0x20u
#include "ticket.h"
_Static_assert(OTA_ALL == OTA_PAGES_ALL && OTA_KERNEL == OTA_PAGES_KERNEL, "core/ticket.h ota_plan ile aynı sayfa sayıları");
#define RUN_MAGIC    REG(0x2001FFF0)          /* set while this app runs; survives a reset, not power-off */
#define RUN_MAGIC_V  0xC0DEB007u
#define CRASHES      REG(0x2001FFF4)          /* crash count, kept across resets */
#define CRASH_LIMIT  3u
/* Bir modül çalışırken MOD_RUN = MOD_MARK | kimlik (main.c mod_call). Modül çökerse ya da watchdog'a
   takılırsa çekirdeğin çökme sayacı artmaz: kimlik MOD_CRASH'e yazılır, çekirdek yeniden başlar ve o
   modülü kapatır (main.c mod_boot). Böylece bozuk bir modül saati güncelleme moduna düşüremez. */
#define MOD_RUN      REG(0x2001FFF8)
#define MOD_CRASH    REG(0x2001FFFC)
#define MOD_MARK     0x4D4F5200u
/* Flash ECC çift hatası (pil yazma sırasında bitti: yarım yazılmış/silinmiş sayfa). Okununca NMI olur.
   Depo ya da modül sayfasıysa sayfa not edilir, çökme sayılmadan yeniden başlanır; main o sayfayı siler. */
#define FLASH_ECCR   REG(0x58004018)
#define ECC_ADDR     REG(0x2001FFE0)          /* hatalı çift sözcüğün flash ofseti (0x08000000'dan) */
#define ECC_MAGIC    REG(0x2001FFE4)          /* ECC_MAGIC_V | deneme sayısı */
#define ECC_MAGIC_V  0xECC0BA00u
#define MOD_MARKED(v) (((v) & 0xFFFFFFF0u) == MOD_MARK)

extern uint32_t _estack, _sidata, _sdata, _edata, __bss_start, __bss_end;
int main(void);
uint32_t boot_csr;                                               /* reset flags at start-up (main.c) */

static void sys_reset(void)
{
    __asm volatile("dsb");
    SCB_AIRCR = 0x05FA0004u | (SCB_AIRCR & 0x700u);
    __asm volatile("dsb");
    for (;;) {}
}

/* The RTC lives in the backup domain, so our settings survive a reset. The bootloader's BLE timer
   server divides by (4 - WUCKSEL) and skips RTC init when the calendar is already set: with our
   1 Hz setting (WUCKSEL = 4) it divides by zero and never advertises. Put back what the official
   firmware leaves: wakeup timer off, WUCKSEL = 0 (RTCCLK/16). The calendar keeps running. */
void rtc_handback(void)
{
    RCC_APB1ENR1 |= 1u << 10;                                    /* RTC APB clock */
    (void) RCC_APB1ENR1;
    PWR_CR1 |= 1u << 8;                                          /* DBP */
    RTC_WPR = 0xCA; RTC_WPR = 0x53;
    RTC_CR &= ~((1u << 14) | (1u << 10));                        /* WUTIE, WUTE off */
    for (int i = 0; i < 400000 && !(RTC_ISR & (1u << 2)); i++) {}   /* WUTWF */
    RTC_CR &= ~7u;                                               /* WUCKSEL = RTCCLK/16 */
    RTC_WUTR = 0xFFFFu;
    RTC_WPR = 0xFF;
    RTC_ISR = ~((1u << 10) | (1u << 7)) | (RTC_ISR & (1u << 7)); /* clear WUTF */
}

/* Update mode only works reliably from a power-on-like state (proven: button held at power-up).
   So before handing over to the bootloader, undo everything v1 set up that survives a reset:
   the whole backup domain (RTC, its wakeup timer, backup registers, crystal) is reset, and our
   low-power and wake-line settings are cleared. The time is lost: the new firmware asks for it. */
static void ota_handback(void)
{
    REG(0x58000884) &= ~0x80013u;                                /* EXTI_EMR1: our event lines off */
    REG(0x58000800) &= ~0x80013u;                                /* EXTI_RTSR1 */
    REG(0x5800080C) = 0x80013u;                                  /* EXTI_PR1 */
    REG(0x40010008) &= ~0x77u;                                   /* SYSCFG_EXTICR1 */
    REG(0x4001000C) &= ~0x7u;                                    /* SYSCFG_EXTICR2 */
    REG(0xE000ED10) &= ~4u;                                      /* SCB_SCR: SLEEPDEEP off */
    PWR_CR1 = (PWR_CR1 & ~7u) | (1u << 8);                       /* LPMS = Stop0 (reset value), DBP on */
    REG(0x58000480) &= ~7u;                                      /* PWR_C2CR1 LPMS = reset value */
    for (volatile int i = 0; i < 100; i++) {}
    REG(0x58000090) |= 1u << 16;                                 /* RCC_BDCR: backup domain reset */
    for (volatile int i = 0; i < 100; i++) {}
    REG(0x58000090) &= ~(1u << 16);
}

/* Silinecek sayfa sayısı (0x08007000'den): OTA_ALL = 184 sayfa, 0x080BF000'e kadar; kaçış yolları ve
   geri dönüş (resmi görüntü çekirdekten büyüktür, eksik silinen alana yazılırsa bozulur) hep bunu ister.
   OTA_KERNEL = 32 sayfa, çekirdeğin tavanı (link.ld): yalnız imzalı çekirdek biletiyle (0.2), modül
   yuvaları (0x08028000..) silinmesin diye. Bootloader bu sayıya uymazsa modüller silinir; çekirdek
   açılışta özetleri tutmayan modülü kurulu saymaz, uygulama yeniden yükler. Saatte doğrulanacak. */
__attribute__((noreturn)) void enter_ota_pages(uint8_t pages)
{
    __asm volatile("cpsid i");
    ota_handback();
    RUN_MAGIC = 0;
    CRASHES = 0;
    OTA_REQ[0] = 1;
    OTA_REQ[1] = 7;                    /* ilk sayfa: 0x08007000 */
    OTA_REQ[2] = pages == OTA_KERNEL ? OTA_KERNEL : OTA_ALL;
    sys_reset();
    for (;;) {}
}
__attribute__((noreturn)) void enter_ota(void) { enter_ota_pages(OTA_ALL); }

/* plain restart into this app: make sure the bootloader does not see an OTA request */
__attribute__((noreturn)) void app_restart(void)
{
    __asm volatile("cpsid i");
    rtc_handback();
    OTA_REQ[0] = 0;
    sys_reset();
    for (;;) {}
}

void crash_ok(void) { CRASHES = 0; }       /* main() calls this after 2 healthy minutes */

/* buttons: A = PE4, C = PD0, L = PD1, inputs with pull-down (pressed = high), as the official firmware sets them */
void buttons_init(void)
{
    RCC_AHB2ENR |= (1u << 3) | (1u << 4);                        /* GPIOD, GPIOE clocks */
    (void) RCC_AHB2ENR;
    GPIOD_MODER &= ~((3u << 0) | (3u << 2));                     /* PD0, PD1 input */
    GPIOD_PUPDR = (GPIOD_PUPDR & ~((3u << 0) | (3u << 2))) | (2u << 0) | (2u << 2);
    GPIOE_MODER &= ~(3u << 8);                                   /* PE4 input */
    GPIOE_PUPDR = (GPIOE_PUPDR & ~(3u << 8)) | (2u << 8);
}
int any_button(void)
{
    return (GPIOD_IDR & 3u) || (GPIOE_IDR & (1u << 4));
}
int button_bits(void)          /* bit0 MODE(PD0), bit1 LIGHT(PD1), bit2 ALARM(PE4) */
{
    return (int) (GPIOD_IDR & 3u) | (int) ((GPIOE_IDR >> 2) & 4u);
}

void Fault_Handler(void)
{
    __asm volatile("cpsid i");
    if (RUN_MAGIC == RUN_MAGIC_V && MOD_MARKED(MOD_RUN)) { MOD_CRASH = MOD_RUN; MOD_RUN = 0; app_restart(); }
    if (RUN_MAGIC != RUN_MAGIC_V || CRASHES > CRASH_LIMIT) CRASHES = 0;
    CRASHES = CRASHES + 1;
    if (CRASHES >= CRASH_LIMIT) enter_ota();
    app_restart();
}

static int ecc_page_ours(uint32_t pg) { return pg == 0xBEu || pg == 0xBFu || (pg >= 0x28u && pg < 0x68u); }
void NMI_Handler(void)
{
    __asm volatile("cpsid i");
    uint32_t e = FLASH_ECCR;
    if ((e & (1u << 31)) && !(e & (1u << 20)) && RUN_MAGIC == RUN_MAGIC_V)   /* ECCD, kullanıcı flash'ı (SYSF_ECC değil) */
    {
        uint32_t addr = (e & 0x1FFFFu) * 8u, pg = addr / 4096u;
        FLASH_ECCR = e;                                          /* ECCD/ECCC: 1 yazınca silinir */
        uint32_t n = (ECC_MAGIC & 0xFFFFFF00u) == ECC_MAGIC_V ? (ECC_MAGIC & 0xFFu) : 0;
        if (ecc_page_ours(pg) && n < 4)                          /* silme de olmazsa 4. seferde çökme sayılır */
        {
            ECC_ADDR = addr;
            ECC_MAGIC = ECC_MAGIC_V | (n + 1);
            app_restart();
        }
    }
    Fault_Handler();
}
/* main açılışta sorar: ECC hatası veren yerin flash ofseti (depo ya da modül sayfası), yoksa 0.
   İşaret silinmez: sayaç sürer (2 sağlıklı dakikada ecc_healthy). */
uint32_t ecc_bad_addr(void)
{
    if ((ECC_MAGIC & 0xFFFFFF00u) != ECC_MAGIC_V) return 0;
    uint32_t a = ECC_ADDR;
    ECC_ADDR = 0;
    return ecc_page_ours(a / 4096u) ? a : 0;
}
void ecc_healthy(void) { ECC_MAGIC = 0; }                        /* 2 sağlıklı dakika */

void Reset_Handler(void);
void SVC_Handler(void);                                          /* svc.c: modülün çekirdeğe tek yolu */
/* MPU ihlali (ayrıcalıksız modül kendi bölgesi dışına dokundu): kanıtlı modül-suçla yolu */
void MemManage_Handler(void) { Fault_Handler(); }
#define F ((void (*)(void)) Fault_Handler)
__attribute__((section(".isr_vector"), used))
void (*const vectors[80])(void) = {
    (void (*)(void)) &_estack,
    Reset_Handler,
    NMI_Handler,                 /* flash ECC: depo/modül sayfasıysa onarılır, değilse çökme */
    [3 ... 79] = F,              /* HardFault, any unexpected interrupt: counts as a crash */
    [4] = MemManage_Handler,     /* MPU ihlali (mpu.c); BusFault/UsageFault/HardFault ve kalanı F'de kalır */
    [11] = SVC_Handler           /* SVCall: modül girişi/dönüşü ve KApi (svc.c); kurala uymayan SVC Fault_Handler'a gider */
};

extern const uint32_t _ota_magic;
__attribute__((section(".ota_tag_ptr"), used)) const uint32_t *const ota_tag_ptr = &_ota_magic;
__attribute__((section(".ota_tag"), used)) const uint32_t ota_magic = 0x94448A29;

void Reset_Handler(void)
{
    __asm volatile("cpsid i");

    /* 1) escape hatch: any button held at power-up -> bootloader. Yalnız gerçek açılışta (pil takıldı, gerilim
       düştü, ilk açılış): çökme ya da watchdog yüzünden yeniden başlarken tuş basılıysa (ör. A uzun basışta
       modül çöktü) kaçış sayılmaz, yoksa çekirdek ve bütün modüller silinirdi. L+A 5 sn kaçışı ayrıdır. */
    uint32_t csr = RCC_CSR;
    int softReset = RUN_MAGIC == RUN_MAGIC_V && !(csr & (1u << 27))            /* BORRSTF: güç gelişi */
                    && (csr & ((1u << 28) | (1u << 29) | (1u << 30)));          /* yazılım, IWDG, WWDG */
    buttons_init();
    for (volatile int i = 0; i < 20000; i++) {}                  /* let the pull-downs settle */
    if (!softReset && any_button()) enter_ota();

    /* 2) crash counter: a watchdog reset while this app was running counts as a crash */
    RCC_CSR = csr | (1u << 23);                                  /* RMVF: clear the reset flags */
    if (RUN_MAGIC != RUN_MAGIC_V || CRASHES > CRASH_LIMIT) { CRASHES = 0; MOD_RUN = 0; MOD_CRASH = 0; ECC_MAGIC = 0; }   /* fresh start */
    else if ((csr & (1u << 29)) && MOD_MARKED(MOD_RUN)) MOD_CRASH = MOD_RUN;   /* bir modül takıldı: çekirdeğin suçu değil */
    else if (csr & (1u << 29))
    {
        CRASHES = CRASHES + 1;
        if (CRASHES >= CRASH_LIMIT) enter_ota();
    }

    /* 3) bootloader'dan kalan işlemci durumu: kaçış yollarından hemen sonra, çekirdeğin ilk işinden önce. VTOR bizim
       tablomuz (fault'lar Fault_Handler'a gelsin), CPACR = 0 (FPU kapalı: çekirdek ve modüller soft-float), CONTROL = 0
       (MSP, ayrıcalıklı, FPCA = 0). FPCA ya da açık FPU kalsa svc_enter'daki svc'nin EXC_RETURN'ü genişletilmiş
       çerçeveli (0xFFFFFFE9) olur, svc.c onu kabul etmez ve her modül suçlanırdı. SPSEL bootloader'dan 1 gelmiş olsa
       bile yığın kaymasın diye önce MSP = o anki SP. Buradan önceki kod bunlardan hiçbirine dayanmaz. */
    SCB_VTOR = (uint32_t) vectors;
    SCB_CPACR = 0;
    __asm volatile(
        "mov r0, sp\n\t"
        "msr msp, r0\n\t"
        "movs r0, #0\n\t"
        "msr control, r0\n\t"
        "dsb\n\t"
        "isb\n\t" : : : "r0", "memory");

    uint32_t *src = &_sidata, *dst = &_sdata;
    while (dst < &_edata) *dst++ = *src++;
    for (uint32_t *b = &__bss_start; b < &__bss_end; b++) *b = 0;
    boot_csr = csr;
    MOD_RUN = 0;
    RUN_MAGIC = RUN_MAGIC_V;

    main();
    app_restart();
}
