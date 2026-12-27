# Mağaza bilgileri (App Store Connect)

**Durum:** Liveink 1.0 (derleme 4.1) **App Store'da yayında**: 26 Ara 2026 02:04 TSİ incelemeye gönderildi, 26 Ara ~11:00 TSİ yayına çıktı. Türkiye, ABD, İngiltere vb.'de var; AB'nin 27 ülkesinde henüz yok (AB satıcı bilgisi Apple'da "In Review", 27 Ara). Mağaza sayfası: https://apps.apple.com/tr/app/liveink-notes-whiteboard/id6851193343

Yazım her yerde **Liveink** (küçük i). Formlara **canlı** adresler yazılır, deneme adresi yazılmaz.

| Alan | Değer |
|---|---|
| Ana ekrandaki ad | Liveink |
| App Store adı | EN `Liveink: Notes & Whiteboard` · TR `Liveink: Not Defteri ve Tahta` |
| Alt başlık | EN `Live tutoring with pen & PDF` · TR `Kalem ve PDF ile canlı ders` |
| Anahtar kelimeler | `magaza/bilgiler.json` (Ramis onayladı, 25 Ara) |
| Kategori | Eğitim (birincil), Verimlilik (ikincil) |
| Fiyat / ülkeler | Ücretsiz · Çin hariç bütün ülkeler (175 bölge açık) |
| Yaş | 4+ (sohbet ve kullanıcı içeriği var, gerisi yok) |
| Paket kimliği | **com.liveink.ios** (`project.yml` › `LIVEINK_KIMLIK`) |
| Uygulamanın açtığı adres | https://liveinkapp.com (canlı) |
| Gizlilik politikası | https://liveink.duckdns.org/privacy · TR https://liveink.duckdns.org/gizlilik (ANA CHAT: geçiş gününe kadar eski adla) |
| Pazarlama adresi | https://liveinkapp.com |
| Hesap silme (5.1.1(v)) | Ana sayfa → sağ üstte adın harfi → "Hesabımı sil" (`/hesap-sil`) |

## Nasıl güncellenir
- Metinler, kategori, yaş, fiyat, ülkeler, inceleme notu: `magaza/bilgiler.json`. Yüklemek: GitHub Actions → **Mağaza** → `islem=yaz` (ekran görüntüleri de gidecekse `ekran=<ci-sonuc klasörü>`). Durumu okumak: `islem=oku`. Göndermek: `islem=gonder`, `derleme=<no>`.
- Ekran görüntüleri: GitHub Actions → **Ekran görüntüleri** (`defter` = **3ZYAMQ**). Bu defter Ramis'in hesabında: 1. sayfa çalışma kâğıdı PDF'i ve el yazısı cevaplar, 2. sayfa matematik tahtası. Öğrenci kilidi kapalı ("Kimse kilitli değil"). Silinmesin. iPhone 6.9" ve 6.3", iPad 13"; Türkçe ve İngilizce, üçer tane.
- Mağaza derlemesi: GitHub Actions → **TestFlight** → `incelenebilir=NO` (Web Inspector ve "Deneme sunucusu" kısayolu kapalı). Deneme derlemesi `YES`.

## Web'de yapılanlar (Ramis ile, 25–26 Ara)
- Uygulama gizliliği (App Privacy) yayınlandı: 9 veri türü (ad, e-posta, mesajlar, foto/video, ses, diğer kullanıcı içeriği, kullanıcı ve cihaz kimliği, ürün etkileşimi), hepsi "uygulamanın çalışması için", kişiye bağlı, takip yok.
- İnceleme bilgileri: canlıda açılmış deneme hesabı ve iletişim bilgisi. Kullanıcı adı ve şifre yalnız App Store Connect'te, depoya yazılmaz.
- AB (DSA) satıcı durumu: "Tacirim". İletişim bilgisi doğrulandı, adres belgesi yüklendi (26 Ara); Apple'da **In Review**.

## Notlar
- Ad çakışması: App Store'da başka bir "LiveInk – Interactive Whiteboard" var; bu yüzden ad "Liveink: …".
- Anahtar kelimelerde başka uygulamaların adı yok; ad ve alt başlıktaki sözcükler tekrar yazılmaz.
- Alan adı geçişi günü (ANA CHAT haber verir): `bilgiler.json`'daki gizlilik adresleri yeni ada çevrilir, `islem=yaz` çalıştırılır.
- 26 Ara: Ramis eski adın kapanmasını istedi → ANA CHAT'ten eski adı yeni ada **yönlendirmesi** istendi (`ANA-CHATten-istekler-iOS-5.md`: yol ve sorgu korunsun, eski ad ve sertifikası kapanmasın). Mağazadaki gizlilik ve destek adresleri Apple kararından sonra (destek adresi bir sonraki sürümde) yeni ada çevrilecek.

## Sonraki mağaza sürümü (1.0.1 ve sonrası)
- "Yenilikler" (What's New) önerisi, 27 Ara (Ramis'e gösterildi; sonraki işler eklenince birlikte güncellenir):
  - TR: "İnternet yokken ya da sunucu yeniden başlarken artık beyaz ekran yerine "Bağlantı bekleniyor" ekranı çıkıyor; bağlantı gelince uygulama kendiliğinden açılıyor."
  - EN: "If there's no connection or the server is restarting, you now see a "Waiting for connection" screen instead of a blank page. The app opens by itself when the connection is back."
- İnceleme notuna ekle (1.0.1'den beri `UIBackgroundModes` ← `audio`): "Background audio keeps the lesson voice call and the metronome running when the screen locks or the user switches apps. To try it: start a call in a notebook on two devices, then lock the iPhone."
- Gönderirken: gizlilik ve destek bağlantıları `https://liveinkapp.com/privacy` ve `/gizlilik` olsun (`bilgiler.json`). `magaza.py` yeni sürümü (1.0.1) açmayı henüz bilmiyor; o gün eklenecek.
