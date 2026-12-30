/* Modül işaretçi ve yığın denetimi (Faz 1 kafesi). Donanımdan bağımsızdır, Mac'te de test edilir.

   Modül ayrıcalıksız çalışır, çekirdeğe yalnız SVC ile ulaşır (svc.c). Çekirdek, modülün verdiği
   işaretçileri ayrıcalıklı çözdüğü için her birini boyuyla denetler (confused deputy): yazılacak yer
   tamamen modülün kendi RAM penceresinde, okunacak yer pencerede ya da modülün kendi yuva flash'ında
   olmalı. Boş aralık (len 0) hiçbir yere dokunmaz, her adresle geçer (ör. set(anahtar, 0, 0) silmedir).

   Modülün yığını kendi RAM penceresinin tepesindedir. Olay argümanının kopyası (ModDraw, ModPhone + veri)
   en tepeye, 8'e hizalı konur; altında modüle giriş çerçevesi (MOD_FRAME), onun altı yığındır. Yığına
   .data/.bss sonuna kadar en az MOD_STACK_MIN bayt kalmıyorsa olay modüle verilmez. */
#ifndef CORE_MODPTR_H
#define CORE_MODPTR_H
#include <stdint.h>
#include "modapi.h"

#define MOD_FRAME      32u           /* temel exception çerçevesi: r0-r3, r12, lr, pc, xPSR */
#define MOD_STACK_MIN  256u          /* olay verilirken modül yığınına en az kalacak yer */

/* [addr, addr+len) kimliğin penceresinde mi (writable = 0: ya da yuvasında mı). 32 bitte taşmaz. */
int mod_ptr_ok(int id, uint32_t addr, uint32_t len, int writable);
/* used_end: modülün .data/.bss sonu (en az MOD_RAM(id)). copy_len baytlık kopya ve çerçeve sığarsa 1 döner,
   *copy (kopyanın adresi) ve *psp (giriş çerçevesinin adresi = ilk PSP) yazılır; sığmazsa 0, hiçbirine dokunmaz. */
int mod_psp_plan(int id, uint32_t used_end, uint32_t copy_len, uint32_t *copy, uint32_t *psp);

/* Süre bütçesi: bir modül çağrısı (ENTER'dan RET'e) 3 sn'yi aşarsa modül suçlanır. Watchdog'dan (~5 sn, main.c) kısa ki
   bütçeyi aşan modül, watchdog çekirdek kodunda dolmadan suçlansın; meşru tek olaydan (flash yazan set, Bluetooth gönderimi)
   uzun. svc_handle her API çağrısından önce, mod_run modül dönünce bakar; aşan modül Fault_Handler yoluyla kapatılır. Hiç
   dönmeyen ve KApi çağırmayan modülü watchdog yakalar (startup.c, MOD_RUN işaretli). */
#define MOD_BUDGET_MS  3000u
/* start'tan now'a (ms) geçen süre MOD_BUDGET_MS'i aştı mı; 32 bit sayacın taşmasında da doğru. */
int mod_over_budget(uint32_t start, uint32_t now);
#endif
