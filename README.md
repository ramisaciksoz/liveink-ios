# Liveink — iPhone / iPad uygulaması

Liveink sitesini (https://liveinkapp.com) tam ekran açan WebView kabuğu: Swift + WKWebView. Tek ek paket: Google ML Kit (internetsiz el yazısı okuma, SORU123) — CocoaPods ile gelir.

- **Tek yer:** sunucu alan adı, deneme portu ve uygulama kimliği yalnız `project.yml`'de (`LIVEINK_ALAN_ADI`, `LIVEINK_DENEME_PORTU`, `LIVEINK_KIMLIK`). Yeni alan adında o satır değişir, yeni sürüm çıkar; sıra için `SARTNAME-DURUM.md`.
- **Geçiş:** `LIVEINK_ESKI_ALAN_ADI` (liveink.duckdns.org) geçiş bitene dek uygulamanın içinde açılır. Bitince o satır ve `Info.plist`'teki iki karşılığı (`WKAppBoundDomains` içindeki satır, `LiveinkEskiAlanAdi`) silinir.

- Proje dosyası `project.yml`'den üretilir (XcodeGen). Mac'te: `brew install xcodegen && xcodegen generate && pod install`, sonra `Liveink.xcworkspace`'i aç (CocoaPods: `araclar/pod-kur.sh`; Actions'ta her iş akışında xcodegen'den sonra çalışır).
- Google ML Kit'in iPhone çerçevelerinde arm64 simülatör dilimi yok: simülatörde ML Kit bağlanmaz, köprü `{ var: false }` döner (Podfile › post_integrate). ML Kit'li kod yalnız cihaz derlemesinde derlenir — dal denetimi `.github/workflows/mlkit.yml` (`araclar/mlkit-olc.sh`).
- Her `main` gönderiminde GitHub Actions (macOS 26, Xcode 26) birim testlerini çalıştırır, uygulamayı iPhone ve iPad simülatöründe açar. Ekran görüntüleri ve ölçümler `ci-sonuc` dalına yazılır (son 3 çalışma).
- Simgeye uzun basınca "Deneme sunucusu" (liveink.duckdns.org:4443); normal açılış canlı site.
- Gizli bilgiler (sertifika, imza, API anahtarı) depoya yazılmaz; GitHub'da Settings › Secrets olarak girilir.
- Kaynak: SORU99 (Hat U1). Şartnameye göre durum: `SARTNAME-DURUM.md`.
