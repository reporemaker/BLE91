/* ChaCha20-Poly1305 (RFC 8439). Donanımdan bağımsız, sabit zamanlı, Mac'te test edilir. */
#ifndef CORE_AEAD_H
#define CORE_AEAD_H
#include <stdint.h>
#include <stddef.h>
#define AEAD_MAX 600
void chacha20_block(uint8_t out[64], const uint8_t key[32], uint32_t counter, const uint8_t nonce[12]);
void chacha20_xor(uint8_t *buf, size_t n, const uint8_t key[32], uint32_t counter, const uint8_t nonce[12]);
void poly1305(uint8_t tag[16], const uint8_t *m, size_t n, const uint8_t key[32]);
int aead_seal(uint8_t *ct, uint8_t tag[16], const uint8_t *pt, size_t n, const uint8_t *aad, size_t an, const uint8_t key[32], const uint8_t nonce[12]);
int aead_open(uint8_t *pt, const uint8_t *ct, size_t n, const uint8_t tag[16], const uint8_t *aad, size_t an, const uint8_t key[32], const uint8_t nonce[12]);
#endif
