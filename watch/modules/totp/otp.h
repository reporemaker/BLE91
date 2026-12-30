/* HMAC-SHA1 ve TOTP (RFC 2104, RFC 6238). Donanımdan bağımsızdır: Mac'te RFC vektörleriyle test edilir
   (make modules-test). */
#ifndef OTP_H
#define OTP_H
#include <stdint.h>

void hmac_sha1(const uint8_t *key, int klen, const uint8_t *msg, int mlen, uint8_t out[20]);
/* 30 saniyelik adımın 6 haneli kodu: utc, 1970'ten saniye (UTC). */
uint32_t totp6(const uint8_t *key, int klen, uint32_t utc);
#endif
