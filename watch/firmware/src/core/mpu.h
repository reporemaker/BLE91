/* ARMv7-M MPU (STM32WB55 Cortex-M4, 8 bölge). Bölge RBAR/RASR hesabı saftır, Mac'te test edilir;
   yazmaçlara yazan kısım yalnız saatte. */
#ifndef CORE_MPU_H
#define CORE_MPU_H
#include <stdint.h>
#define MPU_AP_NONE 0
#define MPU_AP_RW   1
#define MPU_AP_RO   2
/* Bellek türü: bölge yokken öntanımlı harita bu adreslere ne veriyorsa o (modülün davranışı kafesle değişmesin;
   hizasız erişimler yalnız Normal bellekte desteklenir). FLASH: Normal write-through (TEX 000 C1 B0), SRAM: Normal
   write-back write-allocate (TEX 001 C1 B1); ikisinde de S = 0. */
#define MPU_MEM_FLASH 0
#define MPU_MEM_SRAM  1
/* .modshim boyu: bölge 2 bu kadar kapsar. link.ld'deki ALIGN(256) ve ASSERT(... <= 256) ile aynı sayı; link.ld
   önişlenmediği için orada sayı olarak yazılı ve bu sabiti görmez. Biri tek başına değişirse bağlama yakalamaz:
   test_core.c'deki CHECK(MPU_SHIM_SIZE == 256) yakalar. İkisini birlikte değiştir. */
#define MPU_SHIM_SIZE 256u
#define MPU_RG_SLOT 0
#define MPU_RG_RAM  1
#define MPU_RG_SHIM 2
/* size_bytes 2'nin kuvveti ve tabana hizalı olmalı; değilse *rasr = 0 (bölge kapalı). */
void mpu_region_rbar_rasr(int region, uint32_t base, uint32_t size_bytes, int ap, int xn, int mem, uint32_t *rbar, uint32_t *rasr);
/* Modül id için üç bölgenin değerleri (mpu_set_module'ün yazdıklarıyla birebir; saf, Mac'te test edilir):
   0 = yuva flash 16 KB RO, 1 = RAM penceresi 1 KB RW+XN, 2 = .modshim 256 B RO. Dönüş: geçerli (rasr != 0) bölge sayısı;
   3 değilse çağıran bölgeyi açık bırakmaz (modül kısıtsız değil, fault ile durur). */
int mpu_module_regions(int id, uint32_t shim_base, uint32_t rbar[3], uint32_t rasr[3]);
/* MPU_TYPE değerinden: DREGION (bit 15:8) >= 3 mü (modül kafesi için üç bölge şart). 0 = MPU yok. */
int mpu_type_ok(uint32_t mpu_type);
#ifdef __arm__
int mpu_ready(void);               /* mpu_init kafesi kurabildi mi; 0 ise modül ÇALIŞTIRILMAZ */
void mpu_init(void);               /* bir kez: PRIVDEFENA + ENABLE */
void mpu_set_module(int id);       /* bu modül için bölge 0..2 */
void mpu_off(void);                /* modül çalışmazken bölge 0..2'yi kapat */
#endif
#endif
