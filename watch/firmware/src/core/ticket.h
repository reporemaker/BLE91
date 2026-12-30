/* Güncelleme bileti: çekirdek güncelleme moduna yalnız imzalı biletle geçer.
   Biçim ota/sign.py'de anlatılır. Donanımdan bağımsızdır, Mac'te de test edilir. */
#ifndef CORE_TICKET_H
#define CORE_TICKET_H
#include <stdint.h>

#define TICKET_LEN 112
#define TICKET_RESTORE_EPOCH 1796083200u   /* 1 Aralık 2026 00:00 UTC: imza anahtarından önce bilet olamaz */
typedef enum { TICKET_OK = 0, TICKET_LEN_BAD, TICKET_MAGIC_BAD, TICKET_HW_BAD, TICKET_OLD, TICKET_SIG_BAD } TicketResult;

/* build_time: çalışan çekirdeğin derleme zamanı. Bilet ondan yeni olmalı (eşit bile olamaz):
   kurulmuş bir sürümün bileti yeniden kullanılamaz. Sıra: ucuz kontroller önce, imza en son. */
TicketResult ticket_check(const uint8_t *t, int n, const uint8_t pk[32], uint32_t build_time,
                          int hw_major, int hw_minor, void (*tick)(void));
const char *ticket_error(TicketResult r);

/* Bilet kabul edilince bootloader'a ne yaptırılır. Bootloader sayfaları 0x08007000'den (sayfa 7) sayar.
   Çekirdek bileti: yalnız çekirdeğin 32 sayfası silinir, modüller ve depo kalır. Geri dönüş bileti (bayrak 1,
   resmi Ollee yazılımına): bütün alan silinir (184 sayfa, sayfa 7..0xBE). Bu aralık depo ev sayfasını (0xBF)
   kapsamaz: dev13 ve öncesinde 2F sırları, HA anahtarı ve ayarlar Ollee yazılımının altında saatte kalıyordu.
   Bu yüzden geri dönüşte çekirdek depo sayfalarını güncelleme moduna geçmeden önce kendisi siler (wipe_store). */
#define OTA_FIRST_PAGE   0x07u
#define OTA_PAGES_KERNEL 0x20u
#define OTA_PAGES_ALL    0xB8u
#define TICKET_F_RESTORE 1u
typedef struct { uint8_t pages; uint8_t wipe_store; } OtaPlan;
OtaPlan ota_plan(uint8_t flags);                                   /* flags: biletin bayrak baytı (t[6]) */
int ota_erases_page(OtaPlan p, uint32_t page);                     /* bootloader bu sayfayı siler mi */
#endif
