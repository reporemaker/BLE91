/* I2C1 (PB8 SCL, PB9 SDA): ivmeölçer bu hatta, 7 bit adresi 0x18. */
#ifndef I2C_H
#define I2C_H
#include <stdint.h>
void i2c_init(void);
void i2c_clock_changed(uint32_t hz);                       /* işlemci saati değişince (16 / 32 MHz) */
int  i2c_probe(uint8_t addr);                              /* adres cevap veriyorsa 1 */
int  i2c_read(uint8_t addr, uint8_t reg, uint8_t *buf, int n);   /* başarıda 1 */
int  i2c_write(uint8_t addr, uint8_t reg, const uint8_t *buf, int n);   /* başarıda 1 */
#endif
