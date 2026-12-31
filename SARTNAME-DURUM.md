# SARTNAME-DURUM — iOS uygulaması (Hat U1)

Şartname sürümü: **S263** (2026-12-20), SORU99 paketiyle geldi.

Bu uygulama, SORU99'daki **WebView kabuğu**dur: LiveInk sitesini içinde açar. Çizim, protokol ve davranış web kodundadır. Şartnamenin Bölüm 8'deki native taşıması şimdilik yapılmıyor.

## Tamam (bulutta derlendi; 22 Ara 2026'da iPhone 17 Pro Max ve iPad Pro 13" simülatöründe, iOS 26.5, denendi)
- Tam ekran WKWebView. Normal açılış canlı site; simgeye uzun basınca "Deneme sunucusu" (yalnız deneme derlemesinde; mağaza derlemesinde bu kısayol yok, 25 Ara).
- UA eki `LiveInkUygulama/<sürüm> (ios)`; köprü `window.LiveInkUygulama` = { platform, surum, kalemHareketleri, arkaSes, indir, disAc, yerelSes } (SORU99 §4; kalem, arka plan sesi ve yerel ses 27 Ara).
- Mikrofon / kamera izni yalnız bizim adlara (24 Ara'dan beri liveinkapp.com, www.liveinkapp.com, liveink.duckdns.org); izin açıklamaları Türkçe.
- Satır içi oynatma, dokunuşsuz çalma (`mediaTypesRequiringUserActionForPlayback = []`).
- İndirme (blob / data / attachment) → iOS paylaş penceresi. Dış bağlantılar ve yeni pencereler sistem tarayıcısında.
- Google girişi devri (SORU99 §4): uygulama ucu yazıldı; sunucu ucu denemede hazır (22 Ara). Bulutta kontrol edildi: bozuk kanıt → `liveink://giris?hata=dogrulanamadi`, geçerli kanıt → Google'a yönlendirme, sahte kod → `/?hata=…`. `iptal` sessiz geçilir. Uçtan uca deneme gerçek Google hesabıyla telefonda yapılacak.
- Sunucu alan adı, deneme portu ve uygulama kimliği **tek yerde**: `project.yml` (`LIVEINK_ALAN_ADI`, `LIVEINK_DENEME_PORTU`, `LIVEINK_KIMLIK`); Info.plist (App-Bound Domains, kısayol), Swift ve CI betiği oradan okur (ANA CHAT isteği, 23 Ara). Alan adı değişince sıra: `ANA-CHATten-istekler-iOS-3.md`.
- "Bağlanılamadı — Yeniden dene" ekranı. İçerik süreci kapanırsa sayfa yeniden yüklenir.
- App-Bound Domains + `limitsNavigationsToAppBoundDomains` (köprü ve servis çalışanı için): 24 Ara'dan beri liveinkapp.com, www.liveinkapp.com, liveink.duckdns.org. Simülatörde: köprü, servis çalışanı, önbellek, kalıcı çerez, dokunuşsuz ses (AudioContext running), YouTube / dış site iframe'leri çalışıyor.

- Hesap silme (`/hesap-sil`) ve gizlilik (`/gizlilik`, `/privacy`) sayfaları denemede uygulamanın içinde açılıyor (22 Ara).
- Canlıda da var (22 Ara, Linux'ta kontrol): hesap silme, gizlilik sayfaları, Google devri sunucu ucu. Apple ucu (`POST /api/uygulama/apple`) canlıda henüz yok (404); canlıya bir sonraki "LiveInk Yayınla" ile gelir. Mağaza formu bilgileri: `MAGAZA.md`.

## Eksik / sonra
- Apple ile giriş (App Store 4.8; Ramis'in kararı 22 Ara: Google kalsın + Apple ile giriş): uygulama ucu yazıldı (yerel pencere → `POST /api/uygulama/apple` → `/api/uygulama/giris`). Sunucu ucu ANA CHAT'te hazır (22 Ara, deneme; sözleşme uygulamadakiyle aynı: `{kimlik, yetki, nonce: ham, kanit, ad}` → `200 {kod}` / `400 dogrulanamadi` / `422 tamamlanamadi` / `409 kurulu-degil`). Ramis "Deneme Restart"a bastı; 22 Ara 15:19 kontrolü (deneme): boş ya da sahte istek → `409 kurulu-degil` (ayar henüz yok, beklenen), GET → 405, `/api/apple` uygulama dışında → `302 /`, sahte kodda yeni yazı "Girişin süresi doldu…". Ayar girilince yeniden bakılacak: `/api/me` → `apple: true` olmalı (şimdi alan yok). 23 Ara: denemede ayar yokken de iOS uygulamasında "Apple ile devam et" görünüyor; girişsiz `/api/me`'de `apple` alanı yok → ANA CHAT'e bildirildi (`ANA-CHATten-istekler-iOS-3.md`, madde 1). Düğme yalnız sunucuda Apple ayarı (Team ID, Key ID, .p8; yönetim paneli → "Apple ile giriş") girilince görünür. Apple Developer adımları (App ID'de Sign in with Apple, anahtar, Team ID, e-posta kaynağı kaydı) üyelik onayından sonra resimli verilecek.
- Arka planda ders sesi (S235), Pencil kısayolları ve yerel ses (S257): iOS ucu yapıldı (27 Ara) — aşağıda „Uygulama çıktıktan sonraki işler”.
- TestFlight derlemesi: Apple Developer üyeliği 22 Ara'da açıldı. 23 Ara: Ramis ADIM 3–4'ü yaptı (App ID **com.liveink.ios**, çünkü com.liveink.app Apple'da doluydu; Apple girişi anahtarı; e-posta kaynağı; yönetim panelinde Apple ayarı). Sunucu kontrolü 23 Ara 06:00: deneme ve canlıda `/api/me` → `apple: true`, sahte istek → `400 dogrulanamadi`. Sunucu Apple girişinde com.liveink.app bekliyordu → ANA CHAT'e istek 4 → yapıldı (S275, 23 Ara; `srv/apple.js` › `ISTEMCI` = com.liveink.ios; `aud` = com.liveink.app artık reddedilir). Denemede Ramis'in "Deneme Restart"ı, canlıda "LiveInk Yayınla" gerekir. Sıradaki: App Store Connect kaydı + API anahtarı (ADIM 5), sonra `.github/workflows/testflight.yml` (geçici imzalı arşiv + bulutta imza + yükleme). Kuru deneme 23 Ara (gizli bilgiler olmadan): arşiv tamam, kimlik com.liveink.ios, Sign in with Apple yetkisi imzada var. **İlk yükleme 23 Ara 16:56 TSİ: 1.0 (2.1) App Store Connect'e yüklendi** (Ramis ADIM 5'i yaptı; App Store adı "Liveink: Notes & Whiteboard"). Bulutta imza (Admin API anahtarı, App Store profili kendiliğinden) çalıştı; imzalı uygulamada application-identifier, beta-reports-active, applesignin var, get-task-allow 0. Uyarı (ITMS-90725, e-postayla da geldi): Nisan 2027'den sonra iOS 27 SDK gerekecek → 23 Ara: iki iş akışı `runs-on: xcode-27` (Xcode 27.1, macOS 27); derleme uyarısız, 19 test geçti. Sonraki TestFlight sürümleri iOS 27 SDK ile. Dağıtım günlükleri kısa ömürlü giriş belirteci içeriyordu → ci-sonuc dalından silindi, betik artık gizliyor. ADIM 6: Ramis iç test grubu "Ben"i kurdu, uygulamayı TestFlight'tan iPhone'a yükledi (23 Ara). **ADIM 7 (gerçek iPhone, deneme sunucusu, 24 Ara):** Apple ile giriş (gizli e-posta, yeni hesap) 02:35 TSİ oldu; aynı hesabı silme (SİL) 02:37 oldu. Google ile giriş (canlı) de oldu. ADIM 8 (25 Ara): aşağıda.
- Alan adı: yeni adres liveinkapp.com (Ramis'in kararı 23 Ara, Cloudflare), henüz bağlanmadı. ANA CHAT bağlanınca haber verecek; iki adı tanıyan sürüm çıkacak (ANA CHAT sırayı kabul etti).

## ADIM 8 — gerçek iPhone'da ders özellikleri (25 Ara ~22:50 TSİ, TestFlight 1.0 (3.1), canlı liveinkapp.com)
Karşı taraf: Mac'teki Claude tarayıcısı, girişsiz misafir "Bilgisayar", kod FTZPV3.
- Defter açma (iPhone) ve kodla katılma (bilgisayar): oldu.
- Kalem: çizgiler iki yönde göründü; iPhone'da çizim akıcı.
- PDF yükleme: iPhone'da Dosyalar'dan seçildi; bilgisayarda sayfalar ve iPhone'daki çizgiler göründü.
- PDF indirme: iOS paylaş penceresi açıldı.
- Arama: iPhone'da başladı. Bilgisayar tarafında mikrofon yoktu (Claude tarayıcısı izin vermiyor; site "yalnız dinliyorsun" dedi) ve iPhone'un sesi bilgisayara gelmedi. Sebep bilinmiyor; uygulamada mikrofon izni, satır içi ve dokunuşsuz çalma ayarları yerinde. Ramis: önemli değil, gerçek derste bakılacak.
- Metronom ve Birlikte çal müzik defterinde; Ramis gerçek bir derste deneyecek. E-posta + şifre girişi denenmedi.

## Mağazaya gönderim (26 Ara 02:04 TSİ)
- Ramis'in kararı (25 Ara): gerçek ders denemesini beklemeden gönder.
- Mağaza derlemesi **1.0 (4.1)** (Xcode 27.1, Web Inspector ve Deneme kısayolu kapalı) Apple incelemesine gönderildi → `WAITING_FOR_REVIEW`. Onaylanınca kendiliğinden yayına çıkar.
- Mağaza bilgileri, ekran görüntüleri ve nasıl güncellendiği: `MAGAZA.md`. AB satıcı durumu Apple'da inceleniyor.
- **Onaylandı, yayında:** 26 Ara ~11:00 TSİ (App Store'da çıkış tarihi 26 Ara 08:00 UTC). 27 Ara kontrolü: Türkiye, ABD, İngiltere'de var; Almanya, Fransa, Hollanda'da yok, çünkü AB satıcı bilgisi hâlâ "In Review".
- 27 Ara: GitHub Actions işleri başlamıyor: "The job was not started because recent account payments have failed or your spending limit needs to be increased". Yeni derleme, TestFlight ve mağaza değişikliği bu çözülünce yapılabilir (Ramis'e söylendi).
- 26 Ara: ANA CHAT'e istek 5 (`ANA-CHATten-istekler-iOS-5.md`): eski ad liveink.duckdns.org yeni ada yönlendirilsin (yol korunarak); 3. listedeki "eski ad haftalarca yönlendirmesiz kalsın" isteği geri çekildi. Yapılınca kontrol: mağaza bağlantıları ve uygulama.

## SORU127 — "LiveInk ile aç" (Hat UE, 31 Ara 2026; ANA CHAT'e yama olarak — Ramis 31 Ara: GitHub'da dal ve Mac'te derleme YOK)
- Dosyalar / WhatsApp / Mail'de PDF → Paylaş → "Liveink" (ya da "Liveink'e kopyala"). Info.plist › `CFBundleDocumentTypes` (com.adobe.pdf,
  `LSHandlerRank` Alternate, rol Viewer) + `LSSupportsOpeningDocumentsInPlace` = NO → iOS dosyayı `Documents/Inbox`'a kopyalar, sahneye verir
  (`SceneDelegate` › `willConnectTo` · YENİ `scene(_:openURLContexts:)`). Kod: `DisaridanDosya.swift` (UIKit / WebKit'siz çekirdek; 8 birim testi
  `LiveinkTestleri/DisaridanDosyaTestleri.swift`) + `DisaridanDosyaSayfa.swift` (sayfaya olay) + `Kopru.swift`'te üç dal ve betikte üç yöntem.
- Çekirdek: Inbox'takini Application Support/disaridan'a TAŞIR (başka yerden gelen adresi güvenlik kapsamıyla kopyalar), listesini diske yazar
  (`bekleyen.json` — uygulama kapansa da kaybolmaz), 24 saat bekletir; sayfa alınca (`dosyaBitti`) siler. 500 MiB'tan büyük → `hata: 'boyut'`;
  okunamayan → `'okunamadi'`; aynı dosya (SHA-256) zaten bekliyorsa ikinci kopya yok.
- Köprü (Android'le AYNI; web `public/js/disaridan-dosya.js`): `dosyaBekleyen()` → `[{ kimlik, ad, boy, tur, zaman, parca: true } | { …, hata }]` ·
  `dosyaParca(kimlik, bas, boy)` → base64 (≤ 4 MiB) · `dosyaBitti(kimlik)` · olay `window` › `liveink-dosya`. iOS'ta ADRES YOK: WKWebView özel
  şemayı güvensiz sayar, https sayfadan `fetch('ozelsema://…')` karışık içerik diye engellenir (WKURLSchemeHandler yolu bu yüzden seçilmedi);
  baytlar köprüden parça parça. Kural aynen: yalnız kendi alan adımızın ana çerçevesi.
- Denetim (31 Ara, kapta): çekirdek Linux'ta Swift 6.4.4 ile uyarısız derlendi, 8 test geçti (CryptoKit.SHA256 ve URL güvenlik kapsamı taslakla).
  Mac'te derlenmedi (Ramis: şimdilik Actions yok) → ilk Actions koşusu birleşince.
- Yayınlanınca denenecekler (TestFlight): WhatsApp'ta PDF → Paylaş → Liveink → "Bu PDF nereye?" · Dosyalar → Paylaş → Liveink · uygulama
  kapalıyken / açıkken / girişsizken · iki PDF birden · 100 MB+ PDF · aynı PDF iki kez (tek soru) · paylaşımdan sonra uygulamayı kapatıp aç.

## Sayfa hiç açılamazsa: "Bağlantı bekleniyor" (ANA CHAT, TEMEL GÜVENCE 2, 27 Ara)
- Ana sayfa yüklenemezse (internet yok, sunucu kapalı / yeniden başlıyor, DNS / TLS hatası, 20 sn zaman aşımı) beyaz ekran yerine yerel ekran: logo, kart, kesik Wi-Fi simgesi, "Bağlantı bekleniyor" / "Waiting for connection", "Yeniden dene" düğmesi (denerken "Yeniden deneniyor…"). Renkler web'deki ders dışı ekranlarla aynı, açık / koyu temaya uyar; metin cihaz diline göre TR / EN. Kod: `HataEkrani.swift`, kurallar `BaglantiBekleme.swift`.
- Kendiliğinden yeniden dener: 1 → 3 → 7 → 15 sn, sonra 15 sn'de bir. Ağ geri gelince (`NWPathMonitor`) ve uygulama öne gelince beklemeden dener. Sayfa gelince ekran kalkar.
- Sayılmayan hatalar: −999 (yeni yükleme eskisini kesti), WebKit 102 (liveink:// dönüşü, indirme), 204.
- Android'deki gibi ana sayfada 5xx (sunucu yeniden başlarken 502 / 503) da bu ekranı açar; iOS'ta da bu durumda beyaz ya da boş sayfa kalıyordu.
- İçerik süreci ölürse son adres yeniden yüklenir; arada açılış ekranı görünür (beyaz değil).
- Yüklenmiş sayfa internet gidince yeniden YÜKLENMEZ (TEMEL GÜVENCE 1); ağ izleyici yalnız bu ekran açıkken iş yapar.
- Sürüm 1.0.1 (1.0 App Store'da kapandı). **TestFlight 1.0.1 (5.1)** yüklendi, 27 Ara ~06:00 TSİ (deneme derlemesi: Web Inspector + Deneme kısayolu; Apple işledi, VALID). Bulutta: derleme uyarısız, 26 test geçti; simülatörde ekran ve 1-3-7-15 sn denemeler görüldü (`baglanti-0003-0e29e6e`, iş akışı: Ekran görüntüleri → `tur=baglanti`).
- Ramis'in kararı (27 Ara): 1.0.1 bir süre TestFlight'ta kalsın; mağazaya sonraki güncellemelerle birlikte gider (o zaman mağaza derlemesi `incelenebilir=NO`, "Yenilikler" yazısı ve gizlilik / destek bağlantıları liveinkapp.com; yazı önerisi `MAGAZA.md`'de).

## Uygulama çıktıktan sonraki işler (Ramis onayı 27 Ara; ANA CHAT'e: `ANA-CHATten-istekler-iOS-6.md`)
- **Arka planda ders sesi (S235):** Info.plist › `UIBackgroundModes` ← `audio` (WebKit sayfa gizlenince mikrofonu kesmez). `LiveInkUygulama.arkaSes(ac)` → `{ ok: true, arkaPlan: true }`. Ses oturumuna şimdilik uygulama dokunmuyor (WebKit kuruyor); önce cihazda ölçüm, sonucu ANA CHAT iletecek. Mağazaya gönderirken inceleme notuna arka plan sesinin sebebi (derste arama, metronom) yazılacak.
- **Apple Pencil kısayolları:** `UIPencilInteraction` → sayfaya `liveink-kalem` olayı (`hareket` çift dokun / sıkıştır, `asama`, `tercih` = iPad ayarı, havadaysa `x`, `y`); iPad'de `LiveInkUygulama.kalemHareketleri = true`. Kod `KalemHareketleri.swift`. Web tarafını (Kısayollar › Kalem atamaları) ANA CHAT yapacak.
- Bulutta (27 Ara, `calisma-0016-d8974a8`): derleme uyarısız, 29 test geçti; simülatörde köprü `arkaSes` → `{ ok: true, arkaPlan: true }`, `kalemHareketleri` var. **TestFlight 1.0.1 (6.1)** yüklendi (deneme derlemesi; Apple işledi, VALID) — arka planda ses ve Pencil iletimi bunda.
- **Birlikte çal için yerel ses (S257):** ANA CHAT'in cevabı (27 Ara): doğrudan native. Köprü `LiveInkUygulama.yerelSes` = { durum, hazirla, baglan, ayar, kapat }, olay `liveink-yerel-ses` (baglandi / koptu / olcum / hata). Ayrıntı ve tel protokolü v1: `YEREL-SES-tel-protokolu-v1.md` (Android'e de gitti); ANA CHAT'e `ANA-CHATten-istekler-iOS-7.md`. iOS ucu yazıldı (27 Ara):
  - `YerelSesC/` + `ucuncu-taraf/opus` (libopus 1.5.2, BSD; lisans metni uygulamanın içinde de var): paket başlığı, tekrar penceresi, kilitsiz halka, Opus / PCM16, titreşim tamponu (hedef: son ~2 sn'deki varış gecikmelerinin %95'i; en az 2 paket, en çok 60 ms), kayıp gizleme, saat kayması. Linux'ta ağ benzetimiyle denendi (Wi-Fi gibi 2,5 ms paketle toplam ~32 ms; %5 kayıp, geç paket, ±300 ppm, 1 sn duraklama); bulutta her değişiklikte gcc + ASan/UBSan ile yeniden denenir (`.github/workflows/cekirdek.yml`).
  - `Liveink/YerelSes/`: tek UDP soketi (IPv4 + IPv6), STUN (RFC 5389), ChaCha20-Poly1305 (CryptoKit), AVAudioEngine (2,5 ms G/Ç tamponu). Kulaklık takılıp çıkınca ses motoru yeniden kurulur; kurulamazsa `hata: ses-kesildi` + `koptu: kapatildi`. Sayfa yenilenince ya da başka sayfaya geçilince açık düet kapanır. `aramaIleBirlikte` ilk cihaz ölçümüne kadar `null`.
  - Bulutta (27 Ara, `calisma-0018-8562340`): derleme ve testler uyarısız, 36 test geçti. Yeni 7 test: belgedeki örnek paketler bayt bayt, RFC 5769 STUN örnekleri, Opus gidiş-dönüş, iki oturum 127.0.0.1 üstünden gerçek UDP ile (delik açma, ses, ölçüm olayı, BITTI → `koptu: karsi-kapatti`): gecikme 13 ms, ses benzerliği 0,99998.
  - **TestFlight 1.0.1 (10.1)** (deneme derlemesi; 27 Ara 19:55 TSİ yüklendi, Apple işledi, VALID) yerel ses motorunu içerir. Önceki dört yükleme denemesi (16:52–18:44 TSİ) GitHub Mac makinesi atamadığı için başlamadan iptal oldu ("not acquired by Runner of type hosted"); kodla ilgisi yok.

## SORU123 — internetsiz el yazısı okuma (Google ML Kit, Hat U-MK, 30 Ara 2026; dal `mlkit-kopru`)
- Metin kaleminin YEDEĞİ: internet yokken, sunucuya ulaşılamayınca ya da sunucuda sıra uzunken (> 5 sn) web, yazıyı uygulamanın köprüsüyle cihazda okutur (ana yol her yerde kendi sunucumuz — Ramis 30 Ara 05:35). Web tarafı hazır (`yazi-tani.js`).
- Köprü (CEVAP-SORU122 §8): `LiveInkUygulama.elYazisiModel({ dil, indir })` → `{ var }` · `elYazisiTani({ dil, vuruslar, alan, onceki })` → `{ adaylar: [{ metin, puan?, ham? }], ms }`. Kod `Liveink/Kaynak/ElYazisi.swift` + `Kopru.swift` (ana çerçeve + bizim ad kuralı aynen).
- Dil paketi: tr-TR ≈ 14 MB, en ≈ +10 MB; bir kez Google'dan iner, okuma cihazda (yazı Google'a gitmez). **Ramis 30 Ara: metin kalemi ilk seçilince iner, mobil veride de, sormadan** (web metin kalemi seçilince `elYazisiModel({ dil, indir: true })`'yu beklemeden çağırır — ANA CHAT ekler). İnternet yokken istenirse beklemeden `{ var: false }`, internet gelince kendiliğinden iner. İndirme en çok 30 sn beklenir (sonra `{ var: false }`, arkada sürer).
- Paket: Google ML Kit iPhone'a yalnız CocoaPods ile geliyor (Ramis: "hangisi iyiyse" → resmî yol). `Podfile` (GoogleMLKit/DigitalInkRecognition 9.0.0 → MLKitDigitalInkRecognition 8.0.0), `araclar/pod-kur.sh`; betikler workspace varsa onu kullanır; uygulama hedefinde `ENABLE_USER_SCRIPT_SANDBOXING: NO` (CocoaPods'un rsync adımı kum havuzunda çalışmıyor). CocoaPods trunk 2 Ara 2026'dan beri salt okunur: bu sürümler kurulmaya devam eder, yeni sürüm gelmez.
- Simülatör: ML Kit'in çerçevelerinde arm64 simülatör dilimi yok → simülatörde bağlanmaz, köprü `{ var: false }` / "simülatörde yok". Cihaz derlemesi (TestFlight / mağaza) ML Kit'i tam bağlar. Dal denetimi: `.github/workflows/mlkit.yml` (testler + simülatörde köprü + imzasız cihaz derlemesi + boyut önce/sonra → `ci-sonuc` dalı `mlkit-…`).
- Gizlilik: `Liveink/Destek/PrivacyInfo.xcprivacy` (takip yok; gerekçeli API'ler: UserDefaults CA92.1, disk alanı E174.1, dosya zamanı C617.1, açılıştan beri süre 35F9.1). ML Kit statik bağlandığı için kendi bildirimi uygulama paketine KOPYALANMIYOR (bulutta denetlendi) → onun toplanan veri listesi bizimkine aynen alındı (Device ID, Other Data Types, Other Diagnostic Data, Other User Content, Performance Data, Product Interaction — bağlı değil, takip yok; Analiz / Uygulama işlevi). App Store Connect gizlilik etiketleri güncellenecek (CEVAP-SORU123'teki resimli adımlar; Ramis).

## Uygulama test olarak yayınlanınca ya da canlıya çıkınca deneyip düzeltilecek şeyler
Kodu hazır, henüz denenmemiş işler. Şimdi deneme istenmez; gerçek derste denenip düzeltilir.
- **SORU123 — internetsiz el yazısı okuma (ML Kit), TestFlight'taki deneme derlemesinde:** Wi-Fi'de metin kalemini seç → Türkçe paket iner (~14 MB) → uçak kipi → metin kalemiyle bir satır yaz → yazı metne döner, kısa süre "Cihazda okundu" görünür. Formül satırı el yazısı kalır. iPad'de Apple Pencil, iPhone'da parmakla. İngilizce seçilince ikinci paket (~10 MB).
- SORU123: paket hiç inmeden uçak kipinde yazınca satır el yazısı kalır ("Çevrilemedi … Yeniden dene"); uçak kipi kapanınca paket kendiliğinden iner.
- SORU123: uygulama boyu (App Store Connect › TestFlight › derleme › "App Store File Sizes") ML Kit'ten önce / sonra.
- Aramada iki yönde ses, iki gerçek cihazla (ör. iPhone + bilgisayarda Chrome). 25 Ara'da iPhone'un sesi Claude tarayıcısına gelmedi (yukarıda).
- Metronom (müzik defteri) ve iPhone'un sessiz düğmesi açıkken metronom sesi. Ses kesilirse uygulamada ses oturumu ayarı gerekir (S235 işiyle birlikte; önce Ramis'e sorulur).
- Birlikte çal (müzik defteri).
- Birlikte çal yerel ses (S257), ANA CHAT web ucunu bağlayınca: iki cihaz, kulaklıkla; önce aynı Wi-Fi'da, sonra ayrı ağlarda (biri hücresel). İlk seferde iPhone „Yerel ağ” izni sorar; izin verilmezse aynı Wi-Fi'daki kısa yol çalışmaz. Bakılacaklar: `olcum`'daki `toplamGecikmeMs`, düet sırasında aramadaki konuşma sürüyor mu (`aramaIleBirlikte`), kulaklık tak-çıkar, ekran kilidi.
- E-posta + şifreyle giriş (1.0 (3.1), yeni adla).
- Apple Pencil hissi (iPad'de; çizgi gecikmesi, Safari ile kıyas).
- Bağlantı ekranı (27 Ara): uçak kipi aç → uygulamayı aç → yerel ekran çıkar → uçak kipini kapat → sayfa kendiliğinden açılır.
- Bağlantı ekranı: ders açıkken Wi-Fi'ı kapat-aç → sayfa yeniden YÜKLENMEZ, yazılar durur.
- Bağlantı ekranı: deneme sunucusu kısayolu (`https://liveinkapp.com:4443`) Ramis "Deneme Restart"a basarken açılırsa → kısa süre yerel ekran, sonra kendiliğinden açılır. (Deneme kısayolu yalnız TestFlight'taki deneme derlemesinde var.)
- Arka planda ders sesi (S235) ölçümü: TestFlight'taki deneme derlemesinde simgeye uzun bas → "Deneme sunucusu" → `/arka-ses-test.html` → "Ders sesi · başka uygulamaya geç" ve "Ders sesi · ekranı kilitle" adımları (2–5 dk, iki cihaz). Sonucu ANA CHAT okuyup iletir.
- Arka planda ders sesi: gerçek bir derste aramadayken ekranı kilitle / başka uygulamaya geç → karşı taraf sesini duymaya devam ediyor mu; metronom ve zil arkada sürüyor mu.
- Apple Pencil kısayolları (ANA CHAT web tarafını yapınca): iPad'de kalemle çift dokun → kalem ↔ silgi (ya da Kısayollar'daki atama); Pencil Pro'da sıkıştır.
- **Yeni alan adı (24 Ara, ANA CHAT S282, geçiş sırasının 2. adımı):** uygulamanın ana adresi `https://liveinkapp.com` (deneme `:4443`); App-Bound Domains: liveinkapp.com, www.liveinkapp.com ve eski ad liveink.duckdns.org (uygulamanın içinde açılmaya devam eder). Bizim adlar listesi tek yerden (Info.plist ← project.yml); mikrofon/kamera izni, köprü ve Google/Apple devri üç adda da çalışır, devir hangi addan başladıysa o adla biter. iOS'ta mağazada kullanıcı yok, çerez taşıma isteği gerekmedi. Sunucu kontrolü iki adı ve Google'ın dönüş adresini (redirect_uri_mismatch) denetler.
  - Denetim 24 Ara: sunucu kontrolü dört adreste (yeni/eski × canlı/deneme) tamam; Google'ın cevabı dört adda da tamam (Ramis Google Cloud'a yeni dönüş adreslerini eklemiş); www → liveinkapp.com yönleniyor. Bulut derleme (Xcode 27.1): 20 test geçti, uyarı yok; simülatörde liveinkapp.com ve :4443 açıldı, köprü ve servis çalışanı çalışıyor; eski ad (liveink.duckdns.org/gizlilik) uygulamanın içinde açıldı, köprü orada da var.
  - **TestFlight 1.0 (3.1)** yüklendi (24 Ara ~17:36 TSİ, Xcode 27.1 / iOS 27 SDK, yeni alan adı). Güncellemeden sonra yeni adda bir kez yeniden giriş gerekir (çerez ada bağlı).
  - **Oturum taşıma (ANA CHAT S285, 25 Ara):** `/api/oturum-tasi/basla?yol=/panel` iOS'ta **kullanılmadı**: mağazada iOS sürümü yok, eski adla açılmış tek kurulum Ramis'in TestFlight'taki iPhone'u (3.1 yeni adla açılıyor, bir kez yeniden giriş yeter); mağaza sürümü ilk günden yeni adla çıkacak. Gerekirse eklenir: zincir iki adı da uygulamanın içinde tuttuğumuz için çalışır. Yeni sunucu kuralları (çerez `Secure`, çok yanlış şifrede 429) uygulamada değişiklik gerektirmiyor.
