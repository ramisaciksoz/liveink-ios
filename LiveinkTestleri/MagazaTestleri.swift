import StoreKit
import StoreKitTest
import XCTest
@testable import Liveink

// SORU125 (Hat MG — İŞLER 6.2): App Store'dan satın alma — StoreKitTest ile simülatörde (App Store Connect gerekmeden).
// Ürünler: LiveinkTestleri/Liveink.storekit (tek abonelik grubu, 8 ürün, 14 gün deneme; Türkiye mağazası). Sözleşme public/js/magaza.js.
@MainActor
final class MagazaTestleri: XCTestCase {
    private var oturum: SKTestSession!
    private let hepsi = ["liveink.notdefteri.6ay", "liveink.notdefteri.1yil", "liveink.ogrenci.aylik", "liveink.ogrenci.yillik",
                         "liveink.hoca.aylik", "liveink.hoca.yillik", "liveink.hocapro.aylik", "liveink.hocapro.yillik"]

    override func setUp() async throws {
        oturum = try SKTestSession(configurationFileNamed: "Liveink")
        oturum.resetToDefaultState()
        oturum.disableDialogs = true
        oturum.clearTransactions()
    }

    override func tearDown() async throws {
        oturum.clearTransactions()
    }

    private func yuk(_ jws: String) -> [String: Any] {  // imzalı işlemin ortası (doğrulamayı sunucu yapar; burada yalnız alanlara bakılır)
        let p = jws.split(separator: ".")
        guard p.count == 3 else { return [:] }
        var b = String(p[1]).replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while b.count % 4 != 0 { b += "=" }
        guard let veri = Data(base64Encoded: b), let j = try? JSONSerialization.jsonObject(with: veri) as? [String: Any] else { return [:] }
        return j
    }

    func testKimlikVeDonem() {
        XCTAssertTrue(Magaza.urunGecerli("liveink.hocapro.yillik"))
        XCTAssertTrue(Magaza.urunGecerli("liveink.notdefteri.6ay"))
        XCTAssertFalse(Magaza.urunGecerli("liveink.vip.aylik"))
        XCTAssertFalse(Magaza.urunGecerli("liveink.hoca"))
        XCTAssertFalse(Magaza.urunGecerli("com.liveink.hoca.aylik"))
        XCTAssertEqual(Magaza.donem(birim: .week, deger: 2).iso, "P2W")
        XCTAssertEqual(Magaza.donem(birim: .week, deger: 2).gun, 14)
        XCTAssertEqual(Magaza.donem(birim: .month, deger: 1).gun, 30)
        XCTAssertEqual(Magaza.donem(birim: .day, deger: 7).gun, 7)
    }

    func testUrunlerFiyatVeDeneme() async {
        let s = await Magaza.paylasilan.urunSatirlari(hepsi + ["liveink.vip.aylik"])
        XCTAssertEqual(s.count, 8)
        let hoca = s.first { $0["urun"] as? String == "liveink.hoca.aylik" }
        XCTAssertNotNil(hoca)
        XCTAssertFalse((hoca?["fiyatYazi"] as? String ?? "").isEmpty)
        XCTAssertEqual(hoca?["denemeVar"] as? Bool, true)
        XCTAssertEqual(hoca?["denemeDonem"] as? String, "P2W")
        XCTAssertEqual(hoca?["denemeGun"] as? Int, 14)
    }

    func testSatinAlmaHesapAnahtariVeBitir() async {
        let hesap = UUID()
        let r = await Magaza.paylasilan.satinAl(urun: "liveink.hoca.aylik", anahtar: hesap.uuidString, sahne: nil)
        XCTAssertEqual(r["durum"] as? String, "tamam")
        let jws = (r["veri"] as? [String: Any])?["jws"] as? String ?? ""
        let y = yuk(jws)
        XCTAssertEqual((y["appAccountToken"] as? String)?.lowercased(), hesap.uuidString.lowercased())
        XCTAssertEqual(y["productId"] as? String, "liveink.hoca.aylik")
        XCTAssertEqual(y["type"] as? String, "Auto-Renewable Subscription")
        let kimlik = r["kimlik"] as? String ?? ""
        let bekleyen = await Magaza.paylasilan.liste(Transaction.unfinished)
        XCTAssertTrue(bekleyen.contains { $0["kimlik"] as? String == kimlik })  // sunucu doğrulamadan bitirilmez
        let bitti = await Magaza.paylasilan.bitir(kimlik)
        XCTAssertTrue(bitti)
        let sonra = await Magaza.paylasilan.liste(Transaction.unfinished)
        XCTAssertFalse(sonra.contains { $0["kimlik"] as? String == kimlik })
        let mevcut = await Magaza.paylasilan.liste(Transaction.currentEntitlements)
        XCTAssertEqual(mevcut.count, 1)
    }

    func testDenemeHakkiBirKez() async {
        _ = await Magaza.paylasilan.satinAl(urun: "liveink.ogrenci.aylik", anahtar: UUID().uuidString, sahne: nil)
        let s = await Magaza.paylasilan.urunSatirlari(hepsi)
        XCTAssertTrue(s.allSatisfy { ($0["denemeVar"] as? Bool) == false })  // Apple: grupta kişi başına toplam 1 deneme
    }

    func testYukseltme() async {
        let hesap = UUID().uuidString
        let a = await Magaza.paylasilan.satinAl(urun: "liveink.ogrenci.aylik", anahtar: hesap, sahne: nil)
        _ = await Magaza.paylasilan.bitir(a["kimlik"] as? String ?? "")
        let b = await Magaza.paylasilan.satinAl(urun: "liveink.hocapro.aylik", anahtar: hesap, sahne: nil)
        XCTAssertEqual(b["durum"] as? String, "tamam")
        _ = await Magaza.paylasilan.bitir(b["kimlik"] as? String ?? "")
        let mevcut = await Magaza.paylasilan.liste(Transaction.currentEntitlements)
        let urunler = mevcut.compactMap { yuk(($0["veri"] as? [String: Any])?["jws"] as? String ?? "")["productId"] as? String }
        XCTAssertEqual(urunler, ["liveink.hocapro.aylik"])  // aynı grupta tek abonelik: yükseltilen eskisi listede yok
    }

    func testIadeSonrasiYok() async throws {
        let a = await Magaza.paylasilan.satinAl(urun: "liveink.hoca.yillik", anahtar: UUID().uuidString, sahne: nil)
        _ = await Magaza.paylasilan.bitir(a["kimlik"] as? String ?? "")
        try oturum.refundTransaction(identifier: UInt(a["kimlik"] as? String ?? "0") ?? 0)
        let mevcut = await Magaza.paylasilan.liste(Transaction.currentEntitlements)
        XCTAssertTrue(mevcut.isEmpty)
    }

    func testAskToBuyBekliyor() async {
        oturum.askToBuyEnabled = true
        let r = await Magaza.paylasilan.satinAl(urun: "liveink.notdefteri.6ay", anahtar: UUID().uuidString, sahne: nil)
        XCTAssertEqual(r["durum"] as? String, "bekliyor")
    }

    func testYenilemeBekleyenlereGelir() async throws {
        let a = await Magaza.paylasilan.satinAl(urun: "liveink.hoca.aylik", anahtar: UUID().uuidString, sahne: nil)
        _ = await Magaza.paylasilan.bitir(a["kimlik"] as? String ?? "")
        try oturum.forceRenewalOfSubscription(productIdentifier: "liveink.hoca.aylik")
        var yenilendi = false
        for _ in 0..<40 {  // yenileme Transaction.updates'ten gelir (bitirilmemiş)
            let bekleyen = await Magaza.paylasilan.liste(Transaction.unfinished)
            if bekleyen.contains(where: { $0["kimlik"] as? String != a["kimlik"] as? String }) { yenilendi = true; break }
            try await Task.sleep(nanoseconds: 250_000_000)
        }
        XCTAssertTrue(yenilendi)
    }

    func testGecersizIstekler() async {
        let r1 = await Magaza.paylasilan.satinAl(urun: "liveink.vip.aylik", anahtar: UUID().uuidString, sahne: nil)
        XCTAssertEqual(r1["hata"] as? String, "urun")
        let r2 = await Magaza.paylasilan.satinAl(urun: "liveink.hoca.aylik", anahtar: "kotu", sahne: nil)
        XCTAssertEqual(r2["hata"] as? String, "anahtar")
        let r3 = await Magaza.paylasilan.bitir("yok")
        XCTAssertFalse(r3)
    }
}
