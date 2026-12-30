/* Modül işaretçi ve yığın denetimi: bkz. modptr.h */
#include "modptr.h"

/* [addr, addr+len) tamamen [lo, lo+size) içinde mi; toplama yapılmadığı için taşmaz */
static int within(uint32_t addr, uint32_t len, uint32_t lo, uint32_t size)
{
    if (addr < lo) return 0;
    uint32_t off = addr - lo;
    return off <= size && len <= size - off;
}

int mod_ptr_ok(int id, uint32_t addr, uint32_t len, int writable)
{
    if (id < 0 || id >= MOD_SLOTS) return 0;
    if (len == 0) return 1;                                          /* hiçbir bayta dokunulmaz */
    if (within(addr, len, MOD_RAM(id), MOD_RAM_SIZE)) return 1;
    return !writable && within(addr, len, MOD_SLOT(id), MOD_SLOT_SIZE);
}

int mod_psp_plan(int id, uint32_t used_end, uint32_t copy_len, uint32_t *copy, uint32_t *psp)
{
    if (id < 0 || id >= MOD_SLOTS) return 0;
    uint32_t lo = MOD_RAM(id), top = lo + MOD_RAM_SIZE;
    if (used_end < lo || used_end > top || copy_len > MOD_RAM_SIZE) return 0;
    uint32_t c = (top - copy_len) & ~7u;                             /* kopya: tepede, 8'e hizalı */
    if (c < used_end || c - used_end < MOD_FRAME + MOD_STACK_MIN) return 0;
    *copy = c;
    *psp = c - MOD_FRAME;
    return 1;
}

int mod_over_budget(uint32_t start, uint32_t now)
{
    return now - start > MOD_BUDGET_MS;                              /* işaretsiz fark: sayaç taşsa da geçen süre */
}
