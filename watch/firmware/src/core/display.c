/*
 * Segment haritası ve yazı tipi.
 *
 * Harita (hangi hanenin hangi segmenti hangi COM / SEG bitinde) resmi firmware 00.01.11'deki
 * tablodan okundu; biçimi Sensor Watch'ınkiyle aynı: hane başına 8 bayt, a..h sırasıyla,
 * (com << 6) | seg, com == 3 "bu segment yok". SEG, LCD_RAM'deki bit numarasıdır.
 * Yazı tipi ve haneye göre karakter değişimleri bizim plan sayfamızdaki motorla aynı
 * (casio/seu.html: CH, remap, segsFor); tablo oradan üretildi.
 *
 * Haneye özel durumlar:
 *   0   8 segment: h ortadaki dikey çizgi (M, W, T gibi harfler için)
 *   1   b ile c, e ile f aynı elektrot
 *   2   a, d ve g aynı elektrot; f yok
 *   4,6 a ile d aynı elektrot: yalnız biri gerekiyorsa ikisi de kapatılır
 *
 * DURUM: 64 parçalık harita saatte "MO19123456" yazısıyla doğrulandı. Simgeler saatte tek tek
 * yakılarak belirlendi. İki noktadan hangisinin hane 0'a, hangisinin hane 1'e ait olduğu
 * doğrulanmadı: komşu SEG numaralarından çıkarıldı (0/8 hane 0'ın, 0/29 hane 1'in yanında).
 */
#include "display.h"

#define X 0xC0   /* segment yok */
#define P(com, seg) ((uint8_t) ((com) << 6 | (seg)))
static const uint8_t MAP[DISP_POSITIONS][8] = {
    /*        a         b         c         d         e         f         g         h   */
    { P(0,30), P(1,30), P(2,30), P(2, 8), P(2, 7), P(0, 7), P(1, 8), P(1, 7) },
    { P(0,28), P(1,28), P(1,28), P(2,28), P(1,29), P(1,29), P(2,29), X       },
    { P(1,24), P(0,24), P(2,24), P(1,24), P(0,17), X,       P(1,24), X       },
    { P(0,14), P(1,14), P(2,14), P(2,13), P(2,15), P(0,15), P(1,15), X       },
    { P(1,18), P(2,19), P(0,19), P(1,18), P(0,18), P(2,18), P(1,19), X       },
    { P(2,20), P(2, 2), P(1, 2), P(0, 2), P(0,20), P(1,21), P(1,20), X       },
    { P(0, 5), P(2, 3), P(0, 3), P(0, 5), P(1, 5), P(2, 5), P(1, 3), X       },
    { P(2,22), P(2,17), P(0,22), P(0, 4), P(1, 4), P(2, 4), P(1,22), X       },
    { P(2,23), P(2,10), P(0,11), P(0,10), P(0,23), P(1,23), P(1,10), X       },
    { P(2,11), P(2,12), P(1,13), P(0,13), P(0,12), P(1,11), P(1,12), X       },
};

/* 24 SEG x 3 COM = 72 parçanın tabloda olmayan 8'i: nokta, zil, iki nokta, 24H, LAP, ses, PM, nokta */
const uint8_t disp_extra[DISP_EXTRA_COUNT] = {
    P(0, 8), P(0, 9), P(1, 9), P(2, 9), P(1,17), P(0,21), P(2,21), P(0,29),
};
static const uint8_t IND[IND_COUNT] = { P(0, 9), P(1, 9), P(2, 9), P(1,17), P(0,21), P(2,21) };
static const uint8_t DOT[2] = { P(0, 8), P(0,29) };      /* hane 0 ve hane 1'in noktası */

void disp_ind(DispInd i, int on, DispSet set)
{
    if ((int) i >= 0 && i < IND_COUNT) set(IND[i] >> 6, IND[i] & 0x3F, on ? 1 : 0);
}

/* B, D ve @ noktasız 8, 0 ve 8'den ayırt edilemez. */
static int dot(int pos, char c)
{
    (void) pos;
    return c == 'B' || c == 'D' || c == '@';
}

/* 0x20..0x7E; bit0 = a ... bit6 = g, bit7 = h */
static const uint8_t FONT[95] = {
    0x00, 0x60, 0x22, 0x63, 0x2D, 0x00, 0x44, 0x20,   /*  !"#$%&' */
    0x39, 0x0F, 0xC0, 0x70, 0x04, 0x40, 0x40, 0x12,   /* ()*+,-./ */
    0x3F, 0x06, 0x5B, 0x4F, 0x66, 0x6D, 0x7D, 0x07,   /* 01234567 */
    0x7F, 0x6F, 0x00, 0x00, 0x58, 0x48, 0x4C, 0x53,   /* 89:;<=>? */
    0xFF, 0x77, 0x7F, 0x39, 0x3F, 0x79, 0x71, 0x3D,   /* @ABCDEFG */
    0x76, 0x89, 0x1E, 0x75, 0x38, 0xB7, 0x37, 0x3F,   /* HIJKLMNO */
    0x73, 0x67, 0xF7, 0x6D, 0x81, 0x3E, 0x3E, 0xBE,   /* PQRSTUVW */
    0x7E, 0x6E, 0x1B, 0x39, 0x24, 0x0F, 0x23, 0x08,   /* XYZ[\\]^_ */
    0x02, 0x5F, 0x7C, 0x58, 0x5E, 0x7B, 0x71, 0x6F,   /* `abcdefg */
    0x74, 0x10, 0x42, 0x75, 0x30, 0xB7, 0x54, 0x5C,   /* hijklmno */
    0x73, 0x67, 0x50, 0x6D, 0x78, 0x62, 0x1C, 0xBE,   /* pqrstuvw */
    0x7E, 0x6E, 0x1B, 0x3C, 0x36, 0x1E, 0x01,   /* xyz{|}~ */
};

static char swap(char c, const char *pairs)              /* "kaynak hedef kaynak hedef ..." */
{
    for (; pairs[0]; pairs += 2) if (pairs[0] == c) return pairs[1];
    return c;
}

static char remap(int p, char c)
{
    if (p == 4 || p == 6) c = swap(c, "7&AaoOL!MnmnNncCJjvuVuUuWuwu");
    else if (c == 'u') c = 'v';
    else if (c == 'j') c = 'J';
    if (p > 1) { if (c == 'T') c = 't'; else if (c == 'I') c = 'l'; }
    /* Hane 1 (b ile c, e ile f bağlı): I tek dikey; R büyük yazılırsa A ile aynı çizgileri yakar ("FA"), T orta
       dikey ister: ikisi de küçük çizilir (r üst kollu dikey, t). */
    if (p == 1) c = swap(c, "aAoOilIlnNRrTtdDvUVUuUbBcCpAPA");
    else if (c == 'R') c = 'r';
    return c;
}

uint8_t disp_segments(int pos, char c)
{
    if (pos < 0 || pos >= DISP_POSITIONS) return 0;
    c = remap(pos, c);
    uint8_t s = (c >= 0x20 && c <= 0x7E) ? FONT[c - 0x20] : 0;
    if (pos > 0) s &= 0x7F;                               /* h yalnız hane 0'da bir segment */
    if (pos == 1 && c == 'r') s = 0x31;                   /* r: üst çizgi + sol dikey (Γ); e ile g sol dikeyle + gibi okunur */
    if ((pos == 4 || pos == 6) && ((s & 1) != ((s >> 3) & 1))) s &= (uint8_t) ~0x09;
    return s;
}

void disp_char(int pos, char c, DispSet set)
{
    if (pos < 0 || pos >= DISP_POSITIONS) return;
    uint8_t s = disp_segments(pos, c);
    if (pos < 2) set(DOT[pos] >> 6, DOT[pos] & 0x3F, dot(pos, remap(pos, c)));
    for (int i = 0; i < 8; i++) if (MAP[pos][i] != X) set(MAP[pos][i] >> 6, MAP[pos][i] & 0x3F, 0);
    for (int i = 0; i < 8; i++) if (MAP[pos][i] != X && (s & (1u << i))) set(MAP[pos][i] >> 6, MAP[pos][i] & 0x3F, 1);
}

/* Hanenin çizgilerini doğrudan yakar (uygulamanın segment düzenleyicisi): önce hanenin bütün telleri söner,
   sonra istenen çizgilerin telleri yanar. Aynı teldeki iki çizgiden biri istense tel yanar, ikisi birlikte. */
void disp_mask(int pos, uint16_t m, DispSet set)
{
    if (pos < 0 || pos >= DISP_POSITIONS) return;
    for (int i = 0; i < 8; i++) if (MAP[pos][i] != X) set(MAP[pos][i] >> 6, MAP[pos][i] & 0x3F, 0);
    if (pos < 2) set(DOT[pos] >> 6, DOT[pos] & 0x3F, (m >> 8) & 1);
    for (int i = 0; i < 8; i++) if (MAP[pos][i] != X && (m & (1u << i))) set(MAP[pos][i] >> 6, MAP[pos][i] & 0x3F, 1);
}

void disp_text(const char *ten, DispSet set)
{
    int end = 0;
    for (int p = 0; p < DISP_POSITIONS; p++)
    {
        if (!end && !ten[p]) end = 1;
        disp_char(p, end ? ' ' : ten[p], set);
    }
}
