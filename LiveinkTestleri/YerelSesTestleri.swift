import CryptoKit
import XCTest
import YerelSesC
@testable import Liveink

final class YerelSesTestleri: XCTestCase {
    private func hex(_ s: String) -> [UInt8] {
        let temiz = s.replacingOccurrences(of: " ", with: "")
        var b: [UInt8] = []
        var i = temiz.startIndex
        while i < temiz.endIndex {
            let j = temiz.index(i, offsetBy: 2)
            b.append(UInt8(temiz[i..<j], radix: 16)!)
            i = j
        }
        return b
    }

    func testOrnekPaketBelgeyleAyni() throws {  // YEREL-SES-tel-protokolu-v1.md › 2.1
        let anahtar = SymmetricKey(data: Data((0..<32).map { UInt8($0) }))
        var b = ys_baslik(tur: UInt8(YS_SES), kodek: UInt8(YS_KODEK_PCM16), bayrak: 0, oturum: 0x1A2B_3C4D, sayac: 7, saat: 48000)
        var baslik = [UInt8](repeating: 0, count: Int(YS_BASLIK_BOYU))
        ys_baslik_yaz(&baslik, &b)
        XCTAssertEqual(baslik, hex("a1 01 02 00 1a 2b 3c 4d 00 00 00 00 00 00 00 07 00 00 bb 80"))
        let paket = try YerelSesSifre.muhurle(baslik: Data(baslik), yuk: Data(hex("00 00 e8 03 18 fc ff 7f")), anahtar: anahtar, oturum: 0x1A2B_3C4D, sayac: 7)
        XCTAssertEqual([UInt8](paket), hex("a1 01 02 00 1a 2b 3c 4d 00 00 00 00 00 00 00 07 00 00 bb 80 8e 68 b7 46 de 1f be d7 a9 fd f9 0c bb 4f ed 58 48 ab e6 0c 6e 6a 7b 1f"))
        XCTAssertEqual([UInt8](try YerelSesSifre.ac(paket: paket, anahtar: anahtar, oturum: 0x1A2B_3C4D, sayac: 7)), hex("00 00 e8 03 18 fc ff 7f"))
        var bozuk = paket
        bozuk[bozuk.startIndex + 2] ^= 1  // başlık AAD: değişirse açılmaz
        XCTAssertThrowsError(try YerelSesSifre.ac(paket: bozuk, anahtar: anahtar, oturum: 0x1A2B_3C4D, sayac: 7))
        XCTAssertThrowsError(try YerelSesSifre.ac(paket: paket, anahtar: SymmetricKey(size: .bits256), oturum: 0x1A2B_3C4D, sayac: 7))
    }

    func testYoklamaOrnegi() throws {
        let anahtar = SymmetricKey(data: Data((0..<32).map { UInt8($0) }))
        var b = ys_baslik(tur: UInt8(YS_YOKLAMA), kodek: 0, bayrak: 0, oturum: 0x1A2B_3C4D, sayac: 8, saat: 48120)
        var baslik = [UInt8](repeating: 0, count: Int(YS_BASLIK_BOYU))
        ys_baslik_yaz(&baslik, &b)
        let paket = try YerelSesSifre.muhurle(baslik: Data(baslik), yuk: Data(hex("00 00 00 00 49 96 02 d2")), anahtar: anahtar, oturum: 0x1A2B_3C4D, sayac: 8)
        XCTAssertEqual([UInt8](paket), hex("a1 03 00 00 1a 2b 3c 4d 00 00 00 00 00 00 00 08 00 00 bb f8 3b 5c e2 7e 03 13 83 37 3c c1 53 15 11 31 2f 1e b5 68 92 bd f7 c8 56 53"))
    }

    func testStunRfc5769() {
        let islem = hex("b7e7a701bc34d686fa87dfae")
        let v4 = hex("0101003c2112a442b7e7a701bc34d686fa87dfae8022000b7465737420766563746f7220002000080001a147e112a643000800142b91f599fd9e90c38c7489f92af9ba53f06be7d780280004c07d4c96")
        let a4 = Stun.eslenenAdres(v4, islem: islem)
        XCTAssertEqual(a4?.description, "192.0.2.1:32853")
        let v6 = hex("010100482112a442b7e7a701bc34d686fa87dfae8022000b7465737420766563746f7220002000140002a1470113a9faa5d3f179bc25f4b5bed2b9d900080014a382954e4be67bf11784c97c8292c275bfe3ed4180280004c8fb0b4c")
        let a6 = Stun.eslenenAdres(v6, islem: islem)
        XCTAssertEqual(a6?.ipMetni, "2001:db8:1234:5678:11:2233:4455:6677")
        XCTAssertEqual(a6?.port, 32853)
        XCTAssertNil(Stun.eslenenAdres(v4, islem: Stun.yeniIslem()))
        let istek = Stun.istek(islem: islem)
        XCTAssertEqual([UInt8](istek), hex("000100002112a442b7e7a701bc34d686fa87dfae"))
    }

    func testStunSunucuAdresi() {
        XCTAssertEqual(Stun.sunucu("stun:liveinkapp.com:3478")?.ad, "liveinkapp.com")
        XCTAssertEqual(Stun.sunucu("stun:stun.l.google.com:19302")?.port, 19302)
        XCTAssertEqual(Stun.sunucu("stun:ornek.com")?.port, 3478)
        XCTAssertEqual(Stun.sunucu("stun:[2001:db8::1]:3479")?.ad, "2001:db8::1")
        XCTAssertEqual(Stun.sunucu("stun:[2001:db8::1]:3479")?.port, 3479)
        XCTAssertEqual(Stun.sunucu("stun:ornek.com:3478?transport=udp")?.port, 3478)
        XCTAssertNil(Stun.sunucu("turn:ornek.com:3478"))
        XCTAssertNil(Stun.sunucu("stun:"))
    }

    func testUdpAdres() {
        let v4 = UdpAdres(metin: "192.168.1.5", port: 50123)
        XCTAssertEqual(v4?.description, "192.168.1.5:50123")
        XCTAssertEqual(v4?.ipv4Mu, true)
        let v6 = UdpAdres(metin: "2001:db8::1", port: 80)
        XCTAssertEqual(v6?.description, "[2001:db8::1]:80")
        XCTAssertEqual(UdpAdres(metin: "fe80::1", port: 1)?.yerelBaglantiMi, true)
        XCTAssertNil(UdpAdres(metin: "ornek.com", port: 1))
        XCTAssertEqual(UdpAdres.coz("127.0.0.1", 9).first?.description, "127.0.0.1:9")
    }

    func testOpusGidisDonus() {  // C çekirdeği Swift'ten: 2,5 ms Opus çerçeveleri kodla, alıcıdan çal
        let k = ys_kodlayici_kur(Int32(YS_KODEK_OPUS), 120, 128000)
        let a = ys_alici_kur(16384)
        defer {
            ys_kodlayici_birak(k)
            ys_alici_birak(a)
        }
        XCTAssertNotNil(k)
        ys_alici_rt_cerceve(a, 128)
        var giris = [Float](repeating: 0, count: 120)
        var paket = [UInt8](repeating: 0, count: 400)
        var cikis = [Float](repeating: 0, count: 128)
        var enBuyuk: Float = 0
        for j in 0..<200 {
            for i in 0..<120 { giris[i] = 0.5 * sinf(Float(j * 120 + i) * 2 * .pi * 440 / 48000) }
            let n = ys_kodla(k, giris, &paket, Int32(paket.count))
            XCTAssertGreaterThan(n, 0)
            ys_alici_paket(a, UInt32(j * 120), Int32(YS_KODEK_OPUS), paket, n, UInt64(1_000_000 + j * 2500))
            ys_alici_isle(a, UInt64(1_000_000 + j * 2500 + 1000))
            if j > 20 {
                _ = ys_alici_cal(a, &cikis, 120)
                enBuyuk = max(enBuyuk, cikis.map { abs($0) }.max() ?? 0)
            }
        }
        XCTAssertGreaterThan(enBuyuk, 0.3)
        var d = ys_alici_durum()
        ys_alici_durum_al(a, &d, 0)
        XCTAssertEqual(d.alinan, 200)
        XCTAssertEqual(d.kayip, 0)
    }

    // MARK: - iki oturum, 127.0.0.1 üstünden gerçek UDP (ses donanımı yerine sahte uç)

    final class SahteSesUcu: SesUcu {
        var kesildi: (() -> Void)?

        func baslat(giris: OpaquePointer, alici: OpaquePointer, ayar: UnsafeMutablePointer<ys_ayar>) throws -> SesBilgisi {
            SesBilgisi(ornekleme: 48000, tamponMs: 2.7, girisMs: 1, cikisMs: 1, rtOrnek: 128)
        }

        func durdur() {}
        func bilgi() -> SesBilgisi { SesBilgisi() }
    }

    final class OlayKutusu {
        private let kilit = NSLock()
        private var liste: [[String: Any]] = []
        func ekle(_ d: [String: Any]) { kilit.lock(); liste.append(d); kilit.unlock() }
        func hepsi() -> [[String: Any]] { kilit.lock(); defer { kilit.unlock() }; return liste }
    }

    func testIkiOturumYerelDongu() throws {
        let a = try YerelSesOturumu(ses: SahteSesUcu())
        let b = try YerelSesOturumu(ses: SahteSesUcu())
        let olaylarB = OlayKutusu()
        b.olay = { olaylarB.ekle($0) }

        var ca: [String: Any] = [:]
        var cb: [String: Any] = [:]
        let ha = expectation(description: "a hazir")
        let hb = expectation(description: "b hazir")
        a.hazirla(stun: [], yerelAdresler: []) { ca = $0; ha.fulfill() }
        b.hazirla(stun: [], yerelAdresler: []) { cb = $0; hb.fulfill() }
        wait(for: [ha, hb], timeout: 3)
        XCTAssertEqual(ca["ok"] as? Bool, true)
        XCTAssertEqual((ca["anahtar"] as? String).flatMap { Data(base64Encoded: $0) }?.count, 32)
        XCTAssertEqual((cb["oturum"] as? String)?.count, 8)

        let ba = expectation(description: "a bagli")
        let bb = expectation(description: "b bagli")
        a.baglan(["oturum": cb["oturum"] as Any, "anahtar": cb["anahtar"] as Any, "adaylar": [["ip": "127.0.0.1", "port": Int(b.port), "tur": "yerel"] as [String: Any]], "rol": "arayan", "kodek": "opus", "paketMs": 2.5]) { r in
            XCTAssertEqual(r["ok"] as? Bool, true, "\(r)")
            ba.fulfill()
        }
        b.baglan(["oturum": ca["oturum"] as Any, "anahtar": ca["anahtar"] as Any, "adaylar": [["ip": "127.0.0.1", "port": Int(a.port), "tur": "yerel"] as [String: Any]], "rol": "aranan", "kodek": "opus", "paketMs": 2.5]) { r in
            XCTAssertEqual(r["ok"] as? Bool, true, "\(r)")
            bb.fulfill()
        }
        wait(for: [ba, bb], timeout: 5)

        let toplam = 48000 * 2  // 2 sn yukarı kayan ton A'nın "mikrofonuna", B'nin "hoparlöründen" oku
        var giris = [Float](repeating: 0, count: toplam)
        for i in 0..<toplam {
            let t = Double(i) / 48000
            giris[i] = Float(0.45 * sin(2 * Double.pi * (200 * t + 300 * t * t)))
        }
        var cikis = [Float](repeating: 0, count: toplam + 48000)
        var yazilan = 0
        var okunan = 0
        let bas = Date()
        while Date().timeIntervalSince(bas) < 2.4 {
            let gecen = Date().timeIntervalSince(bas)
            let hedefYazilan = min(toplam, Int(gecen * 48000))
            if hedefYazilan > yazilan {
                giris.withUnsafeBufferPointer { _ = ys_halka_yaz(a.girisHalkasi, $0.baseAddress! + yazilan, UInt32(hedefYazilan - yazilan)) }
                yazilan = hedefYazilan
            }
            let hedefOkunan = min(cikis.count, Int(gecen * 48000))
            while okunan + 128 <= hedefOkunan {
                cikis.withUnsafeMutableBufferPointer { _ = ys_alici_cal(b.alici, $0.baseAddress! + okunan, 128) }
                okunan += 128
            }
            Thread.sleep(forTimeInterval: 0.002)
        }

        let (gecikme, ortanca) = YerelSesTestleri.benzerlik(giris, cikis, bas: 24000, uzunluk: 48000)  // 0,5–1,5 sn
        print("yerel döngü: gecikme \(Double(gecikme) / 48) ms, 20 ms'lik blokların benzerlik ortancası \(ortanca)")
        XCTAssertGreaterThan(ortanca, 0.5)
        XCTAssertLessThan(Double(gecikme) / 48, 150)

        let olaylar = olaylarB.hepsi()
        XCTAssertTrue(olaylar.contains { $0["olay"] as? String == "baglandi" })
        let olcumler = olaylar.filter { $0["olay"] as? String == "olcum" }
        XCTAssertFalse(olcumler.isEmpty)
        XCTAssertNotNil(olcumler.last?["rttMs"] as? Double)
        XCTAssertNotNil(olcumler.last?["toplamGecikmeMs"] as? Double)

        a.kapat()
        let son = Date()
        while Date().timeIntervalSince(son) < 2, !olaylarB.hepsi().contains(where: { $0["olay"] as? String == "koptu" }) {
            Thread.sleep(forTimeInterval: 0.05)
        }
        XCTAssertTrue(olaylarB.hepsi().contains { $0["olay"] as? String == "koptu" && $0["sebep"] as? String == "karsi-kapatti" })
        b.kapat()
    }

    // Gecikmeyi bütün pencerede bulur; sonra 20 ms'lik her blok ±5 ms içinde kendi hizasını arar (test iş parçacığı takılınca hiza kayabilir) ve benzerliklerin ortancası döner.
    static func benzerlik(_ giris: [Float], _ cikis: [Float], bas: Int, uzunluk: Int) -> (gecikme: Int, ortanca: Double) {
        giris.withUnsafeBufferPointer { x in
            cikis.withUnsafeBufferPointer { y in
                func carpim(_ g: Int, _ adim: Int) -> Double {
                    var t = 0.0
                    var i = 0
                    while i < uzunluk {
                        t += Double(x[bas + i]) * Double(y[bas + g + i])
                        i += adim
                    }
                    return t
                }
                var enIyi = -Double.infinity
                var gecikme = 0
                var g = 0
                while g < 9600 {  // kaba: 8 örnekte bir, en çok 200 ms
                    let c = carpim(g, 8)
                    if c > enIyi {
                        enIyi = c
                        gecikme = g
                    }
                    g += 8
                }
                let kaba = gecikme
                enIyi = -Double.infinity
                for g in max(0, kaba - 8)...(kaba + 8) {
                    let c = carpim(g, 1)
                    if c > enIyi {
                        enIyi = c
                        gecikme = g
                    }
                }
                var bloklar: [Double] = []
                var b0 = bas
                while b0 + 960 <= bas + uzunluk {
                    var enIyiBlok = -1.0
                    for g in max(0, gecikme - 240)...(gecikme + 240) {
                        var xy = 0.0
                        var xx = 0.0
                        var yy = 0.0
                        var i = 0
                        while i < 960 {
                            let a = Double(x[b0 + i])
                            let b = Double(y[b0 + g + i])
                            xy += a * b
                            xx += a * a
                            yy += b * b
                            i += 1
                        }
                        enIyiBlok = max(enIyiBlok, xy / max(1e-12, (xx * yy).squareRoot()))
                    }
                    bloklar.append(enIyiBlok)
                    b0 += 960
                }
                bloklar.sort()
                return (gecikme, bloklar.isEmpty ? 0 : bloklar[bloklar.count / 2])
            }
        }
    }
}
