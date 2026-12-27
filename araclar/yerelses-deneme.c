// Yerel ses C çekirdeğinin denemesi (iOS'tan bağımsız; gcc / clang ile): araclar/yerelses-deneme.sh
// Ağ benzetimi: gecikme + titreşim + kayıp + sıra bozulması + saat kayması + duraklama.
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "yerelses.h"

static int hata_sayisi = 0;
#define DENE(kosul, ...) do { if (!(kosul)) { printf("  HATA: "); printf(__VA_ARGS__); printf("\n"); hata_sayisi++; } } while (0)

static uint64_t tohum = 12345;
static double rastgele(void) {  // 0..1
    tohum = tohum * 6364136223846793005ull + 1442695040888963407ull;
    return (double)(tohum >> 11) / (double)(1ull << 53);
}

static void baslik_denemesi(void) {
    printf("başlık, rapor\n");
    ys_baslik b = { YS_SES, YS_KODEK_PCM16, 0, 0x1A2B3C4D, 7, 48000 };
    uint8_t c[20];
    ys_baslik_yaz(c, &b);
    const uint8_t beklenen[20] = { 0xa1, 0x01, 0x02, 0x00, 0x1a, 0x2b, 0x3c, 0x4d, 0, 0, 0, 0, 0, 0, 0, 0x07, 0x00, 0x00, 0xbb, 0x80 };
    DENE(memcmp(c, beklenen, 20) == 0, "belgedeki örnek başlıkla aynı değil");
    ys_baslik o;
    DENE(ys_baslik_oku(c, 20, &o) == 0 && o.oturum == 0x1A2B3C4D && o.sayac == 7 && o.saat == 48000 && o.tur == 1 && o.kodek == 2, "geri okuma");
    DENE(ys_baslik_oku(c, 19, &o) == -1, "kısa başlık kabul edildi");
    c[0] = 0x01;
    DENE(ys_baslik_oku(c, 20, &o) == -1, "STUN benzeri ilk bayt kabul edildi");
    ys_rapor r = { 400, 3, 123, 2, -150, 52, 81 }, r2;
    uint8_t rb[20];
    ys_rapor_yaz(rb, &r);
    DENE(ys_rapor_oku(rb, 20, &r2) == 0 && r2.alinan == 400 && r2.kayip == 3 && r2.tampon_x10 == 123 && r2.gec == 2 && r2.kayma_ppm == -150 && r2.giris_x10 == 52 && r2.cikis_x10 == 81, "rapor geri okuma");
}

static void pencere_denemesi(void) {
    printf("tekrar penceresi\n");
    ys_pencere *p = ys_pencere_kur();
    DENE(ys_pencere_yeni_mi(p, 0), "ilk paket yeni değil");
    ys_pencere_isle(p, 0);
    DENE(!ys_pencere_yeni_mi(p, 0), "aynı sayaç ikinci kez kabul edildi");
    DENE(ys_pencere_yeni_mi(p, 5), "5 yeni olmalı");
    ys_pencere_isle(p, 5);
    DENE(ys_pencere_yeni_mi(p, 3), "3 (geride ama görülmedi) yeni olmalı");
    ys_pencere_isle(p, 3);
    DENE(!ys_pencere_yeni_mi(p, 3) && !ys_pencere_yeni_mi(p, 5), "3 / 5 tekrar kabul edildi");
    ys_pencere_isle(p, 2000);
    DENE(!ys_pencere_yeni_mi(p, 900), "pencerenin gerisi kabul edildi");
    DENE(ys_pencere_yeni_mi(p, 1500), "pencere içindeki görülmemiş sayaç reddedildi");
    ys_pencere_isle(p, 2001);
    DENE(!ys_pencere_yeni_mi(p, 2000) && ys_pencere_yeni_mi(p, 1999), "kayan pencere");
    ys_pencere_isle(p, 2001 + 1023);
    DENE(ys_pencere_yeni_mi(p, 2002) && !ys_pencere_yeni_mi(p, 2001), "pencere sınırı");
    ys_pencere_birak(p);
}

static void halka_denemesi(void) {
    printf("halka\n");
    ys_halka *h = ys_halka_kur(100);  // 128'e yuvarlanır
    float a[300], b[300];
    for (int i = 0; i < 300; i++) a[i] = (float)i;
    DENE(ys_halka_bos(h) == 128, "kapasite 128 değil: %u", ys_halka_bos(h));
    DENE(ys_halka_yaz(h, a, 100) == 100 && ys_halka_dolu(h) == 100, "yaz 100");
    DENE(ys_halka_oku(h, b, 60) == 60 && b[0] == 0 && b[59] == 59, "oku 60");
    DENE(ys_halka_yaz(h, a + 100, 100) == 88, "taşma sınırı (88 yazılmalı)");
    DENE(ys_halka_oku(h, b, 200) == 128 && b[0] == 60 && b[39] == 99 && b[40] == 100 && b[127] == 187, "dönen okuma sırası");
    DENE(ys_halka_dolu(h) == 0, "boşalmadı");
    ys_halka_yaz(h, a, 10);
    DENE(ys_halka_at(h, 4) == 4 && ys_halka_oku(h, b, 10) == 6 && b[0] == 4, "at");
    ys_halka_birak(h);
}

static void pcm16_denemesi(void) {
    printf("PCM16 kodla / çöz\n");
    ys_kodlayici *k = ys_kodlayici_kur(YS_KODEK_PCM16, 120, 0);
    ys_alici *a = ys_alici_kur(8192);
    float giris[120], cikis[2000];
    uint8_t paket[400];
    for (int i = 0; i < 120; i++) giris[i] = sinf((float)i * 0.1f) * 0.8f;
    int n = ys_kodla(k, giris, paket, sizeof paket);
    DENE(n == 240, "PCM16 boyu %d", n);
    ys_alici_rt_cerceve(a, 128);
    for (int j = 0; j < 8; j++) ys_alici_paket(a, (uint32_t)(j * 120), YS_KODEK_PCM16, paket, n, 1000 + (uint64_t)j * 2500);
    ys_alici_isle(a, 1000 + 8 * 2500);
    uint32_t r = ys_alici_cal(a, cikis, 120);
    float en_buyuk = 0;
    for (int i = 0; i < 120; i++) en_buyuk = fmaxf(en_buyuk, fabsf(cikis[i] - giris[i]));
    DENE(r == 120 && en_buyuk < 1.0f / 16000.0f, "PCM16 farkı %g (r=%u)", en_buyuk, r);
    ys_kodlayici_birak(k);
    ys_alici_birak(a);
}

typedef struct {
    double varis_us;
    uint32_t saat;
    int boy;
    uint8_t veri[300];
} ag_paketi;

static int varis_sirala(const void *x, const void *y) {
    double a = ((const ag_paketi *)x)->varis_us, b = ((const ag_paketi *)y)->varis_us;
    return a < b ? -1 : a > b;
}

typedef struct {
    const char *ad;
    int kodek;
    int cerceve;
    double sure_s;
    double gecikme_ms, titresim_ms, kayip, gec_oran, gec_ms;
    double kayma_ppm;                 // göndericinin saati ne kadar hızlı
    double duraklama_bas_s, duraklama_s;
} senaryo;

typedef struct {
    double snr_db, gecikme_ms;
    ys_alici_durum d;
    uint32_t toplam_kayip, toplam_gec, toplam_atilan, toplam_eklenen, toplam_eksik, toplam_alinan, toplam_gizlenen;
    double en_cok_tampon_ms;
} sonuc;

static sonuc calistir(const senaryo *s) {  // gönderici → ağ → alıcı; 0,5 ms işçi adımı, 128 örneklik ses donanımı
    sonuc so;
    memset(&so, 0, sizeof so);
    int cer = s->cerceve;
    int cerceve_sayisi = (int)(s->sure_s * YS_ORNEKLEME / cer);
    int toplam = cerceve_sayisi * cer;
    float *giris = calloc((size_t)toplam, sizeof(float));
    for (int i = 0; i < toplam; i++) {
        double t = (double)i / YS_ORNEKLEME;
        double faz = 2 * M_PI * (200.0 * t + 450.0 * t * t / s->sure_s);  // 200 Hz'den yukarı kayan ton (kendini tekrarlamaz)
        giris[i] = (float)(0.45 * sin(faz) + 0.15 * sin(3.1 * faz));
    }
    ys_kodlayici *k = ys_kodlayici_kur(s->kodek, cer, 128000);
    ag_paketi *ag = calloc((size_t)cerceve_sayisi, sizeof(ag_paketi));
    int pn = 0;
    for (int j = 0; j < cerceve_sayisi; j++) {
        double gonderme_us = (double)j * cer * 1e6 / YS_ORNEKLEME / (1.0 + s->kayma_ppm * 1e-6);
        if (s->duraklama_s > 0 && gonderme_us >= s->duraklama_bas_s * 1e6 && gonderme_us < (s->duraklama_bas_s + s->duraklama_s) * 1e6) continue;
        if (rastgele() < s->kayip) continue;
        ag_paketi *p = &ag[pn];
        p->boy = ys_kodla(k, giris + (size_t)j * cer, p->veri, sizeof p->veri);
        if (p->boy <= 0) continue;
        p->saat = (uint32_t)(j * cer) + 4000000000u;  // taşma da denensin
        double gec = s->gecikme_ms + rastgele() * s->titresim_ms;
        if (rastgele() < s->gec_oran) gec += s->gec_ms;
        p->varis_us = 1e6 + gonderme_us + gec * 1000.0;
        pn++;
    }
    qsort(ag, (size_t)pn, sizeof(ag_paketi), varis_sirala);

    ys_alici *a = ys_alici_kur(16384);
    ys_alici_rt_cerceve(a, 128);
    int cikis_boy = toplam + YS_ORNEKLEME;
    float *cikis = calloc((size_t)cikis_boy, sizeof(float));
    int yazilan = 0, sira = 0;
    double rt_aralik = 128.0 * 1e6 / YS_ORNEKLEME, sonraki_rt = 1e6;
    double bitis = 1e6 + s->sure_s * 1e6 + 600000;  // son paketten sonra duraklama algılansın
    for (double t = 1e6; t < bitis; t += 500.0) {
        while (sira < pn && ag[sira].varis_us <= t) {
            ys_alici_paket(a, ag[sira].saat, s->kodek, ag[sira].veri, ag[sira].boy, (uint64_t)ag[sira].varis_us);
            sira++;
        }
        ys_alici_isle(a, (uint64_t)t);
        while (sonraki_rt <= t) {
            if (yazilan + 128 <= cikis_boy) {
                ys_alici_cal(a, cikis + yazilan, 128);
                yazilan += 128;
            }
            sonraki_rt += rt_aralik;
        }
        if (fmod(t - 1e6, 1e6) < 1.0) {  // saniyede bir durum (sayaçları sıfırla)
            ys_alici_durum d;
            ys_alici_durum_al(a, &d, 1);
            so.toplam_kayip += d.kayip;
            so.toplam_gec += d.gec;
            so.toplam_atilan += d.atilan;
            so.toplam_eklenen += d.eklenen;
            so.toplam_gizlenen += d.gizlenen;
            so.toplam_eksik += d.eksik;
            so.toplam_alinan += d.alinan;
            if (t > 2e6 && d.tampon_ms > so.en_cok_tampon_ms) so.en_cok_tampon_ms = d.tampon_ms;
            so.d = d;
        }
    }
    ys_alici_durum d;
    ys_alici_durum_al(a, &d, 1);
    so.toplam_kayip += d.kayip;
    so.toplam_gec += d.gec;
    so.toplam_atilan += d.atilan;
    so.toplam_eklenen += d.eklenen;
    so.toplam_gizlenen += d.gizlenen;
    so.toplam_eksik += d.eksik;
    so.toplam_alinan += d.alinan;
    so.d.kayma_ppm = d.kayma_ppm;
    so.d.titresim_ms = d.titresim_ms;
    so.d.hedef_ms = d.hedef_ms;

    // gecikme: ilk saniyenin sonrasında çapraz ilinti ile hizala, SNR ölç (1–2 sn arası pencere)
    int pen_bas = YS_ORNEKLEME, pen = YS_ORNEKLEME / 2, en_iyi_g = 0;
    double en_iyi = -1;
    for (int g = 0; g < YS_ORNEKLEME / 10; g++) {
        double top = 0;
        for (int i = 0; i < pen; i += 4) top += (double)giris[pen_bas + i] * cikis[pen_bas + g + i];
        if (top > en_iyi) {
            en_iyi = top;
            en_iyi_g = g;
        }
    }
    double sinyal = 0, gurultu = 0;
    for (int i = 0; i < pen; i++) {
        double x = giris[pen_bas + i], y = cikis[pen_bas + en_iyi_g + i];
        sinyal += x * x;
        gurultu += (x - y) * (x - y);
    }
    so.snr_db = 10 * log10(sinyal / (gurultu + 1e-12));
    so.gecikme_ms = en_iyi_g * 1000.0 / YS_ORNEKLEME;
    free(giris);
    free(cikis);
    free(ag);
    ys_kodlayici_birak(k);
    ys_alici_birak(a);
    return so;
}

static sonuc goster(const senaryo *s) {
    sonuc r = calistir(s);
    printf("%-34s SNR %5.1f dB · gecikme %5.1f ms · hedef %4.1f ms · en çok tampon %4.1f ms · titreşim %4.2f ms · alınan %5u · kayıp %4u · gizlenen %4u · geç %4u · atılan %5u · eklenen %5u · eksik %5u · kayma %6.1f ppm\n",
           s->ad, r.snr_db, r.gecikme_ms, r.d.hedef_ms, r.en_cok_tampon_ms, r.d.titresim_ms, r.toplam_alinan, r.toplam_kayip, r.toplam_gizlenen, r.toplam_gec, r.toplam_atilan, r.toplam_eklenen, r.toplam_eksik, r.d.kayma_ppm);
    return r;
}

int main(void) {
    baslik_denemesi();
    pencere_denemesi();
    halka_denemesi();
    pcm16_denemesi();
    printf("ağ benzetimi\n");

    senaryo temiz = { "Opus 2,5 ms, Wi-Fi gibi", YS_KODEK_OPUS, 120, 4, 20, 2, 0, 0, 0, 0, 0, 0 };
    sonuc r = goster(&temiz);
    DENE(r.snr_db > 15, "temiz ağda SNR düşük");
    DENE(r.toplam_kayip == 0 && r.toplam_eksik == 0, "temiz ağda kayıp / eksik var");
    DENE(r.gecikme_ms < 20 + 15, "temiz ağda gecikme fazla: %.1f ms", r.gecikme_ms);

    senaryo pcm = { "PCM16 2,5 ms, Wi-Fi gibi", YS_KODEK_PCM16, 120, 4, 20, 2, 0, 0, 0, 0, 0, 0 };
    r = goster(&pcm);
    DENE(r.snr_db > 40, "PCM16'da SNR düşük");

    senaryo bes = { "Opus 5 ms, hücresel gibi", YS_KODEK_OPUS, 240, 4, 45, 12, 0.01, 0, 0, 0, 0, 0 };
    r = goster(&bes);
    DENE(r.snr_db > 5, "hücreselde SNR çok düşük");
    DENE(r.d.hedef_ms > 10 && r.d.hedef_ms <= 60, "titreşime göre hedef uyarlanmadı: %.1f ms", r.d.hedef_ms);

    senaryo kayipli = { "Opus 2,5 ms, %5 kayıp", YS_KODEK_OPUS, 120, 4, 20, 2, 0.05, 0, 0, 0, 0, 0 };
    r = goster(&kayipli);
    DENE(r.toplam_kayip > 0.03 * r.toplam_alinan && r.toplam_kayip < 0.09 * r.toplam_alinan, "kayıp sayımı tutarsız");

    senaryo gecikmeli = { "Opus 2,5 ms, %2 paket 40 ms geç", YS_KODEK_OPUS, 120, 4, 20, 1, 0, 0.02, 40, 0, 0, 0 };
    r = goster(&gecikmeli);
    DENE(r.toplam_gec > 0 && r.toplam_kayip > 0, "geç paketler sayılmadı");

    senaryo hizli = { "Opus 2,5 ms, gönderici +300 ppm", YS_KODEK_OPUS, 120, 30, 20, 1, 0, 0, 0, 300, 0, 0 };
    r = goster(&hizli);
    DENE(fabs(r.d.kayma_ppm - 300) < 60, "kayma tahmini %.1f ppm (300 olmalı)", r.d.kayma_ppm);
    DENE(r.toplam_atilan > 0 && r.en_cok_tampon_ms < r.d.hedef_ms + 8, "hızlı göndericide tampon büyüdü (%.1f ms)", r.en_cok_tampon_ms);

    senaryo yavas = { "Opus 2,5 ms, gönderici −300 ppm", YS_KODEK_OPUS, 120, 30, 20, 1, 0, 0, 0, -300, 0, 0 };
    r = goster(&yavas);
    DENE(fabs(r.d.kayma_ppm + 300) < 60, "kayma tahmini %.1f ppm (−300 olmalı)", r.d.kayma_ppm);
    DENE(r.toplam_kayip < 20 && r.toplam_gec < 20, "yavaş göndericide kayıp / geç zinciri (kayıp %u, geç %u)", r.toplam_kayip, r.toplam_gec);

    senaryo duraklama = { "Opus 2,5 ms, 1 sn duraklama", YS_KODEK_OPUS, 120, 5, 20, 1, 0, 0, 0, 0, 2.0, 1.0 };
    r = goster(&duraklama);
    DENE(r.toplam_kayip < 5, "duraklama kayıp sayıldı (%u)", r.toplam_kayip);
    DENE(r.toplam_eksik < 48000 / 4, "duraklamada eksik sayıldı (%u)", r.toplam_eksik);

    printf(hata_sayisi ? "SONUÇ: %d HATA\n" : "SONUÇ: hepsi geçti\n", hata_sayisi);
    return hata_sayisi ? 1 : 0;
}
