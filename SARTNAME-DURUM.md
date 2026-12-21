# SARTNAME-DURUM — iOS uygulaması (Hat U1)

Şartname sürümü: **S263** (2026-12-20), SORU99 paketiyle geldi.

Bu uygulama, SORU99'daki **WebView kabuğu**dur: LiveInk sitesini içinde açar. Çizim, protokol ve davranış web kodundadır. Şartnamenin Bölüm 8'deki native taşıması şimdilik yapılmıyor.

## Tamam (bulutta derlendi; 22 Ara 2026'da iPhone 17 Pro Max ve iPad Pro 13" simülatöründe, iOS 26.5, denendi)
- Tam ekran WKWebView. Normal açılış canlı site; simgeye uzun basınca "Deneme sunucusu".
- UA eki `LiveInkUygulama/<sürüm> (ios)`; köprü `window.LiveInkUygulama` = { platform, surum, arkaSes, indir, disAc } (SORU99 §4).
- Mikrofon / kamera izni yalnız liveink.duckdns.org'a; izin açıklamaları Türkçe.
- Satır içi oynatma, dokunuşsuz çalma (`mediaTypesRequiringUserActionForPlayback = []`).
- İndirme (blob / data / attachment) → iOS paylaş penceresi. Dış bağlantılar ve yeni pencereler sistem tarayıcısında.
- Google girişi devri (SORU99 §4): uygulamanın ucu yazıldı. Sunucu ucunu ANA CHAT yazacak.
- "Bağlanılamadı — Yeniden dene" ekranı. İçerik süreci kapanırsa sayfa yeniden yüklenir.
- App-Bound Domains + `limitsNavigationsToAppBoundDomains` (köprü ve servis çalışanı için): liveink.duckdns.org. Simülatörde: köprü, servis çalışanı, önbellek, kalıcı çerez, dokunuşsuz ses (AudioContext running), YouTube / dış site iframe'leri çalışıyor.

## Eksik / sonra
- `arkaSes(ac)`: şimdilik `{ ok: false, sebep: 'henuz-yok' }` döner (S235 ölçümünden sonra yapılacak).
- Yerel ses eklentisi (S257).
- Pencil kısayolları.
- TestFlight derlemesi: Apple Developer hesabı bekleniyor.

## Cihazda denenecek
- Apple Pencil hissi (çizgi gecikmesi, Safari ile kıyas), aramada iki yönlü ses, PDF yükleme, metronom, Birlikte çal.
