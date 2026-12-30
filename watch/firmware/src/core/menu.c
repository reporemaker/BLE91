#include "menu.h"

/* Ekranda dolaşılan sıra: liste + ST'nin ardından CN + ana menünün sonunda SET ve (kayıpken) WA. */
#define EFF_MAX (MENU_MAX + 3)
static int eff(const Menu *m, int w, uint8_t out[EFF_MAX])
{
    int n = 0;
    for (int i = 0; i < m->n[w]; i++)
    {
        out[n++] = m->item[w][i];
        if (m->item[w][i] == FACE_ST) out[n++] = FACE_GE;
    }
    if (!w) { out[n++] = FACE_SET; if (m->lost) out[n++] = FACE_WA; }
    return n;
}
static int count(const Menu *m, int w) { uint8_t e[EFF_MAX]; return eff(m, w, e); }
static int home_idx(const Menu *m) { return m->lost ? count(m, 0) - 1 : 0; }
static void go_home(Menu *m) { m->second = 0; m->idx = (uint8_t) home_idx(m); }

void menu_init(Menu *m, uint32_t now_ms)
{
    static const uint8_t def[] = { FACE_SAAT, FACE_AL, FACE_ST, FACE_00 };
    m->lost = 0; m->lastKeyMs = now_ms; m->n[0] = m->n[1] = 0; m->second = 0; m->idx = 0;
    menu_layout(m, def, 4, 0, 0);
    go_home(m);
}

int menu_layout_ok(const uint8_t *main, int nm, const uint8_t *sec, int ns)
{
    if (nm < 1 || nm > MENU_MAX_MAIN || ns < 0 || ns > MENU_MAX_SECOND || main[0] != FACE_SAAT) return 0;
    uint32_t seen = 0;
    for (int k = 0; k < nm + ns; k++)
    {
        int it = k < nm ? main[k] : sec[k - nm];
        int bit;
        if (it < FACE_WA) bit = it;
        else if (it >= (int) MENU_MOD_FIRST && it <= (int) MENU_MOD_LAST) bit = 8 + it - (int) MENU_MOD_FIRST;
        else return 0;                                   /* WA ya da bilinmeyen öğe */
        if (k >= nm && it == FACE_SAAT) return 0;
        if (seen & (1u << bit)) return 0;
        seen |= 1u << bit;
    }
    return (seen & (1u << FACE_00)) != 0;                /* 00 kapatılamaz: eşleşme oradan açılır */
}

void menu_layout(Menu *m, const uint8_t *main, int nm, const uint8_t *sec, int ns)
{
    int had = -1;
    if (m->n[0]) had = menu_face(m);
    for (int i = 0; i < nm; i++) m->item[0][i] = main[i];
    for (int i = 0; i < ns; i++) m->item[1][i] = sec[i];
    m->n[0] = (uint8_t) nm; m->n[1] = (uint8_t) ns;
    go_home(m);
    if (had < 0 || had == FACE_WA) return;
    menu_show(m, had);                                   /* açık yüz yerinde duruyorsa orada kal */
}

void menu_touch(Menu *m, uint32_t now_ms) { m->lastKeyMs = now_ms; }

void menu_next(Menu *m, uint32_t now_ms)
{
    int n = count(m, m->second);
    m->idx = (uint8_t) (n ? (m->idx + 1) % n : 0);
    m->lastKeyMs = now_ms;
}

int menu_other(Menu *m, uint32_t now_ms)
{
    m->lastKeyMs = now_ms;
    if (m->second) { go_home(m); m->idx = 0; return 1; }   /* M uzun yeniden: saate dön */
    if (!m->n[1]) return 0;
    m->second = 1; m->idx = 0;                             /* ikinci menü ilk öğesinde açılır (PL) */
    return 1;
}

int menu_tick(Menu *m, uint32_t now_ms)
{
    if (now_ms - m->lastKeyMs < MENU_IDLE_MS) return 0;
    if (!m->second && m->idx == home_idx(m)) return 0;
    go_home(m);
    return 1;
}

void menu_set_lost(Menu *m, int lost)
{
    lost = lost ? 1 : 0;
    if (lost == m->lost) return;
    m->lost = (uint8_t) lost;
    go_home(m);                       /* açılınca WA ekrana gelir, kapanınca saate dönülür */
}

int menu_has(const Menu *m, int item)
{
    for (int w = 0; w < 2; w++)
        for (int i = 0; i < m->n[w]; i++)
            if (m->item[w][i] == item) return 1;
    return 0;
}

int menu_show(Menu *m, int item)
{
    for (int w = 0; w < 2; w++)
    {
        uint8_t e[EFF_MAX];
        int n = eff(m, w, e);
        for (int i = 0; i < n; i++)
            if (e[i] == item) { m->second = (uint8_t) w; m->idx = (uint8_t) i; return 1; }
    }
    return 0;
}

int menu_is_second(const Menu *m) { return m->second; }

int menu_bytes_len(const uint8_t *v) { return 2 + v[0] + v[1 + v[0]]; }
int menu_bytes_has(const uint8_t *v, int item)
{
    int nm = v[0], ns = v[1 + nm];
    for (int i = 0; i < nm; i++) if (v[1 + i] == item) return 1;
    for (int i = 0; i < ns; i++) if (v[2 + nm + i] == item) return 1;
    return 0;
}
int menu_bytes_drop(uint8_t *v, int item)
{
    int nm = v[0], len = menu_bytes_len(v), at = -1;
    for (int i = 1; i < len && at < 0; i++) if (i != 1 + nm && v[i] == item) at = i;   /* v[1 + nm] ikinci menünün sayısı */
    if (at < 0) return 0;
    if (at <= nm) v[0]--; else v[1 + nm]--;
    for (int i = at; i < len - 1; i++) v[i] = v[i + 1];
    return 1;
}
int menu_face(const Menu *m) { uint8_t e[EFF_MAX]; int n = eff(m, m->second, e); return m->idx < n ? e[m->idx] : FACE_SAAT; }

void lost_init(Lost *l) { l->secs = 0; l->lost = 0; }

int lost_second_armed(Lost *l, int linked, int ble_enabled, int armed)
{
    if (!armed)                                  /* ayar kapalı ya da numara yok: sayaç sıfırlanır, kayıptaysa hemen çıkılır */
    {
        l->secs = 0;
        if (l->lost) { l->lost = 0; return 1; }
        return 0;
    }
    if (linked)
    {
        l->secs = 0;
        if (l->lost) { l->lost = 0; return 1; }
        return 0;
    }
    if (!ble_enabled || l->lost) return 0;
    if (++l->secs >= LOST_AFTER_SEC) { l->lost = 1; return 1; }
    return 0;
}

int lost_second(Lost *l, int linked, int ble_enabled) { return lost_second_armed(l, linked, ble_enabled, 1); }
