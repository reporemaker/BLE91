#include "taps.h"

void taps_reset(Taps *t) { t->n = 0; t->lastMs = 0; }
void taps_tap(Taps *t, uint32_t now_ms)
{
    if (t->n && now_ms - t->lastMs < TAP_MIN_MS) return;
    if (t->n < 250) t->n++;
    t->lastMs = now_ms;
}
int taps_step(Taps *t, uint32_t now_ms)
{
    if (!t->n || now_ms - t->lastMs < TAP_GAP_MS) return 0;
    int n = t->n;
    t->n = 0;
    return n == 3 || n == 5 ? n : 0;
}
int taps_open(const Taps *t) { return t->n != 0; }
