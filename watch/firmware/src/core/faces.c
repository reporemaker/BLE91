/*
 * Saat: gün adı, gün, saat dakika saniye. AL: alarm saati (saat dakika, son iki hane boş).
 * ST: dakika saniye salise, gün hanesinde tur sayısı; CN modunda saat dakika saniye.
 * 00: sayfa 1 kalan gün (henüz tahmin yok), 2 pil mV, 3 uyku modu, 4 uyku süresi.
 * WA (kayıp): sayfalar kendi döner: LOSt, CHAt, sonra numara 6'şar karakter; gün hanesinde parça numarası. Saat 24 saat biçiminde; saatin, günün ve dakikanın (ST) onlar hanesi sıfırsa boş.
 */
#include "faces.h"

/* Hane 1'de Z O gibi (PO), R A gibi (FA), büyük T okunmaz: pazar PA, cuma Fr, t küçük. */
static const char DAYS_TR[7][3] = { "PA", "Pt", "SA", "CA", "PE", "CU", "Ct" };
static const char DAYS_EN[7][3] = { "SU", "MO", "TU", "WE", "TH", "Fr", "SA" };
/* Almanca: ilk hanede büyük D noktalı 0 gibi görünür, küçük d çizilir; ikinci hanede I tek dikey çizgidir. */
static const char DAYS_DE[7][3] = { "SO", "MO", "dI", "MI", "dO", "Fr", "SA" };

static void two(char *o, int v, int blankTens)
{
    v %= 100; if (v < 0) v = 0;
    o[0] = (v < 10 && blankTens) ? ' ' : (char) ('0' + v / 10);
    o[1] = (char) ('0' + v % 10);
}

static void put(char *o, const char *t) { while (*t) *o++ = *t++; }

void face_text(MainFace f, const FaceCtx *c, char out[11])
{
    for (int i = 0; i < 10; i++) out[i] = ' ';
    out[10] = 0;
    switch (f)
    {
    case FACE_SAAT: {
        const char *n = (c->lang == 2 ? DAYS_DE : c->lang == 1 ? DAYS_EN : DAYS_TR)[c->wd >= 0 && c->wd < 7 ? c->wd : 0];
        if (c->blank != 7) { out[0] = n[0]; out[1] = n[1]; }
        if (c->blank != 4) two(out + 2, c->d, 1);
        if (c->date)                                     /* ayarda tarih alanları: gün ay yıl */
        {
            if (c->blank != 4) two(out + 4, c->d, 0);
            if (c->blank != 5) two(out + 6, c->mo, 0);
            if (c->blank != 6) two(out + 8, c->y, 0);
        }
        else
        {
            if (c->blank != 1) two(out + 4, c->h12 ? face_hour12(c->h) : c->h, 1);
            if (c->blank != 2) two(out + 6, c->m, 0);
            if (c->blank != 3) two(out + 8, c->s, 0);
        }
        break; }
    case FACE_AL:
        out[0] = 'A'; out[1] = 'L';
        if (c->blank != 1) two(out + 4, c->al_h, 1);
        if (c->blank != 2) two(out + 6, c->al_m, 0);
        break;
    case FACE_ST:
        if (c->ge)
        {
            uint32_t sec = (c->cd_ms + 999u) / 1000u;    /* yukarı yuvarla: 0 ancak bitince görünür */
            out[0] = 'C'; out[1] = 'N';
            if (c->blank != 1) two(out + 4, (int) (sec / 3600u % 100u), 0);
            if (c->blank != 2) two(out + 6, (int) (sec / 60u % 60u), 0);
            if (c->blank != 3) two(out + 8, (int) (sec % 60u), 0);
        }
        else
        {
            uint32_t cs = c->sw_ms / 10u;
            out[0] = 'S'; out[1] = 'T';
            if (c->sw_laps > 0) two(out + 2, c->sw_laps, 1);
            two(out + 4, (int) (cs / 6000u % 60u), 1);   /* Casio gibi 60 dk'da başa döner; hane 7'yi çizemez */ two(out + 6, (int) (cs / 100u % 60u), 0); two(out + 8, (int) (cs % 100u), 0);
        }
        break;
    case FACE_00: {
        out[0] = '0'; out[1] = '0';
        out[3] = (char) ('0' + (c->page >= 1 && c->page <= 4 ? c->page : 1));
        if (c->page == 2)
        {
            int v = c->batt_mv; if (v < 0) v = 0; if (v > 9999) v = 9999;
            for (int i = 9; i >= 6; i--) { out[i] = (char) ('0' + v % 10); v /= 10; }
        }
        else if (c->page == 3) put(out + 4,    /* A ana satırın 1. ve 3. hanesinde çizilemez: ALL sağa yaslı */ c->sleep_mode == 1 ? "23-7" : c->sleep_mode == 2 ? "   ALL" : "nOSLEP");
        else if (c->page == 4)
        {
            int v = c->sleep_secs;                      /* 30, 60, 90 ya da 120: 4-6. haneler sağa yaslı sayı, 7-9. haneler SEC */
            if (v >= 100) out[4] = (char) ('0' + v / 100 % 10);
            two(out + 5, v % 100, v < 100);
            put(out + 7, "SEC");
        }
        else
        {
            put(out + 4, " d  --");                      /* kalan gün (pil defteri); bilinmiyorsa çizgi */
            int v = c->batt_days;
            if (v >= 0)
            {
                if (v > 999) v = 999;
                out[7] = v >= 100 ? (char) ('0' + v / 100) : ' ';
                out[8] = v >= 10 ? (char) ('0' + v / 10 % 10) : ' ';
                out[9] = (char) ('0' + v % 10);
            }
        }
        break; }
    case FACE_WA:
        out[0] = 'W'; out[1] = 'A';
        if (c->wa_part > 0) two(out + 2, c->wa_part, 1);
        for (int i = 0; i < 6 && c->wa && c->wa[i]; i++) out[4 + i] = c->wa[i];
        break;
    default: break;
    }
}

int face_hour12(int h) { h %= 12; return h ? h : 12; }

static int slen(const char *s) { int n = 0; while (s && s[n]) n++; return n; }
/* Ana satırın 1. ve 3. hanesi 7'yi çizemez (üst ve alt çizgi aynı elektrot). Numara sayfalara
   bölünürken, bir 7 o iki haneye denk gelecekse sayfa soldan boşlukla kaydırılır. Sayfa: numaranın
   from'dan başlayan parçası, pad boşluktan sonra. Sonraki sayfanın başlangıcını döndürür. */
static int wa_chunk(const char *s, int n, int from, int *pad)
{
    int p = 0;
    for (; p < 3; p++)
    {
        char c0 = p == 0 ? s[from] : ' ';
        char c2 = from + 2 - p < n ? s[from + 2 - p] : ' ';
        if (c0 != '7' && c2 != '7') break;
    }
    *pad = p;
    return from + 6 - p < n ? from + 6 - p : n;
}
int wa_pages(const char *number)
{
    int n = slen(number), pages = 2, pad;
    for (int at = 0; at < n; pages++) at = wa_chunk(number, n, at, &pad);
    return pages;
}
void wa_page(const char *number, int page, char out[7], int *part)
{
    const char *t = page == 1 ? " CHAt " : " LOSt ";
    int n = slen(number), at = 0, next = 0, pad = 0;
    for (int i = 0; i < 6; i++) out[i] = t[i];
    out[6] = 0;
    *part = 0;
    if (page < 2) return;
    for (int k = 2; k <= page; k++)
    {
        if (next >= n) return;                           /* olmayan sayfa: LOSt */
        at = next;
        next = wa_chunk(number, n, at, &pad);
    }
    *part = page - 1;
    for (int i = 0; i < 6; i++) out[i] = i >= pad && at + i - pad < next ? number[at + i - pad] : ' ';
}
int wa_number_ok(const char *s, int n)
{
    if (n < 1 || n > 36) return 0;
    for (int i = 0; i < n; i++)
        if (!((s[i] >= '0' && s[i] <= '9') || s[i] == '+' || s[i] == ' ' || s[i] == '-')) return 0;
    return 1;
}

int face_ticks(MainFace f) { return f == FACE_SAAT; }
int face_colon(MainFace f) { return f == FACE_SAAT || f == FACE_AL || f == FACE_ST; }
