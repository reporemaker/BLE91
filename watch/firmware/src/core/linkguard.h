/* Bluetooth bağlantı bekçisi (0.2.0-dev17): ble_app.c saniyede bir çağırır. Donanımdan bağımsızdır, Mac'te test edilir.
   Neden (23 Aralık 2026): saat "bL OPEn"deyken yayın görünmedi, Mac bağlanamadı; 5 + 3 vuruş düzeltti. İki olasılık:
   (1) bir cihaz oturumsuz bağlantıyı tutuyordu (pencere açıkken 90 sn sayacı duruyordu; macOS kopan bağlantıyı hemen
   yeniden kurabilir) ya da (2) yayın bayrağı 1 iken denetleyici yayın yapmıyordu (ya da bağlanma olayı kaçtı) ve hiçbir yol
   yayını yeniden kurmuyordu. Bekçi ikisine de önlem alır ve tanı sayaçlarını tutar (komut 'B', lg_format).
   Oturumsuz bağlantı kuralları:
     pencere kapalı                      -> LG_UNSEC_SECS (90) sn sonra kesilir (dev16'daki gibi)
     pencere açık, bu bağlantıda deneme yok -> LG_WINDOW_IDLE_SECS (20) sn sonra kesilir
     pencere açık, deneme sürüyor (P1 kabul edildi) -> tutulur (pencerenin 120 sn'si ve proto'nun süreleri geçerli)
   Kural değişince (pencere açıldı/kapandı, deneme başladı/bitti) sayaç baştan başlar. */
#ifndef CORE_LINKGUARD_H
#define CORE_LINKGUARD_H
#include <stdint.h>

#define LG_UNSEC_SECS 90u          /* pencere kapalı: oturumsuz bağlantının süresi */
#define LG_WINDOW_IDLE_SECS 20u    /* pencere açık, deneme yok: oturumsuz boş bağlantının süresi */
#define LG_ADV_REPAIR_SECS 120u    /* bağlı değilken yayın bu aralıkla bayrağa bakmadan yeniden kurulur */
#define LG_LINK_PROBE_SECS 30u    /* bağlıyken asıl bağlantı bu aralıkla denetleyicide yoklanır (kaçmış kopma olayı) */
#define LG_FMT_MAX 101             /* lg_format'ın satırı için tampon (sonundaki 0 dahil, payla): 88 + "|" + 12 hanelik adres (dev18) */

enum { LG_CUT_NONE, LG_CUT_UNSEC, LG_CUT_WINDOW };                  /* kesmenin nedeni: 90 sn kuralı, pencere 20 sn kuralı */
enum { LG_RULE_NONE, LG_RULE_UNSEC, LG_RULE_WINDOW, LG_RULE_HOLD };  /* şu anki kural (oturumsuz bağlantı yoksa NONE) */

typedef struct {
    uint8_t rule, lastCut, lastNd, lastSd;   /* lastNd/lastSd: son onarımda set_non_discoverable ve set_discoverable durumu */
    uint8_t lastDrop;                        /* asıl bağlantının son kopma nedeni (HCI); bağlanmada sıfırlanmaz: 'B' bağlantının içinden okunur */
    uint16_t secs, advSecs, probeSecs;       /* oturumsuz sayaç; yayın onarımı sayacı; bağlantı yoklaması sayacı */
    uint16_t cuts, repairs, repairOdd;       /* açılıştan beri (65535'te durur) */
    uint16_t strays;                         /* kesilen yabancı bağlantı: kaçmış bağlanma olayı ya da asıl bağlantının yanında ikinci merkez */
} LinkGuard;

void lg_init(LinkGuard *g);
void lg_new_link(LinkGuard *g);     /* bağlanma olayı: yeni bağlantının süresi baştan (kopma ve bağlanma aynı saniyeye düşse de) */
void lg_drop(LinkGuard *g, int reason);   /* asıl bağlantı koptu (HCI nedeni): 'B'nin "son kopma"sı */
void lg_stray(LinkGuard *g);              /* yabancı bağlantı kesiliyor: sayılır */
void lg_adv_soon(LinkGuard *g);           /* bir sonraki lg_adv_second onarım istesin (yabancı bağlantı koptu: denetleyicinin yayını bilinmiyor) */
/* Bağlantı olaylarının sınıflaması (ble_app.c hciEvt / ble_poll; saf, Mac'te test edilir). NumOfLinks = 2: asıl bağlantı
   (main) dışındaki her bağlantı yabancıdır. Tutamaçlar 12 bit; pending: bağlıyken gelen ikinci bağlanmanın tutamacı + 1 (0 yok). */
enum { LG_EV_IGNORE, LG_EV_MAIN, LG_EV_PENDING, LG_EV_KILL, LG_EV_DROP, LG_EV_ADV_SOON };
int lg_ev_connect(int connected, unsigned main, unsigned h);      /* MAIN: asıl bağlantı kuruldu; PENDING: bağlıyken ikinci (ble_poll ayırır) */
int lg_ev_disconnect(int connected, unsigned main, unsigned h);   /* MAIN: asıl koptu; ADV_SOON: bağlı değilken yabancı koptu; IGNORE */
/* Yazma (ATTRIBUTE_MODIFIED) ya da Bluetooth eşleşme isteği: MAIN asıl bağlantının; DROP karar bekleyen ikincinin (yutulur);
   KILL yabancı (kesilir). Eşleşme isteğinde pending 0 verilir: bekleyen de kesilir. */
int lg_ev_peer(int connected, unsigned main, unsigned h, unsigned pending);
/* Bekleyen ikinci bağlanma: asıl bağlantının hci_read_rssi durumu. KILL: asıl yaşıyor (yeni gelen ikinci merkez); MAIN: asıl
   yok (kopma olayı kaçmış), yeni bağlantı asıl olur. */
int lg_pending(int connected, int rssiStatus);
int lg_main_gone(int status);             /* komut "Unknown Connection Identifier" (0x02) döndü: asıl bağlantı denetleyicide yok */
int lg_probe_second(LinkGuard *g, int connected);   /* bağlıyken LG_LINK_PROBE_SECS'te bir 1 (yoklama zamanı); bağlı değilken sıfırlanır */
/* Oturumsuz bağlantı: saniyede bir. window: eşleşme penceresi açık; pairing: bu bağlantıda deneme sürüyor (proto_pairing).
   LG_CUT_*: bağlantı şimdi kesilmeli (sayaç sıfırlanır, nedeni ve sayısı tutulur). */
int lg_unsec_second(LinkGuard *g, int connected, int secure, int window, int pairing);
/* Yayın onarımı: saniyede bir. Bağlı değil, radyo açık ve düğme yayını yokken LG_ADV_REPAIR_SECS'te bir 1 döner. */
int lg_adv_second(LinkGuard *g, int connected, int radioOff, int burst);
/* Onarımın sonucu. wasAdv: onarımdan önceki bayrak; nd, sd: iki komutun durumu (0 başarılı). Farklı sonuç: bayrak
   denetleyiciyle uyuşmadı (bayrak 1 iken nd hata, bayrak 0 iken nd başarılı) ya da yayın yeniden kurulamadı (sd hata). */
void lg_adv_result(LinkGuard *g, int wasAdv, int nd, int sd);
/* LAP göstergesi: 1 yanar. Bluetooth açık ve oturumla bağlı: hep; bağlı ama oturum yok: saniyede bir (sec tekken);
   bağlı değil ya da Bluetooth kapalı: söner. sec: saatin saniyesi (0..59). */
int lg_lap(int btOn, int connected, int secure, int sec);
/* Tanı satırı ('B' komutunun cevabı), uzunluğu döner (en çok LG_FMT_MAX - 1):
   "B|1|kopma|son kesme|kesme sayısı|onarım|farklı|son nd|son sd|bağlantı|sayaç|kural|yayın|kademe|yabancı|adres"
   kopma (lastDrop: asıl bağlantının son kopması, açılıştan beri hiç kopmadıysa 00), son nd, son sd: iki onaltılık hane;
   bağlantı: 0 yok, 1 oturumsuz, 2 oturumlu; yayın: bayrak (0/1); kademe: 0 hızlı, 1 ~1 sn, 2 ~2,5 sn; yabancı: kesilen
   yabancı bağlantı sayısı; adres (dev18): saatin rastgele-statik Bluetooth adresi, 12 küçük onaltılık hane, en anlamlı bayt
   önce, iki noktasız (addr en anlamlı bayt önce verilir: ble_app.c ble_address). Alanlar yalnız sona eklenir (1: biçim sürümü). */
int lg_format(char *r, const LinkGuard *g, int connected, int secure, int advertising, int advSlow, const uint8_t addr[6]);
#endif
