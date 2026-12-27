import UIKit

// Apple Pencil çift dokun ve sıkıştır (Pencil Pro) tarayıcıya hiç gelmez; uygulama yakalar, sayfaya 'liveink-kalem' olayı olarak verir.
// Sayfa, Kısayollar › Kalem'deki atamayı çalıştırır; atama yoksa iPad ayarındaki tercihe uyar (ANA-CHATten-istekler-iOS-6.md › 2).

enum KalemTercihi {
    static func ad(_ eylem: UIPencilPreferredAction) -> String {  // iPad Ayarlar › Apple Pencil'daki seçim
        switch eylem {
        case .ignore: return "kapali"
        case .switchEraser: return "silgi"
        case .switchPrevious: return "onceki"
        case .showColorPalette: return "renk"
        case .showInkAttributes: return "cizgi"
        default: break
        }
        if #available(iOS 17.5, *) {
            if eylem == .showContextualPalette { return "palet" }
            if eylem == .runSystemShortcut { return "kisayol" }  // sistem kendisi çalıştırır, sayfa bir şey yapmaz
        }
        return "bilinmiyor"
    }

    static func ayrinti(hareket: String, asama: String, tercih: String, konum: CGPoint?) -> [String: Any] {
        var ayrinti: [String: Any] = ["hareket": hareket, "asama": asama, "tercih": tercih]
        if let konum = konum {
            ayrinti["x"] = (Double(konum.x) * 10).rounded() / 10
            ayrinti["y"] = (Double(konum.y) * 10).rounded() / 10
        } else {
            ayrinti["x"] = NSNull()
            ayrinti["y"] = NSNull()
        }
        return ayrinti
    }
}

extension AnaGorunumDenetleyici: UIPencilInteractionDelegate {
    @available(iOS 17.5, *)
    func pencilInteraction(_ interaction: UIPencilInteraction, didReceiveTap tap: UIPencilInteraction.Tap) {
        kalemHareketi("ciftDokun", asama: "bitti", tercih: UIPencilInteraction.preferredTapAction, konum: tap.hoverPose?.location)
    }

    @available(iOS 17.5, *)
    func pencilInteraction(_ interaction: UIPencilInteraction, didReceiveSqueeze squeeze: UIPencilInteraction.Squeeze) {
        let asama: String
        switch squeeze.phase {
        case .began: asama = "basladi"
        case .ended: asama = "bitti"
        case .cancelled: asama = "iptal"
        default: return  // .changed gönderilmez
        }
        kalemHareketi("sikistir", asama: asama, tercih: UIPencilInteraction.preferredSqueezeAction, konum: squeeze.hoverPose?.location)
    }

    @available(iOS, introduced: 12.1, deprecated: 17.5)
    func pencilInteractionDidTap(_ interaction: UIPencilInteraction) {  // iOS 16.4 – 17.4
        kalemHareketi("ciftDokun", asama: "bitti", tercih: UIPencilInteraction.preferredTapAction, konum: nil)
    }

    private func kalemHareketi(_ hareket: String, asama: String, tercih: UIPencilPreferredAction, konum: CGPoint?) {
        let nokta = konum.map { view.convert($0, to: webView) }
        let ayrinti = KalemTercihi.ayrinti(hareket: hareket, asama: asama, tercih: KalemTercihi.ad(tercih), konum: nokta)
        denemeModu?.kaydet(olay: "kalemHareketi", deger: "\(hareket) \(asama) \(KalemTercihi.ad(tercih))")
        webView.callAsyncJavaScript("window.dispatchEvent(new CustomEvent('liveink-kalem', { detail: ayrinti }));",
                                    arguments: ["ayrinti": ayrinti], in: nil, in: .page, completionHandler: nil)
    }
}
