# SARTNAME-DURUM — iOS uygulaması (Hat U1)

Şartname sürümü: **S263** (2026-12-20), SORU99 paketiyle geldi.

Bu uygulama, SORU99'daki **WebView kabuğu**dur: LiveInk sitesini içinde açar. Çizim, protokol ve davranış web kodundadır. Şartnamenin Bölüm 8'deki native taşıması şimdilik yapılmıyor.

## Tamam (bulutta derlendi; 22 Ara 2026'da iPhone 17 Pro Max ve iPad Pro 13" simülatöründe, iOS 26.5, denendi)
- Tam ekran WKWebView. Normal açılış canlı site; simgeye uzun basınca "Deneme sunucusu".
- UA eki `LiveInkUygulama/<sürüm> (ios)`; köprü `window.LiveInkUygulama` = { platform, surum, arkaSes, indir, disAc } (SORU99 §4).
- Mikrofon / kamera izni yalnız liveink.duckdns.org'a; izin açıklamaları Türkçe.
- Satır içi oynatma, dokunuşsuz çalma (`mediaTypesRequiringUserActionForPlayback = []`).
- İndirme (blob / data / attachment) → iOS paylaş penceresi. Dış bağlantılar ve yeni pencereler sistem tarayıcısında.
- Google girişi devri (SORU99 §4): uygulama ucu yazıldı; sunucu ucu denemede hazır (22 Ara). Bulutta kontrol edildi: bozuk kanıt → `liveink://giris?hata=dogrulanamadi`, geçerli kanıt → Google'a yönlendirme, sahte kod → `/?hata=…`. `iptal` sessiz geçilir. Uçtan uca deneme gerçek Google hesabıyla telefonda yapılacak.
- Sunucu alan adı, deneme portu ve uygulama kimliği **tek yerde**: `project.yml` (`LIVEINK_ALAN_ADI`, `LIVEINK_DENEME_PORTU`, `LIVEINK_KIMLIK`); Info.plist (App-Bound Domains, kısayol), Swift ve CI betiği oradan okur (ANA CHAT isteği, 23 Ara). Alan adı değişince sıra: `ANA-CHATten-istekler-iOS-3.md`.
- "Bağlanılamadı — Yeniden dene" ekranı. İçerik süreci kapanırsa sayfa yeniden yüklenir.
- App-Bound Domains + `limitsNavigationsToAppBoundDomains` (köprü ve servis çalışanı için): liveink.duckdns.org. Simülatörde: köprü, servis çalışanı, önbellek, kalıcı çerez, dokunuşsuz ses (AudioContext running), YouTube / dış site iframe'leri çalışıyor.

- Hesap silme (`/hesap-sil`) ve gizlilik (`/gizlilik`, `/privacy`) sayfaları denemede uygulamanın içinde açılıyor (22 Ara).
- Canlıda da var (22 Ara, Linux'ta kontrol): hesap silme, gizlilik sayfaları, Google devri sunucu ucu. Apple ucu (`POST /api/uygulama/apple`) canlıda henüz yok (404); canlıya bir sonraki "LiveInk Yayınla" ile gelir. Mağaza formu bilgileri: `MAGAZA.md`.

## Eksik / sonra
- Apple ile giriş (App Store 4.8; Ramis'in kararı 22 Ara: Google kalsın + Apple ile giriş): uygulama ucu yazıldı (yerel pencere → `POST /api/uygulama/apple` → `/api/uygulama/giris`). Sunucu ucu ANA CHAT'te hazır (22 Ara, deneme; sözleşme uygulamadakiyle aynı: `{kimlik, yetki, nonce: ham, kanit, ad}` → `200 {kod}` / `400 dogrulanamadi` / `422 tamamlanamadi` / `409 kurulu-degil`). Ramis "Deneme Restart"a bastı; 22 Ara 15:19 kontrolü (deneme): boş ya da sahte istek → `409 kurulu-degil` (ayar henüz yok, beklenen), GET → 405, `/api/apple` uygulama dışında → `302 /`, sahte kodda yeni yazı "Girişin süresi doldu…". Ayar girilince yeniden bakılacak: `/api/me` → `apple: true` olmalı (şimdi alan yok). 23 Ara: denemede ayar yokken de iOS uygulamasında "Apple ile devam et" görünüyor; girişsiz `/api/me`'de `apple` alanı yok → ANA CHAT'e bildirildi (`ANA-CHATten-istekler-iOS-3.md`, madde 1). Düğme yalnız sunucuda Apple ayarı (Team ID, Key ID, .p8; yönetim paneli → "Apple ile giriş") girilince görünür. Apple Developer adımları (App ID'de Sign in with Apple, anahtar, Team ID, e-posta kaynağı kaydı) üyelik onayından sonra resimli verilecek.
- `arkaSes(ac)`: şimdilik `{ ok: false, sebep: 'henuz-yok' }` döner (S235 ölçümünden sonra yapılacak).
- Yerel ses eklentisi (S257).
- Pencil kısayolları.
- TestFlight derlemesi: Apple Developer üyeliği 22 Ara'da açıldı. 23 Ara: Ramis ADIM 3–4'ü yaptı (App ID **com.liveink.ios**, çünkü com.liveink.app Apple'da doluydu; Apple girişi anahtarı; e-posta kaynağı; yönetim panelinde Apple ayarı). Sunucu kontrolü 23 Ara 06:00: deneme ve canlıda `/api/me` → `apple: true`, sahte istek → `400 dogrulanamadi`. Sunucu Apple girişinde com.liveink.app bekliyordu → ANA CHAT'e istek 4 → yapıldı (S275, 23 Ara; `srv/apple.js` › `ISTEMCI` = com.liveink.ios; `aud` = com.liveink.app artık reddedilir). Denemede Ramis'in "Deneme Restart"ı, canlıda "LiveInk Yayınla" gerekir. Sıradaki: App Store Connect kaydı + API anahtarı (ADIM 5), sonra `.github/workflows/testflight.yml` (geçici imzalı arşiv + bulutta imza + yükleme). Kuru deneme 23 Ara (gizli bilgiler olmadan): arşiv tamam, kimlik com.liveink.ios, Sign in with Apple yetkisi imzada var. **İlk yükleme 23 Ara 16:56 TSİ: 1.0 (2.1) App Store Connect'e yüklendi** (Ramis ADIM 5'i yaptı; App Store adı "Liveink: Notes & Whiteboard"). Bulutta imza (Admin API anahtarı, App Store profili kendiliğinden) çalıştı; imzalı uygulamada application-identifier, beta-reports-active, applesignin var, get-task-allow 0. Uyarı (ITMS-90725, e-postayla da geldi): Nisan 2027'den sonra iOS 27 SDK gerekecek → 23 Ara: iki iş akışı `runs-on: xcode-27` (Xcode 27.1, macOS 27); derleme uyarısız, 19 test geçti. Sonraki TestFlight sürümleri iOS 27 SDK ile. Dağıtım günlükleri kısa ömürlü giriş belirteci içeriyordu → ci-sonuc dalından silindi, betik artık gizliyor. ADIM 6: Ramis iç test grubu "Ben"i kurdu, uygulamayı TestFlight'tan iPhone'a yükledi (23 Ara). **ADIM 7 (gerçek iPhone, deneme sunucusu, 24 Ara):** Apple ile giriş (gizli e-posta, yeni hesap) 02:35 TSİ oldu; aynı hesabı silme (SİL) 02:37 oldu. Google ile giriş (canlı) de oldu. Sıradaki: ADIM 8 — SORU99 §2.5 "ilk hedef"in kalanı (e-posta+şifre, defter + kodla katılma, kalem, PDF yükle/indir, aramada iki yönde ses, metronom + sessiz düğmesi, Birlikte çal).
- Alan adı: yeni adres liveinkapp.com (Ramis'in kararı 23 Ara, Cloudflare), henüz bağlanmadı. ANA CHAT bağlanınca haber verecek; iki adı tanıyan sürüm çıkacak (ANA CHAT sırayı kabul etti).

## Cihazda denenecek
- Apple Pencil hissi (çizgi gecikmesi, Safari ile kıyas), aramada iki yönlü ses, PDF yükleme, metronom, Birlikte çal.
