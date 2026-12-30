/* Modül bileti ve görüntü denetimi. Donanımdan bağımsızdır, Mac'te de test edilir.

   Bilet (112 bayt): "ROM1" | kimlik (1) | API (1) | bayraklar (1) | 0 | zaman u32 | boyut u32 |
   SHA-256 (32) | imza (64). İmza ilk 48 baytın üstündedir, çekirdek güncelleme biletiyle aynı anahtar
   (ota/sign.py sign-module). Sihirli sözcük farklı olduğu için bir bilet ötekinin yerine geçemez.
   Açık bilet (Faz 3, 144 bayt): "ROM2" | kimlik (1) | API (1, yalnız 2) | bayraklar (1) | 0 | zaman u32 | boyut u32 |
   SHA-256 (32) | yazar açık anahtarı (32) | imza (64). İmza ilk 80 baytın üstündedir, bilet içindeki yazar anahtarıyla
   (ota/sign.py sign-module-open). Kurulumu kullanıcı saatte yazar parmak izini görüp onaylar (core/approve.h).
   Görüntü bilette yazan boyda ve özette olmalı; başlığı kimliğin yuvasına ve RAM penceresine uymalı. */
#ifndef CORE_MODULE_H
#define CORE_MODULE_H
#include <stdint.h>
#include "modapi.h"

#define MOD_TICKET_LEN 112
#define MOD_OPEN_TICKET_LEN 144
#define MOD_OPEN_MAGIC      0x324D4F52u              /* "ROM2" */
#define MOD_TAG_LEN         8                        /* yazar etiketi: SHA-256(yazar anahtarı)'nın ilk 8 baytı (yuva kaydında) */
#define MOD_FP_LEN          12                       /* parmak izi: aynı özetin ilk 6 baytı, yarım bayt başına bir karakter */
extern const char MOD_FP_ALPHA[17];                  /* "012345689CEGHhnr": ana satırın 6 hanesinde aynı ve ayırt edilir */
typedef enum {
    MOD_OK = 0, MOD_LEN_BAD, MOD_MAGIC_BAD, MOD_ID_BAD, MOD_API_BAD, MOD_SIZE_BAD, MOD_OLD,
    MOD_SIG_BAD, MOD_HASH_BAD, MOD_HEADER_BAD,
    MOD_SLOT_BUSY,                    /* Faz 2: hedef yuva başka bir modülün */
    MOD_KEY_BAD,                      /* Faz 3: açık bilette çekirdeğin anahtarı ya da zayıf anahtar */
    MOD_UID_BAD,                      /* Faz 3: açık modülde uid 0 ya da bizim ad alanında */
    MOD_STORE_DOWN,                   /* Faz 3: depo açılamadı; yazar kuralı kayda dayanır, kurulmaz */
} ModResult;

typedef struct { uint8_t id, api, flags; uint32_t time, size; uint8_t hash[32]; } ModTicket;

/* Ucuz denetimler önce, imza en son (saatte 1-3 sn). out yalnız MOD_OK'ta doldurulur. */
ModResult mod_ticket_check(const uint8_t *t, int n, const uint8_t pk[32], ModTicket *out, void (*tick)(void));
/* Açık bilet: ucuz denetimler önce, imza en son (bilet içindeki anahtarla). ours: çekirdeğin anahtarı (SIGN_PUBKEY); bilette o
   varsa MOD_KEY_BAD (bizim modüllerimiz yalnız ROM1 ile gelir), zayıf anahtar da MOD_KEY_BAD. out ve pk_out yalnız MOD_OK'ta. */
ModResult mod_ticket_open_check(const uint8_t *t, int n, const uint8_t ours[32], ModTicket *out, uint8_t pk_out[32], void (*tick)(void));
void mod_author_tag(const uint8_t pk[32], uint8_t tag[MOD_TAG_LEN]);
void mod_fingerprint(const uint8_t pk[32], char out[MOD_FP_LEN + 1]);
/* Görüntü, hedef yuvaya yazılacak haliyle: başlık, giriş noktası ve bölümler sınırların içinde mi.
   API 1: başlıktaki kimlik == slot şart, adresler mutlak. API 2: slot herhangi biri (0..15), adresler ofset;
   düzeltme tablosundan önce (görüntü hâlâ ofsetli) denetlenir. */
ModResult mod_header_check(const uint8_t *img, uint32_t len, int slot);
/* Yalnız API 2: düzeltme tablosunu slot'a göre uygular (flash ofsetlerine MOD_SLOT(slot), RAM ofsetlerine MOD_RAM(slot)).
   Önce her girdi denetlenir, sonra uygulanır; hata varsa MOD_HEADER_BAD ve görüntüye dokunulmaz. API 1'de dokunmadan MOD_OK.
   İmzalı özet düzeltilmemiş görüntünündür; düzeltmeden önce doğrulanır. */
ModResult mod_relocate(uint8_t *img, uint32_t len, int slot);
/* Kurulum biçimi: görüntüyü flash'a yazılacak haliyle slot'a bağlar. API 1: dokunmaz (başlık slot'a uymalı). API 2: başlık
   denetimi + mod_relocate, sonra başlık yuvanın mutlak adresleriyle API 1 başlığına çevrilir (kimlik = slot, api = 1; giriş ve
   .data lma'ya MOD_SLOT(slot), .data/.bss vma'ya MOD_RAM(slot) eklenir; reloc_off ve uid baytları 40..47'de kalır, artık koddan
   sayılır). Neden: svc.c mod_run ve çekirdeğin geri kalanı yuvadaki başlığı mutlak adres olarak okur; böylece kurulu her modül
   aynı biçimdedir. Bağlanmış görüntü yeniden bağlanırsa değişmez (çift düzeltme yok). Hata varsa görüntüye dokunulmaz. */
ModResult mod_bind(uint8_t *img, uint32_t len, int slot);
/* Bir yuvanın kalıcı anahtarlarını (key0 .. key0 + MOD_KEYS - 1) siler, sonra hepsini yeniden okur. has: anahtar depoda var mı;
   del: siler, 0 başarılı (main.c: store_get / store_put(k, 0, 0)). Biri silinemese de ötekiler silinir. Hepsi gerçekten
   gittiyse 1, biri kaldıysa 0: boş yuvaya kurulumda 0 ise kurulmaz (yeni modül eskisinin sırrını okumasın). */
int mod_keys_wipe(uint8_t key0, int (*has)(uint8_t key), int (*del)(uint8_t key));
/* Kurulum yuvası kararı. target: hedef yuva; t: imzalı bilet; t_uid: görüntünün uid'i (API 1'de 0);
   slot_used: hedefte kayıt var mı; has_uid/slot_uid: o kaydın uid'i (eski 41 baytlık kayıtta has_uid = 0).
   Kurallar: API 1 bileti yalnız kendi kimliğinin yuvasına (aksi MOD_ID_BAD); boş yuva kurulur; uid'li kayıtta aynı uid
   güncelleme, başkası MOD_SLOT_BUSY; eski kayıtta bilet kimliği == hedef ise güncelleme, değilse MOD_SLOT_BUSY. */
ModResult mod_slot_check(int target, const ModTicket *t, uint32_t t_uid, int slot_used, int has_uid, uint32_t slot_uid);

/* Modül kaydı (depoda): zaman u32, boyut u32, SHA-256 (32), kapalı bayrağı (1) [, uid u32 [, yazar etiketi (8)]]; küçük sonlu.
   41 bayt eski (uid yok), 45 bayt uid'li: ikisi de bizim modülümüzdür (Faz 3'e kadar yalnız SIGN_PUBKEY'li kurulabildi).
   53 bayt (Faz 3): yabancı modül, yazar etiketiyle. Okuma tamponu MOD_REC_MAX: kısa tamponla store_get 53 baytı okuyamaz. */
#define MOD_REC_OLD  41
#define MOD_REC_LEN  45
#define MOD_REC_OPEN 53
#define MOD_REC_MAX  MOD_REC_OPEN
typedef struct { uint32_t time, size; uint8_t hash[32]; uint8_t off; int has_uid; uint32_t uid; int open; uint8_t tag[MOD_TAG_LEN]; } ModRec;
/* Geçerli uzunlukta (41, 45 ya da 53) 1 döner ve out'u doldurur; yoksa 0 ve out'a dokunmaz. */
int mod_rec_parse(const uint8_t *r, int n, ModRec *out);
/* Bizim modüllerin uid ad alanı ("B9", BLE91): açık bilet bu uid'leri ve 0'ı alamaz (uygulama modülü uid'le tanır). */
#define MOD_UID_OURS_MASK 0xFFFF0000u
#define MOD_UID_OURS      0x42390000u
int mod_uid_open_ok(uint32_t uid);
/* Yazar kuralı (Faz 3), mod_slot_check'ten önce. open: bilet açık mı; tag: biletin yazar etiketi (open = 0'da bakılmaz);
   slot_used/o: hedefin kaydı. Boş yuva kurulur. Bizim kayıt (41/45) yalnız bizim bilete, yabancı kayıt (53) yalnız aynı
   etiketli açık bilete açıktır; başka her durum MOD_SLOT_BUSY. Neden: yuvanın verisini başka yazarın kodu okuyamasın. */
ModResult mod_author_check(int open, const uint8_t tag[MOD_TAG_LEN], int slot_used, const ModRec *o);
/* 'Y' alt komutu cmd şimdi kabul edilir mi (main.c mod_cmd). pending: saatte onay bekleniyor (dev22'den beri 'Y' 'T'den
   sonra, veriden önce); ready: kurulum ana döngüde bekliyor (görüntü upBuf'ta bağlı). İkisinde de 'T', 'D', 'F', 'X' ve
   (dev21) 'S' reddedilir: yükleme tamponu, yuvalar ve yuvaların ayarları onay ve kurulum sürerken değişmesin.
   'L', 'I', okumalar 'G' ve 'M' ve öbürleri her zaman serbest. */
int mod_cmd_allowed(int pending, int ready, int cmd);
const char *mod_error(ModResult r);       /* "ERR Y …" */

/* 'Y' 'L' cevabı (dev18, sayfalı). Yuva başına durum: state 0 yok (listelenmez), 1 çalışıyor, 2 durdu (çöktü), 3 bozuk;
   time: biletin zamanı; uid: kayıttaki uid (uid'siz eski kayıtta 0); open: yabancı (53 baytlık kayıt). */
typedef struct { uint8_t state, open; uint32_t time, uid; } ModListEnt;
#define MOD_LIST_CAP 160                  /* cevap tamponu (ble_app.c run_cmd), sondaki 0 dahil */
/* r'ye "Y|<yuva>:<durum>:<zaman 8 onaltılık>:<uid 8 onaltılık>:<o|y>|…" yazar, start yuvasından başlayarak (o: bizim imzalı,
   y: yabancı). Girdiler cap'e sığmazsa kesilir ve sona "|+<sonraki yuva, onluk>" yazılır: uygulama 'Y' 'L' <o yuva> ile sürer.
   Yükleme işareti "|U<yuva>" (+ saatte onay bekliyorsa "W") yalnız son sayfaya (ardından "+" gelmeyene) yazılır; up < 0 yok.
   Bir girdi en çok 25 bayt: 160 baytlık tamponda sayfa başına 6 girdi, 16 modül 3 sayfa. Yazılan uzunluğu döner. */
int mod_list_format(char *r, int cap, const ModListEnt e[MOD_SLOTS], int start, int up, int up_wait);
/* 'Y' 'I' cevabı (dev20): bir yuvanın kaydı ve başlığı. used = 0 (yuva boş) ya da o == 0 (kayıt okunamadı) ya da cap yetmezse
   "ERR YI"; name: yuvadaki başlığın 36..39. baytları, flags: başlığın 6. baytı (ikisi de ham, '|' ve 0x00 olsa da onaltılık).
   "YI|<yuva>|<ad 8 onaltılık>|<etiket 16 onaltılık ya da ->|<boyut onluk>|<bayraklar 2 onaltılık>|<o|y>"; etiket yalnız yabancı
   kayıtta (o: bizim imzalı, y: yabancı). Yazılan uzunluğu döner; "ERR YI" bile sığmıyorsa (cap < 7) 0 ve r[0] = 0. En uzun cevap
   (15 yuva, 10 haneli boyut) 47 bayt (+ sondaki 0), MOD_LIST_CAP'tan çok küçük. */
int mod_info_format(char *r, int cap, int slot, int used, const uint8_t name[4], uint8_t flags, const ModRec *o);
/* 'Y' 'G' cevabı (dev21): yabancı modülün 6. anahtarı (MOD_KEY_SETTINGS; uygulamanın 'Y' 'S' ile yazdığı gizlisiz ayar baytları).
   "YG|<yuva>|<onaltılık ya da ->"; n <= 0 (anahtar yok) "-". Çekirdek değerleri yorumlamaz. cap MOD_SETTINGS_REPLY_MAX'tan küçükse,
   yuva 0..15 değilse, n > 60 ya da v yoksa (n > 0) "ERR YG"; o da sığmıyorsa (cap < 7) 0 ve r[0] = 0. Yazılan uzunluğu döner.
   En uzun cevap 3 + 2 + 1 + 120 = 126 bayt (+ sondaki 0), MOD_LIST_CAP'ın altında. */
#define MOD_SETTINGS_REPLY_MAX 127
int mod_settings_format(char *r, int cap, int slot, const uint8_t *v, int n);
/* Manifest bloğu (Faz 7; yerleşim ota/modmanifest.py locate + layout_problems, Dart lib/kernel/module_manifest.dart):
   [ JSON (n bayt) ][ 0x00 dolgu: 4'ün katına ][ n: u16 LE ][ biçim 1 ][ 0 ][ "BMF1" ], tam reloc_off'ta biter; başlığın 7. baytının
   0. biti kurulu. 'Y' 'M' (dev21) bloğun JSON'unu parça parça verir. */
#define MOD_RSV_MANIFEST      0x01u
#define MOD_MANIFEST_JSON_MAX 2048
#define MOD_MANIFEST_CHUNK    48                     /* 'Y' 'M' cevabı başına en çok bayt */
#define MOD_MANIFEST_REPLY_MAX 113                   /* "YM|15|2047|2048|" + 96 onaltılık + sondaki 0 */
/* Bloğu bulur: okuyucunun kararı (modmanifest.read None değilse): locate tutar ve yerleşim kuralı tutar (blok .data ilk
   değerlerinin 4'e yuvarlı sonunda başlar, hiçbir düzeltme girdisi bloğa düşmez; tablonun sonundaki 0xFFFF sayılmaz).
   slot -1: bağlanmamış API 2 görüntüsü (bilet sonrası, ofsetli). slot 0..15: o yuvaya mod_bind'la bağlanmış görüntü (saatteki
   yuva): API baytı 1 ve kimlik baytı slot olmalı; .data lma'sından MOD_SLOT(slot) geri alınır, düzeltme tablosu görüntüde
   değişmeden durur. Yalnız aslı API 2 olan görüntü için anlamlıdır (yabancı modül hep API 2'dir). Bulursa 1 ve *start (görüntü
   başından), *n (JSON boyu); yoksa 0 ve ikisine dokunmaz. Taşmaya dayanıklı (data_lma + data_size 33 bit olabilir). */
int mod_manifest_find(const uint8_t *img, uint32_t len, int slot, uint32_t *start, uint32_t *n);
/* 'Y' 'M' cevabı (dev21): img, slot yuvasına bağlanmış görüntü (len: kayıttaki boyut). Blok yoksa "YM|<yuva>|-"; varsa
   "YM|<yuva>|<ofset>|<toplam>|<onaltılık>": toplam JSON'un bayt sayısı (onluk), ofset JSON başından (onluk), en çok
   MOD_MANIFEST_CHUNK bayt. ofset >= toplam, yuva 0..15 dışı ya da cap < MOD_MANIFEST_REPLY_MAX ise "ERR YM"; o da sığmıyorsa
   (cap < 7) 0 ve r[0] = 0. Yazılan uzunluğu döner. En uzun cevap 112 bayt (+ sondaki 0). */
int mod_manifest_format(char *r, int cap, int slot, const uint8_t *img, uint32_t len, uint32_t off);
/* MOD_EV_CONFIG teslimi (dev21, main.c mod_tick): *pend bekleyen yuvaların bitleri ('Y' 'S' kurar), on şimdi çalışan (MS_ON)
   yuvaların bitleri. on'da olan en küçük bekleyen yuvanın bitini siler ve numarasını döner; yoksa -1 (bekleyenler kalır: modül
   açılınca teslim edilir). Ana döngü -1'e kadar çağırır, her yuvaya bir olay. */
int mod_cfg_take(uint16_t *pend, uint16_t on);
/* uid başka bir yuvada kurulu mu ('Y' 'F', dev18): target dışındaki ilk yuvanın numarası, yoksa -1. has[i]: i. yuvanın kaydı uid'li;
   uid 0 (API 1, uid'siz) hiçbir zaman eşleşmez. Hedefin kendisi güncellemedir, sayılmaz. */
int mod_uid_taken(uint32_t uid, int target, const uint8_t has[MOD_SLOTS], const uint32_t uids[MOD_SLOTS]);
#endif
