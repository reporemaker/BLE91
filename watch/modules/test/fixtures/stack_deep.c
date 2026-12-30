/* Yığın denetimi testi: 900 baytlık yerel dizi, olay kopyasıyla 1 KB pencereye sığmaz. Yalnız test; imzalanmaz. */
#include "modapi.h"
static __attribute__((noinline)) int deep(const KApi *k)
{
    volatile uint8_t big[900];
    for (int i = 0; i < 900; i++) big[i] = (uint8_t) i;
    return big[k->random() % 900u];
}
int mod_main(const KApi *k, int ev, void *arg) { (void) arg; return ev == MOD_EV_SHOW ? deep(k) : 0; }
