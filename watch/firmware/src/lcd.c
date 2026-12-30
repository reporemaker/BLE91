/*
 * Segment ekran sürücüsü (STM32WB55 LCD denetleyicisi).
 *
 * Pinler ve ayarlar resmi firmware 00.01.11'in açılış kodundan okundu; üç kart sürümünde
 * (01.04, 01.05, 02.02) aynı:
 *   28 pin, hepsi AF11:  PA3 PA4 PA6 PA7 PA8 PA9 PA10 PA15
 *                        PB3 PB4 PB5 PB7 PB10..PB15
 *                        PC0..PC6 PC10 PC11 PC12        (PC3 = VLCD)
 *   1/3 görev (3 COM), 1/2 öngerilim, iç gerilim yükseltici, kontrast 3, darbe süresi 2,
 *   ön bölücü /8, bölücü 22 (LSE ile ~62 Hz kare), MUX_SEG açık.
 * Hangi (COM, SEG) çiftinin camda hangi parçayı yaktığı bilinmiyor: test firmware'i bunu bulur.
 *
 * DURUM: saatte denenmedi.
 */
#include "lcd.h"

#define REG(a) (*(volatile uint32_t *) (a))
#define RCC_AHB2ENR  REG(0x5800004C)
#define RCC_APB1ENR1 REG(0x58000058)
#define GPIO(p)      (0x48000000u + 0x400u * (p))
#define MODER(p)     REG(GPIO(p) + 0x00)
#define OTYPER(p)    REG(GPIO(p) + 0x04)
#define OSPEEDR(p)   REG(GPIO(p) + 0x08)
#define PUPDR(p)     REG(GPIO(p) + 0x0C)
#define AFRL(p)      REG(GPIO(p) + 0x20)
#define AFRH(p)      REG(GPIO(p) + 0x24)

#define LCD_CR       REG(0x40002400)
#define LCD_FCR      REG(0x40002404)
#define LCD_SR       REG(0x40002408)
#define LCD_CLR      REG(0x4000240C)
#define LCD_RAM(i)   REG(0x40002414 + 4u * (i))    /* COM n: RAM[2n] = SEG0..31 */

#define CR_LCDEN   (1u << 0)
#define CR_DUTY_3  (2u << 2)     /* 1/3 */
#define CR_BIAS_2  (1u << 5)     /* 1/2 */
#define CR_MUX_SEG (1u << 7)
#define FCR_VALUE  (0x00C00000u | 0x00180000u | 0x00000C00u | 0x00000020u)   /* PS /8, DIV 22, kontrast 3, PON 2 */
#define SR_ENS   (1u << 0)
#define SR_UDR   (1u << 2)
#define SR_UDD   (1u << 3)
#define SR_RDY   (1u << 4)
#define SR_FCRSF (1u << 5)

static const uint16_t PINS[3] = { 0x87D8, 0xFCB8, 0x1C7F };   /* port A, B, C */
static uint32_t buf[LCD_COMS];

static int waitSr(uint32_t mask, uint32_t want)
{
    for (uint32_t i = 0; i < 2000000u; i++) if ((LCD_SR & mask) == want) return 1;
    return 0;
}

static void pins_af11(int port, uint16_t pins)
{
    for (int pin = 0; pin < 16; pin++)
    {
        if (!(pins & (1u << pin))) continue;
        if (pin < 8) AFRL(port) = (AFRL(port) & ~(0xFu << (4 * pin))) | (11u << (4 * pin));
        else AFRH(port) = (AFRH(port) & ~(0xFu << (4 * (pin - 8)))) | (11u << (4 * (pin - 8)));
        OTYPER(port) &= ~(1u << pin);
        OSPEEDR(port) &= ~(3u << (2 * pin));
        PUPDR(port) &= ~(3u << (2 * pin));
        MODER(port) = (MODER(port) & ~(3u << (2 * pin))) | (2u << (2 * pin));
    }
}

int lcd_init(void)
{
    RCC_APB1ENR1 |= 1u << 9;                 /* LCD APB saati */
    RCC_AHB2ENR |= 7u;                       /* GPIOA..C */
    (void) RCC_AHB2ENR;
    for (int p = 0; p < 3; p++) pins_af11(p, PINS[p]);

    LCD_CR &= ~CR_LCDEN;
    for (int i = 0; i < 16; i++) LCD_RAM(i) = 0;
    LCD_SR = SR_UDR;
    LCD_FCR = FCR_VALUE;
    if (!waitSr(SR_FCRSF, SR_FCRSF)) return 0;
    LCD_CR = CR_DUTY_3 | CR_BIAS_2 | CR_MUX_SEG;     /* VSEL = 0: iç gerilim yükseltici */
    LCD_CR |= CR_LCDEN;
    if (!waitSr(SR_ENS, SR_ENS)) return 0;
    if (!waitSr(SR_RDY, SR_RDY)) return 0;
    return 1;
}

uint32_t lcd_status(void) { return LCD_SR; }
/* Uykuda ekran sürücüsü ve iç gerilim yükseltici tamamen kapanır (yalnız boşaltmak onları çalıştırır).
   LCD RAM korunur; açılınca bir sonraki karede cama gelir. */
int lcd_power(int on)
{
    if (on)
    {
        if (LCD_SR & SR_ENS) return 1;
        LCD_CR |= CR_LCDEN;
        return waitSr(SR_ENS, SR_ENS) && waitSr(SR_RDY, SR_RDY);
    }
    if (!(LCD_SR & SR_ENS)) return 1;
    waitSr(SR_UDR, 0);                       /* bekleyen güncelleme (boş ekran) cama geçsin */
    LCD_CR &= ~CR_LCDEN;
    return waitSr(SR_ENS, 0);
}
void lcd_clear(void) { for (int c = 0; c < LCD_COMS; c++) buf[c] = 0; }
void lcd_fill(void) { for (int c = 0; c < LCD_COMS; c++) buf[c] = 0xFFFFFFFFu; }
void lcd_set(int com, int seg, int on)
{
    if (com < 0 || com >= LCD_COMS || seg < 0 || seg >= LCD_SEGS) return;
    if (on) buf[com] |= 1u << seg; else buf[com] &= ~(1u << seg);
}

int lcd_commit(void)
{
    if (!(LCD_SR & SR_ENS)) return 0;
    if (!waitSr(SR_UDR, 0)) return 0;        /* önceki güncelleme bitsin: o sırada RAM yazılamaz */
    LCD_CLR = SR_UDD;
    for (int c = 0; c < LCD_COMS; c++) LCD_RAM(2 * c) = buf[c];
    LCD_SR = SR_UDR;                         /* sonraki karede cama geçer */
    return 1;
}
/* Güncelleme isteğini (UDR) donanım, tampon cama geçince siler: ~62 Hz karede en çok ~16 ms. */
int lcd_wait(void) { return (LCD_SR & SR_ENS) && waitSr(SR_UDR, 0); }
