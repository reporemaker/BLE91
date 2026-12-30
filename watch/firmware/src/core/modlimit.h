/* Modüllerin depo payı (dev18, bütün modüller) ve yabancı modüllerin flash yazma sınırı (Faz 3). Donanımdan bağımsızdır, Mac'te
   test edilir.

   Depo tek 4 KB sayfa (core/store.h). Maliyet core/store.c'deki kayıt boyudur (4 bayt başlık + veri, 8'in katı). Çekirdeğin en
   kötü durumu (onay 8 + ayarlar 184 (adım sayar 16 dahil) + 4 telefon 192 + 32 yazı düzeltmesi 1024 + 16 modül kaydı 1024 + sahip
   kartı 144) 2576 bayttır; en büyük güncelleme için 64 bayt boşlukla çekirdek payı MOD_KERNEL_RESERVE = 2640. Bütün modüllerin
   (bizim + yabancı) anahtarlarına toplam MOD_POOL_ALL = 1408 bayt (22 x 64) kalır (48 bayt pay): modüller ne yazarsa yazsın çekirdeğin yazmaları
   (menü, telefon eşleşmesi, modül kaydı, sahip kartı, adım sayar) sığar. Boş yer 64 baytın altına inmediği için sıkıştırma sık olmaz, ama
   sınırsız da değildir: bizim modüllerde yazma sıklığı sınırı yok (kovalar yalnız yabancıda), sayfa 64 bayt boşluğa kadar
   dolarsa her ~64 baytlık yazma bir sıkıştırma (2 sayfa silme) isteyebilir (stres notu B1/B9; saatte ölçülmedi).
   dev19: sahip kartı (core/owner.h, 144 bayt) için pay 2480'den 2624'e çıktı, havuz 1536'dan 1408'e indi (pay 80'den 64'e).
   dev21: adım sayarın kaydı (main.c SK_STEPS 0x0D, 8 bayt, depoda 16) için pay 2624'ten 2640'a çıktı, havuz 1408 kaldı (sayfadaki
   pay 64'ten 48'e: 2640 + 1408 = 4048). Modül başına sınır bizim modüllerde
   (ROM1 bileti, 41/45 baytlık kayıt) MOD_QUOTA_OURS = 448 (7 x 64), yabancıda MOD_QUOTA_EACH = 256; yabancıların alt toplamı
   MOD_QUOTA_ALL = 768. Sınır aşılınca k_set -1 döner, modül suçlanmaz. Çekirdeğin kendi yazmaları paydan etkilenmez. Eski saatte
   sınırdan büyük veri varsa silinmez: büyümeyen yazma (aynı ya da daha küçük kayıt) geçer, büyüten reddedilir.

   Yazma sınırı (yalnız yabancı) iki jeton kovasıdır, ikisi de 10 dakikada bir hak doldurur: modül başına 8 art arda, bütün
   yabancılar birlikte 16 art arda. Modül kendi kovası boşken yazmaya kalkarsa kötüye kullanımdır, çekirdek onu suçlayıp kapatır
   (main.c k_set). Ortak kova boşsa yazma yalnız reddedilir (-1): suç başka bir modülün olabilir. Aynı değeri yeniden yazmak
   flash'a dokunmaz, sayılmaz. Kovalar RAM'dedir, yeniden başlayınca dolar.

   dev21 (Faz 8): yabancı modül 6. anahtarına (MOD_KEY_SETTINGS) yazamaz, yalnız okur (mod_key_writable); o anahtara uygulama
   'Y' 'S' ile yazar. 'Y' 'S'nin kendi kovası vardır (yuva başına, MOD_CFG_CAP art arda, MOD_CFG_PERIOD_MS'de bir hak): yazma
   kovasıyla aynı işlevler (ModBucket, mod_bucket_take), ayrı durum (main.c). Modülün kendi yazma kovasından düşmez; kotadan ve
   havuzdan düşer.

   Zaman farkı (now - at) taşmaya dayanıklıdır; kova için işaretsiz bırakıldı, çünkü uzun boşta kalan kova (> 24,8 gün) dolmalıdır. */
#ifndef CORE_MODLIMIT_H
#define CORE_MODLIMIT_H
#include <stdint.h>
#include "modapi.h"

#define MOD_KERNEL_RESERVE    2640u          /* çekirdek payı: en kötü durum 2576 (sahip kartı 144, adım sayar 16 dahil) + 64 boşluk */
#define MOD_POOL_ALL          1408u          /* bütün modüllerin anahtarları birlikte (22 x 64) */
#define MOD_QUOTA_OURS        448u           /* bizim modül başına (7 x 64) */
#define MOD_QUOTA_EACH        256u           /* yabancı modül başına */
#define MOD_QUOTA_ALL         768u           /* yabancıların alt toplamı */
#define MOD_SET_CAP           8u
#define MOD_SET_PERIOD_MS     600000u
#define MOD_SETALL_CAP        16u
#define MOD_SETALL_PERIOD_MS  600000u
#define MOD_CFG_CAP           8u             /* 'Y' 'S' (dev21): yuva başına art arda */
#define MOD_CFG_PERIOD_MS     600000u        /* 'Y' 'S': 10 dakikada bir hak */

uint32_t mod_store_cost(int n);                                  /* n baytlık kaydın depoda kapladığı; n <= 0: 0 (kayıt yok) */
/* own[k]: modülün k. anahtarının şimdiki boyu (yoksa 0); others: öteki yabancı modüllerin toplam maliyeti. key'e n bayt
   yazılınca modül ve toplam kota tutuyor mu. n = 0 (silme) her zaman 1. */
int mod_quota_ok(const int own[MOD_KEYS], int key, int n, uint32_t others);
/* Bütün modüller için pay kararı (main.c k_set). own[k]: modülün k. anahtarının şimdiki boyu; open: yabancı modül mü;
   others_open: öteki yabancıların toplam maliyeti (open = 0'da bakılmaz); others_all: öteki bütün modüllerin toplam maliyeti.
   key'e n bayt yazılınca modül sınırı (448 / 256), yabancı alt toplamı (768) ve havuz (1408) tutuyorsa 1. n = 0 (silme) her
   zaman 1. Kaydı büyütmeyen yazma (maliyet <= şimdiki) da her zaman 1: eski saatteki sınırdan büyük veri güncellenebilir,
   yalnız büyüyemez. */
int mod_pool_ok(const int own[MOD_KEYS], int key, int n, int open, uint32_t others_open, uint32_t others_all);
/* Yabancı modül (53 baytlık kayıt) Bluetooth yayını yapamaz (dev20, main.c k_adv). open: modOpen[yuva] (yabancıda 1). Döner: bizim modülde 1, yabancıda 0. */
int mod_adv_ok(int open);
/* Modül bu anahtara k_set ile yazabilir mi (dev21, main.c k_set). open: modOpen[yuva] (yabancıda sıfır değil). Yabancıda
   MOD_KEY_SETTINGS 0 (yalnız okunur), başka her anahtar 1; bizim modülde 0..MOD_KEYS-1 hep 1; aralık dışı anahtar 0. */
int mod_key_writable(int open, int key);
typedef struct { uint32_t at, tokens; int init; } ModBucket;     /* { 0 } ile başlar: ilk çağrıda dolu */
/* Hak varsa birini harcar, 1 döner; yoksa 0. Her period ms'de bir hak, en çok cap. now: 32 bit ms; sayaç taşsa da doğru, boşta kalma süresi 49,7 güne (2^32 ms) kadar doğru. Daha uzunda yalnız eksik dolar, cap'i asla aşmaz. now sürekli artan çalışma süresi olmalı. */
int mod_bucket_take(ModBucket *b, uint32_t now, uint32_t cap, uint32_t period);
/* Yabancı modülün k_set kararı (main.c yalnız uygular). same: yazılacak değer depodakiyle aynı; quota_ok: mod_quota_ok sonucu.
   Sıra: aynı değer -> SAME (yazılmaz, 0 döner, hak harcanmaz); kota dolu -> REFUSE (-1, suç yok); modülün kendi kovası boş
   -> BLAME (Fault_Handler); ortak kova boş -> REFUSE; yoksa ALLOW (yazılır). Kovalara yalnız gerektiğinde dokunur. Hak yalnız iki kovada da
   varsa ikisinden birden harcanır: ortak kova boşken modülün kendi hakkı yanmaz, başkasının yazmaları yüzünden suçlanmaz. */
typedef enum { MOD_SET_ALLOW = 0, MOD_SET_SAME, MOD_SET_REFUSE, MOD_SET_BLAME } ModSetVerdict;
ModSetVerdict mod_set_verdict(int same, int quota_ok, ModBucket *own, ModBucket *all, uint32_t now);
/* k_set'in bütün kararı (dev21, main.c yalnız uygular). open: modOpen[yuva]; quota_ok: mod_pool_ok sonucu. Sıra: önce kilit
   (mod_key_writable 0 ise REFUSE: kovalara, kotaya dokunulmaz, suç yok; aynı değer de reddedilir); yabancıda mod_set_verdict;
   bizim modülde kova yok: aynı -> SAME, kota dolu -> REFUSE, yoksa ALLOW. */
ModSetVerdict mod_kset_verdict(int open, int key, int same, int quota_ok, ModBucket *own, ModBucket *all, uint32_t now);
/* 'Y' 'S' kararı (dev21, main.c yalnız uygular). foreign: yuva geçerli, kaydı yabancı (53 bayt) ve modül çalışıyor ya da
   durmuş (bozuk değil), komut da şimdi serbest (mod_cmd_allowed); n: değer boyu; same: depodakiyle aynı (olmayan anahtarı
   silmek de aynı); room: mod_quota_ok ve mod_pool_ok (6. anahtar, yabancı); cfg: yuvanın ayar kovası.
   Sıra: yabancı değil -> BAD; boy 0..60 dışı -> BAD; aynı -> SAME (kovaya, depoya dokunulmaz); ayar kovası boş -> BUSY (kimse
   suçlanmaz); pay yetmez -> FULL; yoksa bir hak harcanır, WRITE. Hak yalnız gerçekten yazılacaksa harcanır (FULL harcamaz).
   Modülün kendi yazma kovası (k_set) burada yoktur: ayarı uygulama yazar, modül değil. */
typedef enum { MOD_YS_WRITE = 0, MOD_YS_SAME, MOD_YS_BAD, MOD_YS_BUSY, MOD_YS_FULL } ModYsVerdict;
ModYsVerdict mod_ys_verdict(int foreign, int n, int same, int room, ModBucket *cfg, uint32_t now);
/* Kararın cevabı: "OK YS", "OK YS =", "ERR YS", "ERR YS BUSY", "ERR YS FULL". Depo hatası ayrıca mod_error(MOD_STORE_DOWN). */
const char *mod_ys_reply(ModYsVerdict v);
#endif
