/* Yığın denetimi testi: değişken boyutlu dizi (yığın sınırlanamaz). Yalnız test; imzalanmaz. */
#include "modapi.h"
int mod_main(const KApi *k, int ev, void *arg)
{
    volatile uint8_t buf[ev + 1];
    buf[0] = (uint8_t) ev;
    (void) k; (void) arg;
    return buf[0];
}
