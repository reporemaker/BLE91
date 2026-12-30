/* Ed25519 imza doğrulama (yalnız doğrulama) ve SHA-512. Donanımdan bağımsızdır, Mac'te de test edilir. */
#ifndef CORE_ED25519_H
#define CORE_ED25519_H
#include <stdint.h>
#include <stddef.h>

void sha512(uint8_t out[64], const uint8_t *msg, size_t n);
/* İmza tutuyorsa 1. Mesaj en çok ED_MSG_MAX bayt. tick, uzun hesap sırasında ara ara çağrılır
   (watchdog beslemek için); NULL olabilir. Saatte 1-3 saniye sürer. */
#define ED_MSG_MAX 128
int ed25519_verify(const uint8_t sig[64], const uint8_t *msg, size_t n, const uint8_t pk[32], void (*tick)(void));
/* Açık anahtar çözülebiliyor ve küçük mertebeli değilse 1 (8·A özdeşlik değil). Küçük mertebeli anahtarla herkes her mesaja
   geçerli imza üretebilir: yazar anahtarı olarak kabul edilmez (core/module.c mod_ticket_open_check). */
int ed25519_pk_ok(const uint8_t pk[32]);
#endif
