/* Saatte onay (Faz 3, sıra dev22'de değişti): yabancı modülün bileti 'Y' 'T'de doğrulanınca saat yazar parmak izini (biletteki
   yazar anahtarından) gösterir ve kısa A'yı bekler; görüntünün verisi ('Y' 'D', 'Y' 'F') ancak A'dan sonra kabul edilir
   (core/upgate.h). Kısa L ya da 30 sn veriden önce iptal eder: saate hiçbir görüntü gitmez.
   Ekran camda her çizildiğinde (açılışta ve eşleşme ekranının arkasından çıkınca; main.c show, lcd_commit'ten sonra) 1 sn
   tuş sayılmaz (approve_arm): o an başka bir iş için basılı olan A onaylamasın. Çizilmeden önce
   (approve_start'tan ilk approve_arm'a kadar) ve camdan gidince (approve_hide) hiçbir tuş sayılmaz (Düzeltme 1). Çizim
   anında basılı tuşları main.c ayrıca bozuk sayar (keys.spoiled), çünkü KE_A bırakışta gelir. Kısa A ancak basış anı (KE_A_DOWN, approve_key_down) bekleme bittikten
   sonraysa onaylar: beklemede başlayıp bekleme bitince bırakılan A onaylamaz. Süreler işaretli farkla karşılaştırılır: now
   armAt'tan gerideyse bekleme bitmemiş sayılır (32 bit taşmada da). 30 sn ilk açılıştan sayılır. Kısa L'den sonra 60 sn
   açık bilet kabul edilmez (approve_open_ok): telefon saati art arda onay ekranında tutamasın.
   Ekran: hane 0 '?', hane 3 sayfa ('1' / '2'), ana satır (hane 4-9) parmak izinin 6 karakteri; iki yarı 2 sn'de bir yer
   değiştirir. Donanımdan bağımsızdır, Mac'te test edilir. */
#ifndef CORE_APPROVE_H
#define CORE_APPROVE_H
#include <stdint.h>
#include "module.h"

#define APPROVE_TIMEOUT_MS 30000u
#define APPROVE_ARM_MS     1000u
#define APPROVE_PAGE_MS    2000u
#define APPROVE_COOL_MS    60000u
typedef enum { APPROVE_WAIT = 0, APPROVE_YES, APPROVE_NO } ApproveResult;
/* since: açılış (zaman aşımı, sayfa); armAt: ekranın camda son çizildiği an (1 sn bekleme); shown: şimdi camda; downOk: A'nın
   son basışı bekleme bittikten sonra başladı; cool/coolAt: son kısa L */
typedef struct { int active; uint32_t since, armAt; int shown; int downOk; int cool; uint32_t coolAt; char fp[MOD_FP_LEN + 1]; } Approve;

void approve_start(Approve *a, const char *fp, uint32_t now);    /* fp: MOD_FP_LEN karakter (kısaysa boşlukla tamamlanır) */
void approve_arm(Approve *a, uint32_t now);                     /* ekran camda çizildi: 1 sn bekleme baştan; etkin değilse yok */
void approve_hide(Approve *a);                                  /* ekran camdan gitti */
void approve_key_down(Approve *a, uint32_t now);                /* A basıldı (KE_A_DOWN): bekleme bittiyse bu basış onaylayabilir */
ApproveResult approve_key(Approve *a, int key, uint32_t now);   /* key: MOD_KEY_A (onaylar, basış anı uygunsa) / MOD_KEY_L; uzun
                                                                   basışlar ve başka değerler yok sayılır */
ApproveResult approve_tick(Approve *a, uint32_t now);           /* her turda çağrılır, onay etkin olmasa da: süre dolduysa
                                                                   APPROVE_NO ve kapanır; süresi dolmuş soğumayı siler */
void approve_text(const Approve *a, uint32_t now, char out[11]);
int approve_open_ok(Approve *a, uint32_t now);                  /* kısa L'den sonraki 60 sn'de 0; süre geçince bekleme silinir */
uint32_t approve_cool_left(const Approve *a, uint32_t now);    /* kısa L'den sonraki engelin kalan saniyesi (yukarı yuvarlanır,
                                                                  1..60); engel yoksa 0 (dev23, "ERR Y BUSY <sn>") */
#endif
