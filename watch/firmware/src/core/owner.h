/* Sahip kartı (dev19): saatin sahibinin adı soyadı, e-postası ve telefonu, kalıcı depoda (core/store.h). Saati bulan kişi
   hangi BLE91 uygulamasıyla bağlanırsa bağlansın ilk açılışta görsün diye her zaman eşleşmesiz okunur (açık komut 'O' '?',
   core/proto.c); yalnız eşleşmiş, oturumlu uygulama yazar ya da siler ('O' 'W', main.c ble_on_cmd). Alanların hepsi isteğe
   bağlıdır: yalnız ad, yalnız e-posta, yalnız telefon olabilir.

   Depo: üç ayrı kayıt, anahtar OWN_KEY0 + alan (0x0A ad, 0x0B e-posta, 0x0C telefon; main.c SK_* 1..9 ile 0x10 eşleşmeler
   arasında boş duran yer). Değer ham UTF-8 baytlardır, sonunda 0 yok. Boş değer kaydı siler. Sınırlar UTF-8 bayt olarak:
   ad 40, e-posta 60 (STORE_MAX), telefon 24. Geçerli değer: kesin UTF-8 (fazla uzun kodlama, vekil U+D800..DFFF,
   U+10FFFF üstü ve yarım dizi yok), '|' yok (cevap ayırıcısı), denetim karakteri yok (0x00..0x1F, 0x7F, C1 U+0080..U+009F),
   yön/biçim karakteri yok (U+200E, U+200F, U+202A..U+202E, U+2066..U+2069: okuyan tarafta yazıyı ters gösterebilir).
   Depoda en kötü durum (üçü de dolu) 48 + 64 + 32 = 144 bayt: çekirdek payına (core/modlimit.h MOD_KERNEL_RESERVE) dahil.
   Büyüten yazma, sayfada en az OWN_SPARE (64) bayt boş kalacaksa kabul edilir: eski saatte (dev18 havuzu 1536'ya kadar dolu) kart
   çekirdeğin güncelleme boşluğunu yiyip ayar, menü ve eşleşme yazmalarını düşürmesin. Silme ve büyümeyen değiştirme bu sınıra bakmaz.
   Var olan kayıt silinir ya da değişirse OwnerHw.changed çağrılır (main.c sıkıştırma ister: eski değer flash'ta kalmasın).
   Güncellemede (çekirdek bileti) korunur: depo silinmez. "Bütün cihazları unut" (bL CLEAr) dokunmaz: aidiyet eşleşme değildir.
   Resmi Ollee yazılımına dönüş depoyu da siler.

   Donanımdan bağımsızdır: depoya OwnerHw üzerinden erişir (main.c gerçek depoyu, testler benzetimi verir). */
#ifndef CORE_OWNER_H
#define CORE_OWNER_H
#include <stdint.h>

#define OWN_KEY0      0x0Au
#define OWN_FIELDS    3
#define OWN_NAME      0
#define OWN_MAIL      1
#define OWN_TEL       2
#define OWN_NAME_MAX  40
#define OWN_MAIL_MAX  60
#define OWN_TEL_MAX   24
/* "O|ad|e-posta|telefon" en çok 2 + 40 + 1 + 60 + 1 + 24 = 128 bayt (sonundaki 0 hariç): açık cevap tek bildirime (150),
   mühürlü çerçeve 128 + 21 = 149 bayt da tek bildirime sığar; cevap tamponları (ble_app.c 160) yeter. */
#define OWN_LINE_MAX  (2 + OWN_NAME_MAX + 1 + OWN_MAIL_MAX + 1 + OWN_TEL_MAX)
#define OWN_STORE_WORST 144u     /* üç kaydın depoda en çok kapladığı (core/store.c kayıt boyu) */
#define OWN_SPARE     64u        /* büyüten yazmadan sonra sayfada kalması gereken en az boş yer (en büyük kayıt) */

typedef struct {
    int (*get)(uint8_t key, void *buf, int max);           /* store_get: değerin boyu, yoksa -1 */
    int (*put)(uint8_t key, const void *data, int len);    /* store_put: 0 başarılı; len 0 siler */
    int (*fits)(uint8_t key, int len);                     /* store_fits: 1 sığar; silme her zaman 1 */
    uint32_t (*live)(void);                                /* store_live: canlı kayıtların toplam boyu */
    void (*changed)(void);                                 /* var olan kayıt silindi ya da değişti; NULL olabilir */
} OwnerHw;

int owner_max(int field);                                   /* alanın bayt sınırı; geçersiz alan -1 */
int owner_valid(int field, const uint8_t *v, int n);        /* 1: yazılabilir (n = 0 da geçerli: siler) */
/* 'O' '?' cevabı: "O|ad|e-posta|telefon" (boş alan boş; hiç veri yoksa "O|||"), sonunda 0. hw NULL (depo açılmadı) ise
   "O|||". Depodan okunan değer geçersizse (sınır dışı, bozuk UTF-8) o alan boş gösterilir. Cevap boyu; rmax < OWN_LINE_MAX + 1
   ise -1. */
int owner_line(const OwnerHw *hw, char *r, int rmax);
/* 'O' 'W' alan bayt…: b[0] 'O', b[1] 'W', b[2] alan (0 ad, 1 e-posta, 2 telefon), ardından değer (boş: alanı siler).
   Cevap r'ye (en çok 13 bayt + 0): "OK OW"; biçim, alan, sınır ya da karakter hatası "ERR OW"; depo yok, sığmıyor, büyüten
   yazmadan sonra OWN_SPARE kalmıyor ya da yazılamadı "ERR OW STORE" (silme her zaman sığar). Cevap boyu. Aynı değer zaten duruyorsa depo yazmaz (store_put). */
int owner_write(const OwnerHw *hw, const uint8_t *b, int n, char *r);
#endif
