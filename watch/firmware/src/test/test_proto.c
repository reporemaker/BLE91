/* Kripto ve protokol testleri (Mac'te). make firmware-test bu programı test_core'dan sonra çalıştırır. */
#include <stdio.h>
#include <string.h>
#include <stdint.h>
#include "x25519.h"
#include "aead.h"
#include "kdf.h"
#include "proto.h"

static int fails, checks;
#define CHECK(c) do { checks++; if (!(c)) { fails++; printf("HATA %s:%d  %s\n", __FILE__, __LINE__, #c); } } while (0)

static void hex(uint8_t *o, const char *s) { for (size_t i = 0; s[2 * i]; i++) { unsigned v; sscanf(s + 2 * i, "%2x", &v); o[i] = (uint8_t) v; } }

static void test_x25519(void)
{
    uint8_t sk[32], u[32], out[32], want[32];
    /* RFC 7748 §5.2, birinci vektör */
    hex(sk, "a546e36bf0527c9d3b16154b82465edd62144c0ac1fc5a18506a2244ba449ac4");
    hex(u, "e6db6867583030db3594c1a424b15f7c726624ec26b3353b10a903a6d0ab1c4c");
    hex(want, "c3da55379de9c6908e94ea4df28d084f32eccf03491c71f754b4075577a28552");
    CHECK(x25519(out, sk, u, 0) == 1 && memcmp(out, want, 32) == 0);
    /* RFC 7748 §5.2, ikinci vektör (u'nun en üst biti kurulu: maskelemeyi sınar; Python ve OpenSSL ile çapraz doğrulandı) */
    hex(sk, "4b66e9d4d1b4673c5ad22691957d6af5c11b6421e0ea01d42ca4169e7918ba0d");
    hex(u, "e5210f12786811d3f4b7959d0538ae2c31dbe7106fc03c3efc4cd549c715a493");
    hex(want, "95cbde9476e8907d7aade45cb4b873f88b595a68799fa152e6f8f7647aac7957");
    CHECK(x25519(out, sk, u, 0) == 1 && memcmp(out, want, 32) == 0);
    /* RFC 7748 §6.1: Alice ve Bob */
    uint8_t a[32], b[32], pa[32], pb[32], s1[32], s2[32];
    hex(a, "77076d0a7318a57d3c16c17251b26645df4c2f87ebc0992ab177fba51db92c2a");
    hex(b, "5dab087e624a8a4b79e17f8b83800ee66f3bb1292618b6fd1c2f8b27ff88e0eb");
    CHECK(x25519_base(pa, a, 0) == 1);
    hex(want, "8520f0098930a754748b7ddcb43ef75a0dbf3a0d26381af4eba4a98eaa9b4e6a");
    CHECK(memcmp(pa, want, 32) == 0);
    CHECK(x25519_base(pb, b, 0) == 1);
    hex(want, "de9edb7d7b7dc1b4d35b61c2ece435373f8343c85b78674dadfc7e146f882b4f");
    CHECK(memcmp(pb, want, 32) == 0);
    CHECK(x25519(s1, a, pb, 0) == 1 && x25519(s2, b, pa, 0) == 1);
    hex(want, "4a5d9d5ba4ce2de1728e3bf480350f25e07e21c947d19e3376f09b3c1e161742");
    CHECK(memcmp(s1, want, 32) == 0 && memcmp(s2, want, 32) == 0);
    /* düşük mertebeli nokta (u = 0): sonuç sıfır, işlev 0 döner */
    memset(u, 0, 32);
    CHECK(x25519(out, a, u, 0) == 0);
    /* düşük mertebeli ve kanonik olmayan u kodlamaları (Python başvurusu hepsini ValueError ile reddeder) */
    static const char *LOW[] = {
        "0100000000000000000000000000000000000000000000000000000000000000",
        "e0eb7a7c3b41b8ae1656e3faf19fc46ada098deb9c32b1fd866205165f49b800",
        "5f9c95bca3508c24b1d0b1559c83ef5b04445cc4581c8e86d8224eddd09f1157",
        "ecffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff7f",
        "edffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff7f",
        "eeffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff7f" };
    for (int i = 0; i < 6; i++) { hex(u, LOW[i]); memset(out, 0x77, 32); CHECK(x25519(out, a, u, 0) == 0); }
}

static const char SUN[] = "Ladies and Gentlemen of the class of '99: If I could offer you only one tip for the future, sunscreen would be it.";

static void test_aead(void)
{
    uint8_t key[32], nonce[12], buf[200], want[200], tag[16], wtag[16];
    size_t n = strlen(SUN);
    /* RFC 8439 §2.4.2: ChaCha20 şifreleme, sayaç 1 */
    for (int i = 0; i < 32; i++) key[i] = (uint8_t) i;
    hex(nonce, "000000000000004a00000000");
    memcpy(buf, SUN, n);
    chacha20_xor(buf, n, key, 1, nonce);
    hex(want, "6e2e359a2568f98041ba0728dd0d6981e97e7aec1d4360c20a27afccfd9fae0bf91b65c5524733ab8f593dabcd62b3571639d624e65152ab"
              "8f530c359f0861d807ca0dbf500d6a6156a38e088a22b65e52bc514d16ccf806818ce91ab77937365af90bbf74a35be6b40b8eedf2785e42874d");
    CHECK(memcmp(buf, want, n) == 0);
    /* RFC 8439 §2.5.2: Poly1305 */
    hex(key, "85d6be7857556d337f4452fe42d506a80103808afb0db2fd4abff6af4149f51b");
    const char *cfrg = "Cryptographic Forum Research Group";
    poly1305(tag, (const uint8_t *) cfrg, strlen(cfrg), key);
    hex(wtag, "a8061dc1305136c6c22b8baf0c0127a9");
    CHECK(memcmp(tag, wtag, 16) == 0);
    /* Poly1305 uç durumları; etiketler ota/ble91proto.py'nin bağımsız büyük tamsayı uygulamasından */
    uint8_t pk[32], pm[64];
    memset(pm, 0xff, 64);
    memset(pk, 0xff, 32);
    poly1305(tag, pm, 16, pk); hex(wtag, "fbffff17faffff17faffff17faffff17"); CHECK(memcmp(tag, wtag, 16) == 0);
    poly1305(tag, pm, 17, pk); hex(wtag, "7cfe7ff768f81f2763f8bf565df85f86"); CHECK(memcmp(tag, wtag, 16) == 0);
    memset(pk + 16, 0, 16);
    poly1305(tag, pm, 64, pk); hex(wtag, "910fe32bc15fa8d7bca8efe4c7e37eb1"); CHECK(memcmp(tag, wtag, 16) == 0);
    memset(pk, 0, 32);
    poly1305(tag, pm, 32, pk); memset(wtag, 0, 16); CHECK(memcmp(tag, wtag, 16) == 0);
    /* RFC 8439 §2.8.2: AEAD */
    uint8_t aad[12];
    for (int i = 0; i < 32; i++) key[i] = (uint8_t) (0x80 + i);
    hex(nonce, "070000004041424344454647");
    hex(aad, "50515253c0c1c2c3c4c5c6c7");
    CHECK(aead_seal(buf, tag, (const uint8_t *) SUN, n, aad, 12, key, nonce) == 1);
    hex(want, "d31a8d34648e60db7b86afbc53ef7ec2a4aded51296e08fea9e2b5a736ee62d63dbea45e8ca9671282fafb69da92728b1a71de0a9e060b29"
              "05d6a5b67ecd3b3692ddbd7f2d778b8c9803aee328091b58fab324e4fad675945585808b4831d7bc3ff4def08e4b7a9de576d26586cec64b6116");
    hex(wtag, "1ae10b594f09e26a7e902ecbd0600691");
    CHECK(memcmp(buf, want, n) == 0 && memcmp(tag, wtag, 16) == 0);
    uint8_t back[200];
    memset(back, 0xEE, sizeof back);
    CHECK(aead_open(back, buf, n, tag, aad, 12, key, nonce) == 1 && memcmp(back, SUN, n) == 0);
    /* bozulmuş şifreli metin, etiket ve AAD reddedilir; pt'ye dokunulmaz */
    buf[5] ^= 1; memset(back, 0xEE, sizeof back);
    CHECK(aead_open(back, buf, n, tag, aad, 12, key, nonce) == 0 && back[0] == 0xEE);
    buf[5] ^= 1; tag[15] ^= 0x80;
    CHECK(aead_open(back, buf, n, tag, aad, 12, key, nonce) == 0);
    tag[15] ^= 0x80; aad[0] ^= 1;
    CHECK(aead_open(back, buf, n, tag, aad, 12, key, nonce) == 0);
    aad[0] ^= 1;
    /* sınırlar */
    CHECK(aead_seal(buf, tag, buf, AEAD_MAX + 1, aad, 12, key, nonce) == 0);
    CHECK(aead_seal(buf, tag, buf, 10, aad, 17, key, nonce) == 0);
    /* boş metin: yalnız etiket */
    CHECK(aead_seal(buf, tag, buf, 0, aad, 12, key, nonce) == 1 && aead_open(back, buf, 0, tag, aad, 12, key, nonce) == 1);
}

static void test_kdf(void)
{
    uint8_t k[64], out[64], want[64];
    /* RFC 4231 durum 1 ve 2 */
    memset(k, 0x0b, 20);
    hmac256(out, k, 20, (const uint8_t *) "Hi There", 8);
    hex(want, "b0344c61d8db38535ca8afceaf0bf12b881dc200c9833da726e9376c2e32cff7");
    CHECK(memcmp(out, want, 32) == 0);
    hmac256(out, (const uint8_t *) "Jefe", 4, (const uint8_t *) "what do ya want for nothing?", 28);
    hex(want, "5bdcc146bf60754e6a042426089575c75a003f089d2739839dec58b964ec3843");
    CHECK(memcmp(out, want, 32) == 0);
    /* parçalı besleme aynı sonucu verir */
    Hmac256 h;
    hmac256_init(&h, (const uint8_t *) "Jefe", 4);
    hmac256_add(&h, (const uint8_t *) "what do ya ", 11);
    hmac256_add(&h, (const uint8_t *) "want for nothing?", 17);
    hmac256_done(&h, out);
    CHECK(memcmp(out, want, 32) == 0);
    /* RFC 5869 A.1 */
    uint8_t ikm[22], salt[13], info[10];
    memset(ikm, 0x0b, 22);
    for (int i = 0; i < 13; i++) salt[i] = (uint8_t) i;
    for (int i = 0; i < 10; i++) info[i] = (uint8_t) (0xf0 + i);
    CHECK(hkdf256(out, 42, salt, 13, ikm, 22, info, 10) == 1);
    hex(want, "3cb25f25faacd57a90434f64d0362f2a2d2d0a90cf1a5a4c5db02d56ecc4c5bf34007208d5b887185865");
    CHECK(memcmp(out, want, 42) == 0);
    CHECK(hkdf256(out, 65, salt, 13, ikm, 22, info, 10) == 0);
    CHECK(ct_eq(want, want, 42) == 1);
    want[41] ^= 1;
    CHECK(ct_eq(out, want, 42) == 0);
}

static void test_proto_shape(void)
{
    uint8_t pa[32], pw[32], na[16], nw[16], uid[8], addr[6], wid[8], w2[8];
    char code[7], code2[7];
    int seven = 0, bad = 0, same = 0;
    memset(wid, 0x11, 8);
    for (int t = 0; t < 2000; t++)
    {
        for (int i = 0; i < 32; i++) { pa[i] = (uint8_t) (t * 7 + i); pw[i] = (uint8_t) (t * 13 + 3 * i); }
        for (int i = 0; i < 16; i++) { na[i] = (uint8_t) (t + i); nw[i] = (uint8_t) (t ^ (5 * i)); }
        proto_sas(code, wid, pa, pw, na, nw);
        if (code[0] == '7' || code[2] == '7') seven++;
        for (int i = 0; i < 6; i++) if (code[i] < '0' || code[i] > '9') bad++;
        if (code[6] != 0) bad++;
        wid[7] ^= 1; proto_sas(code2, wid, pa, pw, na, nw); wid[7] ^= 1;
        if (!strcmp(code, code2)) same++;
    }
    CHECK(seven == 0 && bad == 0);
    CHECK(same < 10);                 /* 2000 denemede rastlantı beklenen ~0 */
    for (int i = 0; i < 8; i++) uid[i] = (uint8_t) (0x30 + i);
    proto_addr(addr, uid);
    CHECK((addr[5] & 0xC0) == 0xC0);
    proto_wid(wid, uid); proto_wid(w2, uid);
    CHECK(memcmp(wid, w2, 8) == 0);
    uint8_t nonce[12];
    proto_nonce(nonce, 0x01020304u);
    CHECK(nonce[0] == 0 && nonce[3] == 0 && nonce[4] == 4 && nonce[7] == 1 && nonce[8] == 0 && nonce[11] == 0);
}

#include "proto_vectors.h"

static uint8_t pool[96]; static size_t poolAt;
static uint32_t now;
static int randFail, addFail, ticks;
static int vrand(uint8_t *o, size_t n) { if (randFail) return 0; for (size_t i = 0; i < n; i++) o[i] = poolAt < sizeof pool ? pool[poolAt++] : 0xA5; return 1; }
static uint32_t vms(void) { return now; }
static void vtick(void) { ticks++; }
/* Saklama taklidi: yuva seçimi ve en eskinin yerine yazma main.c'nin işi (F9); burada yalnız başarı ya da hata. */
static uint8_t peers[8][40]; static int npeers;
static int findDirty;   /* bulunamayınca key'e çöp yazar: gerçek depo da yarım yazabilir */
static int vfind(const uint8_t id[8], uint8_t key[32]) { for (int i = 0; i < npeers; i++) if (!memcmp(peers[i], id, 8)) { memcpy(key, peers[i] + 8, 32); return 1; } if (findDirty) memset(key, 0x5A, 32); return 0; }
static int vadd(const uint8_t id[8], const uint8_t key[32]) { if (addFail || npeers == 8) return 0; memcpy(peers[npeers], id, 8); memcpy(peers[npeers] + 8, key, 32); npeers++; return 1; }
/* Sahip kartı taklidi (main.c owner_reply yerine): ownLine'ı yazar; ownRet >= 0 ise boy yerine onu döner (hata benzetimi). */
static const char *ownLine = "O|||"; static int ownRet = -1, ownCalls;
static int vowner(char *r, int rmax) { ownCalls++; int n = (int) strlen(ownLine); if (n >= rmax) n = rmax - 1; memcpy(r, ownLine, (size_t) n); r[n] = 0; return ownRet >= 0 ? ownRet : n; }
static const ProtoHw VHW = { vrand, vms, vfind, vadd, vtick, vowner };
static int allzero(const void *v, size_t n) { const uint8_t *b = v; uint8_t a = 0; for (size_t i = 0; i < n; i++) a |= b[i]; return a == 0; }
static int pair_wiped(const Proto *p) { return allzero(p->dh, 32) && allzero(p->nw, 16) && allzero(p->pa, 32) && allzero(p->pw, 32) && allzero(p->na, 16) && allzero(p->code, 7); }

static int hexeq(const char *s, const uint8_t *b, int n) { char h[3]; for (int i = 0; i < n; i++) { snprintf(h, 3, "%02x", b[i]); if (s[2 * i] != h[0] || s[2 * i + 1] != h[1]) return 0; } return 1; }
static int cmd(Proto *p, int window, char *r, const char *head, const uint8_t *a, int an)
{
    uint8_t m[80]; int n = (int) strlen(head);
    memcpy(m, head, (size_t) n); if (an) memcpy(m + n, a, (size_t) an); n += an;
    return proto_open(p, m, n, window, r, 200);
}
static const uint8_t *a1msg(void) { static uint8_t m[56]; memcpy(m, V_ID, 8); memcpy(m + 8, V_NA2, 16); memcpy(m + 24, V_EAP, 32); return m; }
static void fresh(Proto *p) { memcpy(pool, V_RAND, 96); poolAt = 0; npeers = 0; now = 100000; randFail = addFail = 0; proto_init(p, &VHW, V_WID, "x"); proto_window_open(p); }
static void pair_ok(Proto *p, char *r)
{
    cmd(p, 1, r, "P1", V_PA, 32); cmd(p, 1, r, "P2", V_NA, 16); now += PROTO_CONFIRM_MS; proto_confirm(p); cmd(p, 1, r, "P3", V_TAGA, 16);
    proto_take_event(p);
}
static void sess_ok(Proto *p, char *r)   /* kayıt zaten var; NW2 ve ew havuzun 48. baytından */
{
    poolAt = 48; now += PROTO_A1_GAP_MS; cmd(p, 0, r, "A1", a1msg(), 56); cmd(p, 0, r, "A2", V_TA, 16);
}
static int mkframe(uint8_t *f, const uint8_t key[32], uint32_t ctr, const char *pt)
{
    int n = (int) strlen(pt); uint8_t nonce[12];
    f[0] = 'Z'; f[1] = (uint8_t) ctr; f[2] = (uint8_t) (ctr >> 8); f[3] = (uint8_t) (ctr >> 16); f[4] = (uint8_t) (ctr >> 24);
    proto_nonce(nonce, ctr);
    aead_seal(f + 5, f + 5 + n, (const uint8_t *) pt, (size_t) n, f, 5, key, nonce);
    return n + PROTO_OVER;
}

static void test_proto_vectors(void)
{
    Proto p; char r[200]; uint8_t pt[600], out[600];
    fresh(&p); p.ver = "0.2.0-dev16";
    uint8_t a6[6], w8[8]; proto_addr(a6, V_UID); proto_wid(w8, V_UID);
    CHECK(!memcmp(a6, V_ADDR, 6) && !memcmp(w8, V_WID, 8));
    CHECK(cmd(&p, 0, r, "H", 0, 0) > 0 && !strncmp(r, "H|1|0.2.0-dev16|", 16) && hexeq(r + 16, V_WID, 8) && !strcmp(r + 32, "|0|0"));
    CHECK(cmd(&p, 0, r, "P1", V_PA, 32) > 0 && !strcmp(r, "ERR P CLOSED") && proto_take_event(&p) == PE_NONE);
    /* P1: PW ve taahhüt */
    CHECK(cmd(&p, 1, r, "P1", V_PA, 32) == 100);
    CHECK(!strncmp(r, "P1|", 3) && hexeq(r + 3, V_PW, 32) && r[67] == '|' && hexeq(r + 68, V_CW, 16));
    CHECK(proto_code(&p) == 0);
    /* P2: kod ekranda, NW cevapta */
    CHECK(cmd(&p, 1, r, "P2", V_NA, 16) > 0 && !strncmp(r, "P2|", 3) && hexeq(r + 3, V_RAND + 32, 16));
    CHECK(proto_code(&p) && !strcmp(proto_code(&p), V_SAS));
    /* A'ya basılmadan P3: bekle, durum değişmez */
    CHECK(cmd(&p, 1, r, "P3", V_TAGA, 16) > 0 && !strcmp(r, "ERR P WAIT") && proto_code(&p));
    /* kod 1 saniyeden kısa ekrandayken A yok sayılır */
    now += PROTO_CONFIRM_MS - 1;
    CHECK(proto_confirm(&p) == 0);
    now += 1;
    CHECK(proto_confirm(&p) == 1);
    CHECK(cmd(&p, 1, r, "P3", V_TAGA, 16) > 0 && !strncmp(r, "P3|", 3) && hexeq(r + 3, V_TAGW, 16));
    CHECK(npeers == 1 && !memcmp(peers[0], V_ID, 8) && !memcmp(peers[0] + 8, V_K, 32));
    CHECK(proto_take_event(&p) == PE_PAIRED && proto_take_event(&p) == PE_NONE && proto_code(&p) == 0);
    /* oturum yokken çerçeve reddedilir */
    CHECK(proto_unseal(&p, V_F1, V_F1_LEN, pt) == -1);
    /* oturum: A1 (58 bayt), A2 */
    now += PROTO_A1_GAP_MS;
    CHECK(cmd(&p, 0, r, "A1", a1msg(), 56) == 133);
    CHECK(!strncmp(r, "A1|", 3) && hexeq(r + 3, V_RAND + 48, 16) && r[35] == '|' && hexeq(r + 36, V_EWP, 32) && r[100] == '|' && hexeq(r + 101, V_TW, 16));
    CHECK(cmd(&p, 0, r, "A2", V_TA, 16) > 0 && !strcmp(r, "A2|OK") && proto_session(&p));
    CHECK(!memcmp(p.kin, V_KAW, 32) && !memcmp(p.kout, V_KWA, 32));
    /* çerçeveler Python ile bayt bayt aynı */
    CHECK(proto_unseal(&p, V_F1, V_F1_LEN, pt) == 1 && pt[0] == 'S');
    int fn = proto_seal(&p, (const uint8_t *) V_F2_PT, (int) strlen(V_F2_PT), out);
    CHECK(fn == V_F2_LEN && !memcmp(out, V_F2, V_F2_LEN));
    /* tekrar: aynı çerçeve ikinci kez -> red ve oturum kapanır */
    CHECK(proto_unseal(&p, V_F1, V_F1_LEN, pt) == -1 && !proto_session(&p));
}

static void test_proto_negative(void)
{
    Proto p; char r[200]; uint8_t pt[600], bad[64], f[64];
    /* yanlış onay etiketi: kayıt yazılmaz, deneme silinir, pencere kapanmalı */
    fresh(&p);
    cmd(&p, 1, r, "P1", V_PA, 32); cmd(&p, 1, r, "P2", V_NA, 16); now += PROTO_CONFIRM_MS; proto_confirm(&p);
    memcpy(bad, V_TAGA, 16); bad[0] ^= 1;
    CHECK(cmd(&p, 1, r, "P3", bad, 16) > 0 && !strcmp(r, "ERR P TAG") && npeers == 0 && proto_code(&p) == 0 && proto_take_event(&p) == PE_FAILED);
    /* F1: deneme ortasında ikinci P1 -> iptal */
    fresh(&p);
    cmd(&p, 1, r, "P1", V_PA, 32);
    CHECK(cmd(&p, 1, r, "P1", V_PA, 32) > 0 && !strcmp(r, "ERR P STATE") && p.pair == PP_IDLE && proto_take_event(&p) == PE_FAILED);
    /* F1: ikinci P2 -> iptal, kod ekrandan gider */
    fresh(&p);
    cmd(&p, 1, r, "P1", V_PA, 32); cmd(&p, 1, r, "P2", V_NA, 16);
    CHECK(cmd(&p, 1, r, "P2", V_NA, 16) > 0 && !strcmp(r, "ERR P STATE") && proto_code(&p) == 0 && proto_take_event(&p) == PE_FAILED);
    /* F2: kod ekrandayken yeni P1 (kod değiştirme) -> iptal, A artık geçmez */
    fresh(&p);
    cmd(&p, 1, r, "P1", V_PA, 32); cmd(&p, 1, r, "P2", V_NA, 16); now += PROTO_CONFIRM_MS;
    CHECK(cmd(&p, 1, r, "P1", V_PA, 32) > 0 && !strcmp(r, "ERR P STATE") && proto_confirm(&p) == 0);
    /* M ile iptal */
    fresh(&p);
    cmd(&p, 1, r, "P1", V_PA, 32); cmd(&p, 1, r, "P2", V_NA, 16); proto_cancel(&p);
    CHECK(proto_code(&p) == 0 && proto_take_event(&p) == PE_FAILED);
    /* pencere deneme ortasında kapanırsa her şey silinir */
    fresh(&p);
    cmd(&p, 1, r, "P1", V_PA, 32);
    CHECK(cmd(&p, 0, r, "P2", V_NA, 16) > 0 && !strcmp(r, "ERR P CLOSED") && p.pair == PP_IDLE && proto_take_event(&p) == PE_FAILED);
    /* F6: düşük mertebeli açık anahtar P1'de reddedilir, PW gönderilmez */
    fresh(&p); memset(bad, 0, 32);
    CHECK(cmd(&p, 1, r, "P1", bad, 32) > 0 && !strcmp(r, "ERR P KEY") && p.pair == PP_IDLE && proto_take_event(&p) == PE_FAILED);
    /* sıra dışı ve yanlış boylar */
    fresh(&p);
    CHECK(cmd(&p, 1, r, "P2", V_NA, 16) > 0 && !strcmp(r, "ERR P STATE"));
    CHECK(cmd(&p, 1, r, "P1", V_PA, 31) > 0 && !strcmp(r, "ERR P STATE"));
    /* bağlantı kopması denemeyi siler */
    fresh(&p);
    cmd(&p, 1, r, "P1", V_PA, 32); cmd(&p, 1, r, "P2", V_NA, 16); proto_drop(&p);
    CHECK(proto_code(&p) == 0 && proto_take_event(&p) == PE_FAILED);

    /* oturum tarafı */
    fresh(&p); pair_ok(&p, r);
    CHECK(npeers == 1);
    /* bilinmeyen cihaz */
    uint8_t m[56]; memcpy(m, a1msg(), 56); m[0] ^= 0x77;
    now += PROTO_A1_GAP_MS;
    CHECK(cmd(&p, 0, r, "A1", m, 56) > 0 && !strcmp(r, "ERR A UNKNOWN"));
    /* iki A1 arası 2 saniyeden kısa */
    CHECK(cmd(&p, 0, r, "A1", a1msg(), 56) > 0 && !strcmp(r, "ERR A BUSY"));
    /* yanlış oturum etiketi */
    poolAt = 48; now += PROTO_A1_GAP_MS; cmd(&p, 0, r, "A1", a1msg(), 56);
    memcpy(bad, V_TA, 16); bad[3] ^= 4;
    CHECK(cmd(&p, 0, r, "A2", bad, 16) > 0 && !strcmp(r, "ERR A TAG") && !proto_session(&p));
    /* A1 olmadan A2 */
    CHECK(cmd(&p, 0, r, "A2", V_TA, 16) > 0 && !strcmp(r, "ERR A STATE"));
    /* el sıkışması sürerken gelen çerçeve hiçbir şeyi değiştirmez (F5) */
    poolAt = 48; now += PROTO_A1_GAP_MS; cmd(&p, 0, r, "A1", a1msg(), 56);
    CHECK(proto_unseal(&p, V_F1, V_F1_LEN, pt) == -1 && p.authPending);
    CHECK(cmd(&p, 0, r, "A2", V_TA, 16) > 0 && !strcmp(r, "A2|OK"));
    /* oturum varken P ve A hiçbir şeyi değiştirmez (F5) */
    CHECK(cmd(&p, 1, r, "P1", V_PA, 32) > 0 && !strcmp(r, "ERR P STATE") && proto_session(&p) && p.pair == PP_IDLE);
    CHECK(cmd(&p, 0, r, "A1", a1msg(), 56) > 0 && !strcmp(r, "ERR A STATE") && proto_session(&p));
    CHECK(proto_take_event(&p) == PE_NONE);
    /* F4: sayaç atlaması reddedilir */
    int fl = mkframe(f, V_KAW, 2, "S");
    CHECK(proto_unseal(&p, f, fl, pt) == -1 && !proto_session(&p));
    /* bozulmuş çerçeve */
    sess_ok(&p, r);
    memcpy(f, V_F1, V_F1_LEN); f[6] ^= 1;
    CHECK(proto_unseal(&p, f, V_F1_LEN, pt) == -1 && !proto_session(&p));
    /* kısa çerçeve */
    sess_ok(&p, r);
    CHECK(proto_unseal(&p, V_F1, 20, pt) == -1 && !proto_session(&p));
    /* F5: şifreli düz metin A/P/H ile başlayamaz */
    sess_ok(&p, r);
    fl = mkframe(f, V_KAW, 1, "A1");
    CHECK(proto_unseal(&p, f, fl, pt) == -1 && !proto_session(&p));
    /* A1 eşleşme denemesi sürerken reddedilir */
    fresh(&p); pair_ok(&p, r);
    proto_window_open(&p);
    cmd(&p, 1, r, "P1", V_PA, 32);
    now += PROTO_A1_GAP_MS;
    CHECK(cmd(&p, 1, r, "A1", a1msg(), 56) > 0 && !strcmp(r, "ERR A STATE"));
    /* bağlantı kopması oturumu siler */
    fresh(&p); pair_ok(&p, r); sess_ok(&p, r);
    CHECK(proto_session(&p));
    proto_drop(&p);
    CHECK(!proto_session(&p) && proto_unseal(&p, V_F1, V_F1_LEN, pt) == -1);
    /* açık olmayan komut motorun işi değil */
    CHECK(cmd(&p, 0, r, "S", 0, 0) == -1);
}

static void test_proto_review2(void)
{
    Proto p; char r[200]; uint8_t pt[600], f[600], out[600];
    /* N1: pencere başına tek deneme; ilk deneme başarısız olsa da aynı pencerede ikinci P1 geçmez */
    fresh(&p);
    cmd(&p, 1, r, "P1", V_PA, 32);
    CHECK(cmd(&p, 1, r, "P1", V_PA, 32) > 0 && !strcmp(r, "ERR P STATE"));
    CHECK(cmd(&p, 1, r, "P1", V_PA, 32) > 0 && !strcmp(r, "ERR P STATE") && p.pair == PP_IDLE && proto_code(&p) == 0);
    proto_window_open(&p);
    CHECK(cmd(&p, 1, r, "P1", V_PA, 32) == 100);
    /* F2: A'ya basılmış olması yeni denemeye taşınmaz */
    fresh(&p);
    cmd(&p, 1, r, "P1", V_PA, 32); cmd(&p, 1, r, "P2", V_NA, 16); now += PROTO_CONFIRM_MS;
    CHECK(proto_confirm(&p) == 1);
    proto_drop(&p);
    CHECK(pair_wiped(&p) && proto_take_event(&p) == PE_FAILED);
    proto_window_open(&p);
    cmd(&p, 1, r, "P1", V_PA, 32); cmd(&p, 1, r, "P2", V_NA, 16);
    CHECK(cmd(&p, 1, r, "P3", V_TAGA, 16) > 0 && !strcmp(r, "ERR P WAIT"));
    /* silme: başarısızlık, iptal ve başarı sonrası eşleşme değerleri sıfır */
    fresh(&p);
    cmd(&p, 1, r, "P1", V_PA, 32); cmd(&p, 1, r, "P2", V_NA, 16);
    cmd(&p, 1, r, "P2", V_NA, 16);
    CHECK(pair_wiped(&p));
    fresh(&p);
    cmd(&p, 1, r, "P1", V_PA, 32); cmd(&p, 1, r, "P2", V_NA, 16); proto_cancel(&p);
    CHECK(pair_wiped(&p));
    fresh(&p); pair_ok(&p, r);
    CHECK(pair_wiped(&p) && npeers == 1);
    /* CONFIRMED'da yanlış boylu P3 */
    fresh(&p);
    cmd(&p, 1, r, "P1", V_PA, 32); cmd(&p, 1, r, "P2", V_NA, 16); now += PROTO_CONFIRM_MS; proto_confirm(&p);
    CHECK(cmd(&p, 1, r, "P3", V_TAGA, 15) > 0 && !strcmp(r, "ERR P STATE") && npeers == 0 && proto_take_event(&p) == PE_FAILED);
    /* ERR P STORE */
    fresh(&p); addFail = 1;
    cmd(&p, 1, r, "P1", V_PA, 32); cmd(&p, 1, r, "P2", V_NA, 16); now += PROTO_CONFIRM_MS; proto_confirm(&p);
    CHECK(cmd(&p, 1, r, "P3", V_TAGA, 16) > 0 && !strcmp(r, "ERR P STORE") && proto_take_event(&p) == PE_FAILED && pair_wiped(&p));
    /* N2: rastgele sayı hatası: P1 ve A1'e cevap yok */
    fresh(&p); randFail = 1;
    CHECK(cmd(&p, 1, r, "P1", V_PA, 32) == 0 && p.pair == PP_IDLE && proto_take_event(&p) == PE_FAILED && pair_wiped(&p));
    fresh(&p); pair_ok(&p, r); randFail = 1; now += PROTO_A1_GAP_MS;
    CHECK(cmd(&p, 0, r, "A1", a1msg(), 56) == 0 && !p.authPending && allzero(p.k, 32));
    randFail = 0;
    /* N3: oturumun cihaz kimliği oturum boyunca durur, kopunca silinir */
    fresh(&p); pair_ok(&p, r); sess_ok(&p, r);
    CHECK(proto_session(&p) && !memcmp(proto_session_id(&p), V_ID, 8));
    CHECK(allzero(p.k, 32) && allzero(p.ew, 32));                     /* A2 sonrası K ve ew bellekte yok */
    proto_drop(&p);
    CHECK(allzero(proto_session_id(&p), 8));
    /* F3: Z yalnız TA tuttuktan sonra hesaplanır (tick sayacıyla) */
    fresh(&p); pair_ok(&p, r);
    poolAt = 48; now += PROTO_A1_GAP_MS; cmd(&p, 0, r, "A1", a1msg(), 56);
    uint8_t bad[16]; memcpy(bad, V_TA, 16); bad[0] ^= 1;
    ticks = 0;
    CHECK(cmd(&p, 0, r, "A2", bad, 16) > 0 && !strcmp(r, "ERR A TAG") && ticks == 0 && allzero(p.nw2, 16));
    poolAt = 48; now += PROTO_A1_GAP_MS; cmd(&p, 0, r, "A1", a1msg(), 56);
    ticks = 0;
    CHECK(cmd(&p, 0, r, "A2", V_TA, 16) > 0 && !strcmp(r, "A2|OK") && ticks > 0);
    /* F3: geçersiz geçici anahtar (EA = 0) -> ERR A KEY; TA bu A1'e göre hesaplanır */
    fresh(&p); pair_ok(&p, r);
    uint8_t m[56], d[104], ta0[16];
    memcpy(m, V_ID, 8); memcpy(m + 8, V_NA2, 16); memset(m + 24, 0, 32);
    poolAt = 48; now += PROTO_A1_GAP_MS;
    CHECK(cmd(&p, 0, r, "A1", m, 56) == 133);
    memcpy(d, V_ID, 8); memcpy(d + 8, V_NA2, 16); memcpy(d + 24, V_RAND + 48, 16); memset(d + 40, 0, 32); memcpy(d + 72, V_EWP, 32);
    proto_tag(ta0, V_K, "BLE91 oturum a v1", d, sizeof d);
    CHECK(cmd(&p, 0, r, "A2", ta0, 16) > 0 && !strcmp(r, "ERR A KEY") && !proto_session(&p) && !p.authPending);
    /* hız sınırı: ERR A BUSY durumu değiştirmez ve bağlantı kopsa da sürer */
    fresh(&p); pair_ok(&p, r);
    poolAt = 48; now += PROTO_A1_GAP_MS; cmd(&p, 0, r, "A1", a1msg(), 56);
    CHECK(cmd(&p, 0, r, "A1", a1msg(), 56) > 0 && !strcmp(r, "ERR A BUSY") && p.authPending);
    CHECK(cmd(&p, 0, r, "A2", V_TA, 16) > 0 && !strcmp(r, "A2|OK"));
    proto_drop(&p);
    CHECK(cmd(&p, 0, r, "A1", a1msg(), 56) > 0 && !strcmp(r, "ERR A BUSY"));
    /* F5: el sıkışması sürerken P1 hiçbir şeyi değiştirmez */
    poolAt = 48; now += PROTO_A1_GAP_MS; cmd(&p, 0, r, "A1", a1msg(), 56);
    CHECK(cmd(&p, 1, r, "P1", V_PA, 32) > 0 && !strcmp(r, "ERR P STATE") && p.authPending && proto_take_event(&p) == PE_NONE);
    cmd(&p, 0, r, "A2", V_TA, 16);
    /* F4: art arda sayaçlar kabul, alıcı sayacı ilerler */
    int fl = mkframe(f, V_KAW, 1, "S");
    CHECK(proto_unseal(&p, f, fl, pt) == 1);
    fl = mkframe(f, V_KAW, 2, "S");
    CHECK(proto_unseal(&p, f, fl, pt) == 1 && p.cin == 2);
    /* F4: gönderen sınırı */
    p.cout = 0xFFFFFFFDu;
    CHECK(proto_seal(&p, (const uint8_t *) "OK", 2, out) == 23 && out[1] == 0xFE && out[2] == 0xFF && out[3] == 0xFF && out[4] == 0xFF);
    CHECK(proto_seal(&p, (const uint8_t *) "OK", 2, out) == -1 && !proto_session(&p));
    /* F4: çok uzun ve Z ile başlamayan çerçeve */
    sess_ok(&p, r);
    memset(f, 0, sizeof f); f[0] = 'Z';
    CHECK(proto_unseal(&p, f, 534, pt) == -1 && !proto_session(&p));
    sess_ok(&p, r);
    fl = mkframe(f, V_KAW, 1, "S"); f[0] = 'Y';
    CHECK(proto_unseal(&p, f, fl, pt) == -1 && !proto_session(&p));
    /* F5: şifreli düz metin H ya da P ile de başlayamaz */
    sess_ok(&p, r);
    fl = mkframe(f, V_KAW, 1, "H");
    CHECK(proto_unseal(&p, f, fl, pt) == -1 && !proto_session(&p));
    sess_ok(&p, r);
    fl = mkframe(f, V_KAW, 1, "P1");
    CHECK(proto_unseal(&p, f, fl, pt) == -1 && !proto_session(&p));
}


static void hex32(char *dst, const uint8_t *b, int n) { static const char HX[] = "0123456789abcdef"; for (int i = 0; i < n; i++) { dst[2 * i] = HX[b[i] >> 4]; dst[2 * i + 1] = HX[b[i] & 15]; } dst[2 * n] = 0; }

static void test_proto_review3(void)
{
    Proto p; char r[200]; uint8_t pt[600], f[600], out[600], m[56];
    int fl;
    static uint8_t big[513]; memset(big, 'x', 512); big[512] = 0;
    /* N5: deneme yokken bağlantı kopması hakkı silmez */
    fresh(&p);
    proto_drop(&p);
    CHECK(proto_take_event(&p) == PE_NONE);
    CHECK(cmd(&p, 1, r, "P1", V_PA, 32) == 100 && !strncmp(r, "P1|", 3));
    fresh(&p); pair_ok(&p, r); sess_ok(&p, r);
    proto_window_open(&p);
    CHECK(cmd(&p, 1, r, "P1", V_PA, 32) > 0 && !strcmp(r, "ERR P STATE"));
    proto_drop(&p);
    CHECK(cmd(&p, 1, r, "P1", V_PA, 32) == 100 && !strncmp(r, "P1|", 3));
    /* F5 daraltması: A, AR, AW şifreli yoldan geçer; A1x, A2x, H, P2x reddedilir */
    fresh(&p); pair_ok(&p, r); sess_ok(&p, r);
    fl = mkframe(f, V_KAW, 1, "A");
    CHECK(proto_unseal(&p, f, fl, pt) == 1 && pt[0] == 'A' && proto_session(&p));
    fl = mkframe(f, V_KAW, 2, "AR");
    CHECK(proto_unseal(&p, f, fl, pt) == 2 && proto_session(&p));
    fl = mkframe(f, V_KAW, 3, "AWx");
    CHECK(proto_unseal(&p, f, fl, pt) == 3 && proto_session(&p));
    const char *badpt[] = { "A1x", "A2x", "H", "P2x" };
    for (int i = 0; i < 4; i++)
    {
        proto_drop(&p);                    /* yeni oturum: cin = 0, böylece ctr = 1 sayaçtan değil F5'ten reddedilir */
        sess_ok(&p, r);
        CHECK(proto_session(&p) && p.cin == 0);
        fl = mkframe(f, V_KAW, 1, badpt[i]);
        CHECK(proto_unseal(&p, f, fl, pt) == -1 && !proto_session(&p));
    }
    /* alıcı sayacı taşması: cin = 0xFFFFFFFF iken ctr = 0 reddedilir */
    sess_ok(&p, r);
    p.cin = 0xFFFFFFFFu;
    fl = mkframe(f, V_KAW, 0, "S");
    CHECK(proto_unseal(&p, f, fl, pt) == -1 && !proto_session(&p));
    /* proto_session_id: yalnız oturum varken */
    fresh(&p); pair_ok(&p, r);
    CHECK(allzero(proto_session_id(&p), 8));
    poolAt = 48; now += PROTO_A1_GAP_MS; cmd(&p, 0, r, "A1", a1msg(), 56);
    CHECK(p.authPending && allzero(proto_session_id(&p), 8));
    cmd(&p, 0, r, "A2", V_TA, 16);
    CHECK(proto_session(&p) && !memcmp(proto_session_id(&p), V_ID, 8));
    proto_drop(&p);
    CHECK(allzero(proto_session_id(&p), 8));
    /* bilinmeyen kimlik: depo yarım yazsa bile K silinir */
    fresh(&p); pair_ok(&p, r);
    memcpy(m, a1msg(), 56); m[0] ^= 0x77; now += PROTO_A1_GAP_MS; findDirty = 1;
    CHECK(cmd(&p, 0, r, "A1", m, 56) > 0 && !strcmp(r, "ERR A UNKNOWN") && allzero(p.k, 32));
    findDirty = 0;
    /* olay ezilmesi: alınmamış PE_PAIRED ezilmez */
    fresh(&p);
    cmd(&p, 1, r, "P1", V_PA, 32); cmd(&p, 1, r, "P2", V_NA, 16); now += PROTO_CONFIRM_MS; proto_confirm(&p); cmd(&p, 1, r, "P3", V_TAGA, 16);
    CHECK(cmd(&p, 1, r, "P1", V_PA, 32) > 0 && !strcmp(r, "ERR P STATE"));
    CHECK(proto_take_event(&p) == PE_PAIRED && proto_take_event(&p) == PE_NONE);
    fresh(&p);
    cmd(&p, 1, r, "P1", V_PA, 32); cmd(&p, 1, r, "P2", V_NA, 16); now += PROTO_CONFIRM_MS; proto_confirm(&p); cmd(&p, 1, r, "P3", V_TAGA, 16);
    proto_window_open(&p);
    CHECK(proto_take_event(&p) == PE_PAIRED);
    fresh(&p);
    cmd(&p, 1, r, "P1", V_PA, 32); cmd(&p, 1, r, "P2", V_NA, 16); now += PROTO_CONFIRM_MS; proto_confirm(&p); cmd(&p, 1, r, "P3", V_TAGA, 16);
    proto_window_open(&p); cmd(&p, 1, r, "P1", V_PA, 32); proto_cancel(&p);
    CHECK(proto_take_event(&p) == PE_PAIRED);
    /* çerçeve sınırları */
    fresh(&p); pair_ok(&p, r); sess_ok(&p, r);
    fl = mkframe(f, V_KAW, 1, "");
    CHECK(fl == 21 && proto_unseal(&p, f, fl, pt) == 0 && proto_session(&p));
    fl = mkframe(f, V_KAW, 2, (const char *) big);
    CHECK(fl == 533 && proto_unseal(&p, f, fl, pt) == 512 && proto_session(&p));
    CHECK(proto_seal(&p, big, 513, out) == -1 && proto_session(&p));
    CHECK(proto_seal(&p, big, 512, out) == 533 && proto_session(&p));
    proto_drop(&p);
    CHECK(proto_seal(&p, big, 1, out) == -1);
    /* N8: 2 sn sonra yeni A1 el sıkışmasını baştan başlatır; eski TA tutmaz */
    fresh(&p); pair_ok(&p, r);
    poolAt = 48; now += PROTO_A1_GAP_MS; cmd(&p, 0, r, "A1", a1msg(), 56);
    char nw2a[33]; hex32(nw2a, p.nw2, 16);
    poolAt = 0; now += PROTO_A1_GAP_MS;
    CHECK(cmd(&p, 0, r, "A1", a1msg(), 56) == 133 && p.authPending);
    CHECK(strncmp(r + 3, nw2a, 32) != 0 && hexeq(r + 3, V_RAND, 16));
    CHECK(cmd(&p, 0, r, "A2", V_TA, 16) > 0 && !strcmp(r, "ERR A TAG") && !proto_session(&p));
    fresh(&p); pair_ok(&p, r);
    poolAt = 48; now += PROTO_A1_GAP_MS; cmd(&p, 0, r, "A1", a1msg(), 56);
    poolAt = 0; now += PROTO_A1_GAP_MS; cmd(&p, 0, r, "A1", a1msg(), 56);
    {
        uint8_t d[104], t[16];
        memcpy(d, p.id, 8); memcpy(d + 8, p.na2, 16); memcpy(d + 24, p.nw2, 16); memcpy(d + 40, p.ea, 32); memcpy(d + 72, p.ewp, 32);
        proto_tag(t, V_K, "BLE91 oturum a v1", d, sizeof d);
        CHECK(cmd(&p, 0, r, "A2", t, 16) > 0 && !strcmp(r, "A2|OK") && proto_session(&p));
    }
    /* N8: el sıkışması sürerken geçersiz A komutu el sıkışmasını siler */
    for (int i = 0; i < 3; i++)
    {
        fresh(&p); pair_ok(&p, r);
        poolAt = 48; now += PROTO_A1_GAP_MS; cmd(&p, 0, r, "A1", a1msg(), 56);
        CHECK(p.authPending);
        if (i == 0) cmd(&p, 0, r, "A1", a1msg(), 55);        /* yanlış boylu A1 */
        if (i == 1) cmd(&p, 0, r, "A3", V_TA, 16);
        if (i == 2) cmd(&p, 0, r, "A2", V_TA, 15);           /* yanlış boylu A2 */
        CHECK(!p.authPending && allzero(p.k, 32));
        CHECK(cmd(&p, 0, r, "A2", V_TA, 16) > 0 && !strcmp(r, "ERR A STATE") && !proto_session(&p));
    }
    /* H: pencere=1, oturum=1 */
    fresh(&p); pair_ok(&p, r); sess_ok(&p, r);
    CHECK(cmd(&p, 1, r, "H", 0, 0) > 0 && !strncmp(r, "H|1|x|", 6) && hexeq(r + 6, V_WID, 8) && !strcmp(r + 22, "|1|1"));
    CHECK(cmd(&p, 1, r, "H", V_PA, 1) == -1);
    /* P/A biçimleri */
    fresh(&p);
    cmd(&p, 1, r, "P1", V_PA, 32);
    CHECK(cmd(&p, 1, r, "P3", V_TAGA, 16) > 0 && !strcmp(r, "ERR P STATE") && proto_take_event(&p) == PE_FAILED);
    fresh(&p);
    cmd(&p, 1, r, "P1", V_PA, 32); cmd(&p, 1, r, "P2", V_NA, 16); now += PROTO_CONFIRM_MS; proto_confirm(&p);
    CHECK(cmd(&p, 1, r, "P2", V_NA, 16) > 0 && !strcmp(r, "ERR P STATE") && proto_take_event(&p) == PE_FAILED);
    fresh(&p);
    CHECK(cmd(&p, 1, r, "PX", V_PA, 32) > 0 && !strcmp(r, "ERR P STATE") && proto_take_event(&p) == PE_FAILED);
    CHECK(cmd(&p, 0, r, "PX", V_PA, 32) > 0 && !strcmp(r, "ERR P CLOSED"));
    CHECK(cmd(&p, 1, r, "P", 0, 0) == -1 && cmd(&p, 1, r, "A", 0, 0) == -1);
    /* P1 sırasında tick çağrılır */
    fresh(&p); ticks = 0;
    cmd(&p, 1, r, "P1", V_PA, 32);
    CHECK(ticks > 0);
}

/* dev17: proto_pairing (ble_app.c'nin pencere açıkken 20 sn kuralı): P1 kabul edilince 1, deneme bitince (başarılı,
   başarısız, iptal, kopma) 0; reddedilen P1 ve A1/A2 deneme sayılmaz. */
static void test_proto_pairing(void)
{
    Proto p; char r[200]; uint8_t bad[32];
    fresh(&p);
    CHECK(proto_pairing(&p) == 0);                                   /* pencere açık, deneme yok */
    CHECK(cmd(&p, 0, r, "P1", V_PA, 32) > 0 && proto_pairing(&p) == 0);   /* pencere kapalıyken P1: deneme yok */
    fresh(&p);
    cmd(&p, 1, r, "P1", V_PA, 32); CHECK(proto_pairing(&p) == 1);
    cmd(&p, 1, r, "P2", V_NA, 16); CHECK(proto_pairing(&p) == 1);
    now += PROTO_CONFIRM_MS; proto_confirm(&p); CHECK(proto_pairing(&p) == 1);
    cmd(&p, 1, r, "P3", V_TAGA, 16); CHECK(proto_pairing(&p) == 0 && proto_take_event(&p) == PE_PAIRED);   /* başarılı */
    sess_ok(&p, r); CHECK(proto_session(&p) && proto_pairing(&p) == 0);                                     /* oturum deneme değil */
    fresh(&p);
    cmd(&p, 1, r, "P1", V_PA, 32); cmd(&p, 1, r, "P2", V_NA, 16); now += PROTO_CONFIRM_MS; proto_confirm(&p);
    memcpy(bad, V_TAGA, 16); bad[0] ^= 1;
    cmd(&p, 1, r, "P3", bad, 16); CHECK(proto_pairing(&p) == 0 && proto_take_event(&p) == PE_FAILED);      /* başarısız */
    fresh(&p); cmd(&p, 1, r, "P1", V_PA, 32); proto_cancel(&p); CHECK(proto_pairing(&p) == 0);            /* M / pencere süresi */
    fresh(&p); cmd(&p, 1, r, "P1", V_PA, 32); proto_drop(&p); CHECK(proto_pairing(&p) == 0);              /* kopma */
    fresh(&p); memset(bad, 0, 32);
    cmd(&p, 1, r, "P1", bad, 32); CHECK(!strcmp(r, "ERR P KEY") && proto_pairing(&p) == 0);               /* reddedilen P1 */
    fresh(&p); cmd(&p, 1, r, "P2", V_NA, 16); CHECK(proto_pairing(&p) == 0);                              /* sıra dışı */
}

/* Sahip kartı (dev19): 'O' '?' eşleşmesiz, oturumsuz açık komut; hiçbir durumu değiştirmez. 'O' 'W' açık yoldan reddedilir
   (-1 -> ble_app.c "ERR AUTH"). Oturumda ikisi de şifreli geçer (proto_unseal F5'te 'O'yu reddetmez; main.c ble_on_cmd işler). */
static void test_proto_owner(void)
{
    Proto p; char r[200]; uint8_t pt[600], f[600];
    static const char FULL[] = "O|Emek Suna|me@ab.test|+00 76 123 4567";
    fresh(&p); ownLine = FULL; ownRet = -1; ownCalls = 0;
    /* pencere kapalı, oturum yok: okunur */
    CHECK(cmd(&p, 0, r, "O?", 0, 0) == (int) strlen(FULL) && !strcmp(r, FULL) && ownCalls == 1);
    CHECK(!proto_session(&p) && !proto_pairing(&p) && p.armed == 1 && proto_take_event(&p) == PE_NONE);   /* pencerenin hakkı yanmadı */
    CHECK(cmd(&p, 1, r, "O?", 0, 0) > 0 && !strcmp(r, FULL));                                        /* pencere açıkken de */
    /* yalnız tam 2 bayt "O?"; başka her 'O' açık yolda -1 */
    CHECK(cmd(&p, 0, r, "O", 0, 0) == -1 && cmd(&p, 0, r, "O?x", 0, 0) == -1 && cmd(&p, 0, r, "o?", 0, 0) == -1);
    {
        const uint8_t w0[] = { 0 }, menu[] = { 1, 0, 1, 3 };
        CHECK(cmd(&p, 0, r, "OW", w0, 1) == -1);                                                        /* boş değer: silme denemesi */
        CHECK(cmd(&p, 0, r, "OW", (const uint8_t *) "\x00Mallory", 8) == -1);                          /* yazma denemesi */
        CHECK(cmd(&p, 1, r, "OW", (const uint8_t *) "\x02+1", 3) == -1);                               /* pencere açıkken de */
        CHECK(cmd(&p, 0, r, "O", menu, 4) == -1);                                                       /* menü yerleşimi de açık değil */
    }
    CHECK(ownCalls == 2 && !proto_session(&p) && p.armed == 1);
    /* deneme sürerken okuma denemeyi bozmaz: eşleşme ve oturum biter */
    cmd(&p, 1, r, "P1", V_PA, 32);
    CHECK(cmd(&p, 1, r, "O?", 0, 0) > 0 && !strcmp(r, FULL) && proto_pairing(&p) == 1);
    cmd(&p, 1, r, "P2", V_NA, 16);
    CHECK(cmd(&p, 1, r, "O?", 0, 0) > 0 && proto_code(&p) && !strcmp(proto_code(&p), V_SAS));
    now += PROTO_CONFIRM_MS; proto_confirm(&p);
    CHECK(cmd(&p, 1, r, "P3", V_TAGA, 16) > 0 && !strncmp(r, "P3|", 3) && proto_take_event(&p) == PE_PAIRED);
    poolAt = 48; now += PROTO_A1_GAP_MS;
    CHECK(cmd(&p, 0, r, "A1", a1msg(), 56) == 133);
    CHECK(cmd(&p, 0, r, "O?", 0, 0) > 0 && !strcmp(r, FULL) && p.authPending == 1);                  /* A1 ile A2 arası: el sıkışması sürer */
    CHECK(cmd(&p, 0, r, "A2", V_TA, 16) > 0 && !strcmp(r, "A2|OK") && proto_session(&p));
    /* oturum varken açık okuma şifresiz cevaplanır, oturum ve sayaçlar değişmez */
    CHECK(cmd(&p, 0, r, "O?", 0, 0) > 0 && !strcmp(r, FULL) && proto_session(&p) && p.cin == 0 && p.cout == 0);
    CHECK(cmd(&p, 0, r, "OW", (const uint8_t *) "\x00X", 2) == -1 && proto_session(&p));            /* açık yazma oturumda da yok */
    /* şifreli 'O' '?' ve 'O' 'W' F5'ten geçer (main.c işler) */
    int n = mkframe(f, V_KAW, 1, "O?");
    CHECK(proto_unseal(&p, f, n, pt) == 2 && pt[0] == 'O' && pt[1] == '?' && proto_session(&p));
    n = mkframe(f, V_KAW, 2, "OW\x01me@ab.test");
    CHECK(proto_unseal(&p, f, n, pt) == 13 && !memcmp(pt, "OW\x01me@ab.test", 13) && proto_session(&p));
    /* en uzun cevap (128 bayt) tek bildirime sığar: açık 128 <= 150, mühürlü 128 + 21 = 149 <= 150 */
    {
        static char big[129];
        memset(big, 'x', 128); big[0] = 'O'; big[1] = '|'; big[42] = '|'; big[103] = '|'; big[128] = 0;
        ownLine = big;
        CHECK(proto_open(&p, (const uint8_t *) "O?", 2, 0, r, 140) == 128 && !strcmp(r, big));
        CHECK(128 + PROTO_OVER <= 150 && proto_seal(&p, (const uint8_t *) big, 128, f) == 149);
    }
    /* sahip işlevi yok ya da hata dönerse "O|||"; rmax < 140 ise -1 (değişmedi) */
    ownRet = 0; CHECK(cmd(&p, 0, r, "O?", 0, 0) == 4 && !strcmp(r, "O|||"));
    ownRet = 200; CHECK(cmd(&p, 0, r, "O?", 0, 0) == 4 && !strcmp(r, "O|||"));                       /* tampondan büyük boy güvenilmez */
    ownRet = -1; ownLine = FULL;
    CHECK(proto_open(&p, (const uint8_t *) "O?", 2, 0, r, 139) == -1);
    {
        static const ProtoHw NOOWN = { vrand, vms, vfind, vadd, vtick, 0 };
        Proto q; proto_init(&q, &NOOWN, V_WID, "x");
        CHECK(cmd(&q, 0, r, "O?", 0, 0) == 4 && !strcmp(r, "O|||"));
    }
}

int main(void)
{
    test_x25519();
    test_aead();
    test_kdf();
    test_proto_shape();
    test_proto_vectors();
    test_proto_negative();
    test_proto_review2();
    test_proto_review3();
    test_proto_pairing();
    test_proto_owner();
    printf("%d kontrol, %d hata (protokol)\n", checks, fails);
    return fails != 0;
}
