/* Adım sayar (dev21): çipin gömülü adım sayacından (accel.c accel_steps, 16 bit) günün ve çekirdeğin toplam adımı. Donanımdan
   bağımsızdır, Mac'te test edilir (make firmware-test).

   Çekirdek sayacı dakikada bir (bir modül k->steps sorduysa sonraki 2 sn saniyede bir) okur ve steps_feed'e verir. Fark 16 bitte
   alınır (d = ham - önceki): sayacın sarması böylece doğru çıkar. Çip sıfırlandıysa (pil, accel_init'in yazılım sıfırlaması) ham
   düşer ve d çok büyük görünür: d, geçen süreye göre olabilecek en yüksek değerden (STEPS_RATE_MAX x saniye + 50) büyükse çip
   sıfırlanmış sayılır ve d = ham alınır. Her başarılı accel_init'ten sonra steps_chip_reset (önceki ham 0).

   Gün: yerel saatten (telefonun kurduğu) steps_day; 0 "saat kurulu değil" demektir. Her okumada fark önce eski güne eklenir, sonra
   gün değiştiyse (ileri ya da geri: seyahat, saat dilimi) bugün 0 olur; gece yarısını aşan en çok 1 dakikalık adım eski güne yazılır.
   Saat kurulu değilken gün değişmiş sayılmaz: son bilinen gün tutulur, saat kurulunca onunla karşılaştırılır. Hiç gün bilinmiyorsa
   (ilk açılış, kayıt yok) saat kurulunca o gün benimsenir, sayılan adımlar bugünde kalır.

   İki sayı: today (yerel gün) ve total (çekirdeğin saydığı bütün adımlar, 31 bit, sarılır). Modül oturumdaki adımı total farkından
   alır: gece yarısını aşan bir oturum bozulmaz. total azalırsa yedek yazmaçlar silinmiştir (pil ya da güncelleme).

   Saklama (main.c): RTC_BKP12R today, RTC_BKP13R total, RTC_BKP14R steps_bkp_word (işaret 0xA5 << 24 | bayraklar << 16 | gün),
   her okumada. Kalıcı depoda SK_STEPS (0x0D) kaydı steps_pack: [biçim 1][bayraklar][gün u16 LE][bugün u32 LE], yalnız bayrak
   değişince ve batt_keep(1) yerlerinde (güncelleme moduna geçmeden önce). */
#ifndef CORE_STEPS_H
#define CORE_STEPS_H
#include <stdint.h>

typedef struct { uint32_t today, total; uint16_t raw, day; uint8_t on, foreign; } Steps;
#define STEPS_REC       8                 /* SK_STEPS kaydı: biçim, bayraklar, gün u16, bugün u32 */
#define STEPS_FORMAT    1                 /* kaydın ilk baytı */
#define STEPS_RATE_MAX  5                 /* adım/sn: bundan hızlı artış çipin sıfırlanması sayılır (+50 pay) */
#define STEPS_SLACK     50u
#define STEPS_BKP_MAGIC 0xA5u             /* RTC_BKP14R'nin en üst baytı */
#define STEPS_MAX       0x7FFFFFFFu       /* today ve total 31 bit: KApi cevabı (int) hiç negatif olmaz */
#define STEPS_DAY_1970  10957u            /* 1970-01-01 ile 2000-01-01 arası gün (k_clock: steps_day - 1 + bu = 1970'ten gün) */
enum { STEPS_F_ON = 1, STEPS_F_FOREIGN = 2 };
#define STEPS_F_ALL     (STEPS_F_ON | STEPS_F_FOREIGN)
/* KApi.steps'in what değerleri: core/modapi.h MOD_STEPS_TODAY / MOD_STEPS_TOTAL ile aynı (0, 1) */
enum { STEPS_TODAY = 0, STEPS_TOTAL = 1 };

void     steps_init(Steps *s);                                          /* açık, yabancı okuyabilir, 0 */
void     steps_chip_reset(Steps *s);                                    /* accel_init başarılı: raw = 0 */
void     steps_feed(Steps *s, uint16_t raw, uint16_t day, uint32_t secs);   /* day 0: saat kurulu değil; secs: önceki okumadan beri */
int      steps_get(const Steps *s, int what, int open, int chip_ok);   /* KApi cevabı: değer ya da -1 (open: soran yabancı modül) */
int      steps_flags(const Steps *s);                                   /* STEPS_F_ON | STEPS_F_FOREIGN */
int      steps_set_flags(Steps *s, int flags);                          /* bilinmeyen bit varsa 0, s değişmez; yoksa 1 */
void     steps_pack(const Steps *s, uint8_t v[STEPS_REC]);
int      steps_unpack(Steps *s, const uint8_t *v, int n);               /* biçim ya da boy yanlışsa 0, s değişmez */
#define STEPS_STORE_COST 16u               /* SK_STEPS'in depoda kapladığı: 4 bayt başlık + 8 (core/store.c kayıt boyu) */
#define STEPS_SPARE      64u               /* yeni kayıttan sonra sayfada kalması gereken boş yer (en büyük kayıt, core/owner.h OWN_SPARE) */
/* SK_STEPS yazılsın mı. had: kayıt depoda var (aynı boy: yeniden yazma büyümez, her zaman 1); live: core/store.h store_live. Kayıt
   yoksa yazmadan sonra STEPS_SPARE kalmalı: dev21'den eski, modüllerce payın üstünde doldurulmuş saatte (dev18 havuzu 1536) çekirdeğin
   64 baytlık kayıtları (modül kaydı, eşleşme) yeniden yazılabilsin. Sığmazsa sayı yalnız yedek yazmaçta kalır. */
int      steps_rec_fits(int had, uint32_t live);
uint32_t steps_bkp_word(const Steps *s);                                /* RTC_BKP14R: 0xA5 << 24 | bayraklar << 16 | gün */
/* Yedek yazmaçlardan: işaret tutmazsa ya da bilinmeyen bayrak varsa 0, s değişmez. Tutarsa today, total, gün ve bayraklar
   (31 bite kırpılarak) alınır, 1. raw'a dokunmaz. */
int      steps_bkp_load(Steps *s, uint32_t today, uint32_t total, uint32_t word);
uint16_t steps_day(int y, int mo, int d);                               /* y tam yıl (2000..2099): 2000'den gün + 1; k_clock da kullanır */
#endif
