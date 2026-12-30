/* SDK: modun ayarları (çekirdek 0.2.0-dev21 ve sonrası). Kullanım: #include "settings.h" (build.py modules/sdk'yi arama yoluna
   koyar). Yalnız başlık.

   Ayar şemasını manifest.json'un "settings" bölümüne yazarsın; uygulama bundan bir ayar sayfası çizer ve kullanıcının
   seçtiği değerleri saate yazar ('Y' 'S'). Çekirdek değerleri modülün 6. depo anahtarında (MOD_KEY_SETTINGS) saklar ve
   modüle MOD_EV_CONFIG olayını verir (modül çalışıyorsa, bir kez, ana döngüden). Bu anahtara modül yazamaz (k->set -1
   döner), yalnız okur. Değerleri INIT'te ve MOD_EV_CONFIG'te oku, kendi değişkenlerinde tut.

     mod_setting_bool(k, id, def)             "bool" alan: 0 ya da 1
     mod_setting_int(k, id, def, min, max)    "int" alan: min..max'a çekilmiş (manifestteki min ve max'ı ver)
     mod_setting_choice(k, id, def, n)        "choice" alan: seçeneğin sırası, 0..n-1 (n: seçenek sayısı)
     mod_setting(k, id, def)                  türüne bakmadan ham değer (bool 0/1, int işaretli 16 bit, choice sıra)

   def dönen durumlar: anahtar yok (uygulama hiç yazmadı ya da kullanıcı varsayılanlara döndü), değerler bozuk (biçim baytı 1
   değil, tanımsız tür, yarım alan, aynı id iki kez, 60 bayttan uzun: o zaman BÜTÜN alanlar def), id yok, id'nin türü
   istenen tür değil. def olarak manifestteki "default"u ver. Eski çekirdekte (dev20 ve öncesi) uygulama yazamaz; modül
   6. anahtara kendisi bir şey yazmadıysa def döner (dev20'de modülün yazdığı değer dev21'de ayar diye okunur: o anahtara yazma).

   Kodlama (watch/ota/modmanifest.py ile aynı; uygulama ve araçlar ortak vektörlerle denetlenir):
     [1 (biçim)] + her alan için [id << 4 | tür] + değer; tür 1 bool (1 bayt), 2 int (2 bayt, işaretli, küçük uçlu),
     3 choice (1 bayt, seçeneğin sırası). Şemada olmayan id'li alan yok sayılır.

   Yığın: 60 baytlık tampon + birkaç sayı; her çağrı bir k->get yapar (KApi çerçevesi 32 bayt). */
#ifndef SDK_SETTINGS_H
#define SDK_SETTINGS_H
#include "modapi.h"

enum { MOD_SET_BOOL = 1, MOD_SET_INT = 2, MOD_SET_CHOICE = 3 };
#define MOD_SETTINGS_FORMAT 1
#define MOD_SETTINGS_MAX    60

/* İç işlev: id'nin değeri; *type tür kodu, değer yoksa ya da bozuksa 0. Bozukluk için bütün alanlar taranır. */
static inline int mod_settings_find(const KApi *k, int id, int *type)
{
    uint8_t b[MOD_SETTINGS_MAX];
    int n = k->get(MOD_KEY_SETTINGS, b, MOD_SETTINGS_MAX), v = 0, t = 0;
    unsigned seen = 0;
    *type = 0;
    if (n < 2 || n > MOD_SETTINGS_MAX || b[0] != MOD_SETTINGS_FORMAT || id < 1 || id > 15) return 0;
    for (int i = 1; i < n;)
    {
        int fid = b[i] >> 4, ft = b[i] & 15, len = ft == MOD_SET_INT ? 2 : 1;
        if (!fid || ft < MOD_SET_BOOL || ft > MOD_SET_CHOICE || i + 1 + len > n || (seen >> fid & 1u)) return 0;
        seen |= 1u << fid;
        if (fid == id)
        {
            t = ft;
            v = ft == MOD_SET_INT ? (int) (int16_t) (b[i + 1] | b[i + 2] << 8) : ft == MOD_SET_BOOL ? b[i + 1] != 0 : b[i + 1];
        }
        i += 1 + len;
    }
    *type = t;
    return v;
}

static inline int mod_setting(const KApi *k, int id, int def)
{
    int t, v = mod_settings_find(k, id, &t);
    return t ? v : def;
}

static inline int mod_setting_bool(const KApi *k, int id, int def)
{
    int t, v = mod_settings_find(k, id, &t);
    return t == MOD_SET_BOOL ? v : def;
}

static inline int mod_setting_int(const KApi *k, int id, int def, int min, int max)
{
    int t, v = mod_settings_find(k, id, &t);
    if (t != MOD_SET_INT) return def;
    return v < min ? min : v > max ? max : v;
}

static inline int mod_setting_choice(const KApi *k, int id, int def, int n)
{
    int t, v = mod_settings_find(k, id, &t);
    if (t != MOD_SET_CHOICE || n < 1) return def;
    return v >= n ? n - 1 : v;
}
#endif
