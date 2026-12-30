/* HMAC-SHA256 (RFC 2104), HKDF-SHA256 (RFC 5869, en çok 64 bayt), sabit zamanlı karşılaştırma. Mac'te test edilir. */
#ifndef CORE_KDF_H
#define CORE_KDF_H
#include <stdint.h>
#include <stddef.h>
#include "sha256.h"
typedef struct { Sha256 in, out; } Hmac256;
void hmac256_init(Hmac256 *h, const uint8_t *key, size_t kn);
void hmac256_add(Hmac256 *h, const uint8_t *m, size_t n);
void hmac256_done(Hmac256 *h, uint8_t out[32]);
void hmac256(uint8_t out[32], const uint8_t *key, size_t kn, const uint8_t *m, size_t n);
int hkdf256(uint8_t *out, size_t L, const uint8_t *salt, size_t sn, const uint8_t *ikm, size_t in, const uint8_t *info, size_t infon);
int ct_eq(const uint8_t *a, const uint8_t *b, size_t n);
#endif
