import XCTest
@testable import Liveink

// SORU127 (Hat UE): "LiveInk ile aç" çekirdeği — her test kendi geçici klasöründe (uygulamanın gerçek kutusuna dokunmaz).
final class DisaridanDosyaTestleri: XCTestCase {
    private var kok: URL!
    private var kutu: URL!
    private var depo: URL!

    override func setUpWithError() throws {
        kok = FileManager.default.temporaryDirectory.appendingPathComponent("disaridan-test-" + UUID().uuidString, isDirectory: true)
        kutu = kok.appendingPathComponent("Inbox", isDirectory: true)
        depo = kok.appendingPathComponent("disaridan", isDirectory: true)
        try FileManager.default.createDirectory(at: kutu, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws { try? FileManager.default.removeItem(at: kok) }

    private func yeni() -> DisaridanDosya { DisaridanDosya(klasor: depo, gelenKutusu: kutu) }

    private func pdf(_ ad: String, _ boy: Int = 3000, klasor: URL? = nil) throws -> URL {
        var veri = Data("%PDF-1.4\n".utf8)
        veri.append(Data((0..<max(0, boy - veri.count)).map { UInt8($0 % 251) }))
        let yol = (klasor ?? kok).appendingPathComponent(ad)
        try veri.write(to: yol)
        return yol
    }

    private func al(_ d: DisaridanDosya, _ L: [URL]) -> [DisaridanDosya.Kayit] {
        let bekle = expectation(description: "kopya")
        var sonuc: [DisaridanDosya.Kayit] = []
        d.al(L) { sonuc = $0; bekle.fulfill() }
        wait(for: [bekle], timeout: 10)
        return sonuc
    }

    func testDisaridanKopyalanirKaynakKalir() throws {
        let d = yeni()
        let kaynak = try pdf("Türev soruları.pdf")
        let k = try XCTUnwrap(al(d, [kaynak]).first)
        XCTAssertNil(k.hata)
        XCTAssertEqual(k.ad, "Türev soruları.pdf")
        XCTAssertEqual(k.boy, 3000)
        XCTAssertTrue(FileManager.default.fileExists(atPath: kaynak.path))  // başka uygulamanın dosyasına dokunulmaz
        XCTAssertTrue(FileManager.default.fileExists(atPath: depo.appendingPathComponent(k.kimlik + ".pdf").path))
        let b = d.bekleyen()
        XCTAssertEqual(b.count, 1)
        XCTAssertEqual(b[0]["parca"] as? Bool, true)
        XCTAssertNil(b[0]["adres"])  // iOS'ta adres yok — yalnız parça
    }

    func testGelenKutusundakiTasinir() throws {
        let d = yeni()
        let kaynak = try pdf("Ödev.pdf", 5000, klasor: kutu)
        let k = try XCTUnwrap(al(d, [kaynak]).first)
        XCTAssertNil(k.hata)
        XCTAssertEqual(k.boy, 5000)
        XCTAssertFalse(FileManager.default.fileExists(atPath: kaynak.path))  // Inbox'ta kopya kalmaz
    }

    func testParcalarBirlesinceAyniDosya() throws {
        let d = yeni()
        let kaynak = try pdf("büyük.pdf", 9 * 1024 * 1024 + 77)
        let k = try XCTUnwrap(al(d, [kaynak]).first)
        var birlesik = Data(), bas: Int64 = 0
        while true {
            let s = try XCTUnwrap(d.parcaOku(kimlik: k.kimlik, bas: bas, boy: DisaridanDosya.parcaEnCok))
            let p = try XCTUnwrap(Data(base64Encoded: s))
            if p.isEmpty { break }
            birlesik.append(p)
            bas += Int64(p.count)
        }
        XCTAssertEqual(birlesik, try Data(contentsOf: kaynak))
        XCTAssertNil(d.parcaOku(kimlik: "yok", bas: 0, boy: 10))
        XCTAssertNil(d.parcaOku(kimlik: k.kimlik, bas: -1, boy: 10))
    }

    func testAyniDosyaIkiKezTekKayit() throws {
        let d = yeni()
        let a = try pdf("a.pdf"), b = try pdf("b.pdf")  // içerik aynı
        let k1 = try XCTUnwrap(al(d, [a]).first), k2 = try XCTUnwrap(al(d, [b]).first)
        XCTAssertEqual(k1.kimlik, k2.kimlik)
        XCTAssertEqual(d.bekleyen().count, 1)
    }

    func testCokBuyukAlinmaz() throws {
        let d = yeni()
        let yol = kok.appendingPathComponent("dev.pdf")
        FileManager.default.createFile(atPath: yol.path, contents: Data("%PDF-1.4\n".utf8))
        let h = try FileHandle(forWritingTo: yol)
        try h.truncate(atOffset: UInt64(DisaridanDosya.sinir + 1024 * 1024))  // seyrek dosya: diske yazılmaz
        try h.close()
        let k = try XCTUnwrap(al(d, [yol]).first)
        XCTAssertEqual(k.hata, "boyut")
        XCTAssertNil(d.bekleyen().first?["parca"])
        XCTAssertFalse(FileManager.default.fileExists(atPath: depo.appendingPathComponent(k.kimlik + ".pdf").path))
    }

    func testBittiSilerVeKaliciListe() throws {
        let d = yeni()
        let k1 = try XCTUnwrap(al(d, [try pdf("bir.pdf", 1000)]).first)
        let k2 = try XCTUnwrap(al(d, [try pdf("iki.pdf", 2000)]).first)
        XCTAssertTrue(d.bitti(kimlik: k1.kimlik))
        XCTAssertFalse(d.bitti(kimlik: k1.kimlik))
        XCTAssertFalse(FileManager.default.fileExists(atPath: depo.appendingPathComponent(k1.kimlik + ".pdf").path))
        let d2 = yeni()  // uygulama kapanıp açıldı: liste diskten
        let L = d2.bekleyen()
        XCTAssertEqual(L.count, 1)
        XCTAssertEqual(L.first?["kimlik"] as? String, k2.kimlik)
        XCTAssertEqual(L.first?["ad"] as? String, "iki.pdf")
    }

    func testEskilerVeYarimlarTemizlenir() throws {
        let d = yeni()
        let k = try XCTUnwrap(al(d, [try pdf("eski.pdf", 1000)]).first)
        try Data("yarım".utf8).write(to: depo.appendingPathComponent("XYZ.yarim"))
        d.temizle(simdi: Date().addingTimeInterval(DisaridanDosya.beklemeSuresi + 60))
        XCTAssertTrue(d.bekleyen().isEmpty)
        XCTAssertFalse(FileManager.default.fileExists(atPath: depo.appendingPathComponent(k.kimlik + ".pdf").path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: depo.appendingPathComponent("XYZ.yarim").path))
    }

    func testGuvenliAd() {
        XCTAssertEqual(DisaridanDosya.guvenliAd("ödev:1/2.PDF"), "ödev 1 2.PDF")
        XCTAssertEqual(DisaridanDosya.guvenliAd("not"), "not.pdf")
        XCTAssertEqual(DisaridanDosya.guvenliAd("   "), "belge.pdf")
        XCTAssertEqual(DisaridanDosya.guvenliAd(String(repeating: "a", count: 300)).count, 184)
    }
}
