#include "light.h"

static const uint16_t MS[LIGHT_DURS] = { 1000u, 2000u, 3000u, 5000u };
static const uint8_t BITS[LIGHT_COLORS] = { 2, 1, 4, 6, 3, 5, 7 };   /* yeşil, mavi, kırmızı, sarı, turkuaz, mor, beyaz */

void light_init(Light *l) { l->dur = 1; l->color = 6; }
int light_set(Light *l, uint8_t dur, uint8_t color)
{
    if (dur >= LIGHT_DURS || color >= LIGHT_COLORS) return 0;
    l->dur = dur; l->color = color;
    return 1;
}
int light_unpack(Light *l, const uint8_t *v, int n) { return n == LIGHT_LEN && light_set(l, v[0], v[1]); }
void light_pack(const Light *l, uint8_t v[LIGHT_LEN]) { v[0] = l->dur; v[1] = l->color; }
uint32_t light_ms(const Light *l) { return MS[l->dur < LIGHT_DURS ? l->dur : 1]; }
int light_bits(const Light *l) { return BITS[l->color < LIGHT_COLORS ? l->color : 0]; }

int light_hold_toggle(LightHold *h, uint32_t now_ms)
{
    if (now_ms - h->at < LIGHT_BOUNCE_MS) return 0;
    h->on = !h->on; h->at = now_ms;
    return 1;
}
int light_hold_step(LightHold *h, int second, int asleep, uint32_t idle_ms)
{
    if ((h->second && !second) || asleep || idle_ms >= LIGHT_HOLD_MS) h->on = 0;
    h->second = second != 0;
    return h->on;
}
