/* YALNIZ TEST (make modules-test): .data içinde hem flash hem RAM hedefli işaretçiler olan modül.
   MODULES'a eklenmez, imzalanmaz, uygulamaya kopyalanmaz. */
#include "modapi.h"

static int x;                                         /* .bss: RAM hedefi */
static int y = 5;                                     /* .data: RAM hedefi */
static int fn(int v) { return v + 1; }                /* flash hedefi (işlev) */
int *p = &x;                                          /* .data -> RAM (.bss) */
int *q = &y;                                          /* .data -> RAM (.data) */
const char *tbl[] = { "bir", "iki", "uc" };           /* .data -> flash (.rodata) */
int (*fp)(int) = fn;                                  /* .data -> flash (.text) */

__attribute__((section(".text.mod_main")))
int mod_main(const KApi *k, int ev, void *arg)
{
    (void) k; (void) arg;
    *p = ev;
    *q += fp(ev);
    return tbl[ev & 3 ? (ev & 3) - 1 : 0][0] + x;
}
