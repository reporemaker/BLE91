/* Yığın denetimi testi: özyineleme (yığın sınırlanamaz). Yalnız test; imzalanmaz. */
#include "modapi.h"
static __attribute__((noinline)) int fib(int n) { return n < 2 ? n : fib(n - 1) + fib(n - 2); }
int mod_main(const KApi *k, int ev, void *arg) { (void) k; (void) arg; return fib(ev); }
