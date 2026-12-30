/* Segment ekran: STM32WB55'in kendi LCD denetleyicisi, 3 COM x 32 SEG biti. */
#ifndef LCD_H
#define LCD_H
#include <stdint.h>
#define LCD_COMS 3
#define LCD_SEGS 32
int  lcd_init(void);                       /* RTC saati (LSE/LSI) kurulduktan sonra çağrılır. Hazırsa 1 */
uint32_t lcd_status(void);                 /* LCD_SR: bit0 açık, bit4 gerilim hazır */
int lcd_power(int on);                     /* 0: sürücü ve gerilim yükseltici kapalı (uyku), 1: açık */
void lcd_clear(void);                      /* tampon: bütün segmentler kapalı */
void lcd_fill(void);                       /* tampon: bütün segmentler açık */
void lcd_set(int com, int seg, int on);    /* tampon: tek segment */
int  lcd_commit(void);                     /* tamponu cama gönder. Başarıda 1 */
int  lcd_wait(void);                       /* son lcd_commit cama geçene kadar bekle (en çok bir kare). Geçtiyse 1 */
#endif
