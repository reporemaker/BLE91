/* Kalıcı depo: küçük anahtar-değer kayıtları, flash'ta. Pil çıkınca da güncellemede de kalır.
   Donanımdan bağımsızdır (flash'a StoreHw üzerinden erişir), Mac'te elektrik kesintisi benzetimiyle test edilir.

   İki sayfa: 0 = ev (kalıcı; güncelleme modunda silinmez), 1 = geçici (güncellemede silinebilir).
   Kayıtlar eve sırayla eklenir, bir anahtarın son kaydı geçerlidir. Ev dolunca canlı kayıtlar önce
   geçiciye, sonra silinmiş eve kopyalanır: her an en az bir sayfada tam ve onaylı bir kopya durur.
   Bir sayfa silinmeden önce onay işareti sıfırlanır: yarıda kalan silme, bozuk bir sayfayı geçerli
   gösteremez. Veri hiçbir zaman yalnız geçici sayfada bekletilmez. */
#ifndef CORE_STORE_H
#define CORE_STORE_H
#include <stdint.h>

#define STORE_PAGE 4096u
#define STORE_PG_HOME 0xBFu    /* flash sayfası (0x080BF000): ev */
#define STORE_PG_TEMP 0xBEu    /* flash sayfası (0x080BE000): geçici */
#define STORE_MAX  60          /* bir kaydın en büyük boyu */

typedef struct {
    const uint8_t *(*base)(int page);                              /* sayfanın okuma adresi */
    int (*erase)(int page);                                        /* 0 başarılı */
    /* Silinmiş 8 baytı yazar; off 8'in katı. Tek istisna: 8 baytın hepsi 0 ise dolu yerin üstüne de
       yazılabilir (STM32 buna izin verir; onay işaretini geçersiz kılmak için kullanılır). 0 başarılı */
    int (*prog)(int page, uint32_t off, const uint8_t dw[8]);
} StoreHw;

int store_init(const StoreHw *hw);                 /* açılışta: kur, gerekirse onar. 0 başarılı */
int store_get(uint8_t key, void *buf, int max);    /* değerin boyu; yoksa ya da sığmıyorsa -1 */
int store_put(uint8_t key, const void *data, int len);   /* aynı değer zaten duruyorsa yazmaz. 0 başarılı. len 0 siler: yer
                                                           yoksa anahtarı atlayan sıkıştırmayla, sayfa tam doluyken de */
/* key'e len bayt yazmak yer bakımından olur mu (store_put'un kararı, yazmadan): 1 olur. Silme (len 0) her zaman 1.
   Kurulumda yuvayı silmeden önce modül kaydının sığdığını denetlemek için (main.c 'Y' 'T', 'Y' 'F', mod_install). */
int store_fits(uint8_t key, int len);
int store_compact(void);                           /* test için: sıkıştırmayı zorla */
uint32_t store_used(void);                         /* ev sayfasında dolu bayt */
uint32_t store_live(void);                         /* canlı kayıtların sıkıştırmadan sonra kaplayacağı (onay dahil); kurulu değilse 0 */
uint32_t store_compactions(void);
int store_mounted(void);
/* Açılışta, store_init'ten önce: ev sayfasının bad_off'unda okunamayan (ECC) çift sözcük var. Altındaki tam
   kayıtlar geçiciye taşınır, geçici onaylanır, ev geçersiz kılınır. 0 başarılı; değilse ev silinmeli. */
int store_salvage(const StoreHw *hw, uint32_t bad_off);                           /* 0: kurulu değil (açılış onarır) */
#endif
