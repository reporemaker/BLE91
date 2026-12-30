/*
 * BLE91 çekirdeğinin Bluetooth katmanı. ollee-mip'in ble_app.c dosyasından uyarlandı (MIT, bkz. LICENSE.ollee-mip).
 * Değişenler: ad "BLE91" (dev10'dan önce "re-ollee"); 'B' (Bluetooth kapat) komutu yok; resmi firmware'in kimlik doğrulamasız
 * güncelleme komutu yalnız -DDEV_OPEN_UPDATE ile derlenen geliştirme yapılarında açık.
 * BLE91 kimliği (Görev 3.1): saat çip kimliğinden türetilen rastgele-statik adresle yayın yapar (core/proto.c proto_addr),
 * Bluetooth eşleşmesi (bonding) yapmaz, ikinci çekirdeğin ortak eşleşme tablosuna dokunmaz. Güvenlik uygulama
 * katmanında: açık komutlar (H, P1-P3, A1-A2) ve oturumdan sonra şifreli 'Z' çerçeveleri (core/proto.h).
 * Test firmware'i (PROBE) eşleşmesiz ve şifresiz kalır: bağlanan her cihazın komutu kabul edilir.
 *
 * Ollee v2 Bluetooth: talks to the wireless core (CPU2) through ST's transport layer.
 * Only started on request; turning Bluetooth off restarts CPU1 so CPU2 never runs again.
 *
 * Exposes the Nordic UART service (like the official firmware) as "BLE91" on its own random static
 * address (0.2.0-dev15'e kadar resmi firmware'in genel adresi 00:80:E1:...). Commands written to NUS RX:
 *   00 06 aa 55 4f 2e 02 21    reboot to update mode (the official app's command)
 *   'T' yy mo dd hh mm ss      set the clock (yy = year - 2000)
 *   'B'                        Bluetooth off
 * The watch answers on NUS TX (notify) with short text: "OK T", "OK B", "OK U".
 * v2.3: everything else goes to main.c (ble_on_cmd: notifications, status, faces...), and a
 * message too long for one write is sent in pieces: '+' piece ... (answer "OK +" each), then
 * '=' last piece; the joined message is handled like a single write.
 * v3.0: Bluetooth stays on (Pulse): the watch sends its own events on TX too (ble_send, lines
 * starting with '!'), asks the phone for a relaxed connection (50-100 ms, latency 9) once linked,
 * and advertises fast for a minute after starting or losing the phone, then once a second.
 *
 * Nothing here may hang: every wait has a time limit, and a time-out jumps back out of
 * the ST code (ble_fail) so the watch carries on without Bluetooth.
 */
#include <stdint.h>
#include "stm32_wpan_common.h"
#include "tl.h"
#include "shci_tl.h"
#include "shci.h"
#include "hci_tl.h"
#include "ble_core.h"
#include "ble_l2cap_aci.h"
#include "hw.h"
#include "proto.h"
#include "linkguard.h"
#include "sha256.h"
#include "wipe.h"

#define R(a) (*(volatile uint32_t *) (a))

/* provided by main.c */
uint32_t ble_now_ms(void);
void ble_feed(void);
void ble_clock_changed(uint32_t hz);
void ble_on_time(int y, int mo, int d, int h, int m, int s);
void ble_on_ota(void);
int ble_on_cmd(const uint8_t *b, int n, char *reply);
#ifdef PROBE
void ble_on_passkey(uint32_t key);                 /* eşleşme kodu: ekranda gösterilecek (0..999999) */
void ble_on_pair_done(int ok);                     /* eşleşme bitti: 1 başarılı, 0 başarısız, -1 bağlantı koptu */
int ble_pair_allowed(void);                        /* eşleşme penceresi açık mı (saatten açılır) */
#else
int main_pair_window(void);                        /* eşleşme penceresi açık mı (00 yüzünde L uzun): 1 açık */
#endif
extern const char *clockSrc;

/* ------------------------------------------------------------------ escape from stuck waits */
static uint32_t jb[10];
static int jbArmed;
__attribute__((naked, returns_twice)) static int bsetjmp(uint32_t *b)
{
    __asm volatile("mov r2, sp\n stmia r0!, {r2, r4-r11, lr}\n movs r0, #0\n bx lr");
}
__attribute__((naked, noreturn)) static void blongjmp(uint32_t *b, int v)
{
    __asm volatile("ldmia r0!, {r2, r4-r11, lr}\n mov sp, r2\n movs r0, r1\n bx lr");
}
int ble_failed;
static void ble_fail(void)
{
    ble_failed = 1;
    if (jbArmed) { jbArmed = 0; blongjmp(jb, 1); }
}

/* ------------------------------------------------------------------ shared buffers (SRAM2a) */
#define POOL_SIZE (4u * 4u * DIVC((sizeof(TL_PacketHeader_t) + TL_EVT_HDR_SIZE + 255u), 4u))
PLACE_IN_SECTION("MB_MEM2") ALIGN(4) static uint8_t EvtPool[POOL_SIZE];
PLACE_IN_SECTION("MB_MEM2") ALIGN(4) static TL_CmdPacket_t SystemCmdBuffer;
PLACE_IN_SECTION("MB_MEM2") ALIGN(4) static uint8_t SystemSpareEvtBuffer[sizeof(TL_PacketHeader_t) + TL_EVT_HDR_SIZE + 255U];
PLACE_IN_SECTION("MB_MEM2") ALIGN(4) static uint8_t BleSpareEvtBuffer[sizeof(TL_PacketHeader_t) + TL_EVT_HDR_SIZE + 255U];
PLACE_IN_SECTION("MB_MEM1") ALIGN(4) static TL_CmdPacket_t BleCmdBuffer;

/* ------------------------------------------------------------------ polling glue for ST's layer */
static volatile int sysEvtPending, hciEvtPending, sysRespDone, hciRespDone;
void shci_notify_asynch_evt(void *p) { (void) p; sysEvtPending = 1; }
void shci_cmd_resp_release(uint32_t f) { (void) f; sysRespDone = 1; }
void hci_notify_asynch_evt(void *p) { (void) p; hciEvtPending = 1; }
void hci_cmd_resp_release(uint32_t f) { (void) f; hciRespDone = 1; }

static void pump(void)
{
    HW_IPCC_Rx_Handler();
    HW_IPCC_Tx_Handler();
}
static void waitFlag(volatile int *flag, uint32_t ms)
{
    uint32_t t0 = ble_now_ms();
    while (!*flag)
    {
        pump();
        ble_feed();
        if (ble_now_ms() - t0 > ms)
        {
            ble_fail();                                /* kaçış noktası kuruluysa buradan dönülmez */
            /* Kurulu değilse dönmek ST kodunu bozar (döngüde kalır ya da yanlış boyla kopyalar): watchdog
               beslenmeden beklenir, saat yeniden başlar (çökme sayılır). */
            for (;;) {}
        }
    }
    *flag = 0;
}
void shci_cmd_resp_wait(uint32_t timeout) { (void) timeout; waitFlag(&sysRespDone, 3000); }
void hci_cmd_resp_wait(uint32_t timeout) { (void) timeout; waitFlag(&hciRespDone, 3000); }

/* ------------------------------------------------------------------ state */
static volatile int c2Ready, c2Fus;
int ble_connected, ble_advertising;
int ble_drop_reason;                                   /* son kopmanın HCI nedeni (0x08: denetim süresi doldu, telefon uzaklaştı) */
/* Oturum kuruldu (proto_session): her proto çağrısından sonra sess_sync eşitler. Kapalı komutlar ve
   olaylar (ble_send) yalnız bununla, şifreli gider (test firmware'inde eşleşme yok: orada bağlanan herkes
   güvenli sayılır). */
int ble_secure;
#ifdef PROBE
static volatile int passkeyReq, bondLost, pairing;
#else
static volatile int pairKill;                       /* merkez Bluetooth eşleşmesi başlattı: ble_poll bağlantıyı keser */
#endif
static Proto proto;                                 /* eşleşme ve oturum motoru (core/proto.c); main.c ble_proto() ile erişir */
static int bleUp;                                   /* yığın çalışıyor: ona komut gönderilebilir */
static LinkGuard guard;                             /* oturumsuz bağlantı kuralları, yayın onarımı, tanı sayaçları (core/linkguard.h) */
/* Yabancı bağlantılar (dev17 düzeltme): denetleyici NumOfLinks = 2 ile başlatılıyor (resmi firmware'in parametreleri), yani
   bağlıyken de bağlanılabilir yayına izin verebilir. Asıl bağlantı (connHandle) dışındaki her bağlantı yabancıdır: bağlanma
   olayı kaçmış "hayalet" (ble_connected 0 iken yazma geldi) ya da asıl bağlantının yanında ikinci merkez. Yazmaları alınmaz,
   ble_poll keser (olay işleyicisinden ACI komutu gönderilmez: pairKill gibi). Değer tutamaç + 1, 0 boş. */
static volatile uint32_t strayKill[2];
static int advFailed;                               /* ble_poll'un son yayın denemesi başarısız: ble_second saniyede bir siler (deneme sıklığı) */
static void kill_later(uint16_t h)
{
    uint32_t v = (uint32_t) h + 1u;
    if (strayKill[0] == v || strayKill[1] == v) return;
    if (!strayKill[0]) strayKill[0] = v; else strayKill[1] = v;   /* ikisi de doluysa ikinci ezilir: üç yabancı aynı anda olmaz (en çok 2 bağlantı) */
}
static uint16_t connHandle, nusSvc, nusRx, nusTx;
static uint8_t rxBuf[200];
#ifdef PROBE
#define MSG_MAX 512                                  /* birleştirilen mesajın en çok boyu */
#else
#define MSG_MAX (PROTO_PT_MAX + PROTO_OVER)          /* 533: en uzun şifreli çerçeve */
#endif
static uint8_t msg[544];                                /* a message sent in pieces (3.4: a face with a drawing); en çok MSG_MAX */
static int msgLen;
static volatile int rxLen = -1;
static int wantAdv, advSlow, advSecs, connSecs, connMode, cmdFast;
/* advSlow: yayın kademesi. 0: 80-100 ms (telefon gideli 1 dk), 1: ~1 sn (10 dk'ya kadar), 2: ~2,5 sn.
   connMode: 0 telefonun seçtiği, 1 hızlı (komut geldi, 30 sn), 2 seyrek (boşta). */
static int radioOff;                                /* kullanıcı Bluetooth'u kapattı (5 vuruş): yayın ve bağlantı yok */

static void sysEvt(void *p)
{
    tSHCI_UserEvtRxParam *prm = (tSHCI_UserEvtRxParam *) p;
    TL_AsynchEvt_t *e = (TL_AsynchEvt_t *) prm->pckt->evtserial.evt.payload;
    if (e->subevtcode == SHCI_SUB_EVT_CODE_READY)
    {
        SHCI_C2_Ready_Evt_t *r = (SHCI_C2_Ready_Evt_t *) e->payload;
        if (r->sysevt_ready_rsp == WIRELESS_FW_RUNNING) c2Ready = 1;
        else c2Fus = 1;                    /* only the update service is running: no Bluetooth stack */
    }
}

#ifndef PROBE
/* ble_secure = oturum var mı. Oturum açılınca ya da kapanınca birleştirme arabelleği boşaltılır. */
static void sess_sync(void)
{
    int s = proto_session(&proto);
    if (s != ble_secure) msgLen = 0;
    ble_secure = s;
}
#endif

/* Asıl bağlantı kuruldu (bağlanma olayı ya da ble_poll'un benimsemesi). */
static void link_up(uint16_t h)
{
    ble_connected = 1;
    ble_advertising = 0;
    ble_drop_reason = 0;
    connHandle = h;
    connSecs = 0; connMode = 0; cmdFast = 0;
    lg_new_link(&guard);
#ifdef PROBE
    ble_secure = 1;
#else
    pairKill = 0;
    msgLen = 0;
    proto_drop(&proto);                              /* yeni bağlantı eski oturumu taşımaz (kopma olayı kaçtıysa) */
    sess_sync();
#endif
}
/* Asıl bağlantı koptu: denetleyicinin kopma olayı (reason) ya da saatin kendi bulduğu kaçmış kopma (0x02: denetleyici tutamacı
   tanımıyor). Yayını ble_poll açar (bayrak 0). */
static void link_down(uint8_t reason)
{
    ble_connected = 0;
    ble_advertising = 0;
    ble_drop_reason = reason;
    lg_drop(&guard, reason);                         /* 'B' için: bağlanmada sıfırlanmaz (ble_drop_reason sıfırlanır, k_away ona dayanır) */
    msgLen = 0;                                      /* yarım kalan uzun mesaj sonraki bağlantıya taşınmaz */
    advSecs = 0; advSlow = 0;                        /* the phone left: advertise fast again for a while */
#ifdef PROBE
    ble_secure = 0;
    if (pairing) { pairing = 0; ble_on_pair_done(-1); }
#else
    pairKill = 0;
    proto_drop(&proto);                              /* oturum ve süren deneme silinir; olayı main okur (proto_take_event) */
    sess_sync();
#endif
}
/* Asıl bağlantıyı keser. Denetleyici tutamacı tanımıyorsa (0x02) kopma olayı kaçmıştır ve hiç gelmeyecek: kopma burada
   işlenir (dev17 ikinci tur: yoksa 20/90 sn kuralı ve 5 vuruş ölü tutamaca boşuna komut gönderir, saat görünmez kalırdı). */
static void cut_main(uint8_t why)
{
    if (lg_main_gone(aci_gap_terminate(connHandle, why))) link_down(0x02);
}
static volatile uint32_t pendingNew;                /* bağlıyken gelen ikinci bağlanma (tutamaç + 1): ble_poll karar verir */

/* Bağlantı olayları: sınıflama core/linkguard.c'de (lg_ev_*, Mac'te test edilir), burada yalnız uygulanır. Olay işleyicisinden
   ACI komutu gönderilmez: kesmeler ble_poll'da (strayKill, pendingNew, pairKill). */
static void hciEvt(void *p)
{
    tHCI_UserEvtRxParam *prm = (tHCI_UserEvtRxParam *) p;
    uint8_t code = prm->pckt->evtserial.evt.evtcode;
    uint8_t *pl = prm->pckt->evtserial.evt.payload;
    if (code == 0x05)                                  /* disconnection complete: durum, bağlantı (2), neden */
    {
        uint16_t h = (uint16_t) (pl[1] | pl[2] << 8);
        int ev = lg_ev_disconnect(ble_connected, connHandle, h);
        if (ev == LG_EV_MAIN) link_down(pl[3]);
        else
        {
            /* yabancı bağlantı koptu: asıl bağlantının durumuna dokunulmaz. Bağlı değilken denetleyicinin yayını bilinmiyor
               (hayalet bağlandığında yayın durmuştu, bayrak 1 kalmış olabilir): onarım hemen bir sonraki saniyede. */
            if (ev == LG_EV_ADV_SOON) lg_adv_soon(&guard);
            if (pendingNew == (uint32_t) h + 1u) pendingNew = 0;
        }
    }
#ifdef PROBE
    else if (code == 0x08)                             /* encryption change: durum, bağlantı (2), açık mı */
    {
        ble_secure = pl[0] == 0 && pl[3] != 0;         /* eşleşmiş cihaz yeniden bağlandı (ya da eşleşme bitti) */
    }
#endif
    else if (code == 0x3E && (pl[0] == 0x01 || pl[0] == 0x0A) && pl[1] == 0)   /* connected */
    {
        uint16_t h = (uint16_t) (pl[2] | pl[3] << 8);
        if (lg_ev_connect(ble_connected, connHandle, h) == LG_EV_MAIN) link_up(h);
        else pendingNew = (uint32_t) h + 1u;         /* ikinci merkez ya da asıl bağlantının kopma olayı kaçtı: ble_poll ayırır */
    }
#ifdef PROBE
    else if (code == 0xFF && (pl[0] | pl[1] << 8) == ACI_GAP_PASS_KEY_REQ_VSEVT_CODE) passkeyReq = 1;   /* ble_poll cevaplar */
    else if (code == 0xFF && (pl[0] | pl[1] << 8) == ACI_GAP_BOND_LOST_VSEVT_CODE) bondLost = 1;
    else if (code == 0xFF && (pl[0] | pl[1] << 8) == ACI_GAP_PAIRING_COMPLETE_VSEVT_CODE)
    {
        aci_gap_pairing_complete_event_rp0 *e = (aci_gap_pairing_complete_event_rp0 *) (pl + 2);
        pairing = 0;
        if (e->Status != 0) ble_secure = 0;
        ble_on_pair_done(e->Status == 0);
    }
#else
    else if (code == 0xFF && ((pl[0] | pl[1] << 8) == ACI_GAP_PASS_KEY_REQ_VSEVT_CODE
                              || (pl[0] | pl[1] << 8) == ACI_GAP_PAIRING_COMPLETE_VSEVT_CODE))
    {
        /* merkez Bluetooth eşleşmesi başlattı. İki olayda da ilk alan Connection_Handle. Asıl bağlantınınsa ble_poll asıl
           bağlantıyı keser (pairKill); yabancınınsa (bekleyen ikinci dahil) yalnız o kesilir, asıl bağlantı korunur. */
        uint16_t h = (uint16_t) (pl[2] | pl[3] << 8);
        if (lg_ev_peer(ble_connected, connHandle, h, 0) == LG_EV_MAIN) pairKill = 1;
        else kill_later(h);
    }
#endif
    else if (code == 0xFF && (pl[0] | pl[1] << 8) == ACI_GATT_ATTRIBUTE_MODIFIED_VSEVT_CODE)
    {
        aci_gatt_attribute_modified_event_rp0 *m = (aci_gatt_attribute_modified_event_rp0 *) (pl + 2);
        int ev = lg_ev_peer(ble_connected, connHandle, m->Connection_Handle, pendingNew);
        if (ev == LG_EV_KILL) kill_later(m->Connection_Handle);   /* yabancı: yazma alınmaz, bağlantı kesilir */
        else if (ev == LG_EV_MAIN && m->Attr_Handle == nusRx + 1 && rxLen < 0)   /* DROP: bekleyen ikinci, ble_poll ayırır */
        {
            int n = m->Attr_Data_Length > sizeof rxBuf ? (int) sizeof rxBuf : m->Attr_Data_Length;
            for (int i = 0; i < n; i++) rxBuf[i] = m->Attr_Data[i];
            rxLen = n;
        }
    }
}

static void processEvents(void)
{
    pump();
    if (sysEvtPending) { sysEvtPending = 0; shci_user_evt_proc(); }
    if (hciEvtPending) { hciEvtPending = 0; hci_user_evt_proc(); }
}

/* ------------------------------------------------------------------ clocks for the radio */
static int clocks_for_radio(void)
{
    /* HSE load-capacitor trimming from OTP (id 0), as ST and the bootloader do */
    volatile uint8_t *p = (volatile uint8_t *) (0x1FFF73FFu - 7u);
    while (p[7] != 0 && p != (volatile uint8_t *) 0x1FFF7000u) p -= 8;
    if (p[7] == 0)
    {
        R(0x5800009C) = 0xCAFECAFEu;                   /* RCC_HSECR unlock */
        R(0x5800009C) = (R(0x5800009C) & ~(0x3Fu << 8)) | ((uint32_t) (p[6] & 0x3F) << 8);
    }
    R(0x58000000) |= 1u << 16;                         /* HSEON */
    uint32_t t0 = ble_now_ms();
    while (!(R(0x58000000) & (1u << 17))) { ble_feed(); if (ble_now_ms() - t0 > 1000) return 0; }
    R(0x58004000) = (R(0x58004000) & ~7u) | 1u;        /* flash: 1 wait state for 32 MHz */
    while ((R(0x58004000) & 7u) != 1u) {}
    R(0x58000008) = (R(0x58000008) & ~3u) | 2u;        /* SYSCLK = HSE 32 MHz */
    t0 = 0;
    while ((R(0x58000008) & 0xCu) != 0x8u) { if (++t0 > 1000000u) return 0; }
    ble_clock_changed(32000000u);
    R(0x58000094) = (R(0x58000094) & ~(3u << 14)) | (1u << 14);   /* radio wake-up clock = LSE */
    R(0x58000050) |= (1u << 19) | (1u << 20);          /* HSEM, IPCC clocks */
    (void) R(0x58000050);
    return 1;
}

/* ------------------------------------------------------------------ GATT */
static const uint8_t NUS_SVC[16] = { 0x9e,0xca,0xdc,0x24,0x0e,0xe5,0xa9,0xe0,0x93,0xf3,0xa3,0xb5,0x01,0x00,0x40,0x6e };
static const uint8_t NUS_RX[16]  = { 0x9e,0xca,0xdc,0x24,0x0e,0xe5,0xa9,0xe0,0x93,0xf3,0xa3,0xb5,0x02,0x00,0x40,0x6e };
static const uint8_t NUS_TX[16]  = { 0x9e,0xca,0xdc,0x24,0x0e,0xe5,0xa9,0xe0,0x93,0xf3,0xa3,0xb5,0x03,0x00,0x40,0x6e };
static const char NAME[] = "BLE91";                    /* 0.2.0-dev10'a kadar "re-ollee" */
static const uint8_t ADV_NAME[] = { 0x09, 'B', 'L', 'E', '9', '1' };   /* 0x09: tam yerel ad */

static uint8_t burstSecs;                              /* düğme yayını sürüyor (ble_adv_burst): kalan saniye */
static int advertise(void)             /* 80-100 ms at first, then 1 s (saves the coin cell while the phone is away); yığının durumu (0 başarılı) */
{
    /* birim 0,625 ms: 80-100 ms, 1000-1040 ms, 2250-2500 ms */
    uint16_t lo = advSlow == 2 ? 0x0E10 : advSlow ? 0x0640 : 0x80, hi = advSlow == 2 ? 0x0FA0 : advSlow ? 0x0680 : 0xA0;
    int st = aci_gap_set_discoverable(0x00, lo, hi, 0x01, 0x00, sizeof ADV_NAME, ADV_NAME, 0, 0, 0, 0);   /* 0x01: rastgele-statik adres */
    if (st == 0) ble_advertising = 1;
    return st;
}

/* Telefona bir satır (bildirim). Yığının gönderme tamponu doluysa (0x64) bildirim gidene kadar kısa kısa
   beklenip yeniden denenir (yavaş bağlantıda bir bağlantı olayı ~0,5 sn): en çok ~1,2 sn. Olay işlenmez (bu
   işlev olay işleyicisinin içinden de çağrılır); yalnız IPCC pompalanır, ACI komutlarının kendi beklemesi gibi.
   0: gitti. Bildirim en çok 150 bayt (NUS TX). Oturumsuz da gider: açık komut cevapları şifresizdir. */
static int notify(const uint8_t *d, int n)
{
    if (!ble_connected) return -1;
#ifdef PROBE
    if (!ble_secure) return -1;
#endif
    uint32_t t0 = ble_now_ms();
    for (;;)
    {
        int st = aci_gatt_update_char_value(nusSvc, nusTx, 0, (uint8_t) n, d);
        if (st != 0x64 || !ble_connected) return st;        /* BLE_STATUS_INSUFFICIENT_RESOURCES */
        if (ble_now_ms() - t0 > 1200u) return st;
        uint32_t t1 = ble_now_ms();
        while (ble_now_ms() - t1 < 20u) { pump(); ble_feed(); }
    }
}
static int reply(const char *s)                        /* şifresiz satır */
{
    int n = 0;
    while (s[n]) n++;
    return notify((const uint8_t *) s, n);
}
#ifndef PROBE
/* Şifreli gönderme: düz metin mühürlenir ('Z' çerçevesi, en çok 533 bayt). Çerçeve 150 baytı aşarsa '+' (ara) ve
   '=' (son) önekli parçalarla gider, her parçada en çok 149 bayt. pt mühürleme tamponundan ayrıdır (yerinde mühürleme
   yok). Oturum yoksa ya da mühürlenemezse -1; 0: gitti. */
static uint8_t sealBuf[PROTO_PT_MAX + PROTO_OVER];
static uint8_t txPiece[150];
static int send_sealed(const uint8_t *pt, int n)
{
    int f = proto_seal(&proto, pt, n, sealBuf);
    sess_sync();                                       /* gönderme sayacı tükendiyse oturum kapandı */
    if (f < 0) return -1;
    if (f <= 150) return notify(sealBuf, f);
    int st = 0;
    for (int o = 0; o < f && st == 0; )
    {
        int k = f - o > 149 ? 149 : f - o;
        txPiece[0] = o + k < f ? '+' : '=';
        for (int i = 0; i < k; i++) txPiece[1 + i] = sealBuf[o + i];
        st = notify(txPiece, k + 1);
        o += k;
    }
    return st;
}
#endif
/* Olay ya da kapalı komutun cevabı: PROBE dışında yalnız oturumla, mühürlü. */
static int send_line(const char *s)
{
#ifdef PROBE
    return reply(s);
#else
    int n = 0;
    while (s[n]) n++;
    return send_sealed((const uint8_t *) s, n);
#endif
}

/* ------------------------------------------------------------------ public */
static uint8_t bdAddr[6];                             /* yığına yazılan rastgele-statik adres (küçük uçlu, proto_addr) */
#define TX_NORMAL 0x18                                /* ~0 dBm */
#define TX_STRONG 0x1F                                /* +6 dBm: yalnız düğme yayını */
void ble_address(uint8_t out[6]) { for (int i = 0; i < 6; i++) out[i] = bdAddr[5 - i]; }
/* Çip kimliği (protokol "Kimlik"): 0x1FFF7580 ve 0x1FFF7584'teki 32 bitlik sözcükler, ikisi de küçük uçlu. Adres (ble_start)
   ve wid (main.c) ikisi de bundan türetilir. */
void ble_uid(uint8_t uid[8])
{
    uint32_t w0 = R(0x1FFF7580), w1 = R(0x1FFF7584);
    for (int i = 0; i < 4; i++) { uid[i] = (uint8_t) (w0 >> (8 * i)); uid[4 + i] = (uint8_t) (w1 >> (8 * i)); }
}
/* Motor main.c'den kurulur (açılışta, Bluetooth'tan önce); pencere, kod, A/M ve olaylar main.c'de. */
Proto *ble_proto(void) { return &proto; }
void ble_proto_setup(const ProtoHw *hw, const uint8_t wid[8], const char *ver) { proto_init(&proto, hw, wid, ver); }
/* Rastgele sayı (protokol "Rastgele sayı", N2): 4 x hci_le_rand (32 bayt) havuza katılır, havuz = H(havuz || rand32 ||
   sayaç), çıktı = H("BLE91 rng v1" || havuz)[0:n], sonra sayaç artar. Çıktı havuza geri beslenmez. 1: başarılı;
   0: yığın hazır değil, n > 32 ya da hci_le_rand hata verdi; out'a ve havuza dokunulmaz. ProtoHw.rand. */
static uint8_t rngPool[32];
static uint32_t rngCtr;
int ble_rand(uint8_t *out, size_t n)
{
    static const char L_RNG[] = "BLE91 rng v1";
    if (!bleUp || n > 32) return 0;
    uint8_t r[32], c[4], d[32];
    for (int i = 0; i < 4; i++)
        if (hci_le_rand(r + 8 * i) != 0) { wipe_bytes(r, sizeof r); return 0; }
    for (int i = 0; i < 4; i++) c[i] = (uint8_t) (rngCtr >> (8 * i));       /* sayaç: 4 bayt küçük uçlu */
    Sha256 h;                                                               /* sha256_done durumu siler */
    sha256_init(&h); sha256_add(&h, rngPool, 32); sha256_add(&h, r, 32); sha256_add(&h, c, 4); sha256_done(&h, rngPool);
    wipe_bytes(r, sizeof r);
    sha256_init(&h); sha256_add(&h, (const uint8_t *) L_RNG, sizeof L_RNG - 1); sha256_add(&h, rngPool, 32); sha256_done(&h, d);
    for (size_t i = 0; i < n; i++) out[i] = d[i];
    wipe_bytes(d, sizeof d);
    rngCtr++;
    return 1;
}
/* Modül için (HA, BTHome): verilen AD yapısı ~6 sn yayınlanır, sonra önceki duruma dönülür (dev8'de 3 sn
   ve 30-40 ms'ydi: duvardaki Shelly'ye basış başına 1-4 paket ulaşıyordu, bazı basışlar kayboluyordu). Telefondan ve
   Bluetooth anahtarından bağımsızdır: bağlıyken de, yayın 5 vuruşla ya da pil için kapalıyken de çalışır.
   Yayın bağlanılamaz türdendir (dinleme penceresi yok, daha az pil) ve adı taşımaz. Yığın Flags (3) ile TX
   Power (3) baytlarını kendi ekler, 31 baytı aşan paketi reddeder (dev7'ye kadar ad da vardı: 33 bayt, hep
   hata). strong: +6 dBm (yalnız burada; pil zayıfsa çağıran 0 verir). ble_poll'un içinden çağrılmaz. */
int ble_adv_burst(const uint8_t *d, int n, int strong)
{
    if (!bleUp || n < 2 || n > 24) return 0;
    if (bsetjmp(jb)) return 0;
    jbArmed = 1;
    if (burstSecs || ble_advertising) { aci_gap_set_non_discoverable(); ble_advertising = 0; }   /* süren yayının üstüne yenisi açılamaz */
    burstSecs = 6;                                     /* olmasa da olağan yayına dönülsün */
    aci_hal_set_tx_power_level(1, strong ? TX_STRONG : TX_NORMAL);
    int ok = aci_gap_set_discoverable(0x03, 0x20, 0x28, 0x01, 0x00, 0, 0, 0, 0, 0, 0) == 0;   /* ADV_NONCONN_IND, 20-25 ms, rastgele-statik adres */
    if (ok) aci_gap_delete_ad_type(0x0A);              /* TX Power: gereksiz */
    ok = ok && aci_gap_update_adv_data((uint8_t) n, d) == 0;
    jbArmed = 0;
    return ok;
}
int ble_send(const char *s)                          /* an event for the phone (KApi.send): kendi kaçış noktasıyla; yalnız oturumla, mühürlü */
{
    if (!ble_connected || !ble_secure) return 0;
    if (jbArmed) return send_line(s) == 0;           /* dıştaki kaçış noktası korur */
    if (bsetjmp(jb)) return 0;
    jbArmed = 1;
    int ok = send_line(s) == 0;                        /* gitmediyse modül bilir ("nO bL"), sessizce yutulmaz */
    jbArmed = 0;
    return ok;
}
/* once a second while Bluetooth is on: slow advertising after a minute, relaxed connection once linked */
void ble_second(void)
{
    if (bsetjmp(jb)) return;
    jbArmed = 1;
    advFailed = 0;                                     /* ble_poll yayını saniyede en çok bir kez yeniden dener */
    if (burstSecs && --burstSecs == 0)                 /* BTHome yayını bitti: olağan yayın */
    {
        aci_gap_set_non_discoverable();
        aci_hal_set_tx_power_level(1, TX_NORMAL);
        if (!ble_connected && !radioOff) advertise();   /* kaldığı kademede: basış hızlı yayını yeniden başlatmaz (pil) */
    }
    if (radioOff && ble_advertising && aci_gap_set_non_discoverable() == 0) ble_advertising = 0;
    if (!ble_connected && ble_advertising && advSlow < 2 && ++advSecs >= (advSlow ? 600 : 60))
    {
        advSlow++;                                     /* telefon 1 dk yok: 1 sn; 10 dk yok: 2,5 sn */
        if (aci_gap_set_non_discoverable() == 0) { ble_advertising = 0; advertise(); }
    }
    /* Bağlantı: boşta seyrek (460-480 ms, 3 olay atlanabilir: ~2 sn'de bir, 6 sn zaman aşımı; Apple'ın
       sınırları içinde), komut gelince 30 sn hızlı (30-50 ms). İstek yalnız kip değişince gider. */
    if (ble_connected && ble_secure && ++connSecs >= 4)
    {
        connSecs = 4;
        int want = cmdFast ? 1 : 2;
        if (cmdFast) cmdFast--;
        if (want != connMode && aci_l2cap_connection_parameter_update_req(connHandle, want == 1 ? 24 : 368, want == 1 ? 40 : 384,
                                                                         want == 1 ? 0 : 3, want == 1 ? 400 : 600) == 0)
            connMode = want;
    }
    /* Oturumsuz bağlı kalan cihaz bağlantıyı meşgul eder (telefon bağlanamaz, saat yayın yapmaz). Pencere kapalıyken 90 sn
       sonra kesilir; dev17'den beri pencere açıkken de: bu bağlantıda deneme (P1) başlamadıysa 20 sn sonra (dev16'da pencere
       açıkken sayaç duruyordu: macOS'un otomatik yeniden bağlanması pencereyi boşa tutabiliyordu, 23 Aralık). Deneme sürerken
       tutulur; deneme bitip oturum kurulmazsa sayaç yeniden işler. Kurallar ve sayaçlar core/linkguard.c'de. */
#ifdef PROBE
    int window = 0, trying = 0;
#else
    int window = main_pair_window(), trying = proto_pairing(&proto);
#endif
    if (lg_unsec_second(&guard, ble_connected, ble_secure, window, trying)) cut_main(0x13);
    /* Kaçmış kopma olayı (dev17 ikinci tur): asıl bağlantı bağlıyken LG_LINK_PROBE_SECS'te bir denetleyicide yoklanır. Tutamaç
       bilinmiyorsa (0x02) kopma burada işlenir. Yalnız kesme başarısız olunca bakmak yetmez: oturumlu bir bağlantının kopma
       olayı kaçarsa hiç kesme denenmez (LAP hep yanar, saat görünmez, kayıp sayacı işlemez). Bedeli 30 sn'de bir yerel HCI
       komutu (radyo kullanılmaz; işlemci zaten saniyede bir uyanık). Yanlışlıkla düşürülen canlı bağlantı yabancı olur ve ilk
       yazmasında kesilir: kendini düzeltir. */
    if (lg_probe_second(&guard, ble_connected))
    {
        int8_t rssi;
        if (lg_main_gone(hci_read_rssi(connHandle, (uint8_t *) &rssi))) link_down(0x02);
    }
    /* Yayın onarımı (dev17): bağlı değilken, radyo açık ve düğme yayını yokken LG_ADV_REPAIR_SECS'te bir yayın bayrağa
       bakmadan yeniden kurulur. Neden: ble_poll yalnız bayrak 0 iken yayını açar; bayrak 1 kalıp denetleyici yayın yapmıyorsa
       (ya da bağlanma olayı kaçtıysa) saat hiç görünmüyordu ve yalnız 5 + 3 vuruş düzeltiyordu (23 Aralık). Kademe korunur
       (advSlow sıfırlanmaz: pil). Denetleyici NumOfLinks = 2 ile çalıştığından, bağlanma olayı kaçmışken set_discoverable'ın
       hata döneceği varsayılamaz: yayın yeniden açılabilir ve ikinci bir merkez bağlanabilir. Bu yüzden önce bekleyen olaylar
       işlenir (ble_poll ile bu çağrı arasına düşen bağlanma olayı), bağlıysa ya da kesilecek yabancı varsa onarım yapılmaz;
       hayalet yazınca ya da ikinci bağlantı gelince yabancı olarak kesilir (strayKill). Sonuçlar tanıya ('B') yazılır. */
    if (lg_adv_second(&guard, ble_connected, radioOff, burstSecs))
    {
        for (int i = 0; i < 8; i++) { processEvents(); if (!sysEvtPending && !hciEvtPending) break; }
        if (ble_connected || strayKill[0] || strayKill[1]) lg_adv_soon(&guard);   /* bağlandı ya da yabancı kesilecek: sonra */
        else
        {
            int was = ble_advertising;
            int nd = aci_gap_set_non_discoverable();   /* yayın yoksa hata dönebilir: yalnız tanıya yazılır */
            ble_advertising = 0;
            int sd = advertise();
            /* İkisi de hata verdiyse denetleyici büyük olasılıkla yayında (kapatılamadı, yeniden açılamadı): bayrak eski
               değerine döner, ble_poll boşuna denemez; bir sonraki onarım 120 sn sonra. */
            if (was && nd != 0 && sd != 0) ble_advertising = 1;
            lg_adv_result(&guard, was, nd, sd);
        }
    }
    jbArmed = 0;
}
/* Kullanıcının Bluetooth anahtarı (3 vuruş açar, 5 vuruş kapatır). Kablosuz çekirdek çalışmaya devam
   eder; kapalıyken yayın yapılmaz ve bağlantı kesilir, eşleşmeler durur. ble_poll'un içinden çağrılmaz. */
void ble_radio(int on)
{
    if (!bleUp) return;
    if (bsetjmp(jb)) return;
    jbArmed = 1;
    radioOff = !on;
    if (!on)
    {
        if (ble_connected) cut_main(0x13);
        if (ble_advertising && aci_gap_set_non_discoverable() == 0) ble_advertising = 0;
    }
    else if (!ble_connected && !ble_advertising) { advSecs = 0; advSlow = 0; if (!burstSecs) advertise(); }   /* düğme yayını bitince ble_second açar */
    jbArmed = 0;
}
/* Bütün cihazları unut onaylanınca (main.c): bağlantı kesilir; kopma olayı proto_drop ve sess_sync'i her zamanki yoldan
   da yapar; oturum burada hemen düşürülür ki kopma olayına kadar (en çok ~6 sn) unutulan cihazın komutu çalışmasın
   (proto_drop ve sess_sync ble_app.c'nin içinden çağrılır, ble_secure eşit kalır). ble_poll dışından çağrılır. */
void ble_drop_link(void)
{
    if (!bleUp) return;
    if (bsetjmp(jb)) return;
    jbArmed = 1;
    if (ble_connected) cut_main(0x13);
#ifndef PROBE
    proto_drop(&proto); sess_sync();
#endif
    jbArmed = 0;
}
/* Flash sayfası silinmeden önce: kablosuz çekirdek radyo zamanlamasını buna göre korur
   (ST'nin tarifi, bkz. wpan/ble/mesh/PAL/STM32WB/pal_nvm.c). Bluetooth kapalıyken bir şey yapmaz. */
/* ble_poll içinden de çağrılır (P3'te peer_add, 'K' 'X': depo sıkıştırması sayfa siler). O zaman ble_poll'un kaçış noktası
   saklanıp geri konur: yoksa poll'un kalanı kaçışsız kalırdı (zaman aşımı watchdog'a giderdi). */
void ble_flash_erase_activity(int on)
{
    if (!bleUp) return;
    uint32_t outer[10];
    volatile int outerArmed = jbArmed;
    memcpy(outer, jb, sizeof jb);
    if (!bsetjmp(jb))
    {
        jbArmed = 1;
        SHCI_C2_FLASH_EraseActivity(on ? ERASE_ACTIVITY_ON : ERASE_ACTIVITY_OFF);
    }
    memcpy(jb, outer, sizeof jb);
    jbArmed = outerArmed;
}
/* Tanı satırı (main.c 'B' komutu): son kopma nedeni, oturumsuz kesmeler, yayın onarımları, şu anki bağlantı ve yayın
   (biçim: core/linkguard.h lg_format). r en az LG_FMT_MAX bayt. */
int ble_diag(char *r)
{
    uint8_t a[6];
    ble_address(a);                                    /* en anlamlı bayt önce (bdAddr küçük uçlu) */
    return lg_format(r, &guard, ble_connected, ble_secure, ble_advertising, advSlow, a);
}
/* no news waiting from the wireless core (so CPU1 may sleep) */
/* pil defteri için: 0 sessiz, 1 hızlı yayın, 2 yavaş yayın, 3 bağlı */
int ble_power_state(void) { return ble_connected ? (connMode == 2 ? 3 : 5) : burstSecs ? 1 : !ble_advertising ? 0 : advSlow == 2 ? 4 : advSlow ? 2 : 1; }   /* 4 seyrek yayın, 5 hızlı bağlantı */
int ble_idle(void) { return !sysEvtPending && !hciEvtPending && rxLen < 0 && !(R(0x58000C1C) & ~R(0x58000C04) & 0x3Fu); }
int ble_start(void)
{
    ble_failed = 0;
    if (bsetjmp(jb)) return 0;                         /* a wait timed out somewhere below */
    jbArmed = 1;

    if (!clocks_for_radio()) { jbArmed = 0; ble_failed = 1; return 0; }

    /* clear any old mailbox state */
    R(0x58000C08) = 0x3Fu;                             /* IPCC C1SCR: clear CPU1 receive flags */
    R(0x58000C04) = 0x003F003Fu;                       /* C1MR: everything masked */

    TL_Init();
    SHCI_TL_HciInitConf_t sconf = { .p_cmdbuffer = (uint8_t *) &SystemCmdBuffer, .StatusNotCallBack = 0 };
    shci_init(sysEvt, &sconf);
    TL_MM_Config_t mm = { .p_BleSpareEvtBuffer = BleSpareEvtBuffer, .p_SystemSpareEvtBuffer = SystemSpareEvtBuffer,
                          .p_AsynchEvtPool = EvtPool, .AsynchEvtPoolSize = POOL_SIZE };
    TL_MM_Init(&mm);
    R(0x58000480) = (R(0x58000480) & ~7u) | 4u;        /* PWR_C2CR1: CPU2 deep sleep = shutdown, as ST sets it */
    TL_Enable();                                       /* boots the wireless core */

    uint32_t t0 = ble_now_ms();
    while (!c2Ready)
    {
        processEvents();
        ble_feed();
        if (c2Fus || ble_now_ms() - t0 > 3000) ble_fail();
    }

    HCI_TL_HciInitConf_t hconf = { .p_cmdbuffer = (uint8_t *) &BleCmdBuffer, .StatusNotCallBack = 0 };
    hci_init(hciEvt, &hconf);

    /* the exact BLE init parameters the official firmware sends (46 bytes) */
    static uint8_t params[46] = {
        0,0,0,0, 0,0,0,0, 0x44,0x00, 0x08,0x00, 0x40,0x05, 0x02, 0x01, 0x12, 0x29, 0x9c,0x00,
        0xf4,0x01, 0x00, 0x00, 0xff,0xff,0xff,0xff, 0x48,0x01, 0x01, 0x00, 0x00, 0x20, 0xd8, 0x06,
        0x00, 0x03, 0x72,0x06, 0x00,0x00, 0x00,0x00, 0x0d, 0x00 };
    if (clockSrc[2] != 'E') params[23] = 1;            /* no crystal: tell the stack */
    uint32_t rsp[24];
    shci_send(0xFC66, sizeof params, params, (TL_EvtPacket_t *) rsp);
    TL_EvtPacket_t *rp = (TL_EvtPacket_t *) (void *) rsp;
    if (((TL_CcEvt_t *) (void *) rp->evtserial.evt.payload)->payload[0] != 0) ble_fail();

    if (hci_reset()) ble_fail();
    {
        uint8_t uid[8];
        ble_uid(uid);
        proto_addr(bdAddr, uid);                       /* BLE91'in kendi kimliği; Ollee'nin genel adresi yazılmaz */
        if (aci_hal_write_config_data(CONFIG_DATA_RANDOM_ADDRESS_OFFSET, CONFIG_DATA_RANDOM_ADDRESS_LEN, bdAddr))   /* aci_gap_init'ten önce */
            memset(bdAddr, 0, sizeof bdAddr);          /* yığın reddetti: modüllere ve Shelly'ye yanlış adres verilmez (sıfır = bilinmiyor) */
    }
    aci_hal_set_tx_power_level(1, TX_NORMAL);
    if (aci_gatt_init()) ble_fail();
    uint16_t gapSvc, gapName, gapApp;
    if (aci_gap_init(0x01, 0, sizeof NAME - 1, &gapSvc, &gapName, &gapApp)) ble_fail();
    aci_gatt_update_char_value(gapSvc, gapName, 0, sizeof NAME - 1, (const uint8_t *) NAME);
#ifdef PROBE
    aci_gap_set_io_capability(0x03);                   /* test firmware'i: eşleşme yok */
#else
    /* Bluetooth eşleşmesi yok: giriş/çıkış yok, bağlanma (bonding) yok, araya girme koruması yok; ortak eşleşme
       tablosuna hiç yazılmaz. Güvenlik uygulama katmanında (core/proto.c). Merkez yine de eşleşme başlatırsa
       bağlantı kesilir (pairKill). */
    aci_gap_set_io_capability(0x03);
    if (aci_gap_set_authentication_requirement(0x00, 0x00, 0x02, 0x00, 16, 16, 0x01, 0, 0x00)) ble_fail();
#endif

    if (aci_gatt_add_service(0x02, (const Service_UUID_t *) NUS_SVC, 0x01, 8, &nusSvc)) ble_fail();
    /* RX izinsiz yazılır: kimlik doğrulama uygulama katmanında (PROBE'da zaten eşleşme yok) */
    if (aci_gatt_add_char(nusSvc, 0x02, (const Char_UUID_t *) NUS_RX, sizeof rxBuf, 0x08 | 0x04, ATTR_PERMISSION_NONE, 0x01, 0x10, 1, &nusRx)) ble_fail();
    if (aci_gatt_add_char(nusSvc, 0x02, (const Char_UUID_t *) NUS_TX, 150, 0x10, 0x00, 0x00, 0x10, 1, &nusTx)) ble_fail();

    wantAdv = 1;
    advertise();
    jbArmed = 0;
    bleUp = !ble_failed;
    return !ble_failed;
}

/* Komutun cevabı: şifreli komutunki mühürlü, açık yoldakiler (PROBE'un bütün komutları) şifresiz. */
static void answer(const char *s, int sealed)
{
#ifndef PROBE
    if (sealed) { send_line(s); return; }
#endif
    (void) sealed;
    reply(s);
}
/* Düz metin komut (PROBE'da her yazma, PROBE dışında açılmış 'Z' çerçevesinin içi): 'T' burada, kalanı main.c'de.
   Boş komut (n == 0) ble_on_cmd'e gitmez. */
static void run_cmd(const uint8_t *b, int n, int sealed)
{
    if (n == 0) { if (!sealed) answer("ERR ?", 0); }    /* şifreli boş komut yok sayılır (plan: canlı tutma için kullanılabilir) */
    else if (n >= 7 && b[0] == 'T')
    {
        ble_on_time(b[1], b[2], b[3], b[4], b[5], b[6]);
        answer("OK T", sealed);
    }
    else
    {
        char r[PROTO_REPLY_MAX];                       /* 3.7: 'S' grew past 64 (awake meter, QR checksum); main.c ble_on_cmd bu boyu varsayar */
        r[0] = 0;
        ble_on_cmd(b, n, r);
        answer(r, sealed);
        wipe_bytes(r, sizeof r);                       /* mühürleme öncesi düz metin */
    }
}
#ifdef DEV_OPEN_UPDATE   /* kimlik doğrulamasız: menzildeki herkes gönderebilir. Yalnız geliştirme yapılarında. */
static int dev_update(const uint8_t *b, int n)         /* resmi uygulamanın güncelleme komutu; 1: işlendi */
{
    if (!(n == 8 && b[0] == 0x00 && b[1] == 0x06 && b[2] == 0xaa && b[3] == 0x55 && b[7] == 0x21)) return 0;
    reply("OK U");
    uint32_t t0 = ble_now_ms();                        /* let the write response go out first */
    while (ble_now_ms() - t0 < 300) { processEvents(); ble_feed(); }
    jbArmed = 0;
    ble_on_ota();
    return 1;
}
#else
static int dev_update(const uint8_t *b, int n) { (void) b; (void) n; return 0; }
#endif

/* call often while Bluetooth is on */
void ble_poll(void)
{
    if (bsetjmp(jb))                                   /* ikinci çekirdek cevap vermedi: yarım kalan iş ve gizli kalıntılar temizlenir */
    {
        wipe_bytes(rxBuf, sizeof rxBuf); wipe_bytes(msg, sizeof msg);
        msgLen = 0; rxLen = -1;
#ifndef PROBE
        proto_drop(&proto); sess_sync();               /* yarım el sıkışma ya da sayacı boşa artmış oturum kalmaz */
#endif
        return;
    }
    jbArmed = 1;
    for (int i = 0; i < 8; i++) { processEvents(); if (!sysEvtPending && !hciEvtPending) break; }
#ifdef PROBE
    if (bondLost)                                      /* karşı taraf bağı unutmuş: pencere açıksa yeniden eşleşebilir */
    {
        bondLost = 0;
        if (ble_pair_allowed()) aci_gap_allow_rebond(connHandle);
        else aci_gap_terminate(connHandle, 0x05);
    }
    if (passkeyReq && !ble_pair_allowed())             /* pencere kapalı: tanınmayan cihaz eşleşemez, ekrana bir şey çıkmaz */
    {
        passkeyReq = 0;
        aci_gap_terminate(connHandle, 0x05);           /* 0x05: kimlik doğrulama başarısız */
    }
    if (passkeyReq)
    {
        passkeyReq = 0;
        uint8_t rnd[8] = { 0 };
        hci_le_rand(rnd);
        uint32_t key = ((uint32_t) rnd[0] | (uint32_t) rnd[1] << 8 | (uint32_t) rnd[2] << 16 | (uint32_t) rnd[3] << 24) % 1000000u;
        /* Ana satırın 1. ve 3. hanesi 7'yi çizemez: o iki basamakta 7 kullanılmaz. */
        if (key / 100000u == 7) key -= (uint32_t) (1 + rnd[4] % 7) * 100000u;
        if (key / 1000u % 10u == 7) key -= (uint32_t) (1 + rnd[5] % 7) * 1000u;
        pairing = 1;
        ble_on_passkey(key);
        aci_gap_pass_key_resp(connHandle, key);
    }
    if (rxLen >= 0 && !ble_secure) rxLen = -1;         /* olmaması gerekir: yığın yazmayı zaten reddeder */
#else
    if (pairKill)                                      /* Bluetooth eşleşmesi yok: başlatan merkez düşürülür */
    {
        pairKill = 0;
        if (ble_connected) cut_main(0x05);             /* 0x05: kimlik doğrulama başarısız */
    }
#endif
    if (rxLen >= 0)
    {
        cmdFast = 30;                                  /* telefon konuşuyor: bağlantı 30 sn hızlı (ble_second ister) */
        int n = rxLen;
        uint8_t *b = rxBuf;
        if (n >= 1 && (rxBuf[0] == '+' || rxBuf[0] == '='))             /* a piece of a long message */
        {
            if (msgLen + n - 1 > MSG_MAX)              /* arabellek boşalır; PROBE dışında oturum da kapanır */
            {
                msgLen = 0;
#ifndef PROBE
                if (proto_session(&proto))             /* oturum varken deneme olamaz: yalnız oturum silinir */
                {
                    proto_drop(&proto); sess_sync();
                    reply("ERR Z"); rxLen = -1; jbArmed = 0; return;   /* uygulama oturumda yalnız ERR Z'yi dinler: yeniden bağlanır */
                }
#endif
                reply("ERR LONG"); rxLen = -1; jbArmed = 0; return;
            }
            for (int i = 1; i < n; i++) msg[msgLen++] = rxBuf[i];
            if (rxBuf[0] == '+') { reply("OK +"); rxLen = -1; jbArmed = 0; return; }
            b = msg; n = msgLen; msgLen = 0;
        }
        else msgLen = 0;
#ifdef PROBE
        if (!dev_update(b, n)) run_cmd(b, n, 0);       /* test firmware'i: bugünkü gibi açık */
#else
        if (n >= 1 && b[0] == 'Z')                     /* şifreli çerçeve */
        {
            if (!proto_session(&proto)) reply("ERR AUTH");             /* oturum yok: hiçbir şey değişmez */
            else
            {
                int m = proto_unseal(&proto, b, n, b + 5);             /* yerinde açma (proto.h: pt = in + 5) */
                sess_sync();                                           /* reddedildiyse oturum kapandı */
                if (m < 0) reply("ERR Z");
                else run_cmd(b + 5, m, 1);
                wipe_bytes(b, (size_t) n);                             /* açılmış düz metin */
            }
        }
        else if (!dev_update(b, n))                    /* açık komut (N4): cevap her zaman şifresiz, oturum olsa da */
        {
            /* H, P1-P3, A1-A2 ve sahip kartı 'O' '?' (dev19, en çok 128 bayt: tek bildirime sığar); başkası "ERR AUTH" */
            char r[PROTO_REPLY_MAX];
            int k = proto_open(&proto, b, n, main_pair_window(), r, (int) sizeof r);
            sess_sync();                                               /* A2 oturumu açmış olabilir */
            if (k > 0) reply(r);
            else if (k < 0) reply("ERR AUTH");                         /* 0: rastgele sayı hatası, cevap yok */
        }
#endif
        rxLen = -1;
    }
    if (pendingNew)                                    /* bağlıyken ikinci bağlanma olayı */
    {
        uint16_t h = (uint16_t) (pendingNew - 1u);
        int8_t rssi;
        pendingNew = 0;
        /* Asıl bağlantı denetleyicide hâlâ var mı (bilinmeyen tutamaçta komut hata döner)? Varsa yeni gelen ikinci merkezdir:
           kesilir, asıl bağlantı ve oturum korunur. Yoksa asıl bağlantının kopma olayı kaçmıştır: yeni bağlantı asıl olur
           (dev16'daki "yeni bağlantı eski oturumu taşımaz" davranışı). */
        if (lg_pending(ble_connected, ble_connected ? hci_read_rssi(connHandle, (uint8_t *) &rssi) : 0x02) == LG_EV_KILL) kill_later(h);
        else link_up(h);
    }
    for (int i = 0; i < 2; i++)                        /* yabancı bağlantılar (hciEvt): kesilir */
        if (strayKill[i]) { uint16_t h = (uint16_t) (strayKill[i] - 1u); strayKill[i] = 0; lg_stray(&guard); aci_gap_terminate(h, 0x13); }
    /* Bayrak 0 iken yayın açılır. Açılamadıysa (ör. denetleyici gizli bir bağlantıda ya da zaten yayında) yeniden deneme
       saniyede bir (ble_second advFailed'i siler): tuşa basılıyken döngü 20-40 ms'de bir döner. */
    if (wantAdv && !radioOff && !ble_connected && !ble_advertising && !burstSecs && !advFailed) advFailed = advertise() != 0;
    jbArmed = 0;
}
