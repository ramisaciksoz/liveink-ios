// Birlikte çal için yerel ses (S257) — taşınabilir C çekirdeği. Ayrıntı: yerelses.h, YEREL-SES-tel-protokolu-v1.md
#include "yerelses.h"

#include <math.h>
#include <pthread.h>
#include <stdatomic.h>
#include <stdlib.h>
#include <string.h>

#include "opus.h"

// ---------------------------------------------------------------- bayt sırası

static void be16(uint8_t *p, uint16_t v) { p[0] = (uint8_t)(v >> 8); p[1] = (uint8_t)v; }
static void be32(uint8_t *p, uint32_t v) { p[0] = (uint8_t)(v >> 24); p[1] = (uint8_t)(v >> 16); p[2] = (uint8_t)(v >> 8); p[3] = (uint8_t)v; }
static void be64(uint8_t *p, uint64_t v) { be32(p, (uint32_t)(v >> 32)); be32(p + 4, (uint32_t)v); }
static uint16_t rd16(const uint8_t *p) { return (uint16_t)(((uint16_t)p[0] << 8) | p[1]); }
static uint32_t rd32(const uint8_t *p) { return ((uint32_t)p[0] << 24) | ((uint32_t)p[1] << 16) | ((uint32_t)p[2] << 8) | (uint32_t)p[3]; }
static uint64_t rd64(const uint8_t *p) { return ((uint64_t)rd32(p) << 32) | rd32(p + 4); }

// ---------------------------------------------------------------- başlık, rapor

void ys_baslik_yaz(uint8_t c[YS_BASLIK_BOYU], const ys_baslik *b) {
    c[0] = YS_ISARET;
    c[1] = b->tur;
    c[2] = b->kodek;
    c[3] = b->bayrak;
    be32(c + 4, b->oturum);
    be64(c + 8, b->sayac);
    be32(c + 16, b->saat);
}

int ys_baslik_oku(const uint8_t *g, size_t boy, ys_baslik *b) {
    if (g == NULL || boy < YS_BASLIK_BOYU || g[0] != YS_ISARET) return -1;
    b->tur = g[1];
    b->kodek = g[2];
    b->bayrak = g[3];
    b->oturum = rd32(g + 4);
    b->sayac = rd64(g + 8);
    b->saat = rd32(g + 16);
    return 0;
}

void ys_rapor_yaz(uint8_t c[YS_RAPOR_BOYU], const ys_rapor *r) {
    be32(c, r->alinan);
    be32(c + 4, r->kayip);
    be16(c + 8, r->tampon_x10);
    be16(c + 10, r->gec);
    be16(c + 12, (uint16_t)r->kayma_ppm);
    be16(c + 14, r->giris_x10);
    be16(c + 16, r->cikis_x10);
    be16(c + 18, 0);
}

int ys_rapor_oku(const uint8_t *g, size_t boy, ys_rapor *r) {
    if (g == NULL || boy < YS_RAPOR_BOYU) return -1;
    r->alinan = rd32(g);
    r->kayip = rd32(g + 4);
    r->tampon_x10 = rd16(g + 8);
    r->gec = rd16(g + 10);
    r->kayma_ppm = (int16_t)rd16(g + 12);
    r->giris_x10 = rd16(g + 14);
    r->cikis_x10 = rd16(g + 16);
    return 0;
}

// ---------------------------------------------------------------- tekrar penceresi

#define YS_PENCERE 1024

struct ys_pencere {
    uint64_t en_yuksek;
    uint64_t harita[YS_PENCERE / 64];
    int bos;
};

ys_pencere *ys_pencere_kur(void) {
    ys_pencere *p = calloc(1, sizeof *p);
    if (p) p->bos = 1;
    return p;
}

void ys_pencere_birak(ys_pencere *p) { free(p); }

static int pencere_bit(const ys_pencere *p, uint64_t s) {
    uint64_t i = s % YS_PENCERE;
    return (int)((p->harita[i / 64] >> (i % 64)) & 1u);
}

static void pencere_koy(ys_pencere *p, uint64_t s, int deger) {
    uint64_t i = s % YS_PENCERE;
    if (deger) p->harita[i / 64] |= (1ull << (i % 64));
    else p->harita[i / 64] &= ~(1ull << (i % 64));
}

int ys_pencere_yeni_mi(const ys_pencere *p, uint64_t s) {
    if (p->bos || s > p->en_yuksek) return 1;
    if (p->en_yuksek - s >= YS_PENCERE) return 0;
    return !pencere_bit(p, s);
}

void ys_pencere_isle(ys_pencere *p, uint64_t s) {
    if (p->bos) {
        p->bos = 0;
        p->en_yuksek = s;
        memset(p->harita, 0, sizeof p->harita);
    } else if (s > p->en_yuksek) {
        if (s - p->en_yuksek >= YS_PENCERE) {
            memset(p->harita, 0, sizeof p->harita);
        } else {
            for (uint64_t k = p->en_yuksek + 1; k < s; k++) pencere_koy(p, k, 0);
        }
        p->en_yuksek = s;
    } else if (p->en_yuksek - s >= YS_PENCERE) {
        return;
    }
    pencere_koy(p, s, 1);
}

// ---------------------------------------------------------------- halka

struct ys_halka {
    float *veri;
    uint32_t kapasite;
    uint32_t maske;
    _Atomic uint32_t yaz;
    _Atomic uint32_t oku;
};

ys_halka *ys_halka_kur(uint32_t istenen) {
    uint32_t kap = 64;
    while (kap < istenen && kap < (1u << 24)) kap <<= 1;
    ys_halka *h = calloc(1, sizeof *h);
    if (h == NULL) return NULL;
    h->veri = calloc(kap, sizeof(float));
    if (h->veri == NULL) {
        free(h);
        return NULL;
    }
    h->kapasite = kap;
    h->maske = kap - 1;
    atomic_init(&h->yaz, 0);
    atomic_init(&h->oku, 0);
    return h;
}

void ys_halka_birak(ys_halka *h) {
    if (h == NULL) return;
    free(h->veri);
    free(h);
}

uint32_t ys_halka_dolu(const ys_halka *h) {
    ys_halka *d = (ys_halka *)h;
    uint32_t y = atomic_load_explicit(&d->yaz, memory_order_acquire);
    uint32_t o = atomic_load_explicit(&d->oku, memory_order_acquire);
    return y - o;
}

uint32_t ys_halka_bos(const ys_halka *h) { return h->kapasite - ys_halka_dolu(h); }

uint32_t ys_halka_yaz(ys_halka *h, const float *kaynak, uint32_t n) {
    uint32_t y = atomic_load_explicit(&h->yaz, memory_order_relaxed);
    uint32_t o = atomic_load_explicit(&h->oku, memory_order_acquire);
    uint32_t bos = h->kapasite - (y - o);
    if (n > bos) n = bos;
    for (uint32_t i = 0; i < n; i++) h->veri[(y + i) & h->maske] = kaynak[i];
    atomic_store_explicit(&h->yaz, y + n, memory_order_release);
    return n;
}

uint32_t ys_halka_oku(ys_halka *h, float *hedef, uint32_t n) {
    uint32_t o = atomic_load_explicit(&h->oku, memory_order_relaxed);
    uint32_t y = atomic_load_explicit(&h->yaz, memory_order_acquire);
    uint32_t dolu = y - o;
    if (n > dolu) n = dolu;
    for (uint32_t i = 0; i < n; i++) hedef[i] = h->veri[(o + i) & h->maske];
    atomic_store_explicit(&h->oku, o + n, memory_order_release);
    return n;
}

uint32_t ys_halka_at(ys_halka *h, uint32_t n) {
    uint32_t o = atomic_load_explicit(&h->oku, memory_order_relaxed);
    uint32_t y = atomic_load_explicit(&h->yaz, memory_order_acquire);
    uint32_t dolu = y - o;
    if (n > dolu) n = dolu;
    atomic_store_explicit(&h->oku, o + n, memory_order_release);
    return n;
}

// ---------------------------------------------------------------- kodlayıcı

struct ys_kodlayici {
    int kodek;
    int cerceve;
    OpusEncoder *opus;
};

ys_kodlayici *ys_kodlayici_kur(int kodek, int cerceve, int bit_hizi) {
    if (cerceve != 120 && cerceve != 240 && cerceve != 480) return NULL;
    if (kodek != YS_KODEK_OPUS && kodek != YS_KODEK_PCM16) return NULL;
    ys_kodlayici *k = calloc(1, sizeof *k);
    if (k == NULL) return NULL;
    k->kodek = kodek;
    k->cerceve = cerceve;
    if (kodek == YS_KODEK_OPUS) {
        int hata = OPUS_OK;
        k->opus = opus_encoder_create(YS_ORNEKLEME, 1, OPUS_APPLICATION_RESTRICTED_LOWDELAY, &hata);
        if (k->opus == NULL || hata != OPUS_OK) {
            free(k);
            return NULL;
        }
        if (bit_hizi <= 0) bit_hizi = 128000;
        if (bit_hizi < 64000) bit_hizi = 64000;
        if (bit_hizi > 256000) bit_hizi = 256000;
        opus_encoder_ctl(k->opus, OPUS_SET_BITRATE(bit_hizi));
        opus_encoder_ctl(k->opus, OPUS_SET_VBR(0));
        opus_encoder_ctl(k->opus, OPUS_SET_COMPLEXITY(5));
        opus_encoder_ctl(k->opus, OPUS_SET_SIGNAL(OPUS_SIGNAL_MUSIC));
    }
    return k;
}

void ys_kodlayici_birak(ys_kodlayici *k) {
    if (k == NULL) return;
    if (k->opus) opus_encoder_destroy(k->opus);
    free(k);
}

int ys_kodlayici_cerceve(const ys_kodlayici *k) { return k->cerceve; }

int ys_kodla(ys_kodlayici *k, const float *pcm, uint8_t *c, int en_cok) {
    if (k->kodek == YS_KODEK_OPUS) return opus_encode_float(k->opus, pcm, k->cerceve, c, en_cok);
    if (en_cok < k->cerceve * 2) return -1;
    for (int i = 0; i < k->cerceve; i++) {
        float s = pcm[i];
        if (s > 1.0f) s = 1.0f;
        if (s < -1.0f) s = -1.0f;
        int16_t v = (int16_t)lrintf(s * 32767.0f);
        c[2 * i] = (uint8_t)(v & 0xFF);
        c[2 * i + 1] = (uint8_t)(((uint16_t)v >> 8) & 0xFF);
    }
    return k->cerceve * 2;
}

// ---------------------------------------------------------------- alıcı

#define YS_YUVA 128
#define YS_DURAKLAMA_US 250000   // bu kadar paket gelmezse akış durmuş sayılır (kayıp sayılmaz)
#define YS_KAYMA_US 200000       // tampon bu kadar uzun hedefin üstünde / altındaysa örnek atılır / eklenir
#define YS_EN_COK_HEDEF (YS_ORNEKLEME * 60 / 1000)
#define YS_KUTU 240              // varış gecikmesi çizelgesi: 0,5 ms'lik 240 kutu (120 ms)
#define YS_KUTU_US 500.0
#define YS_UNUTMA_S 2.0          // çizelge son ~2 sn'yi tutar

typedef struct {
    int dolu;
    uint32_t saat;
    int kodek;
    int boy;
    uint8_t veri[YS_EN_COK_YUK];
} ys_yuva;

struct ys_alici {
    pthread_mutex_t kilit;
    ys_yuva yuva[YS_YUVA];
    ys_halka *halka;
    OpusDecoder *opus;

    int basladi;
    uint32_t beklenen;
    int son_cerceve;
    int son_kodek;
    uint32_t rt_cerceve;
    uint64_t son_varis_us;
    int kayma_yon;                // +1 fazla, −1 az, 0 yerinde
    uint64_t kayma_basladi_us;
    uint32_t son_paketten_gizlenen;

    int titresim_var;
    double onceki_gecis_us;
    double titresim_us;
    double kutu[YS_KUTU];         // göreli varış gecikmesi çizelgesi (üstel unutmalı)
    double kutu_toplam;
    double gecis_min_simdi, gecis_min_onceki;
    uint64_t pencere_bas_us, onceki_varis_us;
    double yuzde95_us;

    int kayma_var;
    uint32_t onceki_saat_ham;
    int64_t saat_acik;
    int64_t ilk_saat_acik;
    uint64_t ilk_varis_us;
    double kayma_ppm;

    uint32_t alinan, kayip, gec, gizlenen, atilan, eklenen;
    _Atomic uint32_t eksik;
    _Atomic int caliyor;
    double tampon_ort;
    uint32_t son_hedef;
    float pcm[YS_EN_COK_CERCEVE];
};

ys_alici *ys_alici_kur(uint32_t halka_kapasite) {
    ys_alici *a = calloc(1, sizeof *a);
    if (a == NULL) return NULL;
    int hata = OPUS_OK;
    a->opus = opus_decoder_create(YS_ORNEKLEME, 1, &hata);
    a->halka = ys_halka_kur(halka_kapasite < 4096 ? 4096 : halka_kapasite);
    if (a->opus == NULL || hata != OPUS_OK || a->halka == NULL || pthread_mutex_init(&a->kilit, NULL) != 0) {
        if (a->opus) opus_decoder_destroy(a->opus);
        ys_halka_birak(a->halka);
        free(a);
        return NULL;
    }
    a->son_cerceve = 120;
    a->son_kodek = YS_KODEK_YOK;
    a->rt_cerceve = 256;
    atomic_init(&a->eksik, 0);
    atomic_init(&a->caliyor, 0);
    return a;
}

void ys_alici_birak(ys_alici *a) {
    if (a == NULL) return;
    pthread_mutex_destroy(&a->kilit);
    opus_decoder_destroy(a->opus);
    ys_halka_birak(a->halka);
    free(a);
}

void ys_alici_rt_cerceve(ys_alici *a, uint32_t ornek) {
    pthread_mutex_lock(&a->kilit);
    a->rt_cerceve = ornek < 32 ? 32 : (ornek > 4096 ? 4096 : ornek);
    pthread_mutex_unlock(&a->kilit);
}

static int fark(uint32_t x, uint32_t y) { return (int)(int32_t)(x - y); }  // taşmaya dayanıklı x − y

void ys_alici_paket(ys_alici *a, uint32_t saat, int kodek, const uint8_t *yuk, int boy, uint64_t varis_us) {
    if (yuk == NULL || boy <= 0 || boy > YS_EN_COK_YUK) return;
    if (kodek != YS_KODEK_OPUS && kodek != YS_KODEK_PCM16) return;
    pthread_mutex_lock(&a->kilit);
    a->alinan++;
    a->son_varis_us = varis_us;

    if (!a->kayma_var) {  // örnek saatini aç (taşmayı izle), varış titreşimi ve saat kayması
        a->kayma_var = 1;
        a->onceki_saat_ham = saat;
        a->saat_acik = saat;
        a->ilk_saat_acik = saat;
        a->ilk_varis_us = varis_us;
    } else {
        a->saat_acik += fark(saat, a->onceki_saat_ham);
        a->onceki_saat_ham = saat;
    }
    double saat_us = (double)a->saat_acik * 1e6 / YS_ORNEKLEME;
    double gecis = (double)varis_us - saat_us;
    if (a->titresim_var) {
        double d = fabs(gecis - a->onceki_gecis_us);
        a->titresim_us += (d - a->titresim_us) / 16.0;
    } else {
        a->gecis_min_simdi = a->gecis_min_onceki = gecis;
        a->pencere_bas_us = a->onceki_varis_us = varis_us;
    }
    a->titresim_var = 1;
    a->onceki_gecis_us = gecis;
    if (varis_us - a->pencere_bas_us > 1000000) {  // en küçük geçiş süresi: iki 1 sn'lik pencerenin enküçüğü (saat kaymasını izler)
        a->gecis_min_onceki = a->gecis_min_simdi;
        a->gecis_min_simdi = gecis;
        a->pencere_bas_us = varis_us;
    }
    if (gecis < a->gecis_min_simdi) a->gecis_min_simdi = gecis;
    double taban = a->gecis_min_simdi < a->gecis_min_onceki ? a->gecis_min_simdi : a->gecis_min_onceki;
    double unut = exp(-(double)(varis_us - a->onceki_varis_us) / (YS_UNUTMA_S * 1e6));
    a->onceki_varis_us = varis_us;
    a->kutu_toplam = 0;
    for (int k = 0; k < YS_KUTU; k++) {
        a->kutu[k] *= unut;
        a->kutu_toplam += a->kutu[k];
    }
    int kutu = (int)((gecis - taban) / YS_KUTU_US);
    if (kutu < 0) kutu = 0;
    if (kutu >= YS_KUTU) kutu = YS_KUTU - 1;
    a->kutu[kutu] += 1.0;
    a->kutu_toplam += 1.0;
    double birikim = 0;
    for (int k = 0; k < YS_KUTU; k++) {  // gecikmelerin %95'i bu sınırın altında
        birikim += a->kutu[k];
        if (birikim >= 0.95 * a->kutu_toplam) {
            a->yuzde95_us = (k + 1) * YS_KUTU_US;
            break;
        }
    }
    double ses_s = (double)(a->saat_acik - a->ilk_saat_acik) / YS_ORNEKLEME;
    double gercek_s = (double)(varis_us - a->ilk_varis_us) / 1e6;
    if (ses_s >= 10.0 && gercek_s > 1.0) a->kayma_ppm = (ses_s / gercek_s - 1.0) * 1e6;

    if (a->basladi && fark(saat, a->beklenen) < 0) {
        a->gec++;
        pthread_mutex_unlock(&a->kilit);
        return;
    }
    a->son_paketten_gizlenen = 0;
    int bos = -1;
    for (int i = 0; i < YS_YUVA; i++) {
        if (a->yuva[i].dolu) {
            if (a->yuva[i].saat == saat) {  // aynısı zaten var
                pthread_mutex_unlock(&a->kilit);
                return;
            }
        } else if (bos < 0) {
            bos = i;
        }
    }
    if (bos < 0) {  // yer yok: en eskiyi at
        bos = 0;
        for (int i = 1; i < YS_YUVA; i++)
            if (fark(a->yuva[i].saat, a->yuva[bos].saat) < 0) bos = i;
        a->gec++;
    }
    ys_yuva *y = &a->yuva[bos];
    y->dolu = 1;
    y->saat = saat;
    y->kodek = kodek;
    y->boy = boy;
    memcpy(y->veri, yuk, (size_t)boy);
    pthread_mutex_unlock(&a->kilit);
}

static int yuva_bul(const ys_alici *a, uint32_t saat) {
    for (int i = 0; i < YS_YUVA; i++)
        if (a->yuva[i].dolu && a->yuva[i].saat == saat) return i;
    return -1;
}

static void bayatlari_at(ys_alici *a) {  // sırası geçmiş paketler: geç
    for (int i = 0; i < YS_YUVA; i++) {
        if (a->yuva[i].dolu && fark(a->yuva[i].saat, a->beklenen) < 0) {
            a->yuva[i].dolu = 0;
            a->gec++;
        }
    }
}

static int en_erken(const ys_alici *a) {
    int en = -1;
    for (int i = 0; i < YS_YUVA; i++)
        if (a->yuva[i].dolu && (en < 0 || fark(a->yuva[i].saat, a->yuva[en].saat) < 0)) en = i;
    return en;
}

static uint32_t bekleyen_ornek(const ys_alici *a) {
    uint32_t n = 0;
    for (int i = 0; i < YS_YUVA; i++)
        if (a->yuva[i].dolu) n += (uint32_t)a->son_cerceve;
    return n;
}

static uint32_t hedef_hesapla(ys_alici *a) {
    uint32_t cer = (uint32_t)(a->son_cerceve > 0 ? a->son_cerceve : 120);
    uint32_t tit = (uint32_t)(a->yuzde95_us * YS_ORNEKLEME / 1e6);  // son ~2 sn'deki varış gecikmelerinin %95'i
    uint32_t h = a->rt_cerceve + cer + tit;
    if (h < a->rt_cerceve + 2 * cer) h = a->rt_cerceve + 2 * cer;
    if (h > YS_EN_COK_HEDEF) h = YS_EN_COK_HEDEF;
    a->son_hedef = h;
    return h;
}

static int coz(ys_alici *a, const ys_yuva *y) {
    if (y->kodek == YS_KODEK_OPUS) {
        a->son_kodek = YS_KODEK_OPUS;
        return opus_decode_float(a->opus, y->veri, y->boy, a->pcm, YS_EN_COK_CERCEVE, 0);
    }
    int n = y->boy / 2;
    if (n > YS_EN_COK_CERCEVE) n = YS_EN_COK_CERCEVE;
    for (int i = 0; i < n; i++) {
        int16_t v = (int16_t)((uint16_t)y->veri[2 * i] | ((uint16_t)y->veri[2 * i + 1] << 8));
        a->pcm[i] = (float)v / 32768.0f;
    }
    a->son_kodek = YS_KODEK_PCM16;
    return n;
}

static int gizle(ys_alici *a) {
    int n = a->son_cerceve > 0 ? a->son_cerceve : 120;
    if (a->son_kodek == YS_KODEK_OPUS) {
        int r = opus_decode_float(a->opus, NULL, 0, a->pcm, n, 0);
        if (r > 0) return r;
    }
    memset(a->pcm, 0, (size_t)n * sizeof(float));
    return n;
}

static void yaz(ys_alici *a, int n, uint64_t simdi_us, uint32_t dolu, uint32_t hedef) {  // saat kayması: tampon uzun süre fazlaysa 2 örnek at, azsa 2 örnek ekle
    uint32_t bekleyen = bekleyen_ornek(a);
    if ((int64_t)dolu + bekleyen + n - hedef > (int64_t)(YS_ORNEKLEME * 40 / 1000)) {  // ani yığılma (ağ takıldı, sonra boşaldı): çerçeveyi at
        a->atilan += (uint32_t)n;
        return;
    }
    double orta = (double)hedef - a->rt_cerceve / 2.0;  // ses donanımı çektikçe halka hedef ile hedef − rt arasında gidip gelir
    double sapma = a->tampon_ort + bekleyen - orta;
    int yon = sapma > (double)n ? 1 : (sapma < -(double)n / 2.0 ? -1 : 0);
    if (yon != a->kayma_yon) {
        a->kayma_yon = yon;
        a->kayma_basladi_us = simdi_us;
    }
    if (yon != 0 && simdi_us - a->kayma_basladi_us > YS_KAYMA_US && n >= 16) {
        if (yon > 0) {
            n -= 2;
            a->atilan += 2;
        } else if (n + 2 <= YS_EN_COK_CERCEVE) {
            a->pcm[n] = a->pcm[n - 1];
            a->pcm[n + 1] = a->pcm[n - 1];
            n += 2;
            a->eklenen += 2;
        }
    }
    ys_halka_yaz(a->halka, a->pcm, (uint32_t)n);
}

void ys_alici_isle(ys_alici *a, uint64_t simdi_us) {
    pthread_mutex_lock(&a->kilit);
    if (a->basladi && simdi_us > a->son_varis_us && simdi_us - a->son_varis_us > YS_DURAKLAMA_US) {
        a->basladi = 0;  // akış durdu: halka kendiliğinden boşalır; yeni paketle yeniden başlar
        atomic_store_explicit(&a->caliyor, 0, memory_order_relaxed);
        uint32_t g = a->son_paketten_gizlenen;  // duraklamada doldurulanlar kayıp gizleme değildi
        a->gizlenen = a->gizlenen > g ? a->gizlenen - g : 0;
        a->son_paketten_gizlenen = 0;
    }
    uint32_t hedef = hedef_hesapla(a);
    if (!a->basladi) {  // önce hedef kadar paket biriksin, sonra çalmaya başla
        int en = en_erken(a);
        if (en < 0 || (simdi_us > a->son_varis_us && simdi_us - a->son_varis_us > YS_DURAKLAMA_US) ||
            bekleyen_ornek(a) + ys_halka_dolu(a->halka) < hedef) {
            pthread_mutex_unlock(&a->kilit);
            return;
        }
        a->beklenen = a->yuva[en].saat;
        a->basladi = 1;
        a->kayma_yon = 0;
        a->kayma_basladi_us = simdi_us;
        atomic_store_explicit(&a->caliyor, 1, memory_order_relaxed);
    }
    bayatlari_at(a);
    int doldurdu = 0;
    for (int tur = 0; tur < 64; tur++) {
        uint32_t dolu = ys_halka_dolu(a->halka);
        if (dolu >= hedef) break;
        int i = yuva_bul(a, a->beklenen);
        if (i >= 0) {
            int n = coz(a, &a->yuva[i]);
            a->yuva[i].dolu = 0;
            if (n > 0) {
                a->son_cerceve = n;
                yaz(a, n, simdi_us, dolu, hedef);
                a->beklenen += (uint32_t)n;
            } else {
                a->beklenen += (uint32_t)a->son_cerceve;
            }
            continue;
        }
        int en = en_erken(a);
        if (en >= 0 && fark(a->yuva[en].saat, a->beklenen) > YS_ORNEKLEME / 2) {  // gönderici ileri atladı: yeniden eşle
            a->beklenen = a->yuva[en].saat;
            continue;
        }
        if (dolu >= a->rt_cerceve + YS_ORNEKLEME / 1000) break;  // ses donanımı bir sonraki çekişte aç kalmayacak: biraz daha bekle
        if (en >= 0) {  // beklenen gelmedi ama sonrakiler geldi: kayıp say, atla
            int atla = fark(a->yuva[en].saat, a->beklenen);
            int cer = a->son_cerceve > 0 ? a->son_cerceve : 120;
            a->kayip += (uint32_t)((atla + cer - 1) / cer);
            a->beklenen = a->yuva[en].saat;
            continue;
        }
        if (doldurdu && dolu >= a->rt_cerceve) break;  // bir sonraki çekişe yetecek kadar doldu
        doldurdu = 1;
        int n = gizle(a);  // hiçbir şey yok: boşluğu doldur; beklenen yerinde kalır, paket geç gelirse yine çalınır
        ys_halka_yaz(a->halka, a->pcm, (uint32_t)n);
        a->gizlenen++;
        a->son_paketten_gizlenen++;
    }
    bayatlari_at(a);
    a->tampon_ort += ((double)ys_halka_dolu(a->halka) - a->tampon_ort) * 0.01;
    pthread_mutex_unlock(&a->kilit);
}

uint32_t ys_alici_cal(ys_alici *a, float *cikti, uint32_t n) {
    uint32_t r = ys_halka_oku(a->halka, cikti, n);
    if (r < n) {
        memset(cikti + r, 0, (size_t)(n - r) * sizeof(float));
        if (atomic_load_explicit(&a->caliyor, memory_order_relaxed))
            atomic_fetch_add_explicit(&a->eksik, n - r, memory_order_relaxed);
    }
    return r;
}

void ys_alici_durum_al(ys_alici *a, ys_alici_durum *d, int sifirla) {
    pthread_mutex_lock(&a->kilit);
    d->alinan = a->alinan;
    d->kayip = a->kayip;
    d->gec = a->gec;
    d->gizlenen = a->gizlenen;
    d->atilan = a->atilan;
    d->eklenen = a->eklenen;
    d->eksik = sifirla ? atomic_exchange_explicit(&a->eksik, 0, memory_order_relaxed)
                       : atomic_load_explicit(&a->eksik, memory_order_relaxed);
    d->tampon_ms = (float)(a->tampon_ort * 1000.0 / YS_ORNEKLEME);
    d->titresim_ms = (float)(a->titresim_us / 1000.0);
    d->kayma_ppm = (float)a->kayma_ppm;
    d->hedef_ms = (float)a->son_hedef * 1000.0f / YS_ORNEKLEME;
    if (sifirla) {
        a->alinan = a->kayip = a->gec = a->gizlenen = a->atilan = a->eklenen = 0;
    }
    pthread_mutex_unlock(&a->kilit);
}
