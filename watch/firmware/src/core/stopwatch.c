#include "stopwatch.h"

void sw_init(Stopwatch *s) { s->running = s->frozen = s->laps = 0; s->startMs = s->accMs = s->frozenMs = 0; }

uint32_t sw_elapsed(const Stopwatch *s, uint32_t now_ms)
{
    return s->accMs + (s->running ? now_ms - s->startMs : 0);
}
uint32_t sw_shown(const Stopwatch *s, uint32_t now_ms)
{
    return s->frozen ? s->frozenMs : sw_elapsed(s, now_ms);
}
void sw_a(Stopwatch *s, uint32_t now_ms)
{
    if (s->running) { s->accMs += now_ms - s->startMs; s->running = 0; }
    else { s->startMs = now_ms; s->running = 1; }
}
void sw_l(Stopwatch *s, uint32_t now_ms)
{
    if (s->frozen) { s->frozen = 0; return; }
    if (s->running)
    {
        s->frozenMs = sw_elapsed(s, now_ms);
        s->frozen = 1;
        if (s->laps < 99) s->laps++;
    }
    else sw_init(s);
}
int sw_is_zero(const Stopwatch *s) { return !s->running && !s->frozen && s->accMs == 0; }
int sw_moving(const Stopwatch *s) { return s->running && !s->frozen; }
int sw_halt(Stopwatch *s, uint32_t now_ms)
{
    if (!s->running) return 0;
    sw_a(s, now_ms);
    return 1;
}
