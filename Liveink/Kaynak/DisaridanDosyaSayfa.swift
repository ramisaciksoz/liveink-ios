import UIKit
import WebKit

// SORU127 (Hat UE): "LiveInk ile aç" — DisaridanDosya (UIKit / WebKit'siz çekirdek) ile sayfa arasındaki bağ. Yeni dosya hazır olunca sayfaya
// 'liveink-dosya' olayı; sayfa henüz yüklenmediyse olay verilmez — sayfa açılınca LiveInkUygulama.dosyaBekleyen() ile kendisi alır.
extension AnaGorunumDenetleyici {
    func disaridanBagla() {
        DisaridanDosya.ortak.olay = { [weak self] d in self?.disaridanOlayi(d) }
    }

    func disaridanOlayi(_ d: [String: Any]) {
        guard isViewLoaded, let web = webView, Ayarlar.bizimMi(web.url) else { return }
        web.callAsyncJavaScript("window.dispatchEvent(new CustomEvent('liveink-dosya', { detail: d }));",
                                arguments: ["d": d], in: nil, in: .page, completionHandler: nil)
    }
}
