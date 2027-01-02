import UIKit
import WebKit

final class Kopru: NSObject, WKScriptMessageHandlerWithReply {
    static let ad = "liveink"
    weak var sahip: AnaGorunumDenetleyici?
    var denemeModu = false

    static func betik(denemeModu: Bool, kalemHareketleri: Bool = false, ekranVar: Bool = EkranPaylas.destekli, hizliMurekkep: HMKopruBayrak? = nil) -> String {  // kalemHareketleri: iPad'de Apple Pencil çift dokun / sıkıştır sayfaya gelir · ekranVar: SORU132 — iOS 27+ ekran paylaşma · hizliMurekkep: SORU133 (nil → null)
        let dene = denemeModu ? "K._dene = function (x) { return gonder('_dene', { x: x }); };" : ""
        let hmBetik = HizliMurekkep.betikParcasi(hizliMurekkep)  // SORU133 (Hat HMI): hızlı mürekkep (nil → null)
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
          var magaza = Object.freeze({  // SORU125 (Hat MG): mağaza — sözleşme web'in public/js/magaza.js başında (Android'le AYNI adlar)
            urunler: function (o) { return gonder('magaza', { islem: 'urunler', urunler: (o && Array.isArray(o.urunler)) ? o.urunler.map(String) : [] }); },
            satinAl: function (o) { o = o || {}; return gonder('magaza', { islem: 'satinAl', urun: String(o.urun || ''), anahtar: String(o.anahtar || '') }); },
            bitir: function (o) { return gonder('magaza', { islem: 'bitir', kimlik: String((o && o.kimlik) || '') }); },
            bekleyenler: function () { return gonder('magaza', { islem: 'bekleyenler' }); },
            mevcutlar: function () { return gonder('magaza', { islem: 'mevcutlar' }); },
            geriYukle: function () { return gonder('magaza', { islem: 'geriYukle' }); },
            yonet: function () { return gonder('magaza', { islem: 'yonet' }); }
          });
          var ekranPaylas = Object.freeze({  // SORU132 (Hat EP2): ekran paylaşma — EkranPaylas.swift (iOS 27+ ScreenCaptureKit); sözleşme Android'le AYNI (web: ekran-kopru.js)
            var: \(ekranVar ? "true" : "false"),
            ses: false,
            durum: function () { return gonder('ekranDurum'); },
            baslat: function (o) { o = o || {}; return gonder('ekranBaslat', { kareHizi: Math.max(1, Math.min(15, Math.round(+o.kareHizi || 8))), enUzun: Math.max(0, Math.round(+o.enUzun || 0)) }); },
            durdur: function () { return gonder('ekranDurdur'); }
          });
          if (ekranPaylas.var) {  // SORU132: yerel kabuk kareyi base64 verir (callAsyncJavaScript) → Uint8Array → 'liveink-ekran' (Android'in ikili iletisiyle aynı olay)
            try { if (window.MediaDevices && MediaDevices.prototype.getDisplayMedia) delete MediaDevices.prototype.getDisplayMedia; } catch (h) {}  // WebKit'in kendi getDisplayMedia'sı (ileride gelirse) değil, bu yol — ekran-kopru.js köprüyü ancak o yokken kurar
            var ekranCoz = function (b) {
              if (typeof Uint8Array.fromBase64 === 'function') return Uint8Array.fromBase64(b);
              var h = atob(b), n = h.length, a = new Uint8Array(n);
              for (var i = 0; i < n; i++) a[i] = h.charCodeAt(i);
              return a;
            };
            Object.defineProperty(window, '__liveinkEkranKare', { value: function (b, en, boy, sira, zaman) {
              try { window.dispatchEvent(new CustomEvent('liveink-ekran', { detail: { olay: 'kare', veri: ekranCoz(String(b)), en: +en || 0, boy: +boy || 0, sira: +sira || 0, zaman: +zaman || 0 } })); return true; } catch (h) { return false; }
            } });
          }
          var K = {
            platform: 'ios',
            ekranPaylas: ekranPaylas,
            magaza: magaza,
            surum: '\(Ayarlar.surum)',
            kalemHareketleri: \(kalemHareketleri ? "true" : "false"),
            hizliMurekkep: \(hmBetik),  // SORU133 (Hat HMI): hızlı mürekkep — HizliMurekkep.swift (cevapsız iletiler liveinkHm kanalından)
            dosyaBekleyen: function () { return gonder('dosyaBekleyen'); },
            dosyaParca: function (k, b, n) { return gonder('dosyaParca', { kimlik: String(k || ''), bas: Number(b) || 0, boy: Number(n) || 0 }); },
            dosyaBitti: function (k) { return gonder('dosyaBitti', { kimlik: String(k || '') }); },
            arkaSes: function (ac) { return gonder('arkaSes', { ac: !!ac }); },
            indir: function (ad, mime, base64) { return gonder('indir', { ad: String(ad == null ? 'dosya' : ad), mime: String(mime || 'application/octet-stream'), base64: String(base64 || '') }); },
            disAc: function (url) { return gonder('disAc', { url: String(url || '') }); },
            yerelSes: yerelSes,
            elYazisiModel: function (o) { o = o || {}; return gonder('elYazisiModel', { dil: String(o.dil || ''), indir: !!o.indir }); },
            elYazisiTani: function (o) {
              o = o || {};
              var a = (o.alan && typeof o.alan === 'object') ? { w: +o.alan.w || 0, h: +o.alan.h || 0 } : {};
              return gonder('elYazisiTani', { dil: String(o.dil || ''), vuruslar: Array.isArray(o.vuruslar) ? o.vuruslar : [], alan: a, onceki: String(o.onceki || '') });
            }
          };
          \(dene)
          Object.freeze(K);
          Object.defineProperty(window, 'LiveInkUygulama', { value: K, writable: false, configurable: false, enumerable: true });
          // B113 (g644 — Ramis 1 Oca 2027): ders açıkken ekran kararmasın. WKWebView'in Screen Wake Lock'u iPhone'da kilidi TUTMUYOR (g620:
          // __ekranAcik() → destek true, acik false) → navigator.wakeLock burada yerele bağlanır (UIApplication.isIdleTimerDisabled); web'in
          // ekran-acik.js'i DEĞİŞMEZ. Tarayıcı gibi: sayfa gizlenince (başka uygulama / kilit) ya da sayfadan çıkınca kilitler bırakılır; görünür
          // olunca ekran-acik.js yeniden ister.
          try {
            var kilitler = [];
            var bildir = function () { var p = gonder('ekranAcik', { ac: kilitler.length > 0 }); if (p && p.catch) p.catch(function () {}); };
            var birak = function () { kilitler.slice().forEach(function (s) { s.release(); }); };
            var yeniKilit = function () {
              var s = new EventTarget(), bitti = false;
              Object.defineProperty(s, 'type', { value: 'screen', enumerable: true });
              Object.defineProperty(s, 'released', { get: function () { return bitti; }, enumerable: true });
              s.onrelease = null;
              s.release = function () {
                if (bitti) return Promise.resolve();
                bitti = true; kilitler = kilitler.filter(function (x) { return x !== s; }); bildir();
                var e = new Event('release'); s.dispatchEvent(e);
                if (typeof s.onrelease === 'function') { try { s.onrelease(e); } catch (h) {} }
                return Promise.resolve();
              };
              return s;
            };
            var wakeLock = Object.freeze({
              request: function (tur) {
                if (tur !== undefined && tur !== 'screen') return Promise.reject(new TypeError('wakeLock: yalnız screen'));
                var s = yeniKilit(); kilitler.push(s); bildir(); return Promise.resolve(s);
              }
            });
            Object.defineProperty(navigator, 'wakeLock', { value: wakeLock, configurable: true, enumerable: true });
            document.addEventListener('visibilitychange', function () { if (document.visibilityState !== 'visible') birak(); });
            window.addEventListener('pagehide', birak);
          } catch (h) {}
          var yol = location.pathname;  // SORU125: panel / tahta yüklenince bekleyen mağaza işlemleri sunucuya (magaza.js'in açılışı)
          if (yol === '/panel' || yol === '/tahta' || yol === '/panel.html' || yol === '/tahta.html') window.addEventListener('load', function () {
            setTimeout(function () { var s = document.createElement('script'); s.type = 'module'; s.src = '/js/magaza.js'; document.head.appendChild(s); }, 1200);
          });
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
        case "magaza":  // SORU125 (Hat MG): App Store'dan abonelik — Magaza.swift
            Magaza.paylasilan.islem(govde, sahne: sahip?.view.window?.windowScene) { replyHandler($0, $1) }
        case "dosyaBekleyen":  // SORU127 (Hat UE): "LiveInk ile aç" — dışarıdan gelen PDF (DisaridanDosya.swift; sözleşme Android'le aynı)
            replyHandler(DisaridanDosya.ortak.bekleyen(), nil)
        case "dosyaParca":
            let bas = (govde["bas"] as? NSNumber)?.int64Value ?? 0, boy = (govde["boy"] as? NSNumber)?.intValue ?? 0
            DisaridanDosya.ortak.parca(kimlik: govde["kimlik"] as? String ?? "", bas: bas, boy: boy) { s in
                if let s = s { replyHandler(s, nil) } else { replyHandler(nil, "dosya yok") }
            }
        case "dosyaBitti":
            replyHandler(DisaridanDosya.ortak.bitti(kimlik: govde["kimlik"] as? String ?? ""), nil)
        case "ekranAcik":  // B113 (g644 — Ramis 1 Oca 2027 'Evet, ekle'): betikteki navigator.wakeLock'tan; true → ders açıkken ekran kararmaz
            let ac = govde["ac"] as? Bool ?? false
            UIApplication.shared.isIdleTimerDisabled = ac
            sahip?.denemeModu?.kaydet(olay: "ekranAcik", deger: ac ? "1" : "0")
            replyHandler(["ok": true, "acik": ac], nil)
        case "ekranDurum", "ekranBaslat", "ekranDurdur":  // SORU132 (Hat EP2): ekran paylaşma — EkranPaylas.swift (iOS 27+ ScreenCaptureKit)
            guard let sahip = sahip else { return replyHandler(nil, "görünüm yok") }
            sahip.ekranPaylas.koprudenIsle(yontem, govde) { replyHandler($0, $1) }
        case "hmDurum":  // SORU133 (Hat HMI): hızlı mürekkebin sayaçları — sayfanın tanı rozeti ('hmRenkli')
            replyHandler(sahip?.hizliMurekkep.durum() ?? ["destekli": false], nil)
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
        case "elYazisiModel":  // SORU123 (Hat U-MK): cihazda el yazısı okuma — Google ML Kit (ElYazisi.swift; sözleşme CEVAP-SORU122 §8)
            guard let sahip = sahip else { return replyHandler(nil, "görünüm yok") }
            sahip.elYazisi.model(dil: govde["dil"] as? String ?? "", indir: govde["indir"] as? Bool ?? false) { var_ in
                replyHandler(["var": var_], nil)
            }
        case "elYazisiTani":
            guard let sahip = sahip else { return replyHandler(nil, "görünüm yok") }
            sahip.elYazisi.tani(govde) { sonuc, hata in
                if let sonuc = sonuc { replyHandler(sonuc, nil) } else { replyHandler(nil, hata ?? "okunamadı") }
            }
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
