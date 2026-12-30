/* Pomodoro (BLE91 yazar modülü, emekulas). Yalnız herkese açık SDK: modapi.h.

   Döngü: çalışma, kısa mola, çalışma, ... ; tur sayısı kadar çalışmadan sonra uzun mola, sonra durur.
   Varsayılan 25 / 5 / 15 dk, 4 tur.

   Ekran (10 karakter: 2 sol üst + 2 sağ üst + 6 ana satır):
     sol üst   evre: WO çalışma, SH kısa mola, LO uzun mola (F-91W gün adlarının harfleri: W, S, L ve O, H)
     sağ üst   kaçıncı çalışma, 4. hanede (3. hanede a, d, g bağlı, f yok: rakam orada bozulur)
     ana satır kalan süre MM:SS büyük hanelerde (4..7); 8 ve 9 boş. İki nokta çalışırken yanar, duraklatılınca söner.
               Ana satırın 1. ve 3. hanesinde a ile d bağlı: 7 çizilemez. Dakikanın onlar hanesi 7 olunca (70..79 dk)
               ']' (a, b, c, d) yazılır: 7'nin üst çizgisi ve sağ dikeyi görünür, altta fazladan çizgi.
   Ayar:      sol üst alan kodu (WO, SH, LO dk; rn tur), ana satır "SE" ve sağdaki küçük hanelerde değer.

   Tuşlar (MOD_F_PRESS: kısa A ve L basıldığı an gelir; uzun basışta önce kısa gelir, uzun gelince kısanın
   yaptığı geri alınır):
     A        başlat / duraklat               ayarda: değer +1 (en büyükten sonra en küçüğe)
     L        duraklatılmışken döngüyü sıfırla ayarda: sonraki alan
     L uzun   sıradaki evreye geç
     A uzun   ayara gir                        ayarda: kaydet ve çık
   Ayardayken yüz ekrandan çıkarsa ayar kaydedilmeden kapanır.

   Uygulamadan ayar (çekirdek 0.9.0, manifest.json "settings"): dört süre/tur alanı (id 1..4: çalışma, kısa mola,
   uzun mola, tur). Uygulama yazınca MOD_EV_CONFIG gelir; değerler okunur, geçerli sınıra çekilir. Mevcut ayardan farklıysa
   saatte A uzunla kaydetmenin aynısı yapılır (çalışan döngüye uygula, kendi kaydına yaz); ayar ekranı açıksa kapanır.
   Kural "son yapılan geçerli": uygulama da saat de aynı kayda yazar, hangisi sonra yaptıysa o kalır.

   Süre KApi.ms ile ölçülür (saniye olayı yalnız denetim içindir), fark işaretsiz alınır: 49 günlük taşma zararsız.
   Arka planda (MOD_F_BACKGROUND) yüz ekranda değilken de evre biter: 3 kısa bip, 3 sn ışık, sıradaki evre başlar.
   Kalıcı kayıt yalnız ayarlar: anahtar 0, 4 bayt; yalnız ayar kaydedilirken (A uzun ya da uygulama) ve değer değiştiyse yazılır.
   6. anahtar (uygulamanın yazdığı ayarlar) yalnız okunur; INIT onu okumaz, kendi kaydına (anahtar 0) bakar. */
#include "modapi.h"
#include "settings.h"

enum { PH_WORK, PH_SHORT, PH_LONG };
enum { F_WORK, F_SHORT, F_LONG, F_ROUNDS, F_COUNT };

#define BEEPS     3u
#define BEEP_MS   150u
#define GAP_MS    400u                       /* bir bipin başından ötekinin başına */
#define LIGHT_MS  3000u

static const uint8_t LIM[F_COUNT][2] = { { 1, 90 }, { 1, 30 }, { 1, 60 }, { 2, 8 } };
static const uint8_t DEF[F_COUNT] = { 25, 5, 15, 4 };
static const char PHASE_CODE[3][2] = { { 'W', 'O' }, { 'S', 'H' }, { 'L', 'O' } };
static const char FIELD_CODE[F_COUNT][2] = { { 'W', 'O' }, { 'S', 'H' }, { 'L', 'O' }, { 'r', 'n' } };

typedef struct {
    uint8_t phase, round, running;
    uint32_t left;                           /* duraklatılmışken kalan ms; çalışırken başlatma anındaki kalan */
    uint32_t start;                          /* çalışırken son başlatma anı (KApi.ms) */
} Run;

typedef struct {
    Run run;
    uint8_t field;                           /* 0 ayar kapalı, 1..4 ayarlanan alan */
    uint8_t edit[F_COUNT];
} Snap;                                      /* kısa basışın geri alınabilmesi için */

static struct {
    uint8_t cfg[F_COUNT];
    Snap s;
    Snap undo;
    uint8_t undoKey;                         /* 0 yok; MOD_KEY_A ya da MOD_KEY_L */
    uint8_t shown, beeps;
} S;

/* ---- saf işlevler ---- */

static int cfg_valid(const uint8_t *v)
{
    for (int i = 0; i < F_COUNT; i++) if (v[i] < LIM[i][0] || v[i] > LIM[i][1]) return 0;
    return 1;
}

static int cfg_same(const uint8_t *a, const uint8_t *b)
{
    for (int i = 0; i < F_COUNT; i++) if (a[i] != b[i]) return 0;
    return 1;
}

static void cfg_copy(uint8_t *d, const uint8_t *s) { for (int i = 0; i < F_COUNT; i++) d[i] = s[i]; }

static void cfg_inc(uint8_t *v, int f) { v[f] = v[f] >= LIM[f][1] ? LIM[f][0] : (uint8_t) (v[f] + 1); }

static uint32_t phase_ms(const uint8_t *cfg, int ph)
{
    return (uint32_t) cfg[ph == PH_WORK ? F_WORK : ph == PH_SHORT ? F_SHORT : F_LONG] * 60000u;
}

static void run_reset(Run *r, const uint8_t *cfg)
{
    r->phase = PH_WORK; r->round = 1; r->running = 0;
    r->left = phase_ms(cfg, PH_WORK); r->start = 0;
}

static uint32_t run_left(const Run *r, uint32_t now)
{
    if (!r->running) return r->left;
    uint32_t el = now - r->start;            /* işaretsiz fark: ms taşsa da doğru */
    return el >= r->left ? 0 : r->left - el;
}

static void run_toggle(Run *r, uint32_t now)
{
    if (r->running) { r->left = run_left(r, now); r->running = 0; }
    else { r->start = now; r->running = 1; }
}

/* Sıradaki evre, at anında başlar (çalışıyorsa). Uzun moladan sonra döngü sıfırlanır ve durur: 1 döner. */
static int run_advance(Run *r, const uint8_t *cfg, uint32_t at)
{
    if (r->phase == PH_WORK) r->phase = r->round >= cfg[F_ROUNDS] ? PH_LONG : PH_SHORT;
    else if (r->phase == PH_SHORT) { r->phase = PH_WORK; r->round++; }
    else { run_reset(r, cfg); return 1; }
    r->left = phase_ms(cfg, r->phase);
    r->start = at;
    return 0;
}

/* Biten evre sayısı (0 ya da daha çok). Sıradaki evre bitiş anından sayılır: denetim gecikse de kayma olmaz. */
static int run_tick(Run *r, const uint8_t *cfg, uint32_t now)
{
    int ended = 0;
    while (r->running && ended < 32 && now - r->start >= r->left)
    {
        uint32_t at = r->start + r->left;
        ended++;
        if (run_advance(r, cfg, at)) break;
    }
    return ended;
}

static char digit(int v) { return (char) ('0' + v); }

static void format(char *t, uint8_t *colon, const Snap *s, uint32_t now)
{
    for (int i = 0; i < 10; i++) t[i] = ' ';
    if (s->field)
    {
        int f = s->field - 1, v = s->edit[f];
        t[0] = FIELD_CODE[f][0]; t[1] = FIELD_CODE[f][1];
        t[4] = 'S'; t[5] = 'E';
        if (v >= 10) t[8] = digit(v / 10);
        t[9] = digit(v % 10);
        *colon = 0;
        return;
    }
    const Run *r = &s->run;
    uint32_t secs = (run_left(r, now) + 999u) / 1000u;
    int mm = (int) (secs / 60u), ss = (int) (secs % 60u);
    t[0] = PHASE_CODE[r->phase][0]; t[1] = PHASE_CODE[r->phase][1];
    t[3] = digit(r->round > 9 ? 9 : r->round);
    t[4] = mm / 10 == 7 ? ']' : digit(mm / 10 % 10);
    t[5] = digit(mm % 10);
    t[6] = digit(ss / 10);
    t[7] = digit(ss % 10);
    *colon = r->running;
}

/* Kaydedilen ayar: duraklatılmış ve dokunulmamış evre (kalan = eski tam süre) yeni süreyle başlar; ötekiler sıradaki evrede. */
static void cfg_apply(Run *r, const uint8_t *old, const uint8_t *nw)
{
    if (!r->running && r->left == phase_ms(old, r->phase)) r->left = phase_ms(nw, r->phase);
}

/* Yeni ayarı uygula ve kaydet (saatteki A uzun ve uygulamadan gelen ayar ortak): değişmediyse hiçbir şey yapmaz. */
static void cfg_commit(const KApi *k, const uint8_t *nw)
{
    if (cfg_same(nw, S.cfg)) return;
    uint8_t old[F_COUNT];
    cfg_copy(old, S.cfg);
    cfg_copy(S.cfg, nw);
    k->set(0, S.cfg, F_COUNT);
    cfg_apply(&S.s.run, old, S.cfg);
}

/* ---- çekirdekle bağ ---- */

static void alert(const KApi *k)
{
    k->beep(BEEP_MS);
    S.beeps = BEEPS - 1u;
    k->timer(GAP_MS);
    k->light(LIGHT_MS);
}

static void key(const KApi *k, int kk)
{
    uint32_t now = k->ms();
    Snap *s = &S.s;
    if (kk == MOD_KEY_A || kk == MOD_KEY_L)
    {
        S.undo = *s; S.undoKey = (uint8_t) kk;
        if (s->field)
        {
            if (kk == MOD_KEY_A) cfg_inc(s->edit, s->field - 1);
            else s->field = (uint8_t) (s->field % F_COUNT + 1);
        }
        else if (kk == MOD_KEY_A) run_toggle(&s->run, now);
        else if (!s->run.running) run_reset(&s->run, S.cfg);
        return;
    }
    /* uzun: aynı basışın kısa olayını geri al */
    if ((kk == MOD_KEY_A_LONG && S.undoKey == MOD_KEY_A) || (kk == MOD_KEY_L_LONG && S.undoKey == MOD_KEY_L)) *s = S.undo;
    S.undoKey = 0;
    if (kk == MOD_KEY_A_LONG)
    {
        if (!s->field) { cfg_copy(s->edit, S.cfg); s->field = 1; return; }
        cfg_commit(k, s->edit);
        s->field = 0;
    }
    else if (kk == MOD_KEY_L_LONG && !s->field) run_advance(&s->run, S.cfg, now);
}

int mod_main(const KApi *k, int ev, void *arg)
{
    switch (ev)
    {
    case MOD_EV_INIT:
    {
        uint8_t v[F_COUNT];
        if (k->get(0, v, F_COUNT) == F_COUNT && cfg_valid(v)) cfg_copy(S.cfg, v);
        else cfg_copy(S.cfg, DEF);
        run_reset(&S.s.run, S.cfg);
        S.s.field = 0; S.undoKey = 0; S.beeps = 0;
        return 1;
    }
    case MOD_EV_CONFIG:
    {
        uint8_t v[F_COUNT];
        for (int i = 0; i < F_COUNT; i++) v[i] = (uint8_t) mod_setting_int(k, i + 1, DEF[i], LIM[i][0], LIM[i][1]);
        if (cfg_same(v, S.cfg)) return 1;
        cfg_commit(k, v);
        S.s.field = 0;                       /* ayar ekranı açıksa kapanır; son yapılan geçerli */
        S.undoKey = 0;
        if (S.shown) k->redraw();
        return 1;
    }
    case MOD_EV_SHOW:
        S.shown = 1;
        return 1;
    case MOD_EV_HIDE:
        S.shown = 0;
        S.s.field = 0;                       /* kaydedilmemiş ayar atılır */
        S.undoKey = 0;
        return 1;
    case MOD_EV_SECOND:
        if (run_tick(&S.s.run, S.cfg, k->ms()))
        {
            S.undoKey = 0;                   /* evre değişti: basılı tuşun kısası artık geri alınmaz */
            alert(k);
            if (S.shown) k->redraw();
        }
        else if (S.shown && S.s.run.running && !S.s.field) k->redraw();
        return 1;
    case MOD_EV_TIMER:
        if (S.beeps)
        {
            k->beep(BEEP_MS);
            if (--S.beeps) k->timer(GAP_MS);
        }
        return 1;
    case MOD_EV_KEY:
    {
        int kk = (int) (intptr_t) arg;
        if (kk < MOD_KEY_A || kk > MOD_KEY_L_LONG) return 0;
        key(k, kk);
        return 1;
    }
    case MOD_EV_DRAW:
    {
        ModDraw *d = arg;
        format(d->text, &d->colon, &S.s, k->ms());
        return 1;
    }
    default:
        return 0;
    }
}
