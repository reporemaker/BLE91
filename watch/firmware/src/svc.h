/* SVC katmanı (Faz 1 kafesi): modül ayrıcalıksız, kendi PSP yığınında çalışır; çekirdeğe yalnız SVC ile ulaşır.

   Syscall numaraları (svc #imm):
     SVC_ENTER (0xFF)  çekirdekten (ayrıcalıklı, MSP): mod_run hazırladığı modüle girer
     SVC_RET   (0)     modülden (PSP): mod_main döndü, sonuç r0; çekirdek ENTER'dan sonrasına döner
     SVC_API0 + n      modülden (PSP): KApi'nin n. işlevi (ms = 0 … away = 13, steps = 14); .modshim saplamaları atar
   Kurala uymayan SVC Fault_Handler yoluna gider (modül çalışıyorsa modül suçlanır). */
#ifndef SVC_H
#define SVC_H
#include <stdint.h>
#include "modapi.h"

enum { SVC_RET = 0, SVC_API0 = 1, SVC_APIS = 15, SVC_ENTER = 0xFF };
#define SVC_PHONE_MAX 160            /* MOD_EV_PHONE verisi en çok (main.c jBuf) */

/* Modülü ayrıcalıksız çalıştırır, mod_main'in dönüşünü verir. Olay modülün yığınına sığmazsa 0 (çağrılmaz).
   mod_call'dan çağrılır: iç içe çağrı koruması ve MOD_RUN işareti orada. Kesmeler kapalıyken (PRIMASK)
   çağrılabilir: SVC için yalnız giriş anında açılır, dönüşte yeniden kapanır (çekirdek hep PRIMASK = 1 çalışır). */
int mod_run(int id, int ev, void *arg);
/* frame: modülün yığılan çerçevesi {r0..r3, r12, lr, pc, xPSR}; n: KApi işlev sırası. Dönüşü frame[0]'a yazar. */
int svc_dispatch(uint32_t *frame, uint32_t n);

/* main.c ve ble_app.c'deki çekirdek işlevleri: svc_dispatch ayrıcalıklı çağırır */
uint32_t k_ms(void);
void k_clock(ModClock *c);
void k_redraw(void);
void k_beep(uint32_t ms);
void k_light(uint32_t ms);
uint32_t k_random(void);
int k_send(const uint8_t *b, int n);
int k_get(int key, void *v, int max);
int k_set(int key, const void *v, int n);
int k_linked(void);
int k_adv(const uint8_t *d, int n);
void ble_address(uint8_t out[6]);
void k_timer(uint32_t ms);
int k_away(void);
int k_steps(int what);                    /* svc 14 (dev21); önbellekten, I2C yok */
#endif
