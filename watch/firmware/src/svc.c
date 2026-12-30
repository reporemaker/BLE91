/* SVC katmanı (Faz 1 kafesi): bkz. svc.h.

   Modüle giriş (ENTER/RET):
     mod_run (çekirdek, ayrıcalıklı, MSP)  olay argümanını modülün penceresinin tepesine kopyalar, altına giriş
                                           çerçevesini kurar: r0 = &KAPI, r1 = olay, r2 = argüman (kopya),
                                           lr = svc_ret_stub, pc = mod_main, xPSR = Thumb
     svc_enter                             r4-r11'i MSP'de saklayıp sıfırlar, NVIC kesmelerini kapatır,
                                           PRIMASK'ı açar, svc #SVC_ENTER
     SVC_ENTER                             PSP = çerçeve, CONTROL.nPRIV = 1, EXC_RETURN 0xFFFFFFFD: CPU çerçeveyi
                                           açar, modül ayrıcalıksız ve PSP'de çalışır. Çekirdeğin MSP çerçevesi
                                           (svc_enter'daki svc'nin) olduğu yerde bekler.
     mod_main döner -> svc_ret_stub        svc #SVC_RET (sonuç r0'da)
     SVC_RET                               sonucu bekleyen MSP çerçevesinin r0'ına yazar, CONTROL.nPRIV = 0,
                                           EXC_RETURN 0xFFFFFFF9: svc_enter'daki svc'den sonrasına dönülür
     svc_enter                             PRIMASK'ı kapatır, NVIC'i ve r4-r11'i geri yükler, sonucu döner
   Modül çalışırken MSP, çekirdeğin bekleyen çerçevesini gösterir; API SVC'leri onun altında işlenir ve dengeli
   döner, RET'te CPU o çerçeveyi açar.

   Kesmeler: çekirdek açılıştan beri PRIMASK = 1 çalışır (startup.c, kesmeler WFE + SEVONPEND ile yalnız uyandırır;
   NVIC'te hiçbir kesme açık değil, SysTick kesmesiz). PRIMASK = 1 iken svc HardFault'a yükselir, ayrıcalıksız modül
   de PRIMASK'ı değiştiremez: bu yüzden ENTER'dan RET'e kadar PRIMASK = 0'dır. Bu sürede NVIC'te bütün kesmeler
   kapalıdır (svc_enter): hiçbir kesme çalışamaz.

   FPU kapalı (soft-float): çerçeveler hep temel (8 sözcük). */
#include <stdint.h>
#include "modapi.h"
#include "modptr.h"
#include "svc.h"
#include "mpu.h"

void Fault_Handler(void);                                /* startup.c: MOD_RUN işaretliyse modülü suçlar */
#define MOD_RUN (*(volatile uint32_t *) 0x2001FFF8u)     /* startup.c ile aynı */

#define EXC_THREAD_MSP 0xFFFFFFF9u                       /* thread, MSP, temel çerçeve */
#define EXC_THREAD_PSP 0xFFFFFFFDu                       /* thread, PSP, temel çerçeve */
#define XPSR_THUMB     0x01000000u

/* ------------------------------------------------------------------ .modshim: ayrıcalıksız okunur/çalıştırılır
   Modül KAPI'yi okur ve işaretçilerini çağırır: her biri `svc #n ; bx lr` saplamasıdır. Faz 1.4'te MPU bölge 2
   (256 bayt, RO, çalıştırılabilir) yalnız bu bölümü açar; link.ld boyunu denetler. */
#define SHIM __attribute__((naked, used, noinline, section(".modshim.text")))
#define STUB(name, n, ret, args) SHIM static ret name args { __asm volatile("svc #" #n "\n\tbx lr"); }
STUB(s_ms,      1, uint32_t, (void))
STUB(s_clock,   2, void,     (ModClock *c))
STUB(s_redraw,  3, void,     (void))
STUB(s_beep,    4, void,     (uint32_t ms))
STUB(s_light,   5, void,     (uint32_t ms))
STUB(s_random,  6, uint32_t, (void))
STUB(s_send,    7, int,      (const uint8_t *b, int n))
STUB(s_get,     8, int,      (int key, void *v, int max))
STUB(s_set,     9, int,      (int key, const void *v, int n))
STUB(s_linked, 10, int,      (void))
STUB(s_adv,    11, int,      (const uint8_t *d, int n))
STUB(s_addr,   12, void,     (uint8_t out[6]))
STUB(s_timer,  13, void,     (uint32_t ms))
STUB(s_away,   14, int,      (void))
STUB(s_steps,  15, int,      (int what))
/* mod_main'in dönüş adresi: sonuç r0'da. SVC_RET buraya hiç dönmez. */
SHIM void svc_ret_stub(void) { __asm volatile("svc #0\n\tb ."); }

/* saplama n (svc #n) KApi'nin n. işaretçisidir: başlık iki uint16, ardından SVC_APIS işaretçi, boşluk yok.
   KApi'ye alan eklenip SVC_APIS (ya da tersi) unutulursa derleme durur. */
_Static_assert(sizeof(KApi) == 4u + 4u * SVC_APIS, "KApi alanları ile SVC_APIS uyuşmuyor");
_Static_assert(__builtin_offsetof(KApi, ms) == 4u && __builtin_offsetof(KApi, steps) == 4u + 4u * (SVC_APIS - 1),
               "KApi yerleşimi saplama numaralarıyla uyuşmuyor");
/* dev21: steps sona eklendi; eski alanlar yerinde (dev20 modülleri ve KAPI_HAS bunlara dayanır) */
_Static_assert(sizeof(KApi) == 64u && __builtin_offsetof(KApi, steps) == 60u && __builtin_offsetof(KApi, away) == 56u,
               "KApi dev21: 64 bayt, steps 60'ta, away 56'da");
__attribute__((section(".modshim.kapi"), used))
/* api alanı KAPI_VER (çağrı tablosu sürümü), MOD_API (görüntü biçimi) değil: Faz 2 tabloyu değiştirmedi */
const KApi KAPI = { KAPI_VER, sizeof(KApi), s_ms, s_clock, s_redraw, s_beep, s_light, s_random, s_send, s_get, s_set,
                    s_linked, s_adv, s_addr, s_timer, s_away, s_steps };

/* ------------------------------------------------------------------ çekirdek tarafı */
static volatile int svcMod = -1;                         /* ENTER ile çalışan modül; yoksa -1 */
static volatile int enterId = -1;                        /* mod_run hazırladı, ENTER bekliyor */
static volatile uint32_t enterPsp;                       /* hazırlanan giriş çerçevesi = ilk PSP */
static uint32_t *volatile kFrame;                        /* çekirdeğin bekleyen MSP çerçevesi (ENTER'ın) */
static volatile uint32_t runStart;                       /* modül çağrısının başladığı an (svc_ms), süre bütçesi için */

/* Süre bütçesinin saati: k_ms = main.c wall_now, RTC alt saniyesinden yoklamayla okunur. Kesme ve SysTick sayacına
   dayanmaz: modül çalışırken (NVIC kapalı, SVC işleyicisinde) de ilerler. Dakika içinde sarar, iki okuma arası
   60 sn'den kısa olmalı: modül çalışırken iki SVC arası watchdog'la (~5 sn) sınırlı. Test firmware'i modül
   çalıştırmaz, k_* işlevleri yok. */
#ifdef PROBE
static uint32_t svc_ms(void) { return 0; }
#else
static uint32_t svc_ms(void) { return k_ms(); }
#endif

__attribute__((noreturn)) static void svc_fault(void) { Fault_Handler(); for (;;) {} }
static uint32_t svc_imm(const uint32_t *frame) { return ((const uint8_t *) frame[6])[-2]; }   /* svc #imm: yığılan pc'nin 2 gerisi */
static void set_npriv(uint32_t on)
{
    uint32_t c;
    __asm volatile("mrs %0, control" : "=r"(c));
    c = on ? c | 1u : c & ~1u;
    __asm volatile("msr control, %0\n\tisb" : : "r"(c) : "memory");
}
static void bytes(uint8_t *d, const uint8_t *s, uint32_t n) { while (n--) *d++ = *s++; }

int svc_dispatch(uint32_t *f, uint32_t n)
{
#ifdef PROBE                                             /* test firmware'i modül çalıştırmaz, k_* çekirdek işlevleri yok */
    (void) f; (void) n;
    return 0;
#else
    int id = svcMod;                                     /* işaretçiler bu modülün penceresine/yuvasına göre denetlenir */
    switch (n)
    {
    case 0:  f[0] = k_ms(); break;
    case 1:  if (mod_ptr_ok(id, f[0], sizeof(ModClock), 1)) k_clock((ModClock *) f[0]); break;
    case 2:  k_redraw(); break;
    case 3:  k_beep(f[0]); break;
    case 4:  k_light(f[0]); break;
    case 5:  f[0] = k_random(); break;
    case 6:  f[0] = mod_ptr_ok(id, f[0], f[1], 0) ? (uint32_t) k_send((const uint8_t *) f[0], (int) f[1]) : 0u; break;
    case 7:  f[0] = mod_ptr_ok(id, f[1], f[2], 1) ? (uint32_t) k_get((int) f[0], (void *) f[1], (int) f[2]) : (uint32_t) -1; break;
    case 8:  f[0] = mod_ptr_ok(id, f[1], f[2], 0) ? (uint32_t) k_set((int) f[0], (const void *) f[1], (int) f[2]) : (uint32_t) -1; break;
    case 9:  f[0] = (uint32_t) k_linked(); break;
    case 10: f[0] = mod_ptr_ok(id, f[0], f[1], 0) ? (uint32_t) k_adv((const uint8_t *) f[0], (int) f[1]) : 0u; break;
    case 11: if (mod_ptr_ok(id, f[0], 6, 1)) ble_address((uint8_t *) f[0]); break;
    case 12: k_timer(f[0]); break;
    case 13: f[0] = (uint32_t) k_away(); break;
    case 14: f[0] = (uint32_t) k_steps((int) f[0]); break;
    default: return 0;
    }
    return 1;
#endif
}

/* SVC_Handler'dan: frame = yığılan çerçeve (MSP ya da PSP), exc = EXC_RETURN. Dönüş: kullanılacak EXC_RETURN. */
uint32_t svc_handle(uint32_t *frame, uint32_t exc)
{
    if (exc == EXC_THREAD_MSP)                           /* çekirdekten yalnız ENTER, hazırlanmışsa */
    {
        if (svcMod >= 0 || enterId < 0 || svc_imm(frame) != SVC_ENTER) { MOD_RUN = 0; svc_fault(); }   /* çekirdeğin hatası: modül suçlanmaz */
        kFrame = frame;
        svcMod = enterId;
        enterId = -1;
        __asm volatile("msr psp, %0" : : "r"(enterPsp) : "memory");
        set_npriv(1);
        return EXC_THREAD_PSP;
    }
    /* modülden: yalnız modül çalışırken, PSP'den ve çerçeve kendi penceresindeyse (çekirdek oraya yazacak) */
    if (exc != EXC_THREAD_PSP || svcMod < 0 || !mod_ptr_ok(svcMod, (uint32_t) frame, MOD_FRAME, 1)) svc_fault();
    uint32_t n = svc_imm(frame);
    if (n == SVC_RET)
    {
        kFrame[0] = frame[0];                            /* modülün dönüşü yalnız r0 */
        svcMod = -1;
        set_npriv(0);
        return EXC_THREAD_MSP;
    }
    if (n < SVC_API0 || n >= SVC_API0 + SVC_APIS) svc_fault();
    /* süre bütçesi: API'yi çağıramadan suçlanır. k_set/k_send/k_adv içeride watchdog'u besler: bu denetim olmasa
       onlarla dönen modül saati sonsuza dek kilitlerdi. MOD_RUN işaretli, Fault_Handler modülü kapatır. */
    if (mod_over_budget(runStart, svc_ms())) svc_fault();
    svc_dispatch(frame, n - SVC_API0);
    return EXC_THREAD_PSP;
}

/* Vektör 11. Çerçeveyi bulur (EXC_RETURN bit 2: 0 = MSP, 1 = PSP), svc_handle'ın verdiği EXC_RETURN ile döner. */
__attribute__((naked)) void SVC_Handler(void)
{
    __asm volatile(
        "tst lr, #4\n\t"
        "ite eq\n\t"
        "mrseq r0, msp\n\t"
        "mrsne r0, psp\n\t"
        "mov r1, lr\n\t"
        "push {r4, lr}\n\t"                              /* MSP 8'e hizalı kalsın */
        "bl svc_handle\n\t"
        "pop {r4, lr}\n\t"
        "bx r0\n\t");
}

/* Çekirdeğin r4-r11'i MSP'de saklanır (modül AAPCS'e uymayabilir) ve modüle sızmasın diye sıfırlanır; dönüş r0 =
   modülün sonucu (SVC_RET yazar). Modül çalışırken NVIC'teki bütün kesmeler kapatılır (ISER0/1 saklanır, ICER0/1'e
   yazılır), dönüşte geri açılır: PRIMASK = 0 olan bu sürede bootloader'ın ya da çekirdeğin açık bıraktığı bir kesme
   alınamaz. Bekleyen bitlere dokunulmaz (SEVONPEND ile WFE uyanışı aynen sürer). Modül çökerse app_restart tam
   sıfırlama yapar, geri yükleme gerekmez. RET her zaman svc'den sonrasına döner, geri yükleme oradadır.
   noipa: derleyici, hazırlanan çerçeve ve değişkenler yazılmadan bu çağrıyı öne alamaz. */
__attribute__((naked, noinline, noipa)) int svc_enter(void)
{
    __asm volatile(
        "push {r4-r11, ip, lr}\n\t"                      /* 40 bayt */
        "movw r2, #0xE100\n\t"
        "movt r2, #0xE000\n\t"                           /* NVIC_ISER0 */
        "ldr r0, [r2, #0]\n\t"
        "ldr r1, [r2, #4]\n\t"
        "push {r0, r1}\n\t"                              /* açık kesmeler; toplam 48 bayt, MSP 8'e hizalı */
        "mov r3, #-1\n\t"
        "str r3, [r2, #0x80]\n\t"                        /* NVIC_ICER0: hepsini kapat */
        "str r3, [r2, #0x84]\n\t"                        /* NVIC_ICER1 */
        "dsb\n\t"
        "isb\n\t"
        "movs r4, #0\n\t"                                /* çekirdeğin yazmaçları modüle geçmesin */
        "movs r5, #0\n\t"
        "movs r6, #0\n\t"
        "movs r7, #0\n\t"
        "mov r8, r4\n\t"
        "mov r9, r4\n\t"
        "mov r10, r4\n\t"
        "mov r11, r4\n\t"
        "cpsie i\n\t"                                    /* PRIMASK = 1 iken svc HardFault olur */
        "svc #255\n\t"                                   /* SVC_ENTER; RET buraya döner, r0 = sonuç */
        "cpsid i\n\t"
        "pop {r1, r2}\n\t"
        "movw r3, #0xE100\n\t"
        "movt r3, #0xE000\n\t"
        "str r1, [r3, #0]\n\t"                           /* NVIC_ISER0: önceki kesmeler geri */
        "str r2, [r3, #4]\n\t"                           /* NVIC_ISER1 */
        "dsb\n\t"
        "isb\n\t"
        "pop {r4-r11, ip, pc}\n\t");
}

int mod_run(int id, int ev, void *arg)
{
    if (id < 0 || id >= MOD_SLOTS) return 0;
    if (!mpu_ready()) return 0;                          /* MPU kafesi kurulamadıysa modül kısıtsız çalıştırılmaz */
    const ModHeader *h = (const ModHeader *) MOD_SLOT(id);   /* mod_header_check'ten geçmiş */
    uint32_t used = MOD_RAM(id);                         /* .data/.bss sonu: altı modülün değişkenleri */
    if (h->data_size && h->data_vma + h->data_size > used) used = h->data_vma + h->data_size;
    if (h->bss_size && h->bss_vma + h->bss_size > used) used = h->bss_vma + h->bss_size;

    /* çekirdek RAM'indeki argüman ayrıcalıksız okunamaz: modülün yığınına kopyalanır */
    const ModPhone *ph = (const ModPhone *) arg;
    uint32_t len = 0, copy, psp;
    if (ev == MOD_EV_DRAW) { if (!arg) return 0; len = sizeof(ModDraw); }
    else if (ev == MOD_EV_PHONE) { if (!ph || ph->len < 0 || ph->len > SVC_PHONE_MAX) return 0; len = sizeof(ModPhone) + (uint32_t) ph->len; }
    if (!mod_psp_plan(id, used, len, &copy, &psp)) return 0;   /* yığına yer yok: olay verilmez */
    void *a = arg;
    if (ev == MOD_EV_DRAW) { bytes((uint8_t *) copy, (const uint8_t *) arg, sizeof(ModDraw)); a = (void *) copy; }
    else if (ev == MOD_EV_PHONE)
    {
        ModPhone *pc = (ModPhone *) copy;
        uint8_t *d = (uint8_t *) (copy + sizeof(ModPhone));
        bytes(d, ph->data, (uint32_t) ph->len);
        pc->data = d;
        pc->len = ph->len;
        a = pc;
    }

    uint32_t *f = (uint32_t *) psp;                      /* giriş çerçevesi: CPU ENTER dönüşünde açar */
    f[0] = (uint32_t) &KAPI;
    f[1] = (uint32_t) ev;
    f[2] = (uint32_t) a;
    f[3] = 0;
    f[4] = 0;                                            /* r12 */
    f[5] = (uint32_t) svc_ret_stub;                      /* lr: Thumb biti işaretçide */
    f[6] = h->entry & ~1u;                               /* pc: çerçevede Thumb biti olmaz */
    f[7] = XPSR_THUMB;
    enterPsp = psp;
    enterId = id;
    runStart = svc_ms();                                 /* bütçe ENTER'dan sayılır (mod_call watchdog'u az önce besledi) */
    mpu_set_module(id);                                  /* kafes yalnız modül çalışırken: kopyalar yukarıda ayrıcalıklı yazıldı */
    int r = svc_enter();
    mpu_off();                                           /* dönünce bölgeler kapatılır: çekirdek yuvayı CPU yazmasıyla programlar */
    enterId = -1;
    /* bütçe dönüşte de: yalnız API çağrısında bakılsaydı KApi çağırmadan ~4,9 sn dönüp geri dönen modül her olayda saati
       dondururdu (watchdog ~5 sn'de yetişmez). MOD_RUN hâlâ işaretli (mod_call dönüşte siler): Fault_Handler modülü kapatır. */
    if (mod_over_budget(runStart, svc_ms())) svc_fault();
    if (ev == MOD_EV_DRAW) bytes((uint8_t *) arg, (const uint8_t *) copy, sizeof(ModDraw));   /* modülün yazdığı */
    return r;
}
