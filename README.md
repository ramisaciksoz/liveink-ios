# Liveink — iPhone / iPad uygulaması

LiveInk sitesini (https://liveink.duckdns.org) tam ekran açan WebView kabuğu: Swift + WKWebView, ek paket yok.

- Proje dosyası `project.yml`'den üretilir (XcodeGen). Mac'te: `brew install xcodegen && xcodegen generate`, sonra `Liveink.xcodeproj`'u aç.
- Her `main` gönderiminde GitHub Actions (macOS 26, Xcode 26) birim testlerini çalıştırır, uygulamayı iPhone ve iPad simülatöründe açar. Ekran görüntüleri ve ölçümler `ci-sonuc` dalına yazılır (son 3 çalışma).
- Simgeye uzun basınca "Deneme sunucusu" (liveink.duckdns.org:4443); normal açılış canlı site.
- Gizli bilgiler (sertifika, imza, API anahtarı) depoya yazılmaz; GitHub'da Settings › Secrets olarak girilir.
- Kaynak: SORU99 (Hat U1). Şartnameye göre durum: `SARTNAME-DURUM.md`.
