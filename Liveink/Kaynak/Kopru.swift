import UIKit
import WebKit

final class Kopru: NSObject, WKScriptMessageHandlerWithReply {
    static let ad = "liveink"
    weak var sahip: AnaGorunumDenetleyici?
    var denemeModu = false

    static func betik(denemeModu: Bool, kalemHareketleri: Bool = false) -> String {  // kalemHareketleri: iPad'de Apple Pencil çift dokun / sıkıştır sayfaya gelir
        let dene = denemeModu ? "K._dene = function (x) { return gonder('_dene', { x: x }); };" : ""
        return """
        (function () {
          if (window.LiveInkUygulama) return;
          var kanal = window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.\(ad);
          if (!kanal) return;
          var gonder = function (yontem, veri) {
            var m = { yontem: yontem };
            if (veri) for (var k in veri) if (veri[k] !== undefined) m[k] = veri[k];
            return kanal.postMessage(m);
          };
          var yerelSes = Object.freeze({  // S257: Birlikte çal için yerel ses (YEREL-SES-tel-protokolu-v1.md › 8)
            durum: function () { return gonder('yerelSes', { islem: 'durum' }); },
            hazirla: function (a) { a = a || {}; return gonder('yerelSes', { islem: 'hazirla', stun: a.stun || [] }); },
            baglan: function (a) { a = a || {}; return gonder('yerelSes', { islem: 'baglan', oturum: a.oturum, anahtar: a.anahtar, adaylar: a.adaylar || [], rol: a.rol, kodek: a.kodek, paketMs: a.paketMs, bitHizi: a.bitHizi }); },
            ayar: function (a) { a = a || {}; return gonder('yerelSes', { islem: 'ayar', mikrofon: a.mikrofon, dinleme: a.dinleme, izleme: a.izleme, kazanc: a.kazanc }); },
            kapat: function () { return gonder('yerelSes', { islem: 'kapat' }); }
          });
          var K = {
            platform: 'ios',
            surum: '\(Ayarlar.surum)',
            kalemHareketleri: \(kalemHareketleri ? "true" : "false"),
            arkaSes: function (ac) { return gonder('arkaSes', { ac: !!ac }); },
            indir: function (ad, mime, base64) { return gonder('indir', { ad: String(ad == null ? 'dosya' : ad), mime: String(mime || 'application/octet-stream'), base64: String(base64 || '') }); },
            disAc: function (url) { return gonder('disAc', { url: String(url || '') }); },
            yerelSes: yerelSes
          };
          \(dene)
          Object.freeze(K);
          Object.defineProperty(window, 'LiveInkUygulama', { value: K, writable: false, configurable: false, enumerable: true });
        })();
        """
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage, replyHandler: @escaping (Any?, String?) -> Void) {
        guard message.frameInfo.isMainFrame, Ayarlar.bizimAd(message.frameInfo.securityOrigin.host) else {
            replyHandler(nil, "izin yok")
            return
        }
        guard let govde = message.body as? [String: Any], let yontem = govde["yontem"] as? String else {
            replyHandler(nil, "geçersiz ileti")
            return
        }
        switch yontem {
        case "arkaSes":  // S235: Info.plist › UIBackgroundModes ← audio; sayfa gizlenince WebKit mikrofonu kesmez, ses arkada sürer
            sahip?.denemeModu?.kaydet(olay: "arkaSes", deger: String(describing: govde["ac"] ?? NSNull()))
            replyHandler(["ok": true, "arkaPlan": true], nil)
        case "indir":
            indir(govde, replyHandler)
        case "disAc":
            disAc(govde, replyHandler)
        case "yerelSes":
            guard let sahip = sahip else { return replyHandler(nil, "görünüm yok") }
            sahip.yerelSes.islem(govde) { replyHandler($0, nil) }
        case "_dene" where denemeModu:
            replyHandler(["ok": true, "x": govde["x"] ?? NSNull(), "surum": Ayarlar.surum], nil)
        default:
            replyHandler(nil, "bilinmeyen yöntem: \(yontem)")
        }
    }

    private func indir(_ govde: [String: Any], _ cevap: @escaping (Any?, String?) -> Void) {
        guard let metin = govde["base64"] as? String, let veri = Base64Veri.coz(metin) else {
            cevap(nil, "base64 çözülemedi")
            return
        }
        let ad = DosyaAdi.temizle(govde["ad"] as? String ?? "dosya")
        guard let sahip = sahip else {
            cevap(nil, "görünüm yok")
            return
        }
        do {
            let yol = try GeciciDosya.yaz(veri, ad: ad)
            sahip.paylas(yol) { tamam in cevap(["ok": tamam], nil) }
        } catch {
            cevap(nil, "dosya yazılamadı")
        }
    }

    private func disAc(_ govde: [String: Any], _ cevap: @escaping (Any?, String?) -> Void) {
        guard let metin = govde["url"] as? String, let url = URL(string: metin), let sema = url.scheme?.lowercased(),
              ["http", "https", "mailto", "tel", "sms"].contains(sema) else {
            cevap(nil, "geçersiz adres")
            return
        }
        UIApplication.shared.open(url, options: [:]) { tamam in cevap(["ok": tamam], nil) }
    }
}
