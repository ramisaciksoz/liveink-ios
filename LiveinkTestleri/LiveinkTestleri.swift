import XCTest
@testable import Liveink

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
        XCTAssertEqual(karar("https://liveink.duckdns.org/panel"), .icerde)
        XCTAssertEqual(karar("https://liveink.duckdns.org:4443/tahta?d=1"), .icerde)
        XCTAssertEqual(karar("https://LIVEINK.duckdns.org/"), .icerde)
    }

    func testGoogleDevri() {
        XCTAssertEqual(karar("https://liveink.duckdns.org/api/google"), .googleDevri)
        XCTAssertEqual(karar("https://liveink.duckdns.org:4443/api/google?x=1"), .googleDevri)
        XCTAssertEqual(karar("https://liveink.duckdns.org/api/google?uygulama=1&kanit=abc"), .icerde)
        XCTAssertEqual(karar("https://liveink.duckdns.org/api/google/geri?code=1"), .icerde)
        XCTAssertEqual(karar("https://liveink.duckdns.org/api/google", ana: false), .icerde)
    }

    func testDisSiteler() {
        let yt = URL(string: "https://www.youtube.com/watch?v=x")!
        XCTAssertEqual(karar(yt.absoluteString), .disarida(yt))
        XCTAssertEqual(karar("https://www.youtube-nocookie.com/embed/x", ana: false), .icerde)
        let yeni = URL(string: "https://liveink.duckdns.org/panel")!
        XCTAssertEqual(karar(yeni.absoluteString, ana: false, yeni: true), .disarida(yeni))
    }

    func testOzelSemalar() {
        let posta = URL(string: "mailto:a@b.c")!
        XCTAssertEqual(karar(posta.absoluteString), .disarida(posta))
        XCTAssertEqual(karar("blob:https://liveink.duckdns.org/123"), .icerde)
        XCTAssertEqual(karar("data:text/plain,abc"), .icerde)
        XCTAssertEqual(karar("about:blank", ana: false), .icerde)
        XCTAssertEqual(karar("file:///etc/hosts"), .engelle)
        XCTAssertEqual(karar("blob:https://liveink.duckdns.org/123", ana: false, yeni: true), .engelle)
    }
}

final class GoogleDevriTestleri: XCTestCase {
    func testAdresler() {
        let koken = Ayarlar.koken(URL(string: "https://liveink.duckdns.org:4443/api/google?a=1")!)
        XCTAssertEqual(koken.absoluteString, "https://liveink.duckdns.org:4443/")
        XCTAssertEqual(GoogleGiris.baslangicAdresi(koken: koken, kanit: "K").absoluteString, "https://liveink.duckdns.org:4443/api/google?uygulama=1&kanit=K")
        XCTAssertEqual(GoogleGiris.girisAdresi(koken: koken, kod: "abc", dogrula: "D-_x").absoluteString, "https://liveink.duckdns.org:4443/api/uygulama/giris?kod=abc&dogrula=D-_x")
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
    }
}
