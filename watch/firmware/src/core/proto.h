/* BLE91 eşleşme ve oturum protokolü, sürüm 1. Başvuru uygulaması: watch/ota/ble91proto.py.
   Donanımdan bağımsız: rastgele sayı, saat ve depo ProtoHw ile verilir. Mac'te test edilir. */
#ifndef CORE_PROTO_H
#define CORE_PROTO_H
#include <stdint.h>
#include <stddef.h>
#define PROTO_VER 1
#define PROTO_OVER 21
#define PROTO_PT_MAX 512
#define PROTO_REPLY_MAX 160   /* ble_app.c'nin cevap tamponları (açık yol ve run_cmd -> main.c ble_on_cmd); proto_open en az 140 ister */
void proto_addr(uint8_t addr[6], const uint8_t uid[8]);
void proto_wid(uint8_t wid[8], const uint8_t uid[8]);
void proto_commit(uint8_t c[16], const uint8_t nw[16], const uint8_t pw[32], const uint8_t pa[32]);
void proto_sas(char out[7], const uint8_t wid[8], const uint8_t pa[32], const uint8_t pw[32], const uint8_t na[16], const uint8_t nw[16]);
void proto_pair_key(uint8_t k[32], uint8_t id[8], const uint8_t wid[8], const uint8_t dh[32], const uint8_t pa[32], const uint8_t pw[32], const uint8_t na[16], const uint8_t nw[16]);
void proto_tag(uint8_t t[16], const uint8_t k[32], const char *label, const uint8_t *d, size_t n);
void proto_sess_keys(uint8_t kaw[32], uint8_t kwa[32], const uint8_t k[32], const uint8_t z[32], const uint8_t na[16], const uint8_t nw[16], const uint8_t ea[32], const uint8_t ew[32]);
void proto_nonce(uint8_t nonce[12], uint32_t ctr);

#define PROTO_CONFIRM_MS 1000u   /* A, kod en az bu kadar ekrandaysa geçer (F2) */
#define PROTO_A1_GAP_MS 2000u    /* iki A1 arası en az (F3) */
typedef struct {
    int (*rand)(uint8_t *out, size_t n);                               /* kriptografik rastgele (havuzlu, F11); 1: başarılı, 0: hata, out'a dokunulmadı (N2) */
    uint32_t (*ms)(void);                                              /* tekdüze milisaniye */
    int (*peer_find)(const uint8_t id[8], uint8_t key[32]);            /* 1: bulundu */
    int (*peer_add)(const uint8_t id[8], const uint8_t key[32]);       /* 1: yazıldı */
    void (*tick)(void);                                                /* uzun hesapta watchdog, NULL olabilir */
    /* 'O' '?' (sahip kartı, dev19): "O|ad|e-posta|telefon" yazar, cevap boyu (core/owner.h owner_line). NULL olabilir ya da
       0/-1 dönebilir: o zaman cevap "O|||". rmax proto_open'ınkidir (≥ 140). */
    int (*owner)(char *r, int rmax);
} ProtoHw;
enum { PP_IDLE, PP_SENT_P1, PP_SENT_P2, PP_CONFIRMED };
enum { PE_NONE, PE_PAIRED, PE_FAILED };
typedef struct {
    const ProtoHw *hw; uint8_t wid[8]; const char *ver;
    int pair, event, armed; uint32_t codeAt;
    uint8_t pa[32], pw[32], nw[16], na[16], dh[32]; char code[7];
    int sess, authPending, a1Seen; uint32_t a1At;
    uint8_t id[8], k[32], na2[16], nw2[16], ea[32], ew[32], ewp[32], kin[32], kout[32]; uint32_t cin, cout;
} Proto;
void proto_init(Proto *p, const ProtoHw *hw, const uint8_t wid[8], const char *ver);
void proto_window_open(Proto *p);                            /* pencere açıldı: tek deneme hakkı verilir (N1) */
void proto_drop(Proto *p);                                   /* bağlantı koptu: oturum silinir; deneme sürüyorsa deneme silinir (PE_FAILED); deneme yokken hak kalır (N5) */
/* Açık komutsa cevap boyu (0: cevap gönderme), değilse -1; rmax ≥ 140. Açık komutlar: 'H', 'P1'..'P3', 'A1', 'A2' ve 'O' '?'
   (sahip kartı, tam 2 bayt; durum değiştirmez, oturum olsa da olmasa da cevaplanır). 'O' ile başlayan başka her şey -1
   ('O' 'W' yazma yalnız oturumdan: açık yolda "ERR AUTH"). */
int proto_open(Proto *p, const uint8_t *b, int n, int window, char *r, int rmax);
const char *proto_code(const Proto *p);                      /* ekranda gösterilecek kod ya da NULL */
int proto_confirm(Proto *p);                                 /* saatte A; 1: kabul edildi */
void proto_cancel(Proto *p);                                 /* M, pencere süresi, 00'dan çıkış */
int proto_take_event(Proto *p);                              /* PE_PAIRED / PE_FAILED bir kez; main pencereyi kapatır */
int proto_session(const Proto *p);
int proto_pairing(const Proto *p);                           /* bu bağlantıda eşleşme denemesi sürüyor (P1 kabul edildi, bitmedi): 1 */
const uint8_t *proto_session_id(const Proto *p);             /* oturumun cihaz kimliği (8 bayt); oturum yokken sıfırlar (N3) */
/* düz metin boyu; -1: reddedildi (oturum kapanır). 0 dönebilir (boş düz metin): çağıran n==0'ı ele almalı.
   pt, in ya da in+5 olabilir (yerinde açma); başka örtüşme yok. */
int proto_unseal(Proto *p, const uint8_t *in, int n, uint8_t *pt);
/* çerçeve boyu; -1. pt ile out örtüşmemeli. */
int proto_seal(Proto *p, const uint8_t *pt, int n, uint8_t *out);
#endif
