#include "countdown.h"

void cd_init(Countdown *c) { c->h = 0; c->m = 5; c->s = 0; c->running = c->paused = 0; c->endMs = c->leftMs = 0; }
uint32_t cd_total(const Countdown *c) { return ((uint32_t) c->h * 3600u + (uint32_t) c->m * 60u + c->s) * 1000u; }
void cd_reset(Countdown *c) { c->running = c->paused = 0; }
uint32_t cd_left(const Countdown *c, uint32_t now_ms)
{
    if (c->running) return (int32_t) (c->endMs - now_ms) > 0 ? c->endMs - now_ms : 0;
    return c->paused ? c->leftMs : cd_total(c);
}
void cd_a(Countdown *c, uint32_t now_ms)
{
    if (c->running) { c->leftMs = cd_left(c, now_ms); c->running = 0; c->paused = 1; }
    else
    {
        uint32_t left = cd_left(c, now_ms);
        if (!left) return;                               /* süre 0: başlamaz */
        c->endMs = now_ms + left; c->running = 1; c->paused = 0;
    }
}
int cd_fresh(const Countdown *c) { return !c->running && !c->paused; }
int cd_step(Countdown *c, uint32_t now_ms)
{
    if (!c->running || (int32_t) (c->endMs - now_ms) > 0) return 0;
    cd_reset(c);
    return 1;
}
int cd_halt(Countdown *c, uint32_t now_ms)
{
    if (!c->running) return 0;
    if (!cd_left(c, now_ms)) { cd_reset(c); return 1; }
    cd_a(c, now_ms);
    return 1;
}
