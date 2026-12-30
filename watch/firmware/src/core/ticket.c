#include "ticket.h"
#include "ed25519.h"

TicketResult ticket_check(const uint8_t *t, int n, const uint8_t pk[32], uint32_t build_time,
                          int hw_major, int hw_minor, void (*tick)(void))
{
    if (n != TICKET_LEN) return TICKET_LEN_BAD;
    if (t[0] != 'R' || t[1] != 'O' || t[2] != 'T' || t[3] != '1') return TICKET_MAGIC_BAD;
    if (t[4] != hw_major || t[5] != hw_minor) return TICKET_HW_BAD;
    uint32_t when = (uint32_t) t[8] | (uint32_t) t[9] << 8 | (uint32_t) t[10] << 16 | (uint32_t) t[11] << 24;
    /* Geri dönüş bileti (resmi firmware'e, bayrak 1) çekirdek sürümüne bağlı değildir: telefonda önceden
       hazırlanmış dosya çekirdek güncellense de geçerli kalsın. Yalnız anahtarın kullanıldığı dönemden eski olamaz.
       Eşleşmiş bir cihaz onu yeniden gönderebilir (saati resmi firmware'e döndürür): bilinçli kabul. */
    if (t[6] & 1) { if (when < TICKET_RESTORE_EPOCH) return TICKET_OLD; }
    else if (when <= build_time) return TICKET_OLD;
    uint32_t size = (uint32_t) t[12] | (uint32_t) t[13] << 8 | (uint32_t) t[14] << 16 | (uint32_t) t[15] << 24;
    if (!(t[6] & 1) && (size == 0 || size > 131072u)) return TICKET_LEN_BAD;   /* çekirdek bileti: yükleyici yalnız 32 sayfa siler */
    if (!ed25519_verify(t + 48, t, 48, pk, tick)) return TICKET_SIG_BAD;
    return TICKET_OK;
}

OtaPlan ota_plan(uint8_t flags)
{
    if (flags & TICKET_F_RESTORE) return (OtaPlan) { OTA_PAGES_ALL, 1 };
    return (OtaPlan) { OTA_PAGES_KERNEL, 0 };
}

int ota_erases_page(OtaPlan p, uint32_t page) { return page >= OTA_FIRST_PAGE && page < OTA_FIRST_PAGE + p.pages; }

const char *ticket_error(TicketResult r)
{
    switch (r)
    {
    case TICKET_OK:        return "OK U";
    case TICKET_LEN_BAD:   return "ERR U LEN";
    case TICKET_MAGIC_BAD: return "ERR U MAGIC";
    case TICKET_HW_BAD:    return "ERR U HW";
    case TICKET_OLD:       return "ERR U OLD";
    default:               return "ERR U SIG";
    }
}
