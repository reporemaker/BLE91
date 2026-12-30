#include "keys.h"

void keys_init(Keys *k, int bits_now)
{
    k->prev = (uint8_t) bits_now;
    k->longDone = 0;
    k->spoiled = (uint8_t) bits_now;
    k->comboDone = 0;
    k->comboAt = 0;
    for (int i = 0; i < 3; i++) k->downAt[i] = 0;
}

int keys_step(Keys *k, int bits, uint32_t now_ms, KeyEvent *out, int max)
{
    int n = 0;
    uint8_t b = (uint8_t) (bits & 7);
    uint8_t down = (uint8_t) (b & ~k->prev), up = (uint8_t) (k->prev & ~b);

    for (int i = 0; i < 3; i++)
        if (down & (1u << i)) { k->downAt[i] = now_ms; k->longDone &= (uint8_t) ~(1u << i); k->spoiled &= (uint8_t) ~(1u << i); }

    /* basış anı: yalnız tek başına basılan L ya da A (öbür tuş basılıyken gelen basış birlikte basıştır) */
    for (int i = 1; i < 3; i++)
        if ((down & (1u << i)) && b == (1u << i) && n < max) out[n++] = i == 1 ? KE_L_DOWN : KE_A_DOWN;

    /* M basılıyken L: sabit ışık. Önce L basıldıysa sayılmaz: L o an kendi işini yapmıştır */
    if ((down & KEY_LIGHT) && b == (KEY_MODE | KEY_LIGHT) && n < max) out[n++] = KE_M_L;

    /* iki tuş birlikte: hiçbiri kendi olayını üretmez */
    if (b & (b - 1)) k->spoiled |= b;

    /* L + A birlikte 5 sn: güncelleme modu */
    const uint8_t combo = KEY_LIGHT | KEY_ALARM;
    if ((b & combo) == combo)
    {
        if (!(k->prev & KEY_LIGHT) || !(k->prev & KEY_ALARM)) { k->comboAt = now_ms; k->comboDone = 0; }
        if (!k->comboDone && now_ms - k->comboAt >= KEY_UPDATE_MS)
        {
            k->comboDone = 1;
            if (n < max) out[n++] = KE_UPDATE;
        }
    }

    for (int i = 0; i < 3; i++)
    {
        uint8_t m = (uint8_t) (1u << i);
        if ((b & m) && !(k->spoiled & m) && !(k->longDone & m) && now_ms - k->downAt[i] >= KEY_LONG_MS)
        {
            k->longDone |= m;
            if (n < max) out[n++] = (KeyEvent) (KE_M_LONG + i);
        }
        if ((up & m) && !(k->spoiled & m) && !(k->longDone & m))
        {
            if (n < max) out[n++] = (KeyEvent) (KE_M + i);
        }
    }
    k->prev = b;
    return n;
}
