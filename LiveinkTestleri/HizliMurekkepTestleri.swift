import XCTest
#if canImport(UIKit)
import Metal
import UIKit
import WebKit
@testable import Liveink
#endif

// SORU133 (Hat HMI): hızlı mürekkep — eğri (web egri.js ile aynı sayılar), ayar çözümü (CSS px → pt → katman pikseli), durum makinesi
// (onay 150 ms / bitti 600 ms / iptal / ikinci parmak / parmak niyet penceresi / tahmin), köprü betiği; gerçek WKWebView'de köprü (cevapsız
// kanal) ve koordinat (güvenli alan), Metal çizim (ekran dışı doku — piksel), dokunuş yutulmaz (katman hitTest nil).

// MARK: - Sahteler (yalnız test)

final class HMSahteSaat: HMSaat {
    final class Is { let zaman: TimeInterval; let is_: () -> Void; var iptal = false; init(_ z: TimeInterval, _ i: @escaping () -> Void) { zaman = z; is_ = i } }
    var simdi: TimeInterval = 1000
    private var isler: [Is] = []
    func sonra(_ sn: TimeInterval, _ is_: @escaping () -> Void) -> AnyObject { let i = Is(simdi + sn, is_); isler.append(i); return i }
    func iptalEt(_ belirtec: AnyObject?) { (belirtec as? Is)?.iptal = true }
    func ilerle(ms: Double) {  // zamanı ilerletir, vakti gelen işleri sırayla çalıştırır
        let hedef = simdi + ms / 1000
        while true {
            let sirada = isler.filter { !$0.iptal && $0.zaman <= hedef + 1e-9 }.min { $0.zaman < $1.zaman }
            guard let i = sirada else { break }
            simdi = max(simdi, i.zaman)
            i.iptal = true
            i.is_()
        }
        simdi = hedef
        isler.removeAll { $0.iptal }
    }
}

final class HMSahteCizici: HMCizici {
    var kayit: [String] = []
    var tahminler: [[HMNokta]] = []
    var noktaListesi: [[HMNokta]] = []
    var baslangiclar: [(Int, HMCizimAyari, HMNokta)] = []
    func basla(_ no: Int, _ a: HMCizimAyari, _ ilk: HMNokta) { kayit.append("basla \(no)"); baslangiclar.append((no, a, ilk)) }
    func noktalar(_ no: Int, _ yeni: [HMNokta], tahmin: [HMNokta]?) { kayit.append("noktalar \(no) \(yeni.count)"); noktaListesi.append(yeni); tahminler.append(tahmin ?? []) }
    func bitir(_ no: Int) { kayit.append("bitir \(no)") }
    func sil(_ no: Int) { kayit.append("sil \(no)") }
    func hepsiniSil() { kayit.append("hepsiniSil") }
    var kareSayisi: Int { 0 }
    func var_(_ s: String) -> Bool { kayit.contains(s) }
}

func hmAyarSozlugu(parmak: Bool = true, tahmin: Bool = false, tahminMs: Int? = 0, bas: Bool = false) -> [String: Any] {
    var o: [String: Any] = ["acik": true, "renk": "#1a1d21", "w": 5, "bas": bas, "oran": 3, "alan": [16, 109, 868, 651], "sanal": 1.382488, "tahmin": tahmin, "parmak": parmak]
    if let m = tahminMs { o["tahminMs"] = m }
    return o
}

// MARK: - Eğri: web egri.js egriAc ile aynı noktalar (başvuru sayıları node ile egri.js'ten — W 2604 × H 3682 px, sanal 1200 / W)

final class HMEgriTestleri: XCTestCase {
    private static let ham: [(Double, Double, Double)] = [(300, 400, 0.5), (340, 402, 0.55), (420, 410, 0.6), (520, 460, 0.62), (560, 560, 0.7), (562, 600, 0.72), (640, 604, 0.6), (900, 700, 0.5), (905, 702, 0.45), (1000, 520, 0.4)]
    private let P: [HMNokta] = HMEgriTestleri.ham.map { HMNokta(x: $0.0, y: $0.1, p: $0.2) }

    func testWebIleAyniNoktalar() {
        let beklenen: [(Double, Double, Double)] = [
            (300.00000000000000, 400.00000000000000, 0.50000000000000000),
            (310.00414250713186, 400.43784520892774, 0.51249999999999996),
            (320.01104668568513, 400.83425389047369, 0.52500000000000002),
            (330.01242752139575, 401.31353562678288, 0.53750000000000009),
            (340.00000000000000, 402.00000000000000, 0.55000000000000004),
            (349.39024310686079, 402.53659696093109, 0.55714285714285716),
            (360.14434777116890, 402.87709191058678, 0.56428571428571428),
            (371.85166272279793, 403.26039809211761, 0.57142857142857140),
            (384.10153669162162, 403.92542874867388, 0.57857142857142863),
            (396.48331840751410, 405.11109712340595, 0.58571428571428574),
            (408.58635660034895, 407.05631645946460, 0.59285714285714286),
            (420.00000000000000, 410.00000000000000, 0.59999999999999998),
            (429.46000000000004, 413.07400000000001, 0.60199999999999998),
            (439.67999999999995, 416.51199999999994, 0.60399999999999998),
            (450.42000000000007, 420.33800000000008, 0.60599999999999998),
            (461.43999999999994, 424.57599999999996, 0.60799999999999998),
            (472.49999999999994, 429.25000000000000, 0.60999999999999999),
            (483.35999999999990, 434.38400000000007, 0.61199999999999999),
            (493.78000000000003, 440.00199999999990, 0.61399999999999999),
            (503.52000000000004, 446.12800000000004, 0.61599999999999999),
            (512.34000000000003, 452.78600000000000, 0.61799999999999999),
            (520.00000000000000, 460.00000000000000, 0.62000000000000000),
            (526.60100000000000, 468.24500000000000, 0.62800000000000000),
            (532.44799999999998, 477.75999999999999, 0.63600000000000001),
            (537.60700000000008, 488.21499999999997, 0.64400000000000002),
            (542.14400000000001, 499.28000000000003, 0.65200000000000002),
            (546.12500000000000, 510.62499999999994, 0.65999999999999992),
            (549.61599999999999, 521.91999999999996, 0.66799999999999993),
            (552.68299999999999, 532.83499999999992, 0.67599999999999993),
            (555.39199999999983, 543.03999999999996, 0.68399999999999994),
            (557.80899999999986, 552.20499999999993, 0.69199999999999995),
            (560.00000000000000, 560.00000000000000, 0.69999999999999996),
            (561.83710100994767, 569.76950336649259, 0.70499999999999996),
            (562.18853423106464, 579.79511410354905, 0.70999999999999996),
            (561.94570033664922, 589.92316778883082, 0.71499999999999997),
            (562.00000000000000, 600.00000000000000, 0.71999999999999997),
            (573.19719891932584, 600.25379891087061, 0.70285714285714285),
            (584.46685354061037, 600.08409160766416, 0.68571428571428572),
            (595.75462208738418, 599.80850775093825, 0.66857142857142859),
            (607.00616278317898, 599.74467700125115, 0.65142857142857147),
            (618.16713385152570, 600.21022901916035, 0.63428571428571423),
            (629.18319351595562, 601.52279346522391, 0.61714285714285710),
            (640.00000000000000, 604.00000000000000, 0.59999999999999998),
            (651.71813964843739, 607.64526367187500, 0.59375000000000000),
            (665.53417968750000, 612.24023437499989, 0.58750000000000002),
            (681.12805175781250, 617.64868164062489, 0.58124999999999993),
            (698.17968750000000, 623.73437499999989, 0.57499999999999996),
            (716.36901855468750, 630.36108398437489, 0.56874999999999998),
            (735.37597656250000, 637.39257812499989, 0.56250000000000000),
            (754.88049316406239, 644.69262695312489, 0.55625000000000002),
            (774.56250000000000, 652.12500000000011, 0.55000000000000004),
            (794.10192871093750, 659.55346679687489, 0.54374999999999996),
            (813.17871093750000, 666.84179687500000, 0.53749999999999998),
            (831.47277832031239, 673.85375976562489, 0.53125000000000000),
            (848.66406249999989, 680.45312499999989, 0.52500000000000002),
            (864.43249511718750, 686.50366210937477, 0.51875000000000004),
            (878.45800781250000, 691.86914062500000, 0.51249999999999996),
            (890.42053222656250, 696.41333007812489, 0.50624999999999998),
            (900.00000000000000, 700.00000000000000, 0.50000000000000000),
            (905.00000000000000, 702.00000000000000, 0.45000000000000001),
            (910.93749999999989, 690.62499999999989, 0.44687500000000002),
            (916.87500000000000, 679.24999999999989, 0.44375000000000003),
            (922.81250000000000, 667.87500000000011, 0.44062499999999999),
            (928.75000000000000, 656.50000000000000, 0.43750000000000000),
            (934.68750000000000, 645.12500000000000, 0.43437500000000001),
            (940.62500000000011, 633.74999999999989, 0.43125000000000002),
            (946.56249999999989, 622.37500000000000, 0.42812500000000003),
            (952.50000000000000, 611.00000000000000, 0.42500000000000004),
            (958.43750000000000, 599.62499999999989, 0.42187500000000000),
            (964.37500000000000, 588.25000000000000, 0.41875000000000001),
            (970.31250000000000, 576.87500000000000, 0.41562500000000002),
            (976.25000000000011, 565.50000000000000, 0.41250000000000003),
            (982.18749999999989, 554.12500000000000, 0.40937500000000004),
            (988.12500000000000, 542.74999999999989, 0.40625000000000000),
            (994.06250000000000, 531.37500000000000, 0.40312500000000001),
            (1000.0000000000000, 520.00000000000000, 0.40000000000000002),
        ]
        let beklenen2: [(Double, Double, Double)] = [
            (520.00000000000000, 460.00000000000000, 0.62000000000000000),
            (526.60100000000000, 468.24500000000000, 0.62800000000000000),
            (532.44799999999998, 477.75999999999999, 0.63600000000000001),
            (537.60700000000008, 488.21499999999997, 0.64400000000000002),
            (542.14400000000001, 499.28000000000003, 0.65200000000000002),
            (546.12500000000000, 510.62499999999994, 0.65999999999999992),
            (549.61599999999999, 521.91999999999996, 0.66799999999999993),
            (552.68299999999999, 532.83499999999992, 0.67599999999999993),
            (555.39199999999983, 543.03999999999996, 0.68399999999999994),
            (557.80899999999986, 552.20499999999993, 0.69199999999999995),
            (560.00000000000000, 560.00000000000000, 0.69999999999999996),
            (561.83710100994767, 569.76950336649259, 0.70499999999999996),
            (562.18853423106464, 579.79511410354905, 0.70999999999999996),
            (561.94570033664922, 589.92316778883082, 0.71499999999999997),
            (562.00000000000000, 600.00000000000000, 0.71999999999999997),
            (573.19719891932584, 600.25379891087061, 0.70285714285714285),
            (584.46685354061037, 600.08409160766416, 0.68571428571428572),
            (595.75462208738418, 599.80850775093825, 0.66857142857142859),
            (607.00616278317898, 599.74467700125115, 0.65142857142857147),
            (618.16713385152570, 600.21022901916035, 0.63428571428571423),
            (629.18319351595562, 601.52279346522391, 0.61714285714285710),
            (640.00000000000000, 604.00000000000000, 0.59999999999999998),
            (651.71813964843739, 607.64526367187500, 0.59375000000000000),
            (665.53417968750000, 612.24023437499989, 0.58750000000000002),
            (681.12805175781250, 617.64868164062489, 0.58124999999999993),
            (698.17968750000000, 623.73437499999989, 0.57499999999999996),
            (716.36901855468750, 630.36108398437489, 0.56874999999999998),
            (735.37597656250000, 637.39257812499989, 0.56250000000000000),
            (754.88049316406239, 644.69262695312489, 0.55625000000000002),
            (774.56250000000000, 652.12500000000011, 0.55000000000000004),
            (794.10192871093750, 659.55346679687489, 0.54374999999999996),
            (813.17871093750000, 666.84179687500000, 0.53749999999999998),
            (831.47277832031239, 673.85375976562489, 0.53125000000000000),
            (848.66406249999989, 680.45312499999989, 0.52500000000000002),
            (864.43249511718750, 686.50366210937477, 0.51875000000000004),
            (878.45800781250000, 691.86914062500000, 0.51249999999999996),
            (890.42053222656250, 696.41333007812489, 0.50624999999999998),
            (900.00000000000000, 700.00000000000000, 0.50000000000000000),
        ]

        var D: [HMNokta] = []
        HMEgri.ac(P, 0, P.count - 1, sanal: 1200.0 / 2604.0, &D)
        XCTAssertEqual(D.count, beklenen.count)
        for (i, (x, y, p)) in beklenen.enumerated() where i < D.count {
            XCTAssertEqual(D[i].x, x, accuracy: 1e-6, "x \(i)")
            XCTAssertEqual(D[i].y, y, accuracy: 1e-6, "y \(i)")
            XCTAssertEqual(D[i].p, p, accuracy: 1e-9, "p \(i)")
        }
        var D2: [HMNokta] = []
        HMEgri.ac(P, 3, 7, sanal: 1200.0 / 2604.0, &D2)  // (canlı çizimdeki gibi ara dilim: komşu noktalar teğete girer)
        XCTAssertEqual(D2.count, beklenen2.count)
        for (i, (x, y, _)) in beklenen2.enumerated() where i < D2.count {
            XCTAssertEqual(D2[i].x, x, accuracy: 1e-6, "x2 \(i)")
            XCTAssertEqual(D2[i].y, y, accuracy: 1e-6, "y2 \(i)")
        }
    }

    func testUcDurumlar() {
        var D: [HMNokta] = []
        HMEgri.ac(P, 2, 2, sanal: 0.46, &D)
        XCTAssertEqual(D, [P[2]])
        D.removeAll()
        HMEgri.ac(P, 5, 99, sanal: 0.46, &D)  // (sınır dışı bitiş: yalnız ilk nokta — çökmez)
        XCTAssertEqual(D, [P[5]])
        D.removeAll()
        HMEgri.ac([], 0, 0, sanal: 0.46, &D)
        XCTAssertTrue(D.isEmpty)
    }
}

// MARK: - Ayar çözümü (CSS px → pt → katman pikseli)

final class HMAyarTestleri: XCTestCase {
    private let g = HMGeometri(koken: CGPoint(x: 0, y: 59), olcek: 1, piksel: 3)

    func testCozum() throws {
        let a = try XCTUnwrap(HMAyar.coz(hmAyarSozlugu(), g))
        XCTAssertEqual(a.w, 15, accuracy: 1e-9)  // 5 CSS px × 1 × 3
        XCTAssertEqual(a.alan, CGRect(x: 16, y: 168, width: 868, height: 651))  // (güvenli alan kökeni 59 pt)
        XCTAssertEqual(a.sanal, 1.382488 / 3, accuracy: 1e-12)
        XCTAssertEqual(a.tahmin, false)
        XCTAssertEqual(a.tahminMs, 0)
        XCTAssertEqual(a.tahminPx, 90, accuracy: 1e-9)
        XCTAssertEqual(a.parmak, true)
        XCTAssertEqual(a.renk, HMRenk(r: 0x1a / 255.0, g: 0x1d / 255.0, b: 0x21 / 255.0))
        XCTAssertEqual(a.bas, false)
    }

    func testTahminKipleri() throws {
        let y8 = try XCTUnwrap(HMAyar.coz(hmAyarSozlugu(tahmin: true, tahminMs: 8), g))
        XCTAssertTrue(y8.tahmin)
        XCTAssertEqual(y8.tahminMs, 8)
        let y = try XCTUnwrap(HMAyar.coz(hmAyarSozlugu(tahmin: true, tahminMs: nil), g))  // 'y' (tam tahmin): tahminMs yok → 1000
        XCTAssertTrue(y.tahmin)
        XCTAssertEqual(y.tahminMs, 1000)
        let y0 = try XCTUnwrap(HMAyar.coz(hmAyarSozlugu(tahmin: false, tahminMs: 0), g))
        XCTAssertFalse(y0.tahmin)
    }

    func testYakinlastirma() throws {
        let a = try XCTUnwrap(HMAyar.coz(hmAyarSozlugu(), HMGeometri(koken: CGPoint(x: 10, y: 20), olcek: 2, piksel: 3)))
        XCTAssertEqual(a.alan, CGRect(x: 42, y: 238, width: 1736, height: 1302))
        XCTAssertEqual(a.w, 30, accuracy: 1e-9)
        XCTAssertEqual(a.sanal, 1.382488 / 6, accuracy: 1e-12)
    }

    func testGecersiz() {
        var o = hmAyarSozlugu()
        o["acik"] = false
        XCTAssertNil(HMAyar.coz(o, g))
        o = hmAyarSozlugu(); o["alan"] = [0, 0, 5, 400]
        XCTAssertNil(HMAyar.coz(o, g))
        o = hmAyarSozlugu(); o["renk"] = "rgba(0,0,0,0.5)"
        XCTAssertNil(HMAyar.coz(o, g))
        o = hmAyarSozlugu(); o.removeValue(forKey: "alan")
        XCTAssertNil(HMAyar.coz(o, g))
        XCTAssertNil(HMAyar.coz(["acik": false], g))
        o = hmAyarSozlugu(); o.removeValue(forKey: "parmak")
        XCTAssertEqual(HMAyar.coz(o, g)?.parmak, false)  // (parmaksız — Android'in ayarı gibi)
    }
}

// MARK: - Durum makinesi (sahte saat + sahte çizici)

final class HMDurumMakinesiTestleri: XCTestCase {
    private var saat: HMSahteSaat!
    private var cz: HMSahteCizici!
    private var hm: HizliMurekkep!

    override func setUp() {
        super.setUp()
        HizliMurekkep.destekli = true
        saat = HMSahteSaat()
        cz = HMSahteCizici()
        hm = HizliMurekkep(saat: saat)
        hm.geometri = { HMGeometri(koken: .zero, olcek: 1, piksel: 3) }
        let c = cz
        hm.katmanKur = { c }
    }

    private func o(_ x: Double, _ y: Double, p: Double = 0, dt: Double = 0) -> HMOrnek { HMOrnek(x: x, y: y, p: p, t: saat.simdi + dt) }
    private func d(_ k: Int, _ a: HMAsama, _ t: HMTur, _ L: [HMOrnek] = [], tahmin: [HMOrnek] = []) -> HMDokunus { HMDokunus(kimlik: k, asama: a, tur: t, ornekler: L, tahmin: tahmin) }

    func testKapaliykenHicbirSey() {
        XCTAssertFalse(hm.dinliyor)
        hm.dokunuslar([d(1, .basladi, .kalem, [o(100, 200)])])
        XCTAssertTrue(cz.kayit.isEmpty)
        XCTAssertNil(hm.cizici)  // (katman hiç kurulmadı)
    }

    func testKalemOnayBitti() {
        hm.ayarla(hmAyarSozlugu())
        hm.dokunuslar([d(1, .basladi, .kalem, [o(100, 200, p: 0.6)])])
        XCTAssertEqual(cz.kayit, ["basla 1"])
        XCTAssertEqual(cz.baslangiclar.first?.2, HMNokta(x: 300, y: 600, p: 0.5))  // (basınç ayarı kapalı → 0,5)
        saat.ilerle(ms: 5)
        hm.onay(7)
        hm.dokunuslar([d(1, .surdu, .kalem, [o(104, 201), o(108, 202), o(112, 203)])])
        XCTAssertEqual(cz.kayit.last, "noktalar 1 3")
        XCTAssertEqual(cz.noktaListesi.last?.first, HMNokta(x: 312, y: 603, p: 0.5))
        saat.ilerle(ms: 200)  // (onaylı: 150 ms'de silinmez)
        XCTAssertFalse(cz.var_("sil 1"))
        hm.dokunuslar([d(1, .bitti, .kalem, [o(112, 203)])])
        XCTAssertEqual(cz.kayit.last, "bitir 1")
        hm.bitti(7)
        XCTAssertEqual(cz.kayit.last, "sil 1")
        let s = hm.durum()
        XCTAssertEqual(s["vurus"] as? Int, 1)
        XCTAssertEqual(s["onay"] as? Int, 1)
        XCTAssertEqual(s["bitti"] as? Int, 1)
        XCTAssertEqual(s["onaysiz"] as? Int, 0)
    }

    func testOnaysizSilinir() {
        hm.ayarla(hmAyarSozlugu())
        hm.dokunuslar([d(1, .basladi, .kalem, [o(100, 200)])])
        saat.ilerle(ms: 149)
        XCTAssertFalse(cz.var_("sil 1"))
        saat.ilerle(ms: 2)
        XCTAssertTrue(cz.var_("sil 1"))
        XCTAssertEqual(hm.durum()["onaysiz"] as? Int, 1)
        hm.onay(3)  // (geç gelen onay: yok sayılır)
        XCTAssertEqual(hm.durum()["onay"] as? Int, 0)
    }

    func testBittiZamanAsimi() {
        hm.ayarla(hmAyarSozlugu())
        hm.dokunuslar([d(1, .basladi, .kalem, [o(100, 200)])])
        hm.onay(3)
        hm.dokunuslar([d(1, .bitti, .kalem, [o(100, 200)])])
        saat.ilerle(ms: 599)
        XCTAssertFalse(cz.var_("sil 1"))
        saat.ilerle(ms: 2)
        XCTAssertTrue(cz.var_("sil 1"))
        XCTAssertEqual(hm.durum()["zamanAsimi"] as? Int, 1)
    }

    func testIptaller() {
        hm.ayarla(hmAyarSozlugu())
        hm.dokunuslar([d(1, .basladi, .kalem, [o(100, 200)])])
        hm.iptal(0)  // (sayfa: bu inişte ayar değişti / katmanın vuruşu değil)
        XCTAssertTrue(cz.var_("sil 1"))
        hm.dokunuslar([d(1, .bitti, .kalem)])
        hm.dokunuslar([d(2, .basladi, .kalem, [o(100, 220)])])
        hm.onay(9)
        hm.iptal(0)  // (onaylı vuruşa 0 dokunmaz)
        XCTAssertFalse(cz.var_("sil 2"))
        hm.iptal(9)  // (sayfa vuruşu bıraktı)
        XCTAssertTrue(cz.var_("sil 2"))
        XCTAssertEqual(hm.durum()["iptal"] as? Int, 2)
        hm.dokunuslar([d(3, .basladi, .kalem, [o(100, 240)])])
        hm.dokunuslar([d(3, .iptal, .kalem)])  // (sistem dokunuşu iptal etti)
        XCTAssertTrue(cz.var_("sil 3"))
        XCTAssertEqual(hm.durum()["iptal"] as? Int, 3)
    }

    func testParmakNiyetPenceresi() {
        hm.ayarla(hmAyarSozlugu(parmak: true))
        hm.dokunuslar([d(1, .basladi, .parmak, [o(100, 200)])])
        hm.dokunuslar([d(1, .surdu, .parmak, [o(102, 201)])])  // (< 5 CSS px)
        XCTAssertTrue(cz.kayit.isEmpty)
        saat.ilerle(ms: 61)  // pencere doldu → biriken noktalarla çizer
        XCTAssertEqual(cz.kayit, ["basla 1", "noktalar 1 1"])
        hm.dokunuslar([d(1, .surdu, .parmak, [o(110, 204)])])
        XCTAssertEqual(cz.kayit.last, "noktalar 1 1")
    }

    func testParmakBesPikselde() {
        hm.ayarla(hmAyarSozlugu(parmak: true))
        hm.dokunuslar([d(1, .basladi, .parmak, [o(100, 200)])])
        hm.dokunuslar([d(1, .surdu, .parmak, [o(103, 201), o(106, 202)])])  // (6,3 CSS px — pencere beklenmez)
        XCTAssertEqual(cz.kayit, ["basla 1", "noktalar 1 2"])
        saat.ilerle(ms: 151)
        XCTAssertEqual(hm.durum()["onaysiz"] as? Int, 1)  // (sayfa onaylamadı → 150 ms'de silindi)
    }

    func testIkinciParmakIptal() {
        hm.ayarla(hmAyarSozlugu(parmak: true))
        hm.dokunuslar([d(1, .basladi, .parmak, [o(100, 200)])])
        hm.dokunuslar([d(1, .surdu, .parmak, [o(110, 200)])])
        hm.onay(4)
        XCTAssertEqual(cz.kayit.first, "basla 1")
        hm.dokunuslar([d(1, .surdu, .parmak, [o(115, 200)]), d(2, .basladi, .parmak, [o(300, 400)])])  // ikinci parmak (jest)
        XCTAssertTrue(cz.var_("sil 1"))
        XCTAssertEqual(hm.durum()["iptal"] as? Int, 1)
        let n = cz.kayit.count
        hm.dokunuslar([d(1, .surdu, .parmak, [o(120, 200)]), d(2, .surdu, .parmak, [o(305, 400)])])
        hm.dokunuslar([d(1, .bitti, .parmak), d(2, .surdu, .parmak, [o(310, 400)])])  // (kalan parmak yeni vuruş açmaz)
        XCTAssertEqual(cz.kayit.count, n)
        hm.dokunuslar([d(2, .bitti, .parmak)])
        hm.dokunuslar([d(3, .basladi, .parmak, [o(100, 300)])])  // (hepsi kalktı: yeni vuruş olur)
        saat.ilerle(ms: 61)
        XCTAssertEqual(cz.kayit.last, "basla 2")
    }

    func testPinchCizmez() {
        hm.ayarla(hmAyarSozlugu(parmak: true))
        hm.dokunuslar([d(1, .basladi, .parmak, [o(100, 200)])])
        saat.ilerle(ms: 20)
        hm.dokunuslar([d(1, .durdu, .parmak), d(2, .basladi, .parmak, [o(300, 400)])])
        saat.ilerle(ms: 100)
        hm.dokunuslar([d(1, .surdu, .parmak, [o(140, 200)]), d(2, .surdu, .parmak, [o(340, 400)])])
        XCTAssertTrue(cz.kayit.isEmpty)  // (ilk parmak hiç çizmedi — sayfa da vuruş açmaz)
    }

    func testParmakDokunusNokta() {
        hm.ayarla(hmAyarSozlugu(parmak: true))
        hm.dokunuslar([d(1, .basladi, .parmak, [o(100, 200)])])
        saat.ilerle(ms: 30)
        hm.dokunuslar([d(1, .bitti, .parmak, [o(100, 200)])])  // pencere dolmadan kalktı = nokta
        XCTAssertEqual(cz.kayit, ["basla 1", "bitir 1"])
        hm.onay(5)  // (sayfa noktayı kalkışta açar)
        hm.bitti(5)
        XCTAssertEqual(cz.kayit.last, "sil 1")
    }

    func testSadeceKalemdeParmakCizmez() {
        hm.ayarla(hmAyarSozlugu(parmak: false))
        hm.dokunuslar([d(1, .basladi, .parmak, [o(100, 200)])])
        hm.dokunuslar([d(1, .surdu, .parmak, [o(130, 200)])])
        saat.ilerle(ms: 100)
        XCTAssertTrue(cz.kayit.isEmpty)
        hm.dokunuslar([d(1, .bitti, .parmak)])
        hm.dokunuslar([d(2, .basladi, .kalem, [o(100, 200)])])  // (kalem yine çizer)
        XCTAssertEqual(cz.kayit, ["basla 1"])
    }

    func testAlanDisindaBaslamaz() {
        hm.ayarla(hmAyarSozlugu())
        hm.dokunuslar([d(1, .basladi, .kalem, [o(5, 5)])])  // (alan 16, 109'dan başlar)
        hm.dokunuslar([d(1, .surdu, .kalem, [o(60, 200)])])
        XCTAssertTrue(cz.kayit.isEmpty)
    }

    func testKalemVurusunuAvucSilmez() {
        hm.ayarla(hmAyarSozlugu())
        hm.dokunuslar([d(1, .basladi, .kalem, [o(100, 200)])])
        hm.dokunuslar([d(1, .surdu, .kalem, [o(104, 200)]), d(2, .basladi, .parmak, [o(400, 600)])])  // avuç değdi
        XCTAssertFalse(cz.var_("sil 1"))
        hm.dokunuslar([d(1, .surdu, .kalem, [o(108, 200)]), d(2, .durdu, .parmak)])
        XCTAssertEqual(cz.kayit.last, "noktalar 1 1")
        hm.dokunuslar([d(1, .bitti, .kalem), d(2, .durdu, .parmak)])
        hm.dokunuslar([d(3, .basladi, .kalem, [o(120, 250)]), d(2, .durdu, .parmak)])  // (avuç ekrandayken kalem yeniden başlar)
        XCTAssertEqual(cz.kayit.last, "basla 2")
    }

    func testOncekiIslakKopyaBittiyeDekKalir() {
        hm.ayarla(hmAyarSozlugu())
        hm.dokunuslar([d(1, .basladi, .kalem, [o(100, 200)])])
        hm.onay(1)
        hm.dokunuslar([d(1, .bitti, .kalem)])
        hm.dokunuslar([d(2, .basladi, .kalem, [o(140, 200)])])  // hızlı yazış: yeni vuruş, önceki 'bitti' gelmeden
        XCTAssertFalse(cz.var_("sil 1"))
        hm.onay(2)
        hm.bitti(1)
        XCTAssertTrue(cz.var_("sil 1"))
        XCTAssertFalse(cz.var_("sil 2"))
        hm.dokunuslar([d(2, .surdu, .kalem, [o(150, 200)])])
        XCTAssertEqual(cz.kayit.last, "noktalar 2 1")
    }

    func testTahminSinirli() {
        hm.ayarla(hmAyarSozlugu(tahmin: true, tahminMs: 8))
        hm.dokunuslar([d(1, .basladi, .kalem, [o(100, 200)])])
        let t0 = saat.simdi
        let gercek = HMOrnek(x: 104, y: 200, p: 0, t: t0 + 0.008)
        let tahmin = [HMOrnek(x: 106, y: 200, p: 0, t: t0 + 0.012), HMOrnek(x: 108, y: 200, p: 0, t: t0 + 0.016), HMOrnek(x: 112, y: 200, p: 0, t: t0 + 0.024)]
        hm.dokunuslar([d(1, .surdu, .kalem, [gercek], tahmin: tahmin)])
        XCTAssertEqual(cz.tahminler.last, [HMNokta(x: 318, y: 600, p: 0.5), HMNokta(x: 324, y: 600, p: 0.5)])  // (8 ms sınırı: 0,016'ya dek — 0,024 dışarıda)
        let yarim = [HMOrnek(x: 110, y: 200, p: 0, t: t0 + 0.020)]  // sınırı aşan ilk örnek: arasından tam sınıra (0,016) — son gerçekten (0,008) yarı yol
        hm.dokunuslar([d(1, .surdu, .kalem, [gercek], tahmin: yarim)])
        XCTAssertEqual(cz.tahminler.last?.count, 1)
        let beklenenX: Double = (104.0 + 6.0 * (8.0 / 12.0)) * 3.0
        let ilkTahminX: Double = cz.tahminler.last?.first?.x ?? 0
        XCTAssertEqual(ilkTahminX, beklenenX, accuracy: 1e-9)
        XCTAssertEqual(hm.durum()["tahminci"] as? String, "apple")
        hm.ayarla(hmAyarSozlugu(tahmin: false, tahminMs: 0))  // y0: tahmin yok
        hm.dokunuslar([d(1, .bitti, .kalem)])
        hm.dokunuslar([d(2, .basladi, .kalem, [o(100, 260)])])
        hm.dokunuslar([d(2, .surdu, .kalem, [HMOrnek(x: 104, y: 260, p: 0, t: saat.simdi)], tahmin: tahmin)])
        XCTAssertEqual(cz.tahminler.last, [])
    }

    func testBasinc() {
        hm.ayarla(hmAyarSozlugu(bas: true))
        hm.dokunuslar([d(1, .basladi, .kalem, [o(100, 200, p: 0.633)])])
        XCTAssertEqual(cz.baslangiclar.last?.1.bas, true)
        XCTAssertEqual(cz.baslangiclar.last?.2.p ?? 0, 0.63, accuracy: 1e-12)  // (Math.round(p × 100) / 100)
        hm.dokunuslar([d(1, .surdu, .kalem, [o(104, 200, p: 0), o(108, 200, p: 0.7)])])
        XCTAssertEqual(cz.noktaListesi.last?.map { $0.p }, [0.5, 0.7])  // (p || 0,5)
        hm.dokunuslar([d(1, .bitti, .kalem)])
        hm.dokunuslar([d(2, .basladi, .kalem, [o(100, 240, p: 0)])])  // ilk basınç 0 → basınçsız vuruş (startStroke)
        XCTAssertEqual(cz.baslangiclar.last?.1.bas, false)
        hm.dokunuslar([d(2, .bitti, .kalem)])
        hm.dokunuslar([d(3, .basladi, .parmak, [o(100, 280)])])
        saat.ilerle(ms: 61)
        XCTAssertEqual(cz.baslangiclar.last?.1.bas, false)  // (parmak vuruşu hep basınçsız)
    }

    func testDurumVeSayfaDegisti() {
        hm.ayarla(hmAyarSozlugu())
        var s = hm.durum()
        for k in ["destekli", "kurulu", "acik", "tahminMs", "tahminci", "vurus", "onay", "bitti", "zamanAsimi", "iptal", "onaysiz", "ayar", "hata"] {
            XCTAssertNotNil(s[k], k)
        }
        XCTAssertEqual(s["acik"] as? Bool, true)
        XCTAssertEqual(s["tahminMs"] as? Int, 0)
        XCTAssertEqual(s["platform"] as? String, "ios")
        XCTAssertEqual(s["ayar"] as? Int, 1)
        hm.dokunuslar([d(1, .basladi, .kalem, [o(100, 200)])])
        hm.sayfaDegisti()
        XCTAssertTrue(cz.var_("sil 1"))
        XCTAssertTrue(cz.var_("hepsiniSil"))
        XCTAssertFalse(hm.dinliyor)
        s = hm.durum()
        XCTAssertEqual(s["acik"] as? Bool, false)
        XCTAssertTrue(s["tahminMs"] is NSNull)
        hm.ayarla(["acik": false])
        XCTAssertNil(hm.ayar)
    }

    func testDurakla() {
        hm.ayarla(hmAyarSozlugu())
        hm.dokunuslar([d(1, .basladi, .kalem, [o(100, 200)])])
        hm.onay(2)
        hm.durakla()
        XCTAssertTrue(cz.var_("sil 1"))
        XCTAssertNotNil(hm.ayar)  // (ayar kalır — dönünce sayfa yine gönderir)
        hm.dokunuslar([d(1, .surdu, .kalem, [o(110, 200)])])
        XCTAssertEqual(cz.kayit.last, "hepsiniSil")
    }

    func testGorunurluk() {
        var L: [Bool] = []
        hm.gorunurluk = { L.append($0) }
        hm.ayarla(hmAyarSozlugu())
        hm.ayarla(hmAyarSozlugu())
        hm.ayarla(["acik": false])
        XCTAssertEqual(L, [true, false])
    }

    func testKatmanKurulamazsaSusar() {
        let h = HizliMurekkep(saat: saat)
        h.geometri = { HMGeometri(koken: .zero, olcek: 1, piksel: 3) }
        h.katmanKur = { nil }
        h.ayarla(hmAyarSozlugu())
        XCTAssertNil(h.ayar)
        XCTAssertEqual(h.durum()["hata"] as? String, "katman kurulamadı")
        h.dokunuslar([d(1, .basladi, .kalem, [o(100, 200)])])
        XCTAssertFalse(h.dinliyor)
    }
}

// MARK: - Köprü betiği (JS ifadesi)

final class HMBetikTestleri: XCTestCase {
    func testBetikParcasi() {
        XCTAssertEqual(HizliMurekkep.betikParcasi(nil), "null")
        let b = HizliMurekkep.betikParcasi(HMKopruBayrak(kalem: false))
        for s in ["parmak: true", "tahmin: true", "kalem: false", "messageHandlers.liveinkHm", "y: 'ayar'", "y: 'vurus'", "y: 'bitti'", "y: 'iptal'", "gonder('hmDurum')", "Object.freeze"] {
            XCTAssertTrue(b.contains(s), s)
        }
        XCTAssertTrue(HizliMurekkep.betikParcasi(HMKopruBayrak(kalem: true)).contains("kalem: true"))
    }
}

#if canImport(UIKit)
// MARK: - Gerçek WKWebView / Metal / UIKit (simülatörde)

@MainActor
private func hmBekle(_ ne: String, _ kosul: () -> Bool) async throws {
    for _ in 0..<100 {
        if kosul() { return }
        try await Task.sleep(nanoseconds: 50_000_000)
    }
    XCTFail("beklenen gelmedi: \(ne)")
}

// köprü: betikteki hizliMurekkep → cevapsız kanal (liveinkHm) → HizliMurekkep; durum() cevaplı (hmDurum)
@MainActor
final class HMKopruGercekTestleri: XCTestCase {
    func testCevapsizKanalVeDurum() async throws {
        HizliMurekkep.destekli = true
        let hm = HizliMurekkep()
        let cz = HMSahteCizici()
        hm.geometri = { HMGeometri(koken: .zero, olcek: 1, piksel: 3) }
        hm.katmanKur = { cz }
        let kopru = Kopru()
        let ayar = WKWebViewConfiguration()
        ayar.userContentController.addScriptMessageHandler(kopru, contentWorld: .page, name: Kopru.ad)
        ayar.userContentController.add(HizliMurekkepKanali(hm), contentWorld: .page, name: HizliMurekkep.kanalAdi)
        ayar.userContentController.addUserScript(WKUserScript(source: Kopru.betik(denemeModu: false, hizliMurekkep: HMKopruBayrak(kalem: false)), injectionTime: .atDocumentStart, forMainFrameOnly: true))
        let web = WKWebView(frame: CGRect(x: 0, y: 0, width: 320, height: 480), configuration: ayar)
        web.loadHTMLString("<!doctype html><title>t</title><p>t</p>", baseURL: URL(string: "https://\(Ayarlar.alanAdi)/hm-testi"))
        try await hmBekle("sayfa") { !web.isLoading }
        let bayrak = try await web.callAsyncJavaScript("const h = window.LiveInkUygulama.hizliMurekkep; return [h.parmak, h.tahmin, h.kalem, typeof h.ayar, Object.isFrozen(h)].join(',')", contentWorld: .page) as? String
        XCTAssertEqual(bayrak, "true,true,false,function,true")
        let gitti = try await web.callAsyncJavaScript("return LiveInkUygulama.hizliMurekkep.ayar({ acik: true, renk: '#ff6a00', w: 2, bas: false, oran: 3, alan: [10, 20, 300, 400], sanal: 1.4, tahmin: false, tahminMs: 0, parmak: true })", contentWorld: .page) as? Bool
        XCTAssertEqual(gitti, true)  // (cevapsız: Promise değil, hemen true)
        try await hmBekle("ayar") { hm.ayar != nil }
        XCTAssertEqual(hm.ayar?.alan, CGRect(x: 10, y: 20, width: 300, height: 400))
        XCTAssertEqual(hm.ayar?.parmak, true)
        XCTAssertEqual(hm.ayar?.w ?? 0, 6, accuracy: 1e-9)
        hm.dokunuslar([HMDokunus(kimlik: 1, asama: .basladi, tur: .kalem, ornekler: [HMOrnek(x: 50, y: 60, p: 0, t: 0)])])
        _ = try await web.callAsyncJavaScript("LiveInkUygulama.hizliMurekkep.vurus(3); return true", contentWorld: .page)
        try await hmBekle("onay") { (hm.durum()["onay"] as? Int) == 1 }
        _ = try await web.callAsyncJavaScript("LiveInkUygulama.hizliMurekkep.iptal(3); return true", contentWorld: .page)
        try await hmBekle("iptal") { cz.var_("sil 1") }
        let durum = try await web.callAsyncJavaScript("const d = await LiveInkUygulama.hizliMurekkep.durum(); return typeof d === 'object' && d !== null && ('destekli' in d)", contentWorld: .page) as? Bool
        XCTAssertEqual(durum, true)
        XCTAssertTrue(Kopru.betik(denemeModu: false).contains("hizliMurekkep: null,"))
        let yok = try await web.callAsyncJavaScript("return typeof window.LiveInkUygulama.hizliMurekkep.ayar", contentWorld: .page) as? String
        XCTAssertEqual(yok, "function")
    }
}

// koordinat: sayfanın istemci noktası (CSS px) → WKWebView noktası — gerçek pencerede (güvenli alan), görüntüden ölçülür
@MainActor
final class HMKoordinatTestleri: XCTestCase {
    func testGuvenliAlanliPencere() async throws { try await dene(ek: .zero) }

    func testYanGuvenliAlan() async throws { try await dene(ek: UIEdgeInsets(top: 24, left: 44, bottom: 10, right: 30)) }

    private func dene(ek: UIEdgeInsets) async throws {
        let sahne = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let pencere = UIWindow(windowScene: sahne)
        let vc = UIViewController()
        vc.additionalSafeAreaInsets = ek
        pencere.rootViewController = vc
        pencere.isHidden = false
        defer { pencere.isHidden = true }
        let web = WKWebView(frame: pencere.bounds, configuration: WKWebViewConfiguration())
        web.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        vc.view.addSubview(web)
        let html = "<!doctype html><meta name=\"viewport\" content=\"width=device-width, initial-scale=1, maximum-scale=1, user-scalable=no\"><style>html,body{margin:0;height:100%;overflow:hidden;background:#fff}#k{position:fixed;left:100px;top:200px;width:40px;height:40px;background:#f00}</style><div id=\"k\"></div>"
        let t0 = Date()
        web.loadHTMLString(html, baseURL: URL(string: "https://\(Ayarlar.alanAdi)/hm-koordinat"))
        try await hmBekle("sayfa") { !web.isLoading }
        try await Task.sleep(nanoseconds: 600_000_000)  // (yerleşim + güvenli alan)
        let t1 = Date()
        let r = try await web.callAsyncJavaScript("const r = document.getElementById('k').getBoundingClientRect(); return [r.left, r.top].join(',')", contentWorld: .page) as? String
        XCTAssertEqual(r, "100,200")
        let g = HizliMurekkep.geometri(webView: web)
        let beklenen = CGPoint(x: g.koken.x + 100 * CGFloat(g.olcek), y: g.koken.y + 200 * CGFloat(g.olcek))
        let t2 = Date()
        let resim = try await web.takeSnapshot(configuration: nil)
        let t3 = Date()
        let bulunan = try XCTUnwrap(Self.kirmiziSolUst(resim), "kırmızı kutu görüntüde yok")
        let sure = [t1.timeIntervalSince(t0), t2.timeIntervalSince(t1), t3.timeIntervalSince(t2), Date().timeIntervalSince(t3)].map { String(format: "%.1f", $0) }.joined(separator: " / ")
        let bilgi = "koken \(g.koken) ölçek \(g.olcek) piksel \(g.piksel) · güvenli alan \(web.safeAreaInsets) · adjustedContentInset \(web.scrollView.adjustedContentInset) · contentOffset \(web.scrollView.contentOffset) · bulunan \(bulunan) · süre sn (yükleme / js / görüntü / tarama) \(sure)"
        print("HMKoordinat", bilgi)
        XCTAssertEqual(bulunan.x, beklenen.x, accuracy: 1.01, "x — " + bilgi)
        XCTAssertEqual(bulunan.y, beklenen.y, accuracy: 1.01, "y — " + bilgi)
        XCTAssertGreaterThan(g.piksel, 1)
    }

    static func kirmiziSolUst(_ resim: UIImage) -> CGPoint? {
        guard let cg = resim.cgImage else { return nil }
        let en = cg.width, boy = cg.height
        guard let bag = CGContext(data: nil, width: en, height: boy, bitsPerComponent: 8, bytesPerRow: en * 4, space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        bag.draw(cg, in: CGRect(x: 0, y: 0, width: en, height: boy))
        guard let ham = bag.data else { return nil }
        let v = ham.bindMemory(to: UInt8.self, capacity: en * boy * 4)
        var enAzX = Int.max, enAzY = Int.max
        for y in 0..<boy {
            for x in 0..<en {
                let i = (y * en + x) * 4
                if v[i] > 200, v[i + 1] < 80, v[i + 2] < 80 { enAzX = min(enAzX, x); enAzY = min(enAzY, y) }
            }
            if enAzY != Int.max { break }  // (kutu dik dörtgen: ilk kırmızı satır sol üstü verir)
        }
        guard enAzX != Int.max else { return nil }
        let s = resim.scale > 0 ? resim.scale : 1
        return CGPoint(x: CGFloat(enAzX) / s, y: CGFloat(enAzY) / s)
    }
}

// Metal: ekran dışı dokuya çizilen kare — kapsül (yuvarlak uç), makas (alan), tahmini uç (boy sınırı, her olayda yenilenir), silme
final class HMCizimTestleri: XCTestCase {
    private let N = 160

    func testKapsulMakasTahminSilme() throws {
        guard let aygit = MTLCreateSystemDefaultDevice() else { throw XCTSkip("Metal yok") }
        let c = try XCTUnwrap(HMCizer(aygit: aygit), "boru hattı kurulamadı (gölgelendirici derlenmedi)")
        let a = HMCizimAyari(renk: HMRenk(r: 1, g: 106.0 / 255, b: 0), w: 6, bas: false, alanPx: CGRect(x: 0, y: 0, width: 100, height: 100), sanal: 0.46, tahminPx: 90)
        c.basla(1, a, HMNokta(x: 20, y: 30, p: 0.5))
        c.noktalar(1, [HMNokta(x: 70, y: 30, p: 0.5), HMNokta(x: 120, y: 30, p: 0.5)], tahmin: nil)
        let b = HMCizimAyari(renk: HMRenk(r: 0, g: 0, b: 1), w: 4, bas: false, alanPx: CGRect(x: 0, y: 0, width: 160, height: 160), sanal: 0.46, tahminPx: 20)
        c.basla(2, b, HMNokta(x: 20, y: 80, p: 0.5))
        c.noktalar(2, [HMNokta(x: 60, y: 80, p: 0.5)], tahmin: [HMNokta(x: 100, y: 80, p: 0.5)])  // (tahmin en çok 20 px: 60 → 80)
        var px = try ciz(c, aygit)
        XCTAssertGreaterThan(alfa(px, 70, 30), 250, "çizginin ortası")
        XCTAssertGreaterThan(px[bayt(70, 30) + 2], 250)  // R (BGRA)
        XCTAssertEqual(Double(px[bayt(70, 30) + 1]), 106, accuracy: 3)  // G
        XCTAssertLessThan(px[bayt(70, 30)], 5)  // B
        XCTAssertEqual(alfa(px, 70, 40), 0, "çizginin dışı")
        XCTAssertEqual(alfa(px, 110, 30), 0, "makasın dışı (alan 100 px'te biter)")
        XCTAssertGreaterThan(alfa(px, 95, 30), 250)
        XCTAssertGreaterThan(alfa(px, 17, 30), 100, "yuvarlak uç")
        XCTAssertGreaterThan(alfa(px, 75, 80), 250, "tahmini uç")
        XCTAssertEqual(alfa(px, 90, 80), 0, "tahmin boy sınırı")
        c.noktalar(2, [HMNokta(x: 62, y: 80, p: 0.5)], tahmin: nil)  // yeni olay: eski uç kalkar
        px = try ciz(c, aygit)
        XCTAssertEqual(alfa(px, 75, 80), 0, "eski tahmin silindi")
        XCTAssertGreaterThan(alfa(px, 61, 80), 250)
        c.sil(1)
        c.sil(2)
        px = try ciz(c, aygit)
        XCTAssertTrue(stride(from: 3, to: px.count, by: 4).allSatisfy { px[$0] == 0 }, "silinince boş kare")
        XCTAssertGreaterThanOrEqual(c.kareSayisi, 3)
    }

    func testBasincliKalinlik() throws {
        guard let aygit = MTLCreateSystemDefaultDevice() else { throw XCTSkip("Metal yok") }
        let c = try XCTUnwrap(HMCizer(aygit: aygit))
        let a = HMCizimAyari(renk: HMRenk(r: 0, g: 0, b: 0), w: 10, bas: true, alanPx: CGRect(x: 0, y: 0, width: 160, height: 160), sanal: 0.46, tahminPx: 0)
        c.basla(1, a, HMNokta(x: 20, y: 40, p: 0.1))  // 10 × (0,35 + 1,1 × 0,1) = 4,6 px
        c.noktalar(1, [HMNokta(x: 60, y: 40, p: 0.1), HMNokta(x: 100, y: 40, p: 1), HMNokta(x: 140, y: 40, p: 1)], tahmin: nil)  // sonda 14,5 px
        let px = try ciz(c, aygit)
        XCTAssertEqual(alfa(px, 40, 45), 0, "ince yerde 5 px öte boş")
        XCTAssertGreaterThan(alfa(px, 130, 45), 250, "kalın yerde 5 px öte dolu")
    }

    private func bayt(_ x: Int, _ y: Int) -> Int { (y * N + x) * 4 }

    private func alfa(_ px: [UInt8], _ x: Int, _ y: Int) -> UInt8 { px[bayt(x, y) + 3] }

    private func ciz(_ c: HMCizer, _ aygit: MTLDevice) throws -> [UInt8] {
        let t = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: N, height: N, mipmapped: false)
        t.usage = [.renderTarget, .shaderRead]
        t.storageMode = .private
        let doku = try XCTUnwrap(aygit.makeTexture(descriptor: t))
        let bitti = expectation(description: "kare")
        c.sira.sync {
            c.komutlariUygula()
            c.kareyiCiz(hedef: doku, sun: nil) { _ in bitti.fulfill() }
        }
        wait(for: [bitti], timeout: 5)
        let tampon = try XCTUnwrap(aygit.makeBuffer(length: N * N * 4, options: .storageModeShared))
        let k = try XCTUnwrap(aygit.makeCommandQueue()?.makeCommandBuffer())
        let blit = try XCTUnwrap(k.makeBlitCommandEncoder())
        blit.copy(from: doku, sourceSlice: 0, sourceLevel: 0, sourceOrigin: MTLOrigin(x: 0, y: 0, z: 0), sourceSize: MTLSize(width: N, height: N, depth: 1),
                  to: tampon, destinationOffset: 0, destinationBytesPerRow: N * 4, destinationBytesPerImage: N * N * 4)
        blit.endEncoding()
        k.commit()
        k.waitUntilCompleted()
        return Array(UnsafeBufferPointer(start: tampon.contents().assumingMemoryBound(to: UInt8.self), count: N * N * 4))
    }
}

// dokunuş yutulmaz: katman hiçbir dokunuşu almaz (hitTest nil) — altındaki WKWebView alır; Info.plist 120 Hz anahtarı
@MainActor
final class HMYutmazTestleri: XCTestCase {
    func testKatmanDokunusAlmaz() throws {
        guard let k = HizliMurekkepKatmani() else { throw XCTSkip("Metal yok") }
        XCTAssertFalse(k.isUserInteractionEnabled)
        let kap = UIView(frame: CGRect(x: 0, y: 0, width: 320, height: 480))
        let web = WKWebView(frame: kap.bounds)
        kap.addSubview(web)
        k.frame = kap.bounds
        kap.addSubview(k)
        let vurulan = kap.hitTest(CGPoint(x: 160, y: 240), with: nil)
        XCTAssertNotNil(vurulan)
        XCTAssertTrue(vurulan === web || vurulan?.isDescendant(of: web) == true, "dokunuş katmana değil WKWebView'e gider")
        XCTAssertNil(k.hitTest(CGPoint(x: 10, y: 10), with: nil))
        XCTAssertTrue(k.layer is CAMetalLayer)
        XCTAssertEqual((k.layer as? CAMetalLayer)?.maximumDrawableCount, 2)
        XCTAssertEqual((k.layer as? CAMetalLayer)?.presentsWithTransaction, false)
    }

    func testInfoPlist120Hz() {
        XCTAssertEqual(Bundle.main.object(forInfoDictionaryKey: "CADisableMinimumFrameDurationOnPhone") as? Bool, true)
    }

    func testPencereGozcusuVeBetik() {
        let p = LiveinkPencere(frame: CGRect(x: 0, y: 0, width: 10, height: 10))
        XCTAssertNil(p.dokunusGozcusu)
        let b = Kopru.betik(denemeModu: false, kalemHareketleri: true, hizliMurekkep: HMKopruBayrak(kalem: true))
        XCTAssertTrue(b.contains("hizliMurekkep: (function"))
        XCTAssertTrue(b.contains("kalem: true"))
    }
}
#endif
