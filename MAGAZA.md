# Mağaza bilgileri (App Store Connect)

ANA CHAT'in 22 ve 23 Ara 2026 notlarına göre (ad kararları: Ramis, 4–5 Eylül 2026). Formlara **canlı** adresler yazılır, deneme adresi yazılmaz. Yazım her yerde **Liveink** (küçük i).

| Alan | Değer |
|---|---|
| Uygulamanın ana ekrandaki adı | Liveink |
| App Store adı (Name) | **Liveink: Notes & Whiteboard** ("Liveink" App Store'da başkasınındı; Ramis'in seçimi, 23 Ara). Ana ekranda yine Liveink. |
| Alt başlık (Subtitle) | İngilizce: `Notes, PDF & Whiteboard` · Türkçe: `Not defteri, PDF ve tahta` (İngilizce alt başlık artık addaki sözcükleri tekrarlıyor; mağazaya gönderirken Ramis'e sorulacak) |
| Anahtar kelimeler (öneri, Ramis onaylayacak) | İngilizce (95): `notebook,handwriting,pencil,draw,annotate,markup,tutor,lesson,teacher,student,class,online,math` · Türkçe: `ders,özel,öğretmen,öğrenci,kalem,çizim,ödev,matematik,sınıf,online,canlı,beyaz,eğitim` |
| Paket kimliği (Bundle ID) | **com.liveink.ios** (`project.yml` › `LIVEINK_KIMLIK`). com.liveink.app Apple'da doluydu (23 Ara). |
| Uygulamanın açtığı adres | https://liveink.duckdns.org (canlı). Deneme (`:4443`) yalnız uzun basınca. |
| Gizlilik politikası (Privacy Policy URL) | https://liveink.duckdns.org/privacy (İngilizce) · Türkçe: https://liveink.duckdns.org/gizlilik |
| Uygulama içinde hesap silme (5.1.1(v)) | Ana sayfa → sağ üstte adın harfi → "Hesabımı sil" (`/hesap-sil`) |
| Destek / iletişim e-postası | Gizlilik sayfasındaki adres |

- **İnceleme (App Review) için deneme hesabı** gerekirse **canlıda** açılır; canlı ve deneme hesapları ayrıdır. Şifreyi Ramis App Store Connect'e kendisi girer, depoya yazılmaz.
- Apple ile giriş (4.8): uygulama ucu hazır; sunucu ucu denemede hazır (22 Ara). Mağazaya göndermeden önce: canlıya "LiveInk Yayınla", yönetim panelinde Apple ayarı "Kurulu ✓", e-posta kaynağı Apple'a kayıtlı ve TestFlight'ta Apple ile giriş denenmiş olmalı.
- Ad çakışması: App Store'da Clozr Inc'in eski "LiveInk – Interactive Whiteboard" uygulaması var; alt başlık bu yüzden önemli. App Store Connect "Liveink" adını kabul etmezse Ramis'e seçenekli sorulacak.
- Anahtar kelimelerde başka uygulamaların adları (rakip markalar) kullanılmaz; ad ve alt başlıktaki sözcükler tekrar yazılmaz.
- Alan adı: şimdilik liveink.duckdns.org. Ramis'in kararı (23 Ara): yeni adres **liveinkapp.com** (Cloudflare), henüz bağlanmadı. Bağlanınca ANA CHAT haber verir; önce iki adı tanıyan sürüm çıkar, sonra eski adres yönlendirilir; gizlilik ve hesap silme adresleri formlarda da güncellenir.
- 24 Ara: uygulama artık `https://liveinkapp.com` açıyor. Gizlilik ve hesap silme adresleri ANA CHAT'in dediği gibi **şimdilik eski adla** kalır (geçiş günü haber verilecek).
