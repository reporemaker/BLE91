/* X25519 (RFC 7748). Donanımdan bağımsız, Mac'te test edilir. tick: uzun hesapta ara ara (watchdog), NULL olabilir.
   Sonuç 32 baytın hepsi sıfırsa (düşük mertebeli karşı anahtar) 0 döner: çağıran anahtarı reddetmeli. */
#ifndef CORE_X25519_H
#define CORE_X25519_H
#include <stdint.h>
int x25519(uint8_t out[32], const uint8_t sk[32], const uint8_t pk[32], void (*tick)(void));
int x25519_base(uint8_t out[32], const uint8_t sk[32], void (*tick)(void));
#endif
