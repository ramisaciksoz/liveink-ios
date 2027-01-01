import UIKit
import WebKit
import XCTest
@testable import Liveink

private let A = Ayarlar.alanAdi
private let P = Ayarlar.denemePortu

final class PKCETestleri: XCTestCase {
    func testRFC7636Ornegi() {
        XCTAssertEqual(PKCE.kanit("dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk"), "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM")
    }

    func testDogrulayiciBicimi() {
        let izinli = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_")
        var gorulen = Set<String>()
        for _ in 0..<50 {
            let d = PKCE.dogrulayiciUret()
            XCTAssertEqual(d.count, 43)
            XCTAssertTrue(d.unicodeScalars.allSatisfy { izinli.contains($0) })
            gorulen.insert(d)
        }
        XCTAssertEqual(gorulen.count, 50)
    }
}

final class YonlendirmeTestleri: XCTestCase {
    private func karar(_ adres: String, ana: Bool = true, yeni: Bool = false) -> Yonlendirme {
        YonlendirmeKarari.karar(url: URL(string: adres), anaCerceve: ana, yeniPencere: yeni)
    }

    func testKendiSitemizIcerde() {
        XCTAssertEqual(karar("https://\(A)/panel"), .icerde)
        XCTAssertEqual(karar("https://\(A):\(P)/tahta?d=1"), .icerde)
        XCTAssertEqual(karar("https://\(A.uppercased())/"), .icerde)
    }

    func testGoogleDevri() {
        XCTAssertEqual(karar("https://\(A)/api/google"), .googleDevri)
        XCTAssertEqual(karar("https://\(A):\(P)/api/google?x=1"), .googleDevri)
        XCTAssertEqual(karar("https://\(A)/api/google?uygulama=1&kanit=abc"), .icerde)
        XCTAssertEqual(karar("https://\(A)/api/google/geri?code=1"), .icerde)
        XCTAssertEqual(karar("https://\(A)/api/google", ana: false), .icerde)
    }

    func testDisSiteler() {
        let yt = URL(string: "https://www.youtube.com/watch?v=x")!
        XCTAssertEqual(karar(yt.absoluteString), .disarida(yt))
        XCTAssertEqual(karar("https://www.youtube-nocookie.com/embed/x", ana: false), .icerde)
        let yeni = URL(string: "https://\(A)/panel")!
        XCTAssertEqual(karar(yeni.absoluteString, ana: false, yeni: true), .disarida(yeni))
    }

    func testAppleDevri() {
        XCTAssertEqual(karar("https://\(A)/api/apple"), .appleDevri)
        XCTAssertEqual(karar("https://\(A):\(P)/api/apple?x=1"), .appleDevri)
        XCTAssertEqual(karar("https://\(A)/api/apple", ana: false), .icerde)
        XCTAssertEqual(karar("https://\(A)/api/apple/geri"), .icerde)
    }

    func testOzelSemalar() {
        let posta = URL(string: "mailto:a@b.c")!
        XCTAssertEqual(karar(posta.absoluteString), .disarida(posta))
        XCTAssertEqual(karar("blob:https://\(A)/123"), .icerde)
        XCTAssertEqual(karar("data:text/plain,abc"), .icerde)
        XCTAssertEqual(karar("about:blank", ana: false), .icerde)
        XCTAssertEqual(karar("file:///etc/hosts"), .engelle)
        XCTAssertEqual(karar("blob:https://\(A)/123", ana: false, yeni: true), .engelle)
    }
}

final class GoogleDevriTestleri: XCTestCase {
    func testAdresler() {
        let koken = Ayarlar.koken(URL(string: "https://\(A):\(P)/api/google?a=1")!)
        XCTAssertEqual(koken.absoluteString, "https://\(A):\(P)/")
        XCTAssertEqual(GoogleGiris.baslangicAdresi(koken: koken, kanit: "K").absoluteString, "https://\(A):\(P)/api/google?uygulama=1&kanit=K")
        XCTAssertEqual(GoogleGiris.girisAdresi(koken: koken, kod: "abc", dogrula: "D-_x").absoluteString, "https://\(A):\(P)/api/uygulama/giris?kod=abc&dogrula=D-_x")
    }

    func testHataMetinleri() {
        XCTAssertNil(GoogleGiris.hataMetni("iptal"))
        for kod in ["kurulu-degil", "dogrulanamadi", "tamamlanamadi", "baska"] {
            XCTAssertNotNil(GoogleGiris.hataMetni(kod))
        }
    }

    func testDonusCozumu() {
        XCTAssertEqual(GoogleGiris.donusuCoz(URL(string: "liveink://giris?kod=XYZ")).kod, "XYZ")
        XCTAssertEqual(GoogleGiris.donusuCoz(URL(string: "liveink://giris?hata=iptal")).hata, "iptal")
        XCTAssertEqual(GoogleGiris.donusuCoz(URL(string: "https://x/giris?kod=1")).hata, "donus-yok")
        XCTAssertEqual(GoogleGiris.donusuCoz(nil).hata, "donus-yok")
    }
}

final class YardimciTestleri: XCTestCase {
    func testDosyaAdi() {
        XCTAssertEqual(DosyaAdi.temizle("ders 1.pdf"), "ders 1.pdf")
        XCTAssertEqual(DosyaAdi.temizle("a/b:c.pdf"), "a-b-c.pdf")
        XCTAssertFalse(DosyaAdi.temizle("../../x").contains("/"))
        XCTAssertEqual(DosyaAdi.temizle(""), "dosya")
        XCTAssertEqual(DosyaAdi.temizle("..."), "dosya")
        let uzun = String(repeating: "a", count: 300) + ".pdf"
        XCTAssertTrue(DosyaAdi.temizle(uzun).hasSuffix(".pdf"))
        XCTAssertLessThanOrEqual(DosyaAdi.temizle(uzun).count, 120)
    }

    func testBase64() {
        XCTAssertEqual(Base64Veri.coz("TGl2ZWluaw==").flatMap { String(data: $0, encoding: .utf8) }, "Liveink")
        XCTAssertEqual(Base64Veri.coz("TGl2ZWluaw").flatMap { String(data: $0, encoding: .utf8) }, "Liveink")
        XCTAssertEqual(Base64Veri.coz("data:text/plain;base64,TGl2ZWluaw==").flatMap { String(data: $0, encoding: .utf8) }, "Liveink")
    }

    func testKullaniciAraciEki() {
        let ek = Ayarlar.kullaniciAraciEki
        XCTAssertTrue(ek.hasPrefix("LiveInkUygulama/"))
        XCTAssertTrue(ek.hasSuffix(" (ios)"))
    }

    func testKopruBetigi() {
        let betik = Kopru.betik(denemeModu: false)
        XCTAssertTrue(betik.contains("platform: 'ios'"))
        XCTAssertFalse(betik.contains("_dene"))
        XCTAssertTrue(Kopru.betik(denemeModu: true).contains("_dene"))
        XCTAssertTrue(betik.contains("kalemHareketleri: false"))
        XCTAssertTrue(Kopru.betik(denemeModu: false, kalemHareketleri: true).contains("kalemHareketleri: true"))
        XCTAssertTrue(betik.contains("arkaSes: function"))
        XCTAssertTrue(betik.contains("gonder('ekranAcik'"))  // B113 (g644)
        XCTAssertTrue(betik.contains("Object.defineProperty(navigator, 'wakeLock'"))
    }
}

// B113 (g644): betikteki navigator.wakeLock → "ekranAcik" iletisi → UIApplication.isIdleTimerDisabled (gerçek WKWebView, ekran dışı)
@MainActor
final class EkranAcikTestleri: XCTestCase {
    func testWakeLockYereleGider() async throws {
        let kopru = Kopru()
        let ayar = WKWebViewConfiguration()
        ayar.userContentController.addScriptMessageHandler(kopru, contentWorld: .page, name: Kopru.ad)
        ayar.userContentController.addUserScript(WKUserScript(source: Kopru.betik(denemeModu: false), injectionTime: .atDocumentStart, forMainFrameOnly: true))
        let web = WKWebView(frame: CGRect(x: 0, y: 0, width: 320, height: 480), configuration: ayar)
        UIApplication.shared.isIdleTimerDisabled = false
        web.loadHTMLString("<!doctype html><title>t</title><p>t</p>", baseURL: URL(string: "https://\(A)/ekran-acik-testi"))
        try await bekle("sayfa") { !web.isLoading }
        let tur = try await web.callAsyncJavaScript("const s = await navigator.wakeLock.request('screen'); window.__s = s; return s.type", contentWorld: .page) as? String
        XCTAssertEqual(tur, "screen")
        try await bekle("açık") { UIApplication.shared.isIdleTimerDisabled }
        let birakti = try await web.callAsyncJavaScript("await window.__s.release(); return window.__s.released", contentWorld: .page) as? Bool
        XCTAssertEqual(birakti, true)
        try await bekle("kapalı") { !UIApplication.shared.isIdleTimerDisabled }
    }

    private func bekle(_ ne: String, _ kosul: () -> Bool) async throws {
        for _ in 0..<100 {
            if kosul() { return }
            try await Task.sleep(nanoseconds: 50_000_000)
        }
        XCTFail("beklenen gelmedi: \(ne)")
    }
}

final class AppleGirisTestleri: XCTestCase {
    func testNonceOzeti() {
        XCTAssertEqual(AppleGiris.nonceOzeti("abc"), "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
    }

    func testIstekGovdesi() {
        let govde = AppleGiris.istekGovdesi(kimlik: .init(kimlik: "J", yetki: "Y", ad: "Ramis"), nonce: "N", kanit: "K")
        XCTAssertEqual(govde, ["kimlik": "J", "yetki": "Y", "nonce": "N", "kanit": "K", "ad": "Ramis"])
        XCTAssertEqual(AppleGiris.ucAdresi(koken: URL(string: "https://\(A):\(P)/")!).absoluteString, "https://\(A):\(P)/api/uygulama/apple")
    }

    func testCevap() {
        XCTAssertEqual(AppleGiris.cevabiCoz(durum: 200, veri: Data("{\"kod\":\"ABC\"}".utf8)).kod, "ABC")
        XCTAssertEqual(AppleGiris.cevabiCoz(durum: 400, veri: Data("{\"hata\":\"dogrulanamadi\"}".utf8)).hata, "dogrulanamadi")
        XCTAssertEqual(AppleGiris.cevabiCoz(durum: 500, veri: Data("x".utf8)).hata, "tamamlanamadi")
        XCTAssertEqual(AppleGiris.cevabiCoz(durum: 200, veri: Data("{}".utf8)).hata, "tamamlanamadi")
        XCTAssertNil(AppleGiris.hataMetni("iptal"))
        XCTAssertNotNil(AppleGiris.hataMetni("kurulu-degil"))
    }
}

final class TekYerTestleri: XCTestCase {
    func testSunucuAdresiTekYerden() {
        XCTAssertFalse(A.isEmpty)
        XCTAssertFalse(A.contains("$"))
        XCTAssertEqual(Sunucu.canli.adres.absoluteString, "https://\(A)/")
        XCTAssertEqual(Sunucu.deneme.adres.absoluteString, "https://\(A):\(P)/")
        let bagli = Bundle.main.object(forInfoDictionaryKey: "WKAppBoundDomains") as? [String] ?? []
        XCTAssertEqual(bagli.first, A)
        XCTAssertTrue(bagli.contains("www.\(A)"))
        XCTAssertLessThanOrEqual(bagli.count, 10)
    }

    func testEskiAdUygulamaninIcindeAcilir() {
        let eski = (Bundle.main.object(forInfoDictionaryKey: "LiveinkEskiAlanAdi") as? String ?? "").lowercased()
        XCTAssertFalse(eski.isEmpty)
        XCTAssertNotEqual(eski, A)
        XCTAssertTrue(Ayarlar.bizimMi(URL(string: "https://\(eski)/panel")))
        XCTAssertTrue(Ayarlar.bizimMi(URL(string: "https://\(eski):\(P)/")))
        XCTAssertTrue(Ayarlar.bizimMi(URL(string: "https://www.\(A)/")))
        XCTAssertTrue(Ayarlar.bizimAd(eski.uppercased()))
        XCTAssertFalse(Ayarlar.bizimMi(URL(string: "https://\(A).ornek.com/")))
        XCTAssertFalse(Ayarlar.bizimMi(URL(string: "https://ornek.com/\(A)")))
        XCTAssertEqual(YonlendirmeKarari.karar(url: URL(string: "https://\(eski)/gizlilik"), anaCerceve: true, yeniPencere: false), .icerde)
        XCTAssertEqual(YonlendirmeKarari.karar(url: URL(string: "https://\(eski)/api/google"), anaCerceve: true, yeniPencere: false), .googleDevri)
        XCTAssertEqual(YonlendirmeKarari.karar(url: URL(string: "https://\(eski)/api/apple"), anaCerceve: true, yeniPencere: false), .appleDevri)
        XCTAssertEqual(GoogleGiris.girisAdresi(koken: Ayarlar.koken(URL(string: "https://\(eski)/panel")!), kod: "k", dogrula: "d").host, eski)
    }

    func testKisayolTipiUygulamaKimligindan() {
        let kimlik = Bundle.main.bundleIdentifier ?? ""
        XCTAssertFalse(kimlik.isEmpty)
        XCTAssertEqual(Ayarlar.kisayolDeneme, kimlik + ".deneme")
        XCTAssertNil(Bundle.main.object(forInfoDictionaryKey: "UIApplicationShortcutItems"))  // kısayol çalışırken kurulur
        XCTAssertTrue(Ayarlar.denemeKisayolu)  // deneme derlemesi (mağaza derlemesinde LIVEINK_DENEME_KISAYOLU=NO)
        XCTAssertEqual(SunucuSecimi.kisayoldan(UIApplicationShortcutItem(type: Ayarlar.kisayolDeneme, localizedTitle: "d")), .deneme)
        XCTAssertEqual(SunucuSecimi.kisayoldan(UIApplicationShortcutItem(type: Ayarlar.kisayolCanli, localizedTitle: "c")), .canli)
        XCTAssertNil(SunucuSecimi.kisayoldan(UIApplicationShortcutItem(type: "baska", localizedTitle: "b")))
    }
}

final class BaglantiEkraniTestleri: XCTestCase {
    func testYenidenDenemeAraliklari() {
        XCTAssertEqual((0..<7).map { YenidenDenemePlani.bekleme(sonrakiDeneme: $0) }, [1, 3, 7, 15, 15, 15, 15])
        XCTAssertEqual(YenidenDenemePlani.bekleme(sonrakiDeneme: -1), 1)
    }

    func testSayilmayanHatalar() {
        XCTAssertFalse(YuklemeHatasi.sayilir(NSError(domain: NSURLErrorDomain, code: NSURLErrorCancelled)))
        XCTAssertFalse(YuklemeHatasi.sayilir(NSError(domain: "WebKitErrorDomain", code: 102)))
        XCTAssertFalse(YuklemeHatasi.sayilir(NSError(domain: "WebKitErrorDomain", code: 204)))
    }

    func testSayilanHatalar() {
        for kod in [NSURLErrorNotConnectedToInternet, NSURLErrorTimedOut, NSURLErrorCannotFindHost, NSURLErrorCannotConnectToHost,
                    NSURLErrorNetworkConnectionLost, NSURLErrorSecureConnectionFailed, NSURLErrorDNSLookupFailed] {
            XCTAssertTrue(YuklemeHatasi.sayilir(NSError(domain: NSURLErrorDomain, code: kod)), "kod \(kod)")
        }
        XCTAssertTrue(YuklemeHatasi.sayilir(NSError(domain: "WKErrorDomain", code: 14)))
    }

    func testSunucuHatasi() {
        XCTAssertTrue(YuklemeHatasi.sunucuHatasiMi(durum: 502, host: A))
        XCTAssertTrue(YuklemeHatasi.sunucuHatasiMi(durum: 503, host: A.uppercased()))
        XCTAssertTrue(YuklemeHatasi.sunucuHatasiMi(durum: 500, host: A))
        XCTAssertFalse(YuklemeHatasi.sunucuHatasiMi(durum: 404, host: A))
        XCTAssertFalse(YuklemeHatasi.sunucuHatasiMi(durum: 200, host: A))
        XCTAssertFalse(YuklemeHatasi.sunucuHatasiMi(durum: 503, host: "example.com"))
        XCTAssertFalse(YuklemeHatasi.sunucuHatasiMi(durum: 503, host: nil))
    }

    func testRenkler() {
        let acik = UITraitCollection(userInterfaceStyle: .light)
        let koyu = UITraitCollection(userInterfaceStyle: .dark)
        XCTAssertEqual(BaglantiRenkleri.zemin.resolvedColor(with: acik), UIColor(onaltilik: 0xF4F5F7))
        XCTAssertEqual(BaglantiRenkleri.zemin.resolvedColor(with: koyu), UIColor(onaltilik: 0x111216))
        XCTAssertEqual(BaglantiRenkleri.dugme.resolvedColor(with: acik), UIColor(onaltilik: 0x4F46E5))
        XCTAssertEqual(BaglantiRenkleri.dugme.resolvedColor(with: koyu), UIColor(onaltilik: 0x918AFF))
    }

    func testEkranKurulur() {
        let ekran = HataEkrani {}
        ekran.frame = CGRect(x: 0, y: 0, width: 390, height: 844)
        ekran.layoutIfNeeded()
        XCTAssertEqual(ekran.accessibilityIdentifier, "hataEkrani")
        XCTAssertFalse(ekran.denemede)
        ekran.deneniyor(true)
        XCTAssertTrue(ekran.denemede)
        XCTAssertNotNil(UIImage(named: "LogoSimge"))
    }
}

final class ArkaPlanVeKalemTestleri: XCTestCase {
    func testArkaPlandaSesAcik() {
        let kipler = Bundle.main.object(forInfoDictionaryKey: "UIBackgroundModes") as? [String] ?? []
        XCTAssertEqual(kipler, ["audio", "screen-capture"])  // SORU132: screen-capture — ekran paylaşımı arkada sürsün (ScreenCaptureKit, iOS 27+)
    }

    func testKalemTercihleri() {
        XCTAssertEqual(KalemTercihi.ad(.ignore), "kapali")
        XCTAssertEqual(KalemTercihi.ad(.switchEraser), "silgi")
        XCTAssertEqual(KalemTercihi.ad(.switchPrevious), "onceki")
        XCTAssertEqual(KalemTercihi.ad(.showColorPalette), "renk")
        XCTAssertEqual(KalemTercihi.ad(.showInkAttributes), "cizgi")
        if #available(iOS 17.5, *) {
            XCTAssertEqual(KalemTercihi.ad(.showContextualPalette), "palet")
            XCTAssertEqual(KalemTercihi.ad(.runSystemShortcut), "kisayol")
        }
    }

    func testKalemAyrintisi() {
        let havada = KalemTercihi.ayrinti(hareket: "ciftDokun", asama: "bitti", tercih: "silgi", konum: CGPoint(x: 10.04, y: 20.06))
        XCTAssertEqual(havada["hareket"] as? String, "ciftDokun")
        XCTAssertEqual(havada["tercih"] as? String, "silgi")
        XCTAssertEqual(havada["x"] as? Double, 10.0)
        XCTAssertEqual(havada["y"] as? Double, 20.1)
        let konumsuz = KalemTercihi.ayrinti(hareket: "sikistir", asama: "basladi", tercih: "palet", konum: nil)
        XCTAssertTrue(konumsuz["x"] is NSNull)
        XCTAssertTrue(JSONSerialization.isValidJSONObject(konumsuz))
        XCTAssertTrue(JSONSerialization.isValidJSONObject(havada))
    }
}
