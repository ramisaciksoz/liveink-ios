import UIKit
import WebKit

// SORU132 (Hat EP2): köprünün ekranPaylas'ı — iPhone / iPad (U1). Kopru.swift'teki üç yöntem buraya gelir (ekranDurum / ekranBaslat /
// ekranDurdur). Sözleşme Android'le AYNI (web: public/js/ekran-kopru.js — DEĞİŞMEDEN çalışır):
//   LiveInkUygulama.ekranPaylas = { var, ses, durum(), baslat({ kareHizi, enUzun, ses }), durdur() }
//   window › 'liveink-ekran' (CustomEvent): { olay: 'kare', veri: Uint8Array (JPEG), en, boy, sira, zaman } | { olay: 'bitti', neden }
// iOS 27+ (cihaz): ScreenCaptureKit (EkranYakalayici.swift). iOS < 27 ve simülatör (SDK'sında ScreenCaptureKit yok): var false → web'de
// ekran düğmesi bugünkü gibi gizli. Kare yolu: JPEG → base64 → callAsyncJavaScript → BETİK'in window.__liveinkEkranKare'si → Uint8Array →
// aynı olay (iOS'ta yerelden sayfaya ikili ileti yolu yok; uygulama olayları bugün de böyle yolluyor — liveink-yerel-ses, liveink-kalem).
// Sayfa kareyi yetiştiremezse (2'den çok cevapsız kare) yenisi atılır: gecikme birikmez (web de çözülmekte kare varken yalnız son kareyi tutar).
// ses: false (ilk tur — SORU128 §7 madde 6: iOS 27.0'da excludesCurrentProcessAudio etkisizdi, hocanın sesi geri yankı yapardı).
// Bitiş nedenleri (web'in bildirimleri): 'sistem' (iOS'un göstergesinden durduruldu / sistem durdurdu) · 'kilit' (ekran kilitlendi — biz
// durdururuz: kilit ekranındaki bildirimler paylaşılmasın; Android 15+'ta sistem de böyle bitirir) · 'sayfa' (yeni sayfa) · 'web' (üst
// çubuktaki düğme) · 'hata'. Kural aynen: köprü yalnız kendi alan adlarımızın ANA çerçevesinde (Kopru.userContentController).
final class EkranPaylas: NSObject {
    static var destekli: Bool {
        #if canImport(ScreenCaptureKit)
        if #available(iOS 27, *) { return true }
        #endif
        return false
    }

    static let enCokUcusta = 2  // sayfaya gitmiş, cevabı gelmemiş kare

    weak var sahip: AnaGorunumDenetleyici?
    private var yakalayici: AnyObject?  // iOS 27+ (cihaz): EkranYakalayici
    private var bekleyenCevap: ((Any?, String?) -> Void)?
    private var ucusta = 0
    private(set) var sayac = (giden: 0, atilan: 0, hata: 0)

    override init() {
        super.init()
        NotificationCenter.default.addObserver(self, selector: #selector(kilitlendi), name: UIApplication.protectedDataWillBecomeUnavailableNotification, object: nil)
    }

    var suruyor: Bool {
        #if canImport(ScreenCaptureKit)
        if #available(iOS 27, *), let y = yakalayici as? EkranYakalayici { return y.durum != .bos }
        #endif
        return false
    }

    func durum() -> [String: Any] {  // mikrofonArkada: Info.plist › audio (S235) — konuşma arkada da sürer · olcum: cihaz işi / inceleme için sayılar
        var d: [String: Any] = ["var": Self.destekli, "suruyor": suruyor, "mikrofonArkada": true, "uygulamaSesi": false]
        var o: [String: Any] = ["giden": sayac.giden, "atilan": sayac.atilan, "hata": sayac.hata, "ucusta": ucusta]
        #if canImport(ScreenCaptureKit)
        if #available(iOS 27, *), let y = yakalayici as? EkranYakalayici {
            let s = y.sayac
            o["gelen"] = s.gelen
            o["gonderilen"] = s.gonderilen
            o["atlanan"] = s.atlanan
            o["kareHatasi"] = s.hata
            d["secici"] = y.seciciVar
        }
        #endif
        d["olcum"] = o
        return d
    }

    func koprudenIsle(_ yontem: String, _ govde: [String: Any], _ cevap: @escaping (Any?, String?) -> Void) {
        switch yontem {
        case "ekranDurum":
            cevap(durum(), nil)
        case "ekranBaslat":
            baslat(kareHizi: (govde["kareHizi"] as? NSNumber)?.intValue ?? 8, enUzun: (govde["enUzun"] as? NSNumber)?.intValue ?? 0, cevap)
        default:
            durdur(neden: "web")
            cevap(true, nil)
        }
    }

    private func baslat(kareHizi: Int, enUzun: Int, _ cevap: @escaping (Any?, String?) -> Void) {
        #if canImport(ScreenCaptureKit)
        guard #available(iOS 27, *) else { return cevap(nil, "desteklenmiyor") }
        guard bekleyenCevap == nil, !suruyor else { return cevap(nil, "suruyor") }
        let y = (yakalayici as? EkranYakalayici) ?? yeniYakalayici()
        bekleyenCevap = cevap
        let ekran = sahip?.view.window?.windowScene?.screen
        let olcek = ekran?.nativeScale ?? 3
        let sinir = ekran?.bounds.size ?? CGSize(width: 430, height: 932)
        sahip?.denemeModu?.kaydet(olay: "ekranBaslat", deger: "\(kareHizi)")
        y.baslat(kareHizi: kareHizi, enUzun: enUzun, ekran: CGSize(width: sinir.width * olcek, height: sinir.height * olcek), ipad: UIDevice.current.userInterfaceIdiom == .pad)
        #else
        cevap(nil, "desteklenmiyor")
        #endif
    }

    #if canImport(ScreenCaptureKit)
    @available(iOS 27, *)
    private func yeniYakalayici() -> EkranYakalayici {
        let y = EkranYakalayici()
        y.basladi = { [weak self] en, boy in
            guard let self = self else { return }
            let c = self.bekleyenCevap
            self.bekleyenCevap = nil
            self.ucusta = 0
            self.sahip?.denemeModu?.kaydet(olay: "ekranBasladi", deger: "\(en)x\(boy)")
            c?(["en": en, "boy": boy, "mikrofonArkada": true, "ses": false], nil)
        }
        y.basarisiz = { [weak self] neden in
            guard let self = self else { return }
            let c = self.bekleyenCevap
            self.bekleyenCevap = nil
            self.sahip?.denemeModu?.kaydet(olay: "ekranBaslamadi", deger: neden)
            c?(nil, neden)
        }
        y.bitti = { [weak self] neden in self?.bittiGonder(neden) }
        y.kareGeldi = { [weak self] k in
            let b64 = k.jpeg.base64EncodedString()  // yakalama kuyruğunda (ana iş parçacığı boş kalsın)
            DispatchQueue.main.async { self?.kareGonder(b64, en: k.en, boy: k.boy, sira: Int(k.sira), zaman: k.zaman) }
        }
        yakalayici = y
        return y
    }
    #endif

    private func kareGonder(_ b64: String, en: Int, boy: Int, sira: Int, zaman: Double) {
        guard let web = sahip?.webView, suruyor else { return }
        guard ucusta < Self.enCokUcusta else {
            sayac.atilan += 1
            return
        }
        ucusta += 1
        sayac.giden += 1
        web.callAsyncJavaScript("return window.__liveinkEkranKare ? window.__liveinkEkranKare(b, en, boy, s, z) : false;",
                                arguments: ["b": b64, "en": en, "boy": boy, "s": sira, "z": zaman], in: nil, in: .page) { [weak self] sonuc in
            guard let self = self else { return }
            self.ucusta = max(0, self.ucusta - 1)
            if case .failure = sonuc { self.sayac.hata += 1 }
        }
    }

    private func bittiGonder(_ neden: String) {
        ucusta = 0
        sahip?.denemeModu?.kaydet(olay: "ekranBitti", deger: neden)
        sahip?.webView?.callAsyncJavaScript("window.dispatchEvent(new CustomEvent('liveink-ekran', { detail: { olay: 'bitti', neden: n } }));",
                                            arguments: ["n": neden], in: nil, in: .page, completionHandler: nil)
    }

    func durdur(neden: String) {
        #if canImport(ScreenCaptureKit)
        if #available(iOS 27, *), let y = yakalayici as? EkranYakalayici { y.durdur(neden: neden) }
        #endif
    }

    func sayfaDegisti() {  // AnaGorunumDenetleyici: yeni ana sayfa (didCommit) ya da içerik süreci kapandı — paylaşımın sayfası gitti
        if suruyor || bekleyenCevap != nil { durdur(neden: "sayfa") }
    }

    @objc private func kilitlendi() {  // ekran kilitlendi (parolalı cihazda): kilit ekranı paylaşılmasın
        if suruyor { durdur(neden: "kilit") }
    }
}
