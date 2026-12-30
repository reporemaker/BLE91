/* İvmeölçer: ST LIS2DUX12 (I2C 0x18, WHO_AM_I 0x47): tek vuruş algılama ve (dev21) gömülü adım sayacı. */
#ifndef ACCEL_H
#define ACCEL_H
#include <stdint.h>
int accel_init(void (*delay_ms)(int));     /* başarıda 1; başarısızsa vuruş özelliği kapalı kalır */
int accel_poll(void);                      /* son çağrıdan beri bir vuruş bildirildiyse 1 */
int accel_ok(void);
int accel_pins(void);                      /* bit 0: PA5, bit 1: PA12 (o anki seviye) */
int accel_dead(void);                      /* yok sayılan kesme hatları (aynı bitler) */
int accel_reg_read(uint8_t reg, uint8_t *v, int n);
int accel_reg_write(uint8_t reg, uint8_t v);
/* Gömülü adım sayarı açar ya da kapatır (varsayılan açık). Sürücü kuruluysa ve durum değişiyorsa accel_init yeniden çalışır (yazılım
   sıfırlaması, aynı vuruş ayarı; çipin sayacı 0'dan başlar); başarıda 1. Sürücü kapalıyken yalnız istek kaydedilir (1): sonraki
   accel_init uygular. I2C'ye dokunabilir: ana döngüden çağrılır. */
int accel_steps_on(int on);
/* Gömülü sayfadan 16 bitlik sayaç; ana sayfaya dönemezse (3 deneme) sürücüyü kapatır (accel_ok 0); başarıda 1. */
int accel_steps(uint16_t *raw);
int accel_steps_ok(void);                  /* sürücü kurulu ve adım sayar çipte çalışıyor */
#endif
