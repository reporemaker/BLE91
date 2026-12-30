/* Derleyicinin atamayacağı silme: volatile yazma. Gizli anahtar, ara değer ve nonce tutan yerel diziler için. */
#ifndef CORE_WIPE_H
#define CORE_WIPE_H
#include <stdint.h>
#include <stddef.h>
static inline void wipe_bytes(void *v, size_t n) { volatile uint8_t *p = (volatile uint8_t *) v; while (n--) *p++ = 0; }
#endif
