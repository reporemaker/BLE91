#include "edit.h"

void edit_clear(Edit *e) { e->active = 0; e->field = 0; e->n = 0; e->lastMs = e->heldMs = e->repMs = 0; }
void edit_add(Edit *e, uint8_t *val, int lo, int hi)
{
    if (e->n >= EDIT_FIELDS) return;
    e->val[e->n] = val; e->lo[e->n] = (uint8_t) lo; e->hi[e->n] = (uint8_t) hi;
    e->n++;
}
void edit_begin(Edit *e, uint32_t now_ms) { e->active = e->n > 0; e->field = 0; e->lastMs = now_ms; e->heldMs = 0; e->repMs = 0; }
void edit_next(Edit *e, uint32_t now_ms)
{
    if (!e->active) return;
    e->field = (uint8_t) ((e->field + 1) % e->n);
    e->lastMs = now_ms;
}
void edit_plus(Edit *e, uint32_t now_ms)
{
    if (!e->active) return;
    uint8_t *v = e->val[e->field];
    *v = (*v >= e->hi[e->field] || *v < e->lo[e->field]) ? e->lo[e->field] : (uint8_t) (*v + 1);
    e->lastMs = now_ms;
}
int edit_step(Edit *e, int plus_down, uint32_t now_ms)
{
    if (!e->active) return 0;
    if (!plus_down) e->heldMs = 0;
    else if (!e->heldMs) { e->heldMs = now_ms ? now_ms : 1; e->repMs = 0; }
    else if (now_ms - e->heldMs >= EDIT_HOLD_MS && (!e->repMs || now_ms - e->repMs >= EDIT_REPEAT_MS))
    {
        e->repMs = now_ms ? now_ms : 1;
        edit_plus(e, now_ms);
        return 1;
    }
    if (now_ms - e->lastMs >= EDIT_IDLE_MS) { e->active = 0; return 1; }
    return 0;
}
int edit_blank(const Edit *e, uint32_t now_ms)
{
    if (!e->active || e->heldMs) return 0;               /* A basılıyken değer hep görünür */
    return (now_ms - e->lastMs) % 500u >= 250u;
}
