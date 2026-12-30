#include "bthome.h"
#include "ccm.h"

int bthome_ad(const uint8_t key[16], const uint8_t mac[6], uint32_t counter, const uint8_t *objs, int n, uint8_t *out)
{
    uint8_t nonce[13], c[4] = { (uint8_t) counter, (uint8_t) (counter >> 8), (uint8_t) (counter >> 16), (uint8_t) (counter >> 24) };
    if (n < 1 || n > 8) return 0;
    for (int i = 0; i < 6; i++) nonce[i] = mac[i];
    nonce[6] = 0xD2; nonce[7] = 0xFC; nonce[8] = 0x41;
    for (int i = 0; i < 4; i++) nonce[9 + i] = c[i];
    int k = 0;
    out[k++] = (uint8_t) (1 + 2 + 1 + n + 4 + 4);
    out[k++] = 0x16; out[k++] = 0xD2; out[k++] = 0xFC; out[k++] = 0x41;
    for (int i = 0; i < n; i++) out[k + i] = objs[i];
    ccm_encrypt(key, nonce, 0, 0, out + k, n, out + k + n + 4, 4);
    k += n;
    for (int i = 0; i < 4; i++) out[k++] = c[i];
    return k + 4;
}
