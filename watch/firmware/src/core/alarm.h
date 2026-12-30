/* Alarmlar, saat başı çan ve bip desenleri. Donanımdan bağımsızdır, Mac'te de test edilir.
   Altı alarm yeri vardır. 0. yer saatteki AL yüzünün alarmıdır (tuşlarla da kurulur); öbürlerini telefon yazar.
   Hepsi saatte durur ve telefonsuz çalar. */
#ifndef CORE_ALARM_H
#define CORE_ALARM_H
#include <stdint.h>

#define ALARM_SLOTS 6
#define AL_ON      0x80u        /* açık */
#define AL_USED    0x40u        /* yer dolu (0. yer hep dolu) */
#define AL_SNOOZE  0x08u        /* ertelenebilir */
#define AL_TUNE    0x03u        /* çalma ritmi: 0 klasik, 1 yavaş, 2 hızlı, 3 artan */
#define AL_OPTS    (AL_ON | AL_USED | AL_SNOOZE | AL_TUNE)
#define AL_DAILY   0x7Fu
#define SNOOZE_MS  300000u      /* 5 dk */
#define SNOOZE_MAX 3            /* bir alarm en çok bu kadar yeniden çalar */

/* days: bit 0 pazar … bit 6 cumartesi; 0 = tek sefer (çalınca kapanır) */
typedef struct { uint8_t h, m, days, opt; } AlarmSlot;
typedef struct { AlarmSlot s[ALARM_SLOTS]; uint8_t chime_on; } Alarm;

void     alarm_init(Alarm *a);                       /* 0. yer 07:00 her gün; hepsi ve çan kapalı */
int      alarm_on(const Alarm *a);                   /* 0. yer açık mı */
void     alarm_set_on(Alarm *a, int on);
int      alarm_any(const Alarm *a);                  /* herhangi biri açık mı (zil simgesi) */
void     alarm_cycle(Alarm *a);                      /* A: (alarm, çan) 10 -> 01 -> 11 -> 00 */
uint32_t alarm_pack(const Alarm *a);                 /* 0. yerin saati ve durumu + çan: yedek yazmaç ve depo */
int      alarm_unpack(Alarm *a, uint32_t v);         /* geçerliyse 1; 0. yerin günü ve ritmi değişmez */
#define ALARM_BYTES (4 * ALARM_SLOTS)
void     alarm_table(const Alarm *a, uint8_t out[ALARM_BYTES]);        /* bütün yerler: sa, dk, günler, seçenekler */
int      alarm_table_set(Alarm *a, const uint8_t in[ALARM_BYTES]);     /* hepsi geçerliyse yazar ve 1 döner */

typedef enum { RING_NONE = 0, RING_CHIME, RING_TEST, RING_TIMER, RING_ALARM } Ring;   /* büyük olan küçüğü keser */
/* Dakikada bir: şimdi ne çalar. wd 0 = pazar. Alarm çalıyorsa yeri *slot'a yazılır (aynı dakikada ilki). */
Ring alarm_minute(const Alarm *a, int h, int m, int wd, int *slot);
/* Çalan alarmlar (aynı dakikadakilerin hepsi) tek seferlikse kapatır; değiştiyse 1. */
int  alarm_fired(Alarm *a, int h, int m, int wd);
/* Kapalı AL / ST (kullanıcı kararı, dev18): yüz hiçbir menüde değilse onun sesi çalmaz. al_on / st_on: AL / ST iki menüden
   birinde mi. Alarm ve saat başı çan AL'ye, geri sayım bitişi ST'ye (CN onunla gelir) bağlıdır; telefonun ritim denemesi
   (RING_TEST) her zaman çalar. Ayarlar (alarm saatleri, açık/kapalı, çan) değişmez: AL menüye dönünce aynen çalışır. Çağıran
   Kapalı AL'de alarm_minute'u hiç çağırmaz (tek seferlik alarm kapanmasın), ertelemeyi durdurur. */
Ring ring_gate(Ring r, int al_on, int st_on);
/* Çalma başladıktan ms sonra: 1 ses var, 0 sessiz, -1 bitti. tune yalnız alarm ve denemede. */
int  ring_tone(Ring r, int tune, uint32_t ms);

/* Erteleme: L basılınca ya da kimse susturmayınca 5 dk sonra yeniden, en çok SNOOZE_MAX kez. */
typedef struct { uint8_t on, left, tune; uint32_t at; } Snooze;
void snooze_begin(Snooze *z, const AlarmSlot *s);    /* alarm kendi saatinde çaldı */
int  snooze_later(Snooze *z, uint32_t now_ms);       /* ertele; hakkı yoksa 0 */
void snooze_stop(Snooze *z);
int  snooze_due(Snooze *z, uint32_t now_ms);         /* vakti geldiyse bir kez 1 */

#endif
