#include "upgate.h"

void upgate_ticket(UpGate *g, int open) { g->open = open != 0; g->approved = 0; g->at = 0; }
void upgate_yes(UpGate *g, uint32_t now) { if (g->open) { g->approved = 1; g->at = now; } }
int upgate_data_ok(const UpGate *g) { return !g->open || g->approved; }
int upgate_expired(UpGate *g, uint32_t now)
{
    if (!g->open || !g->approved || (int32_t) (now - g->at) < (int32_t) UPGATE_DATA_MS) return 0;
    g->approved = 0;
    return 1;
}
