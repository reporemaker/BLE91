/*
 * I2C1 ana birim, kesmesiz ve her beklemesi sınırlı.
 * Pinler resmi firmware 00.01.11'den okundu: PB8 SCL, PB9 SDA, AF4, açık kollektör, iç pull-up.
 * Resmi firmware ivmeölçerle 7 bit 0x18 adresinde, 1 baytlık yazmaç adresiyle konuşuyor.
 * Test firmware'i yalnız okur, hiçbir yazmaca yazmaz; yazmayı çekirdek (accel.c) kullanır.
 *
 * DURUM: okuma saatte denendi (WHO_AM_I), yazma denenmedi.
 */
#include "i2c.h"

#define REG(a) (*(volatile uint32_t *) (a))
#define RCC_AHB2ENR  REG(0x5800004C)
#define RCC_APB1ENR1 REG(0x58000058)
#define GPIOB        0x48000400u
#define I2C_CR1      REG(0x40005400)
#define I2C_CR2      REG(0x40005404)
#define I2C_TIMINGR  REG(0x40005410)
#define I2C_ISR      REG(0x40005418)
#define I2C_ICR      REG(0x4000541C)
#define I2C_RXDR     REG(0x40005424)
#define I2C_TXDR     REG(0x40005428)

#define ISR_TXIS  (1u << 1)
#define ISR_RXNE  (1u << 2)
#define ISR_NACKF (1u << 4)
#define ISR_STOPF (1u << 5)
#define ISR_TC    (1u << 6)
#define CR2_RD      (1u << 10)
#define CR2_START   (1u << 13)
#define CR2_STOP    (1u << 14)
#define CR2_AUTOEND (1u << 25)

/* ~100 kHz: ST'nin 16 MHz ve 32 MHz için standart mod değerleri */
#define TIMING_16M 0x00303D5Bu
#define TIMING_32M 0x00707CBBu

static void set_timing(uint32_t v)
{
    I2C_CR1 &= ~1u;
    I2C_TIMINGR = v;
    I2C_CR1 |= 1u;
}

void i2c_init(void)
{
    RCC_AHB2ENR |= 1u << 1;                  /* GPIOB */
    RCC_APB1ENR1 |= 1u << 21;                /* I2C1 */
    (void) RCC_APB1ENR1;
    for (int pin = 8; pin <= 9; pin++)
    {
        REG(GPIOB + 0x24) = (REG(GPIOB + 0x24) & ~(0xFu << (4 * (pin - 8)))) | (4u << (4 * (pin - 8)));   /* AF4 */
        REG(GPIOB + 0x04) |= 1u << pin;                                                                   /* açık kollektör */
        REG(GPIOB + 0x0C) = (REG(GPIOB + 0x0C) & ~(3u << (2 * pin))) | (1u << (2 * pin));                 /* pull-up */
        REG(GPIOB + 0x00) = (REG(GPIOB + 0x00) & ~(3u << (2 * pin))) | (2u << (2 * pin));
    }
    set_timing(TIMING_16M);
}

void i2c_clock_changed(uint32_t hz) { if (RCC_APB1ENR1 & (1u << 21)) set_timing(hz > 16000000u ? TIMING_32M : TIMING_16M); }

/* mask'teki bitlerden biri gelene kadar bekle; zaman aşımında 0 */
static uint32_t waitIsr(uint32_t mask)
{
    for (uint32_t i = 0; i < 200000u; i++) { uint32_t s = I2C_ISR & mask; if (s) return s; }
    return 0;
}
static int fail(void)                        /* hattı bırak, bayrakları temizle */
{
    I2C_CR2 |= CR2_STOP;
    waitIsr(ISR_STOPF);
    I2C_ICR = ISR_STOPF | ISR_NACKF;
    I2C_CR1 &= ~1u;                          /* çevre birimini sıfırla */
    I2C_CR1 |= 1u;
    return 0;
}

int i2c_probe(uint8_t addr)
{
    I2C_ICR = ISR_STOPF | ISR_NACKF;
    I2C_CR2 = ((uint32_t) addr << 1) | CR2_START | CR2_AUTOEND;      /* 0 bayt yazma: yalnız adres */
    if (!waitIsr(ISR_STOPF)) return fail();
    int ack = !(I2C_ISR & ISR_NACKF);
    I2C_ICR = ISR_STOPF | ISR_NACKF;
    return ack;
}

int i2c_read(uint8_t addr, uint8_t reg, uint8_t *buf, int n)
{
    if (n < 1 || n > 255) return 0;
    I2C_ICR = ISR_STOPF | ISR_NACKF;
    I2C_CR2 = ((uint32_t) addr << 1) | (1u << 16) | CR2_START;       /* 1 bayt yaz: yazmaç adresi */
    uint32_t s = waitIsr(ISR_TXIS | ISR_NACKF);
    if (!(s & ISR_TXIS)) return fail();
    I2C_TXDR = reg;
    s = waitIsr(ISR_TC | ISR_NACKF);
    if (!(s & ISR_TC)) return fail();
    I2C_CR2 = ((uint32_t) addr << 1) | CR2_RD | ((uint32_t) n << 16) | CR2_START | CR2_AUTOEND;
    for (int i = 0; i < n; i++)
    {
        s = waitIsr(ISR_RXNE | ISR_NACKF);
        if (!(s & ISR_RXNE)) return fail();
        buf[i] = (uint8_t) I2C_RXDR;
    }
    if (!waitIsr(ISR_STOPF)) return fail();
    I2C_ICR = ISR_STOPF;
    return 1;
}

int i2c_write(uint8_t addr, uint8_t reg, const uint8_t *buf, int n)
{
    if (n < 1 || n > 254) return 0;
    I2C_ICR = ISR_STOPF | ISR_NACKF;
    I2C_CR2 = ((uint32_t) addr << 1) | ((uint32_t) (n + 1) << 16) | CR2_START | CR2_AUTOEND;
    for (int i = -1; i < n; i++)
    {
        uint32_t s = waitIsr(ISR_TXIS | ISR_NACKF);
        if (!(s & ISR_TXIS)) return fail();
        I2C_TXDR = i < 0 ? reg : buf[i];
    }
    if (!waitIsr(ISR_STOPF)) return fail();
    int ack = !(I2C_ISR & ISR_NACKF);
    I2C_ICR = ISR_STOPF | ISR_NACKF;
    return ack;
}
