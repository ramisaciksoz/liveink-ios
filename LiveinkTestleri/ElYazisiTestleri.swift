import XCTest
@testable import Liveink

// SORU123 (Hat U-MK): köprünün ML Kit'e bağlı olmayan parçaları (simülatörde ML Kit yok; bunlar her yerde derlenir).
final class ElYazisiTestleri: XCTestCase {
    func testDilEtiketi() {
        XCTAssertEqual(ElYazisiGirdi.etiket("tr-TR"), "tr-TR")
        XCTAssertEqual(ElYazisiGirdi.etiket(""), "tr-TR")  // Otomatik → Türkçe
        XCTAssertEqual(ElYazisiGirdi.etiket("en"), "en")
        XCTAssertEqual(ElYazisiGirdi.etiket("en-US"), "en")
        XCTAssertEqual(ElYazisiGirdi.etiket("de-DE"), "de-DE")
    }

    func testOncekiSon20Harf() {
        XCTAssertEqual(ElYazisiGirdi.onceki("Bugün hava çok güzel. Yarın"), "ava çok güzel. Yarın")
        XCTAssertEqual(ElYazisiGirdi.onceki("kısa"), "kısa")
    }

    func testVuruslarZamansiz() {
        let girdi: [Any] = [[[NSNumber(value: 0), NSNumber(value: 10)], [NSNumber(value: 5.5), NSNumber(value: 12)]], [[NSNumber(value: 100), NSNumber(value: 200)]]]
        let v = ElYazisiGirdi.vuruslar(girdi)
        XCTAssertEqual(v.count, 2)
        XCTAssertEqual(v[0], [.init(x: 0, y: 10, t: nil), .init(x: 5.5, y: 12, t: nil)])
        XCTAssertEqual(v[1], [.init(x: 100, y: 200, t: nil)])
    }

    func testVuruslarZamanliVeBozuk() {
        let girdi: [Any] = [
            [[NSNumber(value: 1), NSNumber(value: 2), NSNumber(value: 30)], "bozuk", [NSNumber(value: Double.nan), NSNumber(value: 1)], [NSNumber(value: 3)]],
            [],  // boş vuruş atılır
            "bozuk",
        ]
        let v = ElYazisiGirdi.vuruslar(girdi)
        XCTAssertEqual(v, [[.init(x: 1, y: 2, t: 30)]])
        XCTAssertEqual(ElYazisiGirdi.vuruslar(nil), [])
        XCTAssertEqual(ElYazisiGirdi.vuruslar("x"), [])
    }

    func testVuruslarSiniri() {
        let nokta: [Any] = [NSNumber(value: 1), NSNumber(value: 1)]
        let girdi: [Any] = Array(repeating: Array(repeating: nokta, count: 10), count: 10)
        let v = ElYazisiGirdi.vuruslar(girdi, enCokVurus: 3, enCokNokta: 25)
        XCTAssertEqual(v.count, 3)
        XCTAssertEqual(v.map(\.count), [10, 10, 5])
    }

    func testPuanlar() {
        XCTAssertNil(ElYazisiGirdi.puanlar([]))
        XCTAssertNil(ElYazisiGirdi.puanlar([1.0, nil]))  // bir adayın puanı yoksa hiç puan yok
        let p = ElYazisiGirdi.puanlar([2.0, 2.0])!
        XCTAssertEqual(p, [0.5, 0.5])
        let q = ElYazisiGirdi.puanlar([0.1, 1.5, 4.0])!  // ML Kit: küçük = daha olası
        XCTAssertGreaterThan(q[0], q[1])
        XCTAssertGreaterThan(q[1], q[2])
        XCTAssertEqual(q.reduce(0, +), 1, accuracy: 0.002)
    }
}
