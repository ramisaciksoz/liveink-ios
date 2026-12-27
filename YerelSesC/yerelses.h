// Birlikte çal için yerel ses (S257) — taşınabilir C çekirdeği (iOS; Android NDK'de de derlenir)
// Tel protokolü v1: YEREL-SES-tel-protokolu-v1.md. Şifreleme ve ses giriş-çıkışı platformda kalır.
#ifndef YERELSES_H
#define YERELSES_H

#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

#define YS_ISARET 0xA1            // işaret + sürüm (v1)
#define YS_BASLIK_BOYU 20
#define YS_ETIKET_BOYU 16
#define YS_ORNEKLEME 48000
#define YS_EN_COK_CERCEVE 960     // 20 ms; protokol 10 ms'ye kadar kullanır
#define YS_EN_COK_YUK 1400
#define YS_RAPOR_BOYU 20

enum { YS_SES = 1, YS_DELIK = 2, YS_YOKLAMA = 3, YS_YANIT = 4, YS_RAPOR = 5, YS_BITTI = 6 };
enum { YS_KODEK_YOK = 0, YS_KODEK_OPUS = 1, YS_KODEK_PCM16 = 2 };

// ---- ses ayarı (sayfa değiştirir, ses iş parçacıkları okur) ----
typedef struct {
    float kazanc;                 // mikrofon kazancı 0…2
    float dinleme;                // karşının sesi 0…1
    int izleme;                   // kendi mikrofonunu yerel yoldan duy
    int mikrofon;                 // 0: sıfır örnek gönder (akış sürer)
} ys_ayar;

// ---- başlık (20 bayt, big-endian) ----
typedef struct {
    uint8_t tur;
    uint8_t kodek;
    uint8_t bayrak;
    uint32_t oturum;
    uint64_t sayac;
    uint32_t saat;
} ys_baslik;

void ys_baslik_yaz(uint8_t cikti[YS_BASLIK_BOYU], const ys_baslik *b);
int ys_baslik_oku(const uint8_t *girdi, size_t boy, ys_baslik *b);  // 0 tamam; -1 kısa ya da işaret yanlış

// ---- RAPOR yükü (20 bayt) ----
typedef struct {
    uint32_t alinan;
    uint32_t kayip;
    uint16_t tampon_x10;          // 0,1 ms
    uint16_t gec;
    int16_t kayma_ppm;
    uint16_t giris_x10;           // 0,1 ms
    uint16_t cikis_x10;           // 0,1 ms
} ys_rapor;

void ys_rapor_yaz(uint8_t cikti[YS_RAPOR_BOYU], const ys_rapor *r);
int ys_rapor_oku(const uint8_t *girdi, size_t boy, ys_rapor *r);

// ---- tekrar penceresi (1024 sayaç) ----
typedef struct ys_pencere ys_pencere;
ys_pencere *ys_pencere_kur(void);
void ys_pencere_birak(ys_pencere *p);
int ys_pencere_yeni_mi(const ys_pencere *p, uint64_t sayac);  // 1: hiç görülmedi ve pencerede
void ys_pencere_isle(ys_pencere *p, uint64_t sayac);          // doğrulanmış paketten sonra

// ---- tek yazarlı, tek okurlu kilitsiz halka (float örnek) ----
typedef struct ys_halka ys_halka;
ys_halka *ys_halka_kur(uint32_t kapasite);                     // 2'nin kuvvetine yukarı yuvarlanır
void ys_halka_birak(ys_halka *h);
uint32_t ys_halka_dolu(const ys_halka *h);
uint32_t ys_halka_bos(const ys_halka *h);
uint32_t ys_halka_yaz(ys_halka *h, const float *kaynak, uint32_t n);   // yazılan
uint32_t ys_halka_oku(ys_halka *h, float *hedef, uint32_t n);          // okunan
uint32_t ys_halka_at(ys_halka *h, uint32_t n);                         // okumadan atılan

// ---- kodlayıcı ----
typedef struct ys_kodlayici ys_kodlayici;
ys_kodlayici *ys_kodlayici_kur(int kodek, int cerceve, int bit_hizi);  // cerceve: 120 / 240 / 480
void ys_kodlayici_birak(ys_kodlayici *k);
int ys_kodlayici_cerceve(const ys_kodlayici *k);
int ys_kodla(ys_kodlayici *k, const float *pcm, uint8_t *cikti, int en_cok);  // bayt; < 0 hata

// ---- alıcı: titreşim tamponu + çözme + kayıp gizleme + saat kayması ----
typedef struct {
    uint32_t alinan;              // gelen SES paketi
    uint32_t kayip;               // sırası geldiğinde olmayan (gizlenen) çerçeve
    uint32_t gec;                 // geç gelip atılan paket
    uint32_t gizlenen;            // kayıp gizleme çerçevesi
    uint32_t atilan;              // saat kayması için atılan örnek
    uint32_t eklenen;             // saat kayması için eklenen örnek
    uint32_t eksik;               // çalarken halkada olmayan örnek (sıfır çalındı)
    float tampon_ms;              // ortalama tampon (halka)
    float titresim_ms;            // RFC 3550 titreşimi
    float kayma_ppm;              // göndericinin saati bizimkinden ne kadar hızlı
    float hedef_ms;
} ys_alici_durum;

typedef struct ys_alici ys_alici;
ys_alici *ys_alici_kur(uint32_t halka_kapasite);
void ys_alici_birak(ys_alici *a);
void ys_alici_rt_cerceve(ys_alici *a, uint32_t ornek);        // ses donanımının bir seferde çektiği örnek
// ağ iş parçacığı (doğrulanmış SES yükü):
void ys_alici_paket(ys_alici *a, uint32_t saat, int kodek, const uint8_t *yuk, int boy, uint64_t varis_us);
// işçi iş parçacığı (0,5–1 ms'de bir):
void ys_alici_isle(ys_alici *a, uint64_t simdi_us);
// gerçek zamanlı ses iş parçacığı (kilitsiz):
uint32_t ys_alici_cal(ys_alici *a, float *cikti, uint32_t n);  // n örnek yazar; dönüş: halkadan gelen
void ys_alici_durum_al(ys_alici *a, ys_alici_durum *d, int sayaclari_sifirla);

#ifdef __cplusplus
}
#endif

#endif
