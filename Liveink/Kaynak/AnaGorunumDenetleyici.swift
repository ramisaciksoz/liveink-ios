import Network
import os
import UIKit
import WebKit

final class AnaGorunumDenetleyici: UIViewController {
    private(set) var sunucu: Sunucu
    let denemeModu: DenemeModu?
    private(set) var webView: WKWebView!
    private let kopru = Kopru()
    let yerelSes = YerelSesYoneticisi()  // S257: Birlikte çal için yerel ses
    let elYazisi = ElYazisi()  // SORU123: internetsiz el yazısı okuma (Google ML Kit, cihazda)
    let ekranPaylas = EkranPaylas()  // SORU132 (Hat EP2): ekran paylaşma (iOS 27+ ScreenCaptureKit)
    let hizliMurekkep = HizliMurekkep()  // SORU133 (Hat HMI): yerel hızlı mürekkep — sayfa açmadıkça hiçbir şey kurmaz (HizliMurekkep*.swift)
    private let indirici = Indirici()
    private let googleGiris = GoogleGiris()
    private let appleGiris = AppleGiris()
    private var hataEkrani: HataEkrani?
    private var yukleniyorEkrani: YukleniyorEkrani?
    private var temaGozlemcisi: NSKeyValueObservation?
    private var sonIstenenAdres: URL?
    private var acikYazi = true
    private let gunluk = Logger(subsystem: Ayarlar.kimlik, category: "gorunum")
    private let agIzleyici = NWPathMonitor()
    private var agVar = true
    private var hataSayisi = 0  // art arda başarısız yükleme: 1 → 3 → 7 → 15 sn bekleme
    private var denemeKusagi = 0  // artınca bekleyen otomatik deneme iptal olur

    init(sunucu: Sunucu, denemeModu: DenemeModu?) {
        self.sunucu = sunucu
        self.denemeModu = denemeModu
        super.init(nibName: nil, bundle: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) kullanılmaz") }

    override var preferredStatusBarStyle: UIStatusBarStyle {
        if hataEkrani != nil { return .default }  // bağlantı ekranı açık / koyu temaya uyar
        return acikYazi ? .lightContent : .darkContent
    }

    override func loadView() {
        let kok = UIView()
        kok.backgroundColor = Ayarlar.lacivert
        view = kok
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        GeciciDosya.eskileriSil()
        kopru.sahip = self
        ekranPaylas.sahip = self  // SORU132
        yerelSes.olayGonder = { [weak self] d in self?.yerelSesOlayi(d) }
        Magaza.paylasilan.olayGonder = { [weak self] d in self?.magazaOlayi(d) }  // SORU125
        kopru.denemeModu = denemeModu != nil
        indirici.sahip = self
        hmBagla()  // SORU133: katman ilk 'acik' ayarda kurulur
        webView = webGorunumuKur()
        webView.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(webView)
        NSLayoutConstraint.activate([
            webView.topAnchor.constraint(equalTo: view.topAnchor),
            webView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            webView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
        ])
        let kalem = UIPencilInteraction()  // Apple Pencil çift dokun / sıkıştır → sayfaya 'liveink-kalem' olayı
        kalem.delegate = self
        view.addInteraction(kalem)
        temaGozlemcisi = webView.observe(\.themeColor, options: [.new]) { [weak self] gorunum, _ in
            DispatchQueue.main.async { self?.temaRenginiUygula(gorunum.themeColor) }
        }
        NotificationCenter.default.addObserver(self, selector: #selector(onePlanaGeldi), name: UIApplication.willEnterForegroundNotification, object: nil)
        agIzlemeyiBaslat()
        yukleniyorGoster()
        if let yol = denemeModu?.yol, let adres = URL(string: yol, relativeTo: sunucu.adres)?.absoluteURL {
            yukle(adres: adres)
        } else {
            yukle(sunucu)
        }
    }

    private func webGorunumuKur() -> WKWebView {
        let ayar = WKWebViewConfiguration()
        ayar.websiteDataStore = .default()
        ayar.allowsInlineMediaPlayback = true
        ayar.mediaTypesRequiringUserActionForPlayback = []
        ayar.allowsAirPlayForMediaPlayback = true
        ayar.allowsPictureInPictureMediaPlayback = true
        ayar.preferences.javaScriptCanOpenWindowsAutomatically = true
        ayar.dataDetectorTypes = []
        ayar.limitsNavigationsToAppBoundDomains = true
        let varsayilanAd = ayar.applicationNameForUserAgent ?? ""
        ayar.applicationNameForUserAgent = varsayilanAd.isEmpty ? Ayarlar.kullaniciAraciEki : "\(varsayilanAd) \(Ayarlar.kullaniciAraciEki)"
        let icerik = ayar.userContentController
        icerik.addScriptMessageHandler(kopru, contentWorld: .page, name: Kopru.ad)
        icerik.add(HizliMurekkepKanali(hizliMurekkep), contentWorld: .page, name: HizliMurekkep.kanalAdi)  // SORU133: cevapsız iletiler
        let hm = HizliMurekkep.destekli ? HMKopruBayrak(kalem: UIDevice.current.userInterfaceIdiom == .pad) : nil  // SORU133: Metal yoksa köprüde null
        icerik.addUserScript(WKUserScript(source: Kopru.betik(denemeModu: denemeModu != nil, kalemHareketleri: UIDevice.current.userInterfaceIdiom == .pad, hizliMurekkep: hm), injectionTime: .atDocumentStart, forMainFrameOnly: true))

        let gorunum = WKWebView(frame: .zero, configuration: ayar)
        gorunum.navigationDelegate = self
        gorunum.uiDelegate = self
        gorunum.isOpaque = false
        gorunum.backgroundColor = Ayarlar.lacivert
        gorunum.scrollView.backgroundColor = Ayarlar.lacivert
        gorunum.underPageBackgroundColor = Ayarlar.lacivert
        gorunum.allowsBackForwardNavigationGestures = false
        gorunum.allowsLinkPreview = false
        gorunum.isInspectable = Ayarlar.incelenebilir || denemeModu != nil
        gorunum.accessibilityIdentifier = "liveinkWeb"
        return gorunum
    }

    func yukle(_ yeni: Sunucu) {
        let degisti = yeni != sunucu
        sunucu = yeni
        hataEkraniniKaldir()
        sonIstenenAdres = yeni.adres
        webView.load(anaIstek(yeni.adres))
        SunucuSecimi.kisayollariGuncelle(simdiki: yeni)
        if yeni == .deneme || degisti { bilgiBalonu(yeni.gorunenAd) }
    }

    func yukle(adres: URL) {
        hataEkraniniKaldir()
        sonIstenenAdres = adres
        webView.load(anaIstek(adres))
    }

    private func anaIstek(_ adres: URL) -> URLRequest {
        URLRequest(url: adres, cachePolicy: .useProtocolCachePolicy, timeoutInterval: 20)  // 20 sn ses gelmezse bağlantı ekranı
    }

    @objc private func onePlanaGeldi() {
        if hataEkrani != nil { yenidenDene(sebep: "onPlan") }
    }

    private func yerelSesOlayi(_ d: [String: Any]) {
        denemeModu?.kaydet(olay: "yerelSes", deger: d["olay"] as? String ?? "")
        webView.callAsyncJavaScript("window.dispatchEvent(new CustomEvent('liveink-yerel-ses', { detail: d }));",
                                    arguments: ["d": d], in: nil, in: .page, completionHandler: nil)
    }

    private func magazaOlayi(_ d: [String: Any]) {  // SORU125: satın alma dışından gelen App Store işlemi → sayfa (magaza.js) sunucuya verir
        webView.callAsyncJavaScript("window.dispatchEvent(new CustomEvent('liveink-magaza', { detail: d }));",
                                    arguments: ["d": d], in: nil, in: .page, completionHandler: nil)
    }

    private func agIzlemeyiBaslat() {
        agIzleyici.pathUpdateHandler = { [weak self] yol in
            let baglanti = yol.status == .satisfied
            DispatchQueue.main.async { self?.agDegisti(baglanti) }
        }
        agIzleyici.start(queue: DispatchQueue(label: Ayarlar.kimlik + ".ag"))
    }

    private func agDegisti(_ baglanti: Bool) {
        let geldi = baglanti && !agVar
        agVar = baglanti
        guard geldi, hataEkrani != nil else { return }  // yüklenmiş sayfaya dokunulmaz (TEMEL GÜVENCE 1)
        yenidenDene(sebep: "ag")
    }

    private func yenidenDene(sebep: String) {  // bağlantı ekranı açık kalır, sayfa gelince kalkar
        denemeKusagi += 1
        hataEkrani?.deneniyor(true)
        denemeModu?.kaydet(olay: "yenidenDeneme", deger: sebep)
        webView.load(anaIstek(sonIstenenAdres ?? sunucu.adres))
    }

    private func yenidenDenemeyiPlanla() {
        denemeKusagi += 1
        let kusak = denemeKusagi
        let bekleme = YenidenDenemePlani.bekleme(sonrakiDeneme: hataSayisi)
        hataSayisi += 1
        denemeModu?.kaydet(olay: "yenidenDenemePlani", deger: String(Int(bekleme)))
        DispatchQueue.main.asyncAfter(deadline: .now() + bekleme) { [weak self] in
            guard let self = self, self.denemeKusagi == kusak, self.hataEkrani != nil else { return }
            self.yenidenDene(sebep: "otomatik")
        }
    }

    private func temaRenginiUygula(_ renk: UIColor?) {
        let secilen = renk ?? Ayarlar.lacivert
        view.backgroundColor = secilen
        webView.underPageBackgroundColor = secilen
        acikYazi = secilen.parlaklik < 0.6
        setNeedsStatusBarAppearanceUpdate()
    }

    private func yukleniyorGoster() {
        guard yukleniyorEkrani == nil else { return }
        let ekran = YukleniyorEkrani()
        ekran.frame = view.bounds
        ekran.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(ekran)
        yukleniyorEkrani = ekran
    }

    private func yukleniyorKaldir() {
        guard let ekran = yukleniyorEkrani else { return }
        yukleniyorEkrani = nil
        UIView.animate(withDuration: 0.25, animations: { ekran.alpha = 0 }, completion: { _ in ekran.removeFromSuperview() })
    }

    private func hataGoster() {
        yukleniyorKaldir()
        if let ekran = hataEkrani {
            ekran.deneniyor(false)
        } else {
            let ekran = HataEkrani { [weak self] in self?.yenidenDene(sebep: "dugme") }
            ekran.frame = view.bounds
            ekran.autoresizingMask = [.flexibleWidth, .flexibleHeight]
            view.addSubview(ekran)
            hataEkrani = ekran
            setNeedsStatusBarAppearanceUpdate()
            UIAccessibility.post(notification: .screenChanged, argument: ekran)
        }
        yenidenDenemeyiPlanla()
    }

    private func hataEkraniniKaldir() {
        denemeKusagi += 1
        hataSayisi = 0
        guard let ekran = hataEkrani else { return }
        hataEkrani = nil
        ekran.removeFromSuperview()
        setNeedsStatusBarAppearanceUpdate()
    }

    private func bilgiBalonu(_ metin: String) {
        let etiket = PaddingLabel()
        etiket.text = metin
        etiket.font = UIFont.systemFont(ofSize: 14, weight: .semibold)
        etiket.textColor = .white
        etiket.backgroundColor = Ayarlar.kirmizi
        etiket.layer.cornerRadius = 14
        etiket.layer.masksToBounds = true
        etiket.alpha = 0
        etiket.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(etiket)
        NSLayoutConstraint.activate([
            etiket.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            etiket.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor, constant: 8),
        ])
        UIView.animate(withDuration: 0.2, animations: { etiket.alpha = 1 }, completion: { _ in
            UIView.animate(withDuration: 0.4, delay: 2.2, options: [], animations: { etiket.alpha = 0 }, completion: { _ in etiket.removeFromSuperview() })
        })
    }

    func disaridaAc(_ url: URL) {
        gunluk.info("dışarıda açılıyor: \(url.absoluteString, privacy: .public)")
        if denemeModu != nil { denemeModu?.kaydet(olay: "disarida", deger: url.absoluteString); return }
        UIApplication.shared.open(url, options: [:], completionHandler: nil)
    }

    func uyari(_ metin: String, tamam: (() -> Void)? = nil) {
        if denemeModu != nil {
            denemeModu?.kaydet(olay: "uyari", deger: metin)
            tamam?()
            return
        }
        let uyari = UIAlertController(title: nil, message: metin, preferredStyle: .alert)
        uyari.addAction(UIAlertAction(title: Metin.sec(tr: "Tamam", en: "OK"), style: .default) { _ in tamam?() })
        if !ustteGoster(uyari) { tamam?() }
    }

    func paylas(_ yol: URL, bitti: @escaping (Bool) -> Void) {
        if denemeModu != nil {
            denemeModu?.kaydet(olay: "paylas", deger: yol.lastPathComponent)
            bitti(true)
            return
        }
        let pencere = UIActivityViewController(activityItems: [yol], applicationActivities: nil)
        var cagrildi = false
        pencere.completionWithItemsHandler = { _, tamam, _, _ in
            guard !cagrildi else { return }
            cagrildi = true
            bitti(tamam)
        }
        if let balon = pencere.popoverPresentationController {
            balon.sourceView = view
            balon.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 1, height: 1)
            balon.permittedArrowDirections = []
        }
        if !ustteGoster(pencere) {
            cagrildi = true
            bitti(false)
        }
    }

    @discardableResult
    private func ustteGoster(_ denetleyici: UIViewController) -> Bool {
        var ust: UIViewController = self
        while let sunulan = ust.presentedViewController, !sunulan.isBeingDismissed { ust = sunulan }
        guard ust.viewIfLoaded?.window != nil else { return false }
        ust.present(denetleyici, animated: true)
        return true
    }

    private func googleDevriBaslat(_ istek: URL) {
        if denemeModu != nil { denemeModu?.kaydet(olay: "googleDevri", deger: istek.absoluteString); return }
        googleGiris.baslat(istek: istek, pencere: view.window) { [weak self] sonuc in
            guard let self = self else { return }
            switch sonuc {
            case let .kod(kod, dogrula, koken):
                self.yukle(adres: GoogleGiris.girisAdresi(koken: koken, kod: kod, dogrula: dogrula))
            case let .hata(ad):
                if let metin = GoogleGiris.hataMetni(ad) { self.uyari(metin) }
            case .vazgecildi:
                break
            }
        }
    }

    private func appleDevriBaslat(_ istek: URL) {
        if denemeModu != nil { denemeModu?.kaydet(olay: "appleDevri", deger: istek.absoluteString); return }
        appleGiris.baslat(istek: istek, pencere: view.window) { [weak self] sonuc in
            guard let self = self else { return }
            switch sonuc {
            case let .kod(kod, dogrula, koken):
                self.yukle(adres: GoogleGiris.girisAdresi(koken: koken, kod: kod, dogrula: dogrula))
            case let .hata(ad):
                if let metin = AppleGiris.hataMetni(ad) { self.uyari(metin) }
            case .vazgecildi:
                break
            }
        }
    }

    private func yuklemeHatasi(_ hata: Error) {
        let ns = hata as NSError
        guard YuklemeHatasi.sayilir(ns) else { return }
        gunluk.error("yükleme hatası: \(ns.domain, privacy: .public) \(ns.code)")
        denemeModu?.kaydet(olay: "yuklemeHatasi", deger: "\(ns.domain) \(ns.code)")
        hataGoster()
    }
}

extension AnaGorunumDenetleyici: WKNavigationDelegate {
    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, preferences: WKWebpagePreferences, decisionHandler: @escaping (WKNavigationActionPolicy, WKWebpagePreferences) -> Void) {
        if navigationAction.shouldPerformDownload {
            decisionHandler(.download, preferences)
            return
        }
        let yeniPencere = navigationAction.targetFrame == nil
        let anaCerceve = navigationAction.targetFrame?.isMainFrame ?? false
        let url = navigationAction.request.url
        if !anaCerceve && !yeniPencere, let url = url { denemeModu?.altCerceveIstegi(url) }
        switch YonlendirmeKarari.karar(url: url, anaCerceve: anaCerceve, yeniPencere: yeniPencere) {
        case .icerde:
            if anaCerceve, let url = url, let sema = url.scheme?.lowercased(), sema == "http" || sema == "https" { sonIstenenAdres = url }
            decisionHandler(.allow, preferences)
        case let .disarida(hedef):
            decisionHandler(.cancel, preferences)
            disaridaAc(hedef)
        case .googleDevri:
            decisionHandler(.cancel, preferences)
            if let url = url { googleDevriBaslat(url) }
        case .appleDevri:
            decisionHandler(.cancel, preferences)
            if let url = url { appleDevriBaslat(url) }
        case .engelle:
            decisionHandler(.cancel, preferences)
        }
    }

    func webView(_ webView: WKWebView, decidePolicyFor navigationResponse: WKNavigationResponse, decisionHandler: @escaping (WKNavigationResponsePolicy) -> Void) {
        if navigationResponse.isForMainFrame, let http = navigationResponse.response as? HTTPURLResponse,
           YuklemeHatasi.sunucuHatasiMi(durum: http.statusCode, host: http.url?.host) {
            gunluk.error("ana sayfa sunucu hatası: \(http.statusCode)")
            denemeModu?.kaydet(olay: "yuklemeHatasi", deger: "http \(http.statusCode)")
            decisionHandler(.cancel)  // ardından gelen WebKit 102 hata sayılmaz
            hataGoster()
            return
        }
        if !navigationResponse.isForMainFrame, let url = navigationResponse.response.url {
            denemeModu?.altCerceveYaniti(url, durum: (navigationResponse.response as? HTTPURLResponse)?.statusCode ?? 0)
        }
        if !navigationResponse.canShowMIMEType {
            decisionHandler(.download)
            return
        }
        if let http = navigationResponse.response as? HTTPURLResponse,
           let ek = http.value(forHTTPHeaderField: "Content-Disposition")?.lowercased(), ek.hasPrefix("attachment") {
            decisionHandler(.download)
            return
        }
        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView, navigationAction: WKNavigationAction, didBecome download: WKDownload) {
        download.delegate = indirici
    }

    func webView(_ webView: WKWebView, navigationResponse: WKNavigationResponse, didBecome download: WKDownload) {
        download.delegate = indirici
    }

    func webView(_ webView: WKWebView, didCommit navigation: WKNavigation!) {
        hataEkraniniKaldir()
        UIApplication.shared.isIdleTimerDisabled = false  // B113 (g644): yeni sayfa — ders sayfasıysa ekran-acik.js yeniden ister
        yerelSes.sayfaDegisti()
        ekranPaylas.sayfaDegisti()  // SORU132: paylaşımın sayfası gitti → dur
        hizliMurekkep.sayfaDegisti()  // SORU133: eski sayfanın ayarı / ıslak çizgisi kalmaz
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in self?.yukleniyorKaldir() }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        yukleniyorKaldir()
        hataEkraniniKaldir()
        denemeModu?.sayfaYuklendi(self)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        yuklemeHatasi(error)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        yuklemeHatasi(error)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        UIApplication.shared.isIdleTimerDisabled = false  // B113 (g644): sayfa gitti → ekran açık tutulmaz
        ekranPaylas.sayfaDegisti()  // SORU132: sayfa gitti → ekran paylaşımı da biter
        hizliMurekkep.sayfaDegisti()  // SORU133
        gunluk.error("içerik süreci kapandı; sayfa yeniden yükleniyor")
        denemeModu?.kaydet(olay: "surecKapandi", deger: sonIstenenAdres?.absoluteString ?? "")
        if hataEkrani == nil { yukleniyorGoster() }  // beyaz ekran yerine açılış ekranı
        webView.load(anaIstek(sonIstenenAdres ?? sunucu.adres))
    }
}

extension AnaGorunumDenetleyici: WKUIDelegate {
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if let url = navigationAction.request.url, let sema = url.scheme?.lowercased(), sema == "http" || sema == "https" {
            disaridaAc(url)
        }
        return nil
    }

    func webView(_ webView: WKWebView, requestMediaCapturePermissionFor origin: WKSecurityOrigin, initiatedByFrame frame: WKFrameInfo, type: WKMediaCaptureType, decisionHandler: @escaping (WKPermissionDecision) -> Void) {
        decisionHandler(Ayarlar.bizimAd(origin.host) ? .grant : .deny)
    }

    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
        uyari(message, tamam: completionHandler)
    }

    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
        if denemeModu != nil {
            denemeModu?.kaydet(olay: "onay", deger: message)
            completionHandler(false)
            return
        }
        let uyari = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        uyari.addAction(UIAlertAction(title: Metin.sec(tr: "Vazgeç", en: "Cancel"), style: .cancel) { _ in completionHandler(false) })
        uyari.addAction(UIAlertAction(title: Metin.sec(tr: "Tamam", en: "OK"), style: .default) { _ in completionHandler(true) })
        if !ustteGoster(uyari) { completionHandler(false) }
    }

    func webView(_ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String, defaultText: String?, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (String?) -> Void) {
        if denemeModu != nil {
            denemeModu?.kaydet(olay: "soru", deger: prompt)
            completionHandler(nil)
            return
        }
        let uyari = UIAlertController(title: nil, message: prompt, preferredStyle: .alert)
        uyari.addTextField { alan in alan.text = defaultText }
        uyari.addAction(UIAlertAction(title: Metin.sec(tr: "Vazgeç", en: "Cancel"), style: .cancel) { _ in completionHandler(nil) })
        uyari.addAction(UIAlertAction(title: Metin.sec(tr: "Tamam", en: "OK"), style: .default) { [weak uyari] _ in
            completionHandler(uyari?.textFields?.first?.text ?? "")
        })
        if !ustteGoster(uyari) { completionHandler(nil) }
    }
}

final class PaddingLabel: UILabel {
    var ic = UIEdgeInsets(top: 6, left: 14, bottom: 6, right: 14)

    override func drawText(in rect: CGRect) {
        super.drawText(in: rect.inset(by: ic))
    }

    override var intrinsicContentSize: CGSize {
        let boyut = super.intrinsicContentSize
        return CGSize(width: boyut.width + ic.left + ic.right, height: boyut.height + ic.top + ic.bottom)
    }
}
