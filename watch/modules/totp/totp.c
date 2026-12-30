/* 2F iki adımlı kod (TOTP, RFC 6238: SHA-1, 30 sn, 6 hane). Kodu saat kendisi hesaplar, telefon gerekmez.
   Anahtarlar yalnız saatin kalıcı deposunda durur (anahtar 0..5 = hesap sırası), telefona geri okunmaz.
   Hesap adları gizli değildir: saatte durur, telefona liste olarak gider.

   Ekran: sol üst hep "2F".
     Ad ekranı (yüze her gelişte): ana satırda seçili hesabın adı (6 karakter).
       A: sonraki hesap. L: kodu aç.
     Kod ekranı: sağ üst kalan saniye, ana satır kod. A hiçbir şey yapmaz. L: ad ekranına dön.
       Kod yalnız burada hesaplanır (ad ekranında anahtar okunmaz); yüzden çıkınca (M) kapanır, kod bellekten silinir.
       Saat ayarlı değilse (pil yeni takıldı, telefon henüz bağlanmadı) kod yerine "----".
     Mod ışık yakmaz: ışık çekirdeğindir (M basılıyken L). M çekirdeğindir.
     Hesap yoksa " nOnE ".
   Ana satırın 1. ve 3. hanesi (a ile d bağlı) 7'yi çizemez: orada 7 a+b+c+d ile "]" gibi görünür (')' karakteri);
   başka hiçbir rakamla karışmaz. Adda da aynı kural. Adda yalnız A-Z a-z 0-9 '-' ve boşluk durur; başka her bayt
   (yazarken ve çizerken) boşluk olur.

   Kayıt (anahtar 0..5):
     yeni   0x00 ad[6] anahtar…   (7 + 10..32 bayt)
     eski   k0 k1 anahtar…        (2 + 10..32 bayt; k0 basılabilir, 0 olamaz). Ad = k0 k1 + 4 boşluk.

   Telefondan ('J' 1 …):
     'A' sıra k0 k1 anahtar…   hesap ekler ya da değiştirir, eski biçimle (eski uygulama; anahtar 10..32 bayt, sıra 0..5,
                               en çok hesap sayısı kadar; ilk bayt 0 ise boşluğa çevrilir: 0 yeni biçim demek, anahtar ad gibi okunmasın)
     'S' sıra ad[6] anahtar…   aynısı, 6 karakterlik adla (yeni biçim)
     'R' sıra ad[6]            yalnız adı değiştirir, anahtar korunur (eski kayıt yeni biçime geçer)
     'D' sıra                  hesabı siler, sonrakiler bir öne kayar
     'Z' fark(int16, dk)       yerel saat - UTC (telefon saat ayarında gönderir)
     '?'                       yalnız liste
   Her komuttan sonra (geçersiz olsa da) iki cevap: önce 'L' sayı k0 k1 … (adların ilk iki baytı, kayıttaki gibi:
   eski uygulama bunu okur), sonra 'N' sayı ad[6] … (ekrandaki adlar, temizlenmiş; eski uygulama tanımadığı için yok sayar). */
#include "modapi.h"
#include "otp.h"

#ifndef MOD_MAIN_ATTR
#define MOD_MAIN_ATTR __attribute__((section(".text.mod_main")))
#endif
#define NOINL __attribute__((noinline))

#define MAX_ACC 6
#define K_ZONE  6
#define CODE_NONE 0xFFFFFFFFu                /* kayıt okunamadı: ekranda 000000 yerine ---- */
#define REC_MAX 40                           /* en uzun kayıt 7 + 32 = 39 */

static int n, cur, zone, showing;              /* hesap sayısı, ekrandaki, dakika, kod ekranı */
static void close_code(void);
static char names[MAX_ACC][6];               /* kayıttaki baytlar (eski kayıtta k0 k1 + 4 boşluk) */
static uint32_t lastStep = 0xFFFFFFFFu, code;
static int lastAcc = -1;

static char clean(uint8_t c)                 /* ekranın her hanede okunur çizdiği küme; gerisi boşluk */
{
    return (c >= 'A' && c <= 'Z') || (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') || c == '-' ? (char) c : ' ';
}
static void wipe(uint8_t *v, int l)          /* anahtar yığında kalmasın; volatile: derleyici "ölü yazma" diye atmasın */
{
    volatile uint8_t *p = v;
    for (int i = 0; i < l; i++) p[i] = 0;
}
/* Kaydın anahtarı: yeni biçimde 7., eskide 2. bayttan. Geçersizse 0. */
static int key_at(const uint8_t *v, int l)
{
    if (v[0] == 0) return l >= 7 + 10 && l <= 7 + 32 ? 7 : 0;
    return l >= 2 + 10 && l <= 2 + 32 ? 2 : 0;
}

static NOINL void load(const KApi *k)
{
    uint8_t v[REC_MAX];
    n = 0;
    for (int i = 0; i < MAX_ACC; i++)
    {
        int l = k->get(i, v, sizeof v);
        if (l < 1 || !key_at(v, l)) break;
        for (int j = 0; j < 6; j++) names[i][j] = v[0] ? (j < 2 ? (char) v[j] : ' ') : (char) v[1 + j];
        n = i + 1;
    }
    wipe(v, sizeof v);
    if (cur >= n) cur = 0;
    if (!n) showing = 0;
    int16_t z;
    zone = k->get(K_ZONE, &z, 2) == 2 ? z : 0;
    lastAcc = -1;
}
static NOINL void report(const KApi *k)
{
    uint8_t r[2 + 6 * MAX_ACC];
    r[0] = 'L'; r[1] = (uint8_t) n;
    for (int i = 0; i < n; i++) { r[2 + 2 * i] = (uint8_t) names[i][0]; r[3 + 2 * i] = (uint8_t) names[i][1]; }
    k->send(r, 2 + 2 * n);
    r[0] = 'N';
    for (int i = 0; i < n; i++) for (int j = 0; j < 6; j++) r[2 + 6 * i + j] = (uint8_t) clean((uint8_t) names[i][j]);
    k->send(r, 2 + 6 * n);
}
static NOINL void phone(const KApi *k, const ModPhone *p)
{
    const uint8_t *d = p->data;
    int len = p->len;
    uint8_t v[REC_MAX];
    int touched = -1, del = 0;                /* telefonun değiştirdiği kayıt (kod açıksa kapatmak için) */
    if (len >= 4 + 10 && len <= 4 + 32 && d[0] == 'A' && d[1] < MAX_ACC && d[1] <= n)
    {
        for (int i = 2; i < len; i++) v[i - 2] = d[i];
        if (!v[0]) v[0] = ' ';               /* ilk bayt 0 yeni biçim demek: eski komut anahtarı ad sanılıp okunabilir olmasın */
        k->set(d[1], v, len - 2);
        touched = d[1];
    }
    else if (len >= 8 + 10 && len <= 8 + 32 && d[0] == 'S' && d[1] < MAX_ACC && d[1] <= n)
    {
        v[0] = 0;
        for (int i = 0; i < 6; i++) v[1 + i] = (uint8_t) clean(d[2 + i]);
        for (int i = 8; i < len; i++) v[i - 1] = d[i];
        k->set(d[1], v, len - 1);
        touched = d[1];
    }
    else if (len == 8 && d[0] == 'R' && d[1] < n)
    {
        int l = k->get(d[1], v, sizeof v);
        if (l > 0 && key_at(v, l))
        {
            if (v[0]) { for (int i = l - 1; i >= 2; i--) v[i + 5] = v[i]; l += 5; v[0] = 0; }   /* eski -> yeni biçim */
            for (int i = 0; i < 6; i++) v[1 + i] = (uint8_t) clean(d[2 + i]);
            k->set(d[1], v, l);
            touched = d[1];
        }
    }
    else if (len == 2 && d[0] == 'D' && d[1] < n)
    {
        for (int i = d[1]; i + 1 < n; i++)
        {
            int l = k->get(i + 1, v, sizeof v);
            if (l > 0) k->set(i, v, l);
        }
        k->set(n - 1, 0, 0);
        touched = d[1]; del = 1;
    }
    else if (len == 3 && d[0] == 'Z')
    {
        int16_t z = (int16_t) (d[1] | d[2] << 8);
        if (z >= -14 * 60 && z <= 14 * 60) k->set(K_ZONE, &z, 2);
    }
    wipe(v, sizeof v);
    if (showing && touched >= 0 && (del ? touched <= cur : touched == cur)) close_code();   /* gösterilen hesap değişti: başka hesabın kodu sessizce görünmesin */
    load(k);
    report(k);                               /* her komuttan sonra liste: telefon kendi kopyasını denetler */
    k->redraw();
}
/* Seçili hesabın kodu; kayıt (anahtar) yalnız burada, kod ekranında okunur. */
static NOINL uint32_t code_of(const KApi *k, uint32_t utc)
{
    uint8_t v[REC_MAX];
    int l = k->get(cur, v, sizeof v), o = l > 0 ? key_at(v, l) : 0;
    uint32_t c = o ? totp6(v + o, l - o, utc) : CODE_NONE;
    wipe(v, sizeof v);
    return c;
}
static NOINL int now(const KApi *k, uint32_t *unix)   /* ModClock (36 bayt) bu çerçevede kalır, kod hesabından önce biter */
{
    ModClock c;
    k->clock(&c);
    *unix = c.unix;
    return c.set;
}
/* Kod ekranı: saati okur, adım ya da hesap değiştiyse kodu yeniden hesaplar. Kalan saniye (1..30), saat ayarsızsa 0.
   draw'dan ayrı: kodu hesaplarken yığında yalnız bu küçük çerçeve olur, ModClock ve ekran yazısı olmaz. */
static NOINL int refresh(const KApi *k)
{
    uint32_t unix;
    if (!now(k, &unix)) return 0;
    uint32_t utc = unix - (uint32_t) (zone * 60);
    uint32_t step = utc / 30u;
    if (step != lastStep || cur != lastAcc) { code = code_of(k, utc); lastStep = step; lastAcc = cur; }
    return (int) (30u - utc % 30u);
}
static void six(char *t, const char *s)
{
    for (int i = 0; i < 6; i++) { char ch = s[i]; t[i] = ch == '7' && (i == 0 || i == 2) ? ')' : ch; }
}
static NOINL void draw(ModDraw *dr, int left)  /* left: refresh'in dönüşü (yalnız kod ekranında) */
{
    char *t = dr->text, s[6];
    t[0] = '2'; t[1] = 'F';
    if (n == 0) { six(t + 4, " nOnE "); return; }
    if (!showing) for (int i = 0; i < 6; i++) s[i] = clean((uint8_t) names[cur][i]);
    else if (!left || code == CODE_NONE) { six(t + 4, "  ----"); return; }
    else
    {
        t[2] = left >= 10 ? (char) ('0' + left / 10) : ' ';
        t[3] = (char) ('0' + left % 10);
        uint32_t v = code;
        for (int i = 5; i >= 0; i--) { s[i] = (char) ('0' + v % 10u); v /= 10u; }
    }
    six(t + 4, s);
}
static void close_code(void) { showing = 0; lastAcc = -1; code = 0; }   /* kodu bellekte tutma */

MOD_MAIN_ATTR
int mod_main(const KApi *k, int ev, void *arg)
{
    switch (ev)
    {
    case MOD_EV_INIT:
        close_code();
        load(k);
        return 1;
    case MOD_EV_KEY:
    {
        int key = (int) (intptr_t) arg;
        if (key == MOD_KEY_L) { if (showing) close_code(); else if (n) { showing = 1; lastAcc = -1; } }
        else if (key == MOD_KEY_A) { if (!showing && n > 1) cur = (cur + 1) % n; }
        else return 0;                       /* A uzun ve L uzun: kullanılmıyor */
        k->redraw();
        return 1;
    }
    case MOD_EV_PHONE:
        phone(k, arg);
        return 1;
    case MOD_EV_DRAW:
        draw(arg, showing && n ? refresh(k) : 0);
        return 1;
    case MOD_EV_HIDE:
        close_code();
        return 1;
    default:
        return 0;
    }
}
