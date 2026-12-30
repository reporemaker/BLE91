/* Eşleşmiş cihaz kayıtları (plan "Kayıtlar (F9)"): kalıcı depoda (core/store.h) anahtar 0x10..0x13, en çok 4 cihaz.
   Kayıt 44 bayt: ID(8) + K(32) + sıra u32 küçük uçlu. Yeni kayda en büyük mevcut sıra + 1 verilir; dört yuva doluysa
   en düşük sıralının yerine yazılır. Başka uzunluktaki kayıt boş yuva sayılır. K depoda şifresiz durur (F10).
   Donanımdan bağımsız: Mac'te depo benzetimiyle test edilir (make firmware-test). */
#ifndef CORE_PEERS_H
#define CORE_PEERS_H
#include <stdint.h>

#define PEER_KEY0  0x10u
#define PEER_SLOTS 4
#define PEER_REC   44

/* Saf seçim: yazılacak yuva. İlk boş yuva; hepsi doluysa en düşük sıralı (eşitse küçük numaralı). */
int peer_pick(const uint8_t used[PEER_SLOTS], const uint32_t seq[PEER_SLOTS]);
/* Dört yuva doluysa yeni eşleşmenin yerine yazacağı yuva (0..3; ekranda 1..4), değilse -1. peer_add aynı yuvayı seçer. */
int peer_replace_slot(void);
int peer_count(void);                                          /* dolu yuva sayısı */
int peer_find(const uint8_t id[8], uint8_t key[32]);           /* ProtoHw.peer_find: 1 bulundu; 0: key'e dokunulmadı */
int peer_add(const uint8_t id[8], const uint8_t key[32]);      /* ProtoHw.peer_add: 1 yazıldı */
int peer_forget(const uint8_t id[8]);                          /* K X: yalnız bu ID'li kayıt silinir. 1: artık yok */
int peer_forget_all(void);                                     /* bütün cihazları unut: 0x10..0x13. 1: hepsi silindi */
#endif
