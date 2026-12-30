/* SHA-256 (FIPS 180-4). Donanımdan bağımsızdır, Mac'te de test edilir. Modül görüntüsünün özeti için. */
#ifndef CORE_SHA256_H
#define CORE_SHA256_H
#include <stdint.h>
#include <stddef.h>

typedef struct { uint32_t h[8]; uint64_t len; uint8_t buf[64]; uint32_t n; } Sha256;
void sha256_init(Sha256 *s);
void sha256_add(Sha256 *s, const uint8_t *p, size_t n);
void sha256_done(Sha256 *s, uint8_t out[32]);
void sha256(uint8_t out[32], const uint8_t *p, size_t n);
#endif
