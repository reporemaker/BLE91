#include "mpu.h"
#include "modapi.h"
static int log2sz(uint32_t n) { int l = 0; while ((1u << l) < n) l++; return (1u << l) == n ? l : -1; }
static uint32_t ap_bits(int ap) { return ap == MPU_AP_RW ? 3u : ap == MPU_AP_RO ? 6u : 0u; }  /* 0b011 / 0b110 */
void mpu_region_rbar_rasr(int region, uint32_t base, uint32_t size_bytes, int ap, int xn, int mem, uint32_t *rbar, uint32_t *rasr)
{
    int l = log2sz(size_bytes);
    if (l < 5 || l > 31 || (base & (size_bytes - 1u)) || region < 0 || region > 7) { *rbar = 0; *rasr = 0; return; }
    *rbar = (base & ~0x1Fu) | 0x10u | (uint32_t) region;                 /* taban | VALID | REGION */
    uint32_t attr = mem == MPU_MEM_SRAM ? (1u << 19) | (1u << 17) | (1u << 16)   /* TEX 001, C, B */
                                        : (1u << 17);                            /* TEX 000, C (write-through) */
    *rasr = 1u | ((uint32_t)(l - 1) << 1) | attr | (ap_bits(ap) << 24) | ((uint32_t)(xn & 1) << 28);  /* ENABLE|SIZE|TEX/C/B|AP|XN */
}

int mpu_module_regions(int id, uint32_t shim_base, uint32_t rbar[3], uint32_t rasr[3])
{
    int n = 0;
    if (id < 0 || id >= MOD_SLOTS) { for (int i = 0; i < 3; i++) rbar[i] = rasr[i] = 0; return 0; }
    mpu_region_rbar_rasr(MPU_RG_SLOT, MOD_SLOT(id), MOD_SLOT_SIZE, MPU_AP_RO, 0, MPU_MEM_FLASH, &rbar[0], &rasr[0]);
    mpu_region_rbar_rasr(MPU_RG_RAM, MOD_RAM(id), MOD_RAM_SIZE, MPU_AP_RW, 1, MPU_MEM_SRAM, &rbar[1], &rasr[1]);
    mpu_region_rbar_rasr(MPU_RG_SHIM, shim_base, MPU_SHIM_SIZE, MPU_AP_RO, 0, MPU_MEM_FLASH, &rbar[2], &rasr[2]);
    for (int i = 0; i < 3; i++) if (rasr[i]) n++;
    return n;
}

static uint32_t dregion(uint32_t t) { return (t >> 8) & 0xFFu; }   /* MPU_TYPE.DREGION */
int mpu_type_ok(uint32_t t) { return dregion(t) >= 3u; }

#ifdef __arm__
#define MPU_TYPE   (*(volatile uint32_t *) 0xE000ED90u)
#define MPU_CTRL   (*(volatile uint32_t *) 0xE000ED94u)
#define MPU_RNR    (*(volatile uint32_t *) 0xE000ED98u)
#define MPU_RBAR   (*(volatile uint32_t *) 0xE000ED9Cu)
#define MPU_RASR   (*(volatile uint32_t *) 0xE000EDA0u)
#define SCB_SHCSR  (*(volatile uint32_t *) 0xE000ED24u)
extern const char _modshim_start[];                      /* link.ld: 256 bayt hizalı .modshim */

static void barrier(void) { __asm volatile("dsb\n\tisb" : : : "memory"); }

static int mpuReady;                                     /* 0: kafes kurulamadı, mod_run modülü çalıştırmaz */
int mpu_ready(void) { return mpuReady; }

/* Bir kez, hiçbir modül çalışmadan önce. Bootloader'ın bıraktığı MPU durumuna güvenilmez: önce MPU kapatılır, sonra
   DREGION kadar bütün bölge silinir (açık kalmış bir bölge 3..7 ayrıcalıksıza erişim verip kafesi delebilirdi;
   yüksek bölge numarası çakışmada kazanır). PRIVDEFENA: ayrıcalıklı çekirdek bölgelerin dışında öntanımlı haritayla
   tam erişir; ayrıcalıksız kod yalnız bir bölgenin izin verdiği yere erişir. HFNMIENA kapalı: yalnız HardFault ve NMI
   MPU'yu atlar; MemManage/BusFault/UsageFault işleyicileri bölge 0..2 açıkken çalışır (Fault_Handler bugün yalnız
   arka plan adreslerine dokunur: çekirdek RAM'i, çevre birimleri, depo flash'ı). MPU yoksa ya da 3'ten az bölge varsa kafes kurulamaz: mpuReady 0 kalır ve modül hiç çalıştırılmaz. */
void mpu_init(void)
{
    mpuReady = 0;
    MPU_CTRL = 0;
    barrier();
    uint32_t t = MPU_TYPE;
    if (!mpu_type_ok(t)) return;                         /* kafes yok: modül kısıtsız çalışmasın */
    for (uint32_t i = 0; i < dregion(t); i++) { MPU_RNR = i; MPU_RASR = 0; MPU_RBAR = 0; }
    MPU_CTRL = 4u | 1u;                                  /* PRIVDEFENA | ENABLE */
    SCB_SHCSR |= 1u << 16;                               /* MEMFAULTENA: ihlal HardFault'a değil MemManage'e düşer */
    barrier();
    mpuReady = 1;
}

/* Modül girerken (mod_run, ayrıcalıklı). Her bölge önce kapatılıp sonra kurulur. Geçersiz değer (çekirdek hatası)
   bölgeyi kapalı bırakır: modül kısıtsız çalışmaz, ilk erişimde fault yer ve modül suçlanır (çekirdek hatasında bile
   güvenli taraf; PRIVDEFENA ile ayrıcalıksıza hiçbir bölge yoksa hiçbir yer açık değildir). */
void mpu_set_module(int id)
{
    uint32_t rbar[3], rasr[3];
    mpu_module_regions(id, (uint32_t) _modshim_start, rbar, rasr);
    for (uint32_t i = 0; i < 3; i++)
    {
        MPU_RNR = i;
        MPU_RASR = 0;
        if (!rasr[i]) continue;
        MPU_RBAR = rbar[i] & ~0x1Fu;                     /* VALID=0: bölge RNR'den gelir */
        MPU_RASR = rasr[i];
    }
    barrier();
}

/* Modülden dönünce: çekirdek modül yuvasını CPU yazmasıyla programlar, bölge 0 (RO/RO) ayrıcalıklıyı da engellerdi. */
void mpu_off(void)
{
    for (uint32_t i = 0; i < 3; i++) { MPU_RNR = i; MPU_RASR = 0; }
    barrier();
}
#endif
