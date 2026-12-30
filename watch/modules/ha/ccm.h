/* AES-128 (FIPS-197) ve AES-CCM (RFC 3610). Donanımdan bağımsızdır: Mac'te vektörlerle test edilir. */
#ifndef CCM_H
#define CCM_H
#include <stdint.h>

void aes128(const uint8_t key[16], const uint8_t in[16], uint8_t out[16]);
/* Şifreler (yerinde) ve m baytlık doğrulama kodunu yazar. nonce 13 bayt (L = 2), aad olmayabilir (alen 0). */
void ccm_encrypt(const uint8_t key[16], const uint8_t nonce[13], const uint8_t *aad, int alen,
                 uint8_t *data, int len, uint8_t *mic, int m);
#endif
