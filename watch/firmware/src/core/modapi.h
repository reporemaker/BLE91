/* Modül arayüzü (API 1 ve 2): çekirdekle modüllerin ortak başlığı. Modüller bunu derlenirken içerir
   (watch/modules/build.py), çekirdek de aynısını kullanır.

   Yerleşim: her modül kimliğinin (0..15) flash'ta sabit bir yuvası ve RAM'de sabit bir penceresi
   vardır; modül kendi yuvasının adresine bağlanır. Menü öğesi 0x10 + kimliktir.
     yuva    0x08028000 + kimlik * 16 KB   (0x08028000..0x08067FFF; çekirdeğin tavanı 0x08027000)
     RAM     0x20013000 + kimlik * 1 KB    (0x20013000..0x20016FFF; çekirdeğin RAM'i bunun altında)
   Görüntü yuvanın başından başlar ve ModHeader ile açılır. Boyu 8'in katıdır.

   Kafes (Faz 1): modül ayrıcalıksız çalışır, çekirdeğe yalnız KApi üzerinden (SVC, firmware/src/svc.c)
   ulaşır; KApi'ye verilen işaretçiler modülün kendi RAM penceresinde (okunacaklar yuvasında da olabilir)
   olmalı. Modül çalışırken MPU (core/mpu.c) ona yalnız kendi yuvasını (RO, çalıştırılır), kendi RAM
   penceresini (RW, çalıştırılmaz) ve KApi saplamalarını (.modshim, RO) açar; başka her erişim fault'tur
   ve modülü kapatır. Bir çağrı 3 sn'yi aşarsa (core/modptr.h MOD_BUDGET_MS) modül kapatılır: bir sonraki KApi çağrısında,
   dönüşte ya da hiç dönmüyorsa en geç watchdog'da (~5 sn). Saat böyle bir modül yüzünden bir kez en çok ~5 sn donar.
   Modül iki yolla yüklenir (core/module.h): bizim imzaladığımız (ROM1) onaysız; başka bir yazarın kendi anahtarıyla
   imzaladığı (ROM2) yalnız kullanıcı saatte yazar parmak izini görüp kısa A'ya basınca (core/approve.h). Yabancı modülün
   yuvasını yalnız aynı yazar aynı uid'le günceller, bizim yuvalarımıza giremez; yuva 0..15 ona da açıktır (bizim
   kayıtlı yuvalar hariç); Bluetooth yayını yapamaz (adv hep 0); depo kotası ve yazma sınırı ona uygulanır (core/modlimit.h).
   Yazar notu (dev21): adım sayısı için k->steps'i doğrudan çağırma, KAPI_HAS(k, steps) ile sor ya da SDK'nın mod_steps'ini
   (watch/modules/sdk/steps.h) kullan: eski çekirdekte alan yoktur. Cevap -1 olabilir (adım sayar kapalı, ivmeölçer yok, yabancı
   modüllere kapalı). Oturumdaki adımı MOD_STEPS_TOTAL farkından al (gece yarısında bugün sıfırlanır, toplam sürer); toplam azalırsa
   saat pil ya da güncelleme yüzünden sayacı kaybetmiştir.
   Yazar notu (C9): yeni kurulan modül Kapalı başlar (menüde değil). Kurulumdaki INIT'te k_timer ile kurulan zamanlayıcı, modül
   menüye girene kadar yok sayılır (k_timer, dev18): zamanlayıcıyı menüye girdikten sonra da (örneğin ilk saniye olayında)
   kur.
   Modül çökerse ya da takılırsa (watchdog) çekirdek yeniden başlar ve o modülü kapatır; telefondan
   yeniden açılana ya da yeniden yüklenene kadar çalışmaz.

   Yığın küçük: modülün yığını kendi 1 KB penceresinin tepesindedir, .data + .bss ile paylaşılır. Olayın
   argümanı (ModDraw; ModPhone + en çok 160 bayt veri) pencerenin en tepesine kopyalanır, yığın onun
   altından .data/.bss sonuna kadar uzanır. Bu arada en az 256 bayt + 32 bayt çerçeve kalmıyorsa olay
   modüle verilmez (core/modptr.h). Her KApi çağrısı yığına 32 bayt çerçeve daha koyar. */
#ifndef CORE_MODAPI_H
#define CORE_MODAPI_H
#include <stdint.h>

/* API 2 (Faz 2): görüntü yuvadan bağımsızdır; başlıktaki adresler ofsettir (flash: görüntü başından, RAM: pencere
   başından) ve görüntünün sonundaki düzeltme tablosu kurulumda hedef yuvaya göre adrese çevrilir (core/module.c
   mod_relocate). API 1 görüntüleri (başlık 40 bayt, mutlak adres, kimlik = yuva) aynen çalışmaya devam eder. */
#define MOD_API        2u
/* KApi çağrı tablosunun sürümü (KApi.api): görüntü biçimi sürümü MOD_API'den ayrıdır. Yalnız KApi alanları/sırası değişince artar;
   Faz 2 görüntü biçimini değiştirdi ama çağrı tablosunu değiştirmedi, o yüzden 1 kaldı. Sona eklenen alan (dev6 away, dev21 steps)
   sürümü artırmaz: ayrımı size yapar (KAPI_HAS). */
#define KAPI_VER       1u
#define MOD_MAGIC      0x314D4F52u               /* "ROM1" */
#define MOD_SLOTS      16
#define MOD_SLOT_BASE  0x08028000u
#define MOD_SLOT_SIZE  0x4000u
#define MOD_RAM_BASE   0x20013000u
#define MOD_RAM_SIZE   0x400u
#define MOD_SLOT(id)   (MOD_SLOT_BASE + (uint32_t) (id) * MOD_SLOT_SIZE)
#define MOD_RAM(id)    (MOD_RAM_BASE + (uint32_t) (id) * MOD_RAM_SIZE)
#define MOD_KEYS       7                         /* modül başına kalıcı depo anahtarı: 0..6 */
/* Ayar anahtarı (dev21, Faz 8): uygulama yabancı modülün ayarlarını ('Y' 'S') bu anahtara yazar, modül k->get ile okur.
   Yazar notu: 6. anahtar yabancı modülde yalnız okunur (dev21): k->set(MOD_KEY_SETTINGS, …) -1 döner, modül suçlanmaz.
   Bilinmeyen olaya 0 dön: eski modül MOD_EV_CONFIG'i böyle yok sayar. */
#define MOD_KEY_SETTINGS 6

typedef struct {
    uint32_t magic;                  /* MOD_MAGIC */
    uint8_t  id, api, flags, rsv;    /* flags: MOD_F_* */
    uint32_t size;                   /* görüntünün bayt sayısı, başlık dahil */
    uint32_t entry;                  /* mod_main adresi (Thumb: bit 0 = 1) */
    uint32_t data_lma, data_vma, data_size;   /* .data: flash'taki ilk değerler -> RAM penceresi */
    uint32_t bss_vma, bss_size;      /* .bss: RAM penceresinde, sıfırlanır */
    char     name[4];                /* saatteki iki harf (bilgi için) */
} ModHeader;                         /* 40 bayt */
#define MOD_HEADER_LEN 40u

/* API 2 başlığı. Adresler ofsettir. size = başlık + kod + .data ilk değerleri + düzeltme tablosu, 8'in katı. */
typedef struct {
    uint32_t magic;                  /* MOD_MAGIC */
    uint8_t  id, api, flags, rsv;    /* id: tercih edilen yuva (0..15), api = 2 */
    uint32_t size;
    uint32_t entry;                  /* mod_main flash ofseti | 1 */
    uint32_t data_lma, data_vma, data_size;   /* lma: flash ofseti, vma: RAM ofseti */
    uint32_t bss_vma, bss_size;      /* RAM ofseti */
    char     name[4];
    uint32_t reloc_off;              /* düzeltme tablosunun flash ofseti; tablo görüntünün sonuna kadar */
    uint32_t uid;                    /* modül kimliği (yazar seçer); aynı uid = aynı modülün yeni sürümü */
} ModHeader2;                        /* 48 bayt */
#define MOD_HEADER2_LEN 48u
/* Düzeltme girdisi (uint16): bit 15 = hedef RAM (yoksa flash), bit 14 = 0, bit 0..13 = düzeltilecek kelimenin ofseti / 4.
   Kelime görüntüde bir ofset taşır; kurulumda yuvanın (flash) ya da penceresinin (RAM) tabanı eklenir.
   0xFFFF yalnız tablonun sonunda dolgudur (görüntü boyu 8'in katına 0xFF ile tamamlanır). */
#define MOD_REL_RAM   0x8000u

enum { MOD_F_BACKGROUND = 1,         /* ekranda değilken de her saniye MOD_EV_SECOND alır */
       MOD_F_PRESS = 2 };            /* MOD_KEY_A ve MOD_KEY_L basıldığı an gelir (0.2.0-dev7); yoksa ve eski çekirdekte bırakınca */

/* Olaylar. Hepsi çekirdeğin ana döngüsünden gelir; modül hiçbir zaman kesmeden çağrılmaz. */
enum {
    MOD_EV_INIT = 1,     /* açılışta ya da yüklendikten sonra bir kez; arg yok */
    MOD_EV_SHOW,         /* yüz ekrana geldi */
    MOD_EV_HIDE,         /* yüz ekrandan çıktı */
    MOD_EV_KEY,          /* arg: MOD_KEY_*; ele aldıysa 1 döner */
    MOD_EV_SECOND,       /* her saniye: ekrandayken ya da MOD_F_BACKGROUND ile */
    MOD_EV_DRAW,         /* arg: ModDraw*; ekrandaki yazıyı doldurur */
    MOD_EV_PHONE,        /* arg: ModPhone*; telefondan bu modüle gelen veri ('J' komutu) */
    MOD_EV_TIMER,        /* KApi.timer ile istenen süre doldu */
    MOD_EV_CONFIG,       /* (dev21) uygulama bu modülün ayarını yazdı ('Y' 'S'); modül k->get(MOD_KEY_SETTINGS, …) ile okur. arg yok */
};
_Static_assert(MOD_EV_CONFIG == 9, "MOD_EV_CONFIG değeri sabittir: modüller 9'u bilir");
_Static_assert(MOD_KEY_SETTINGS < MOD_KEYS, "ayar anahtarı modülün anahtarlarından biri olmalı");
/* M ve M uzun çekirdeğindir (yüz ve menü değiştirir), L + A 5 sn kaçış yoludur, M basılıyken L sabit ışıktır: modüle gelmez. */
enum { MOD_KEY_A = 1, MOD_KEY_L, MOD_KEY_A_LONG, MOD_KEY_L_LONG };

/* 10 karakter, faces.h'deki biçim: 2 gün adı + 2 gün + 6 ana satır. Çekirdek boşlukla doldurup verir. */
typedef struct { char text[11]; uint8_t colon; } ModDraw;
typedef struct { const uint8_t *data; int len; } ModPhone;
/* Saat yerel saattir (telefon kurar). unix: yerel saatin 1970'ten saniyesi, UTC farkı eklenmeden. */
typedef struct { int h, m, s, d, mo, y, wd; uint32_t unix; int set; } ModClock;

typedef struct {
    uint16_t api, size;                              /* KAPI_VER, sizeof(KApi) */
    uint32_t (*ms)(void);                            /* açılıştan beri milisaniye */
    void     (*clock)(ModClock *c);
    void     (*redraw)(void);                        /* yüz yakında yeniden çizilsin */
    void     (*beep)(uint32_t ms);                   /* en çok 5000 ms */
    void     (*light)(uint32_t ms);                  /* arka ışık, en çok 5000 ms */
    uint32_t (*random)(void);                        /* şifrelemeye uygun DEĞİL: tuş zamanlarıyla karılan sayaç */
    int      (*send)(const uint8_t *b, int n);       /* telefona: "J|kimlik|onaltılık"; en çok 64 bayt. Bağlı değilse 0 */
    int      (*get)(int key, void *v, int max);      /* kendi kalıcı anahtarları 0..MOD_KEYS-1; boy ya da -1 */
    int      (*set)(int key, const void *v, int n);  /* en çok 60 bayt; 0 başarılı. n = 0 siler. Yabancı modülde (core/modlimit.h):
                                                        kota dolunca ya da ortak yazma hakkı bitince -1; art arda 8'den sonra
                                                        10 dakikada birden sık yazan modül kapatılır; aynı değer sayılmaz;
                                                        MOD_KEY_SETTINGS'e her zaman -1 (dev21, suç yok, hak harcanmaz) */
    int      (*linked)(void);                        /* telefon bağlı ve eşleşmiş */
    int      (*adv)(const uint8_t *d, int n);        /* ~6 sn yayınlanacak AD yapısı (en çok 18 bayt, BTHome); telefon gerekmez (0.2.0-dev8); olmazsa 0; başka yazarın modülünde her zaman 0 (dev20) */
    void     (*addr)(uint8_t out[6]);                /* saatin Bluetooth adresi, yazıldığı sırayla (AA:BB:… -> AA BB …) */
    void     (*timer)(uint32_t ms);                  /* ms sonra bir kez MOD_EV_TIMER (en çok 10000; yenisi eskisinin yerine geçer) */
    /* 0.2.0-dev6 ve sonrası: size bu alanı kapsamıyorsa çağırma (eski çekirdek). */
    int      (*away)(void);                          /* bağlı değil ve bağlantı telefon uzaklaştığı için koptu */
    /* 0.2.0-dev21 ve sonrası: size bu alanı kapsamıyorsa çağırma (eski çekirdek). */
    int      (*steps)(int what);   /* MOD_STEPS_TODAY: yerel günün adımı; MOD_STEPS_TOTAL: çekirdeğin toplamı (31 bit, sarılır,
                                      fark al). Adım sayar kapalı, ivmeölçer yok, yabancıya kapalı ya da bilinmeyen what: -1 */
} KApi;

enum { MOD_STEPS_TODAY = 0, MOD_STEPS_TOTAL = 1 };
/* Alan bu çekirdeğin tablosunda var mı: tablo sona doğru büyür, eski çekirdeğin size'ı yeni alanı kapsamaz. */
#define KAPI_HAS(k, f) ((k)->size >= __builtin_offsetof(KApi, f) + sizeof((k)->f))

typedef int (*ModMain)(const KApi *k, int ev, void *arg);
#endif
