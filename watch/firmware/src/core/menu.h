/* İki menü ve kayıp modu. Donanımdan bağımsızdır, Mac'te de test edilir.
   Her menü bir öğe listesidir; sırayı ve yerleri telefon yazar (menu_layout_ok ile denetlenir).
   Öğeler: çekirdek yüzleri (Saat, AL, ST, 00) ve modüller (MENU_MOD_FIRST ve üstü).
   WA listede durmaz: yalnız kayıp modunda ana menünün sonunda görünür. */
#ifndef CORE_MENU_H
#define CORE_MENU_H
#include <stdint.h>

/* CN ve SET listede durmaz, telefon onları bilmez: CN (geri sayım) ST'nin hemen ardından gelir, SET (saat ayarı) ana
   menünün son yüzüdür (özgün Casio'da da ayar saatten önceki son duraktır). */
typedef enum { FACE_SAAT = 0, FACE_AL, FACE_ST, FACE_00, FACE_WA, FACE_GE, FACE_SET, FACE_MAIN_COUNT } MainFace;
#define MENU_MOD_FIRST 0x10u            /* modül öğeleri: 0x10 + modül kimliği */
#define MENU_MOD_LAST  0x1Fu
#define MENU_MAX       8                /* dizilerin boyu */
#define MENU_MAX_MAIN  5                /* ana menüde en çok öğe (kullanıcı kararı, 20 Aralık 2026) */
#define MENU_MAX_SECOND 6               /* ikinci menüde en çok öğe */
#define MENU_IDLE_MS   180000u          /* 3 dk tuşsuz: saate dönüş */
#define LOST_AFTER_SEC (36u * 3600u)   /* 36 saat bağlantısız: kayıp modu (kullanıcı kararı, 23 Aralık 2026; önce 5 gündü) */

typedef struct {
    uint8_t  item[2][MENU_MAX];   /* 0: ana menü, 1: ikinci menü */
    uint8_t  n[2];
    uint8_t  second;              /* 0: ana menü, 1: ikinci menü */
    uint8_t  idx;                 /* menü içindeki sıra (CN, SET ve WA dahil; kayıpken ana menünün sonuncusu WA) */
    uint8_t  lost;                /* WA yüzü görünür */
    uint32_t lastKeyMs;
} Menu;

void menu_init(Menu *m, uint32_t now_ms);          /* ana menü: Saat, AL, ST (CN), 00 (SET); ikinci menü boş */
/* Yerleşim geçerli mi: ana menü Saat ile başlar, 00 menülerden birinde, öğe başına bir kez, WA yok,
   en çok MENU_MAX. Telefondan gelen yerleşim yazılmadan önce buradan geçer. */
int  menu_layout_ok(const uint8_t *main, int nm, const uint8_t *sec, int ns);
/* Yeni yerleşim (geçerli olmalı). Açık yüz hâlâ duruyorsa ekranda kalır, durmuyorsa saate dönülür. */
void menu_layout(Menu *m, const uint8_t *main, int nm, const uint8_t *sec, int ns);
void menu_next(Menu *m, uint32_t now_ms);          /* M: sonraki yüz */
int  menu_other(Menu *m, uint32_t now_ms);         /* M uzun: öbür menü. İkinci menü boşsa 0 döner, yerinde kalır */
void menu_touch(Menu *m, uint32_t now_ms);         /* herhangi bir tuş: boşta sayacını sıfırlar */
int  menu_tick(Menu *m, uint32_t now_ms);          /* boşta kaldıysa ana yüze döner; değiştiyse 1 */
void menu_set_lost(Menu *m, int lost);             /* kayıp modu açılır/kapanır, ekranı alır ya da saate döner */
int  menu_has(const Menu *m, int item);           /* öğe iki menüden birinin listesinde mi (Kapalı modül: değil) */
int  menu_show(Menu *m, int item);                 /* öğeyi ekrana getirir (biten geri sayım); menülerde yoksa 0 */
int  menu_is_second(const Menu *m);
/* Saklanan yerleşim baytları (main.c menuSaved, depoda SK_MENU): [nm, ana öğeler…, ns, ikinci öğeler…], geçerli olmalı.
   menu_bytes_has: öğe iki listeden birinde mi (yüklü olup olmadığına bakmaz). menu_bytes_drop: öğeyi çıkarır, yerinde
   kısaltır; çıkardıysa 1 (boy 1 azalır). Modül öğesi çıkınca yerleşim geçerli kalır (Saat ve 00 modül değildir). */
int  menu_bytes_has(const uint8_t *v, int item);
int  menu_bytes_drop(uint8_t *v, int item);
int  menu_bytes_len(const uint8_t *v);             /* 2 + nm + ns */
int  menu_face(const Menu *m);                     /* ekrandaki öğe: MainFace ya da modül öğesi */

/* Kayıp sayacı: saniyede bir çağrılır. Bluetooth vuruşla kapalıysa sayaç durur. Durum değiştiyse 1. */
typedef struct { uint32_t secs; uint8_t lost; } Lost;
void lost_init(Lost *l);
int  lost_second(Lost *l, int linked, int ble_enabled);
/* armed = WA ayarı açık VE numara var; değilse sayaç sıfırlanır, kayıptaysa çıkılır (dönüş 1 = durum değişti) */
int  lost_second_armed(Lost *l, int linked, int ble_enabled, int armed);
#endif
