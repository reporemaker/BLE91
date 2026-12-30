/* Saatte onay: bkz. approve.h */
#include "approve.h"

/* now, at'tan en az ms sonra mı. Fark işaretli okunur: now at'tan gerideyse (çağıranın zaman sırası bozuk) süre geçmemiş
   sayılır. İşaretsiz farkla now = at - 1 0xFFFFFFFF olur ve süre geçmiş sayılırdı. 32 bit taşmada da doğru çalışır
   (farklar 2^31 ms'den, ~24 günden küçük). */
static int elapsed(uint32_t now, uint32_t at, uint32_t ms)
{
    return (int32_t) (now - at) >= (int32_t) ms;
}

void approve_start(Approve *a, const char *fp, uint32_t now)
{
    int i = 0;
    for (; i < MOD_FP_LEN && fp && fp[i]; i++) a->fp[i] = fp[i];
    for (; i < MOD_FP_LEN; i++) a->fp[i] = ' ';
    a->fp[MOD_FP_LEN] = 0;
    a->since = now;
    a->armAt = now;
    a->downOk = 0;
    a->shown = 0;
    a->active = 1;
}

/* Ekran camda çizildi (main.c show, lcd_commit'ten sonra): bekleme buradan sayılır. approve_start camı bilmez: başlamak
   ekranın görüldüğü anlamına gelmez (ana döngü 'Y' 'T' ile çizim arasında saniyelerce takılabilir; Düzeltme 1). */
void approve_arm(Approve *a, uint32_t now)
{
    if (a->active) { a->armAt = now; a->downOk = 0; a->shown = 1; }   /* görünmezken başlamış basış sayılmaz */
}

void approve_hide(Approve *a) { a->shown = 0; a->downOk = 0; }      /* yeniden çizilene kadar hiçbir tuş sayılmaz */

/* A'nın basıldığı an (KE_A_DOWN). Bekleme bittiyse bu basış onaylayabilir; değilse bir önceki uygun basış da silinir:
   bırakışta gelen KE_A ancak bekleme bittikten sonra başlamış bir basışınsa onaylar. */
void approve_key_down(Approve *a, uint32_t now)
{
    a->downOk = a->active && a->shown && elapsed(now, a->armAt, APPROVE_ARM_MS);
}

ApproveResult approve_key(Approve *a, int key, uint32_t now)
{
    if (!a->active || !a->shown || !elapsed(now, a->armAt, APPROVE_ARM_MS)) return APPROVE_WAIT;   /* camda değilken tuş yok */
    if (key == MOD_KEY_A && a->downOk) { a->active = 0; a->downOk = 0; return APPROVE_YES; }
    if (key == MOD_KEY_L) { a->active = 0; a->cool = 1; a->coolAt = now; return APPROVE_NO; }
    return APPROVE_WAIT;
}

int approve_open_ok(Approve *a, uint32_t now)
{
    if (a->cool && !elapsed(now, a->coolAt, APPROVE_COOL_MS)) return 0;
    a->cool = 0;
    return 1;
}

uint32_t approve_cool_left(const Approve *a, uint32_t now)
{
    if (!a->cool || elapsed(now, a->coolAt, APPROVE_COOL_MS)) return 0;
    int32_t gone = (int32_t) (now - a->coolAt);
    if (gone < 0) return APPROVE_COOL_MS / 1000u;                   /* saat geri gitti: bütün süre */
    return (APPROVE_COOL_MS - (uint32_t) gone + 999u) / 1000u;
}

ApproveResult approve_tick(Approve *a, uint32_t now)
{
    /* Süresi dolmuş soğuma, onay etkin olmasa da burada silinir (main.c her turda çağırır). coolAt'ı ancak bilet gelince
       okusaydık, 2^31 ms (~24,9 gün) sonra işaretli fark negatife döner ve soğuma ~24,9 gün geri gelirdi. since ve armAt
       böyle bayatlamaz: yalnız etkinken okunur ve onay en çok 30 sn sürer (bu işlev her turda kapatır). */
    if (a->cool && elapsed(now, a->coolAt, APPROVE_COOL_MS)) a->cool = 0;
    if (!a->active || !elapsed(now, a->since, APPROVE_TIMEOUT_MS + 1u)) return APPROVE_WAIT;   /* tam 30 sn'de daha sürer */
    a->active = 0;
    return APPROVE_NO;
}

void approve_text(const Approve *a, uint32_t now, char out[11])
{
    uint32_t d = elapsed(now, a->since, 0) ? now - a->since : 0;   /* now since'ten gerideyse sayfa 1 */
    int page = (int) ((d / APPROVE_PAGE_MS) & 1u);
    out[0] = '?'; out[1] = ' '; out[2] = ' '; out[3] = (char) ('1' + page);
    for (int i = 0; i < 6; i++) out[4 + i] = a->fp[page * 6 + i];
    out[10] = 0;
}
