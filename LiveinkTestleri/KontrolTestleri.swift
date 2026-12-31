import StoreKit
import StoreKitTest
import XCTest

// g643 (ana chat) GEÇİCİ TANI — yalnız g643-storekit dalında, main'e GİRMEZ: StoreKitTest bu bulut Mac'inde EN BASİT dosyayla ürün yüklüyor mu?
final class KontrolTestleri: XCTestCase {
    private func dene(_ ad: String) async -> Int {
        do {
            let s = try SKTestSession(configurationFileNamed: ad)
            s.resetToDefaultState(); s.disableDialogs = true; s.clearTransactions()
            let u = try await Product.products(for: ["kontrol.bir"])
            print("KONTROL: \(ad) urun=\(u.count)")
            return u.count
        } catch {
            print("KONTROL: \(ad) HATA \(error)")
            return -1
        }
    }
    func testKontrolABD() async { let n = await dene("KontrolABD"); XCTAssertEqual(n, 1) }
    func testKontrolTR() async { let n = await dene("KontrolTR"); XCTAssertEqual(n, 1) }
}
