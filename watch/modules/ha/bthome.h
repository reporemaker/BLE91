/* BTHome v2 şifreli reklam verisi (bthome.io). Donanımdan bağımsızdır: Mac'te test edilir.
   AD yapısı: boy | 0x16 | D2 FC | 0x41 (şifreli, sürüm 2) | şifreli nesneler | sayaç (4, küçük uçlu) | MIC (4).
   Nonce: adres (yazıldığı sırayla, 6) | D2 FC | 0x41 | sayaç (4). AES-CCM, MIC 4 bayt, ek veri yok. */
#ifndef BTHOME_H
#define BTHOME_H
#include <stdint.h>

/* objs: düz nesneler (nesne kimliği + değer), en çok 8 bayt. out en az 14 + n bayt; yazılan boyu döner. */
int bthome_ad(const uint8_t key[16], const uint8_t mac[6], uint32_t counter, const uint8_t *objs, int n, uint8_t *out);
#endif
