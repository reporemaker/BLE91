/* Pil defteri: tüketimi sayarak kalan yüzdeyi ve kalan günü tahmin eder. Donanıma dokunmaz.
 *
 * Neden gerilimden değil: CR20xx (lityum-mangan) pilin gerilimi ömrünün büyük bölümünde neredeyse
 * sabittir (2,9-3,0 V) ve ancak sona yakın düşer. Gerilim yalnız iki uçta bilgi verir: yeni pil
 * (3,0 V ve üstü) ve bitmek üzere olan pil (2,6 V altı). Arada yüzde ancak tüketim sayılarak bulunur.
 *
 * Nasıl: her saniye, saatin o anki durumuna göre çekilen akım toplanır (µA·s). Defter RTC yedek
 * yazmaçlarında durur ve pil çıkınca silinir. Güncelleme moduna geçiş de o yazmaçları siler
 * (startup.c, ota_handback); bu yüzden defter geçişten hemen önce ve günde bir kalıcı depoya
 * kopyalanır. Açılışta yazmaçlar boşsa: saat yeniden başlatmayla açıldıysa depodaki defter sürer
 * (güncelleme); pil takılarak açıldıysa ve gerilim yeni pil gibi değilse yine sürer (aynı pil
 * çıkarılıp takılmış); yoksa yeni pil sayılır ve defter sıfırlanır. İlk bir saatte dinlenmiş gerilimden başlangıç yüzdesi alınır
 * (kullanılmış pil takıldıysa). Gerilim 2,5 V'un altına düşerse tahmin 1 günle sınırlanır.
 *
 * Kalan gün, ömür ortalamasına değil son günlerin ortalamasına bölünür (kullanıcı isteği, 19 Aralık
 * 2026: geliştirme dönemindeki yoğun kullanım tahmini kalıcı olarak bozmasın). dev23'ten beri (kullanıcı kararı,
 * 25 Aralık 2026) 4 tam gün sayıldıysa ortalama son 4 tam günün düz ortalamasıdır; bitmemiş gün girmez. Daha az gün
 * varsa eski yol: her 24 saatte ortalama yarı yarıya yenilenir ve bugünün kalanı eski düzende geçecek sayılır.
 *
 * Akım değerleri ve kapasite ÖLÇÜLMEDİ, veri sayfalarından ve benzer devrelerden tahmindir.
 * Düzeltme: biten bir pilin defteri kalıcı depoda durur; yeni pil takılınca, eski pil tam doluyken
 * başlamış ve boşalarak bitmişse, sayılan toplam yeni kapasite olarak öğrenilir (batt_learn).
 */
#ifndef BATTERY_H
#define BATTERY_H
#include <stdint.h>

#define BATT_UAS_PER_MAH 3600000u
#define BATT_CAP_DEFAULT (75u * BATT_UAS_PER_MAH)   /* CR2016: 90 mAh anma, darbeli yükte kullanılabilir ~75 mAh (tahmin) */
#define BATT_RATE_DEFAULT 20u                       /* µA: ilk gün, kendi ortalaması oluşana kadar (telefon bağlı ve boşta, vuruş algılama açık) */
#define BATT_OTA_COST (BATT_UAS_PER_MAH / 10u)      /* bir güncellemenin payı: 0,1 mAh (bootloader ~30 sn uyanık + radyo + silme; tahmin) */
#define BATT_HIST 4u                                /* kalan gün bunların düz ortalamasından (dev23): son tam günler */

enum {
    BP_ACCEL = 1, BP_ADV_FAST = 2, BP_ADV_SLOW = 4, BP_CONN = 8,
    BP_LED = 16, BP_RING = 32, BP_AWAKE = 64, BP_ADV_SLOWER = 128, BP_CONN_FAST = 256,
    BP_STEPS = 512                                  /* adım sayar açık ve çip kurulu (dev21) */
};

typedef struct {
    uint32_t used;      /* µA·s: başlangıç tahmini dahil */
    uint32_t secs;      /* defterin saydığı süre */
    uint32_t seed;      /* µA·s: takıldığında eksik sayılan kısım (gerilimden) */
    uint32_t cap;       /* µA·s */
    uint8_t seeded;
    uint32_t rate;      /* µA: son günlerin ortalaması (her gün yarı yarıya yenilenir); 0 = henüz yok */
    uint32_t dayUsed;   /* µA·s: içinde bulunulan 24 saatte sayılan */
    uint32_t daySecs;
    uint16_t hist[BATT_HIST];   /* µA: son tam günlerin ortalamaları, [0] en yenisi; 0 = o gün yok (dev23). dayUsed 32 bit
                                   olduğu için bir gün en çok 49710 µA olabilir: 16 bite sığar */
} Batt;

void     batt_new(Batt *b, uint32_t cap);
uint32_t batt_current(int flags);                   /* µA */
void     batt_tick(Batt *b, int flags);             /* saniyede bir */
void     batt_seed(Batt *b, int pct);               /* dinlenmiş gerilimin yüzdesi; yalnız ilk saatte etkili */
int      batt_pct(const Batt *b);                   /* 0..100 */
int      batt_days(const Batt *b, int mv);          /* 0..999; başlangıç alınmadıysa -1 */
uint32_t batt_rate(const Batt *b);                  /* µA: son günlerin ortalaması + bugün */
void     batt_charge(Batt *b, uint32_t uas);        /* sayılamayan tek seferlik tüketim (güncelleme): ortalamayı etkilemez */
int      batt_same_cell(int power_on, int boot_mv, int snap_mv);   /* yedek yazmaçlar boşken: depodaki defter bu pilin mi */
uint32_t batt_learn(const Batt *old, int last_mv);  /* öğrenilen kapasite; öğrenilemezse 0 */
void     batt_hist_pack(const Batt *b, uint32_t w[2]);   /* yedek yazmaç ve depo: w0 = h0 | h1 << 16, w1 = h2 | h3 << 16 */
void     batt_hist_unpack(Batt *b, const uint32_t w[2]); /* ilk 0'dan sonrakiler de 0 sayılır */
#endif
