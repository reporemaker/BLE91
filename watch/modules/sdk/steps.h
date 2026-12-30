/* SDK: adım sayısı (çekirdek 0.2.0-dev21 ve sonrası). Kullanım: #include "steps.h" (build.py modules/sdk'yi arama yoluna koyar).

   mod_steps(k, MOD_STEPS_TODAY)  yerel günün adımı (gece yarısında 0'dan başlar)
   mod_steps(k, MOD_STEPS_TOTAL)  çekirdeğin saydığı bütün adımlar (31 bit, sarılır): oturumdaki adımı farkından al, gece yarısını
                                  aşan oturum bozulmaz. Toplam azalırsa saat sayacı kaybetmiştir (pil ya da güncelleme).
   -1: eski çekirdek (KApi'de steps yok), adım sayar kapalı, ivmeölçer yok, başka yazarın moduna kapalı ya da bilinmeyen what.
   Değer çekirdeğin önbelleğindendir (dakikada bir okunur; sordukça sonraki 2 sn her saniye), çağrı beklemez. */
#ifndef SDK_STEPS_H
#define SDK_STEPS_H
#include "modapi.h"

static inline int mod_steps(const KApi *k, int what) { return KAPI_HAS(k, steps) ? k->steps(what) : -1; }
#endif
