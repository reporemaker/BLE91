#include "linkguard.h"
#include <string.h>

static void inc(uint16_t *v) { if (*v < 0xFFFFu) (*v)++; }

void lg_init(LinkGuard *g) { memset(g, 0, sizeof *g); }
void lg_new_link(LinkGuard *g) { g->rule = LG_RULE_NONE; g->secs = 0; }
void lg_drop(LinkGuard *g, int reason) { g->lastDrop = (uint8_t) reason; }
void lg_stray(LinkGuard *g) { inc(&g->strays); }
void lg_adv_soon(LinkGuard *g) { g->advSecs = LG_ADV_REPAIR_SECS - 1u; }

int lg_unsec_second(LinkGuard *g, int connected, int secure, int window, int pairing)
{
    if (!connected || secure) { g->rule = LG_RULE_NONE; g->secs = 0; return LG_CUT_NONE; }
    int rule = !window ? LG_RULE_UNSEC : pairing ? LG_RULE_HOLD : LG_RULE_WINDOW;
    if (rule != g->rule) { g->rule = (uint8_t) rule; g->secs = 0; }   /* kural değişti: süre baştan */
    if (rule == LG_RULE_HOLD) return LG_CUT_NONE;
    if (++g->secs < (rule == LG_RULE_UNSEC ? LG_UNSEC_SECS : LG_WINDOW_IDLE_SECS)) return LG_CUT_NONE;
    g->secs = 0;
    g->lastCut = rule == LG_RULE_UNSEC ? LG_CUT_UNSEC : LG_CUT_WINDOW;
    inc(&g->cuts);
    return g->lastCut;
}

int lg_adv_second(LinkGuard *g, int connected, int radioOff, int burst)
{
    if (connected || radioOff || burst) { g->advSecs = 0; return 0; }
    if (++g->advSecs < LG_ADV_REPAIR_SECS) return 0;
    g->advSecs = 0;
    return 1;
}

void lg_adv_result(LinkGuard *g, int wasAdv, int nd, int sd)
{
    inc(&g->repairs);
    if ((wasAdv ? nd != 0 : nd == 0) || sd != 0) inc(&g->repairOdd);
    g->lastNd = (uint8_t) nd; g->lastSd = (uint8_t) sd;
}

int lg_ev_connect(int connected, unsigned main, unsigned h) { return connected && h != main ? LG_EV_PENDING : LG_EV_MAIN; }
int lg_ev_disconnect(int connected, unsigned main, unsigned h)
{
    if (connected && h == main) return LG_EV_MAIN;
    return connected ? LG_EV_IGNORE : LG_EV_ADV_SOON;     /* bağlı değilken: hayalet bağlanınca durmuş yayın bilinmiyor */
}
int lg_ev_peer(int connected, unsigned main, unsigned h, unsigned pending)
{
    if (connected && h == main) return LG_EV_MAIN;
    return pending && pending == h + 1u ? LG_EV_DROP : LG_EV_KILL;
}
int lg_pending(int connected, int rssiStatus) { return connected && rssiStatus == 0 ? LG_EV_KILL : LG_EV_MAIN; }
int lg_main_gone(int status) { return status == 0x02; }
int lg_probe_second(LinkGuard *g, int connected)
{
    if (!connected) { g->probeSecs = 0; return 0; }
    if (++g->probeSecs < LG_LINK_PROBE_SECS) return 0;
    g->probeSecs = 0;
    return 1;
}

int lg_lap(int btOn, int connected, int secure, int sec) { return btOn && connected && (secure || (sec & 1)); }

static char *num(char *r, unsigned v)
{
    char t[6]; int n = 0;
    do t[n++] = (char) ('0' + v % 10u); while ((v /= 10u) && n < 6);
    while (n) *r++ = t[--n];
    *r++ = '|';
    return r;
}
static char *hex2(char *r, unsigned v)
{
    static const char H[] = "0123456789ABCDEF";
    *r++ = H[(v >> 4) & 15]; *r++ = H[v & 15]; *r++ = '|';
    return r;
}
int lg_format(char *r, const LinkGuard *g, int connected, int secure, int advertising, int advSlow, const uint8_t addr[6])
{
    char *e = r;
    *e++ = 'B'; *e++ = '|'; *e++ = '1'; *e++ = '|';
    e = hex2(e, g->lastDrop);
    e = num(e, g->lastCut); e = num(e, g->cuts); e = num(e, g->repairs); e = num(e, g->repairOdd);
    e = hex2(e, g->lastNd); e = hex2(e, g->lastSd);
    e = num(e, !connected ? 0u : secure ? 2u : 1u);
    e = num(e, g->secs); e = num(e, g->rule);
    e = num(e, advertising != 0); e = num(e, (unsigned) advSlow & 3u); e = num(e, g->strays);
    static const char h[] = "0123456789abcdef";
    for (int i = 0; i < 6; i++) { *e++ = h[addr[i] >> 4]; *e++ = h[addr[i] & 15]; }
    *e++ = '|';
    e[-1] = 0;                                         /* son '|' yerine */
    return (int) (e - 1 - r);
}
