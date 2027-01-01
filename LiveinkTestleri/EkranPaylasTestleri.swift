import CoreVideo
#if canImport(ScreenCaptureKit)
import ScreenCaptureKit  // yalnız cihaz SDK'sında (simülatör SDK'sında yok)
#endif
import UIKit
import WebKit
import XCTest
@testable import Liveink

// SORU132 (Hat EP2): iPhone / iPad'de ekran paylaşma — köprü betiği, iOS sürüm kapısı, durum / durdur, boyut + JPEG + yön,
// gerçek WKWebView'de base64 → 'liveink-ekran' olayı + WebKit'in tuval yolu (web'in ekran-kopru.js'i burada bu yolla çalışır).
// Sistemin seçici penceresi birim testinde açılmaz (kişinin onayı) — o adım cihazda (test kapısı) / yayınlanınca.
private let EA = Ayarlar.alanAdi

final class EkranPaylasTestleri: XCTestCase {
    func testBetikteEkranPaylas() {
        let acik = Kopru.betik(denemeModu: false, ekranVar: true)
        XCTAssertTrue(acik.contains("ekranPaylas: ekranPaylas,"))
        XCTAssertTrue(acik.contains("var: true,"))
        XCTAssertTrue(acik.contains("ses: false,"))
        XCTAssertTrue(acik.contains("gonder('ekranBaslat'"))
        XCTAssertTrue(acik.contains("gonder('ekranDurum'"))
        XCTAssertTrue(acik.contains("gonder('ekranDurdur'"))
        XCTAssertTrue(acik.contains("'__liveinkEkranKare'"))
        let kapali = Kopru.betik(denemeModu: false, ekranVar: false)
        XCTAssertTrue(kapali.contains("var: false,"))
        XCTAssertTrue(kapali.contains("if (ekranPaylas.var)"))  // kare girişi yalnız destekli cihazda kurulur
    }

    func testIosSurumKapisi() {  // iOS 27'den eski cihazda ve simülatörde (ScreenCaptureKit yok) var: false → web'de ekran düğmesi bugünkü gibi gizli
        var beklenen = ProcessInfo.processInfo.isOperatingSystemAtLeast(OperatingSystemVersion(majorVersion: 27, minorVersion: 0, patchVersion: 0))
        #if !canImport(ScreenCaptureKit)
        beklenen = false
        #endif
        XCTAssertEqual(EkranPaylas.destekli, beklenen)
        XCTAssertEqual(Kopru.betik(denemeModu: false).contains("var: true,"), beklenen)
        if !beklenen {  // desteksizken baslat hemen reddeder (web: NotReadableError → paylaşım başlamaz, yer bırakılır)
            var cevap: String?
            EkranPaylas().koprudenIsle("ekranBaslat", ["kareHizi": 8]) { _, h in cevap = h }
            XCTAssertEqual(cevap, "desteklenmiyor")
        }
    }

    func testDurumVeDurdur() {
        let e = EkranPaylas()
        var cevap: Any?
        e.koprudenIsle("ekranDurum", [:]) { d, _ in cevap = d }
        let d = cevap as? [String: Any]
        XCTAssertEqual(d?["var"] as? Bool, EkranPaylas.destekli)
        XCTAssertEqual(d?["suruyor"] as? Bool, false)
        XCTAssertEqual(d?["uygulamaSesi"] as? Bool, false)
        XCTAssertEqual(d?["mikrofonArkada"] as? Bool, true)
        XCTAssertNotNil(d?["olcum"] as? [String: Any])
        var durdu: Any?
        e.koprudenIsle("ekranDurdur", [:]) { d, _ in durdu = d }
        XCTAssertEqual(durdu as? Bool, true)  // sürmüyorsa da true (Android'le aynı)
        e.sayfaDegisti()
    }

}

final class EkranOlcuTestleri: XCTestCase {  // ScreenCaptureKit'ten bağımsız kısım (simülatörde de koşar)
    func testBoyutlar() {
        XCTAssertEqual(EkranOlcu.uzunKenar(istenen: 0, ipad: false), 1280)
        XCTAssertEqual(EkranOlcu.uzunKenar(istenen: 0, ipad: true), 1600)
        XCTAssertEqual(EkranOlcu.uzunKenar(istenen: 800, ipad: false), 800)
        XCTAssertEqual(EkranOlcu.uzunKenar(istenen: 5000, ipad: false), 1280)
        let dikey = EkranOlcu.kucukBoyut(en: 1290, boy: 2796, enUzun: 1280)  // iPhone 14 Pro Max
        XCTAssertEqual(dikey.0, 590)
        XCTAssertEqual(dikey.1, 1280)
        let yatay = EkranOlcu.kucukBoyut(en: 2796, boy: 1290, enUzun: 1280)
        XCTAssertEqual(yatay.0, 1280)
        XCTAssertEqual(yatay.1, 590)
        let ipad = EkranOlcu.kucukBoyut(en: 2048, boy: 2732, enUzun: 1600)
        XCTAssertEqual(ipad.0, 1198)
        XCTAssertEqual(ipad.1, 1600)
        let kucuk = EkranOlcu.kucukBoyut(en: 800, boy: 600, enUzun: 1280)
        XCTAssertEqual(kucuk.0, 800)
        XCTAssertEqual(kucuk.1, 600)
        XCTAssertEqual(EkranOlcu.aralik(kareHizi: 8), 0.125, accuracy: 1e-9)
        XCTAssertEqual(EkranOlcu.aralik(kareHizi: 99), 1.0 / 15, accuracy: 1e-9)
        XCTAssertEqual(EkranOlcu.aralik(kareHizi: 0), 1.0, accuracy: 1e-9)
    }

    func testBitisNedenleri() {
        XCTAssertEqual(EkranOlcu.neden(hataKodu: -3817), "sistem")  // iOS'un göstergesinden durduruldu
        XCTAssertEqual(EkranOlcu.neden(hataKodu: -3821), "sistem")
        XCTAssertEqual(EkranOlcu.neden(hataKodu: -3824), "sistem")  // arka plan kipi yok
        XCTAssertEqual(EkranOlcu.neden(hataKodu: -3811), "hata")
    }

    func testJpegKucultmeVeYon() throws {  // iPhone 14 Pro Max ekranı (1290 × 2796) → 590 × 1280 JPEG; yatay yön eki (.right) → 1280 × 590
        let piksel = try XCTUnwrap(Self.ornekKare(en: 1290, boy: 2796))
        let j = EkranJpeg()
        let (jpeg, en, boy) = try XCTUnwrap(j.yap(piksel, enUzun: 1280))
        XCTAssertEqual(en, 590)
        XCTAssertEqual(boy, 1280)
        let resim = try XCTUnwrap(UIImage(data: jpeg))
        XCTAssertEqual(Int((resim.size.width * resim.scale).rounded()), 590)
        XCTAssertEqual(Int((resim.size.height * resim.scale).rounded()), 1280)
        XCTAssertLessThan(jpeg.count, 600_000)
        let (_, en2, boy2) = try XCTUnwrap(j.yap(piksel, yon: .right, enUzun: 1280))
        XCTAssertEqual(en2, 1280)
        XCTAssertEqual(boy2, 590)
        let (_, en3, boy3) = try XCTUnwrap(j.yap(piksel, enUzun: 5000))  // küçültme yok
        XCTAssertEqual(en3, 1290)
        XCTAssertEqual(boy3, 2796)
        var sureler: [Double] = []
        for _ in 0..<10 {
            let t0 = CACurrentMediaTime()
            _ = j.yap(piksel, enUzun: 1280)
            sureler.append((CACurrentMediaTime() - t0) * 1000)
        }
        sureler.sort()
        print("SORU132-OLCUM jpeg \(jpeg.count) B; kare başına orta \(Int(sureler[5])) ms, en çok \(Int(sureler[9])) ms (simülatör)")
    }

    static func ornekKare(en: Int, boy: Int) -> CVPixelBuffer? {  // BGRA, IOSurface'li; yatay şeritler (yazı benzeri ince çizgiler)
        var p: CVPixelBuffer?
        let ayar = [kCVPixelBufferIOSurfacePropertiesKey as String: [String: Any]()] as CFDictionary
        guard CVPixelBufferCreate(kCFAllocatorDefault, en, boy, kCVPixelFormatType_32BGRA, ayar, &p) == kCVReturnSuccess, let b = p else { return nil }
        CVPixelBufferLockBaseAddress(b, [])
        defer { CVPixelBufferUnlockBaseAddress(b, []) }
        guard let taban = CVPixelBufferGetBaseAddress(b) else { return nil }
        let satir = CVPixelBufferGetBytesPerRow(b)
        for yy in 0..<boy {
            let deger: Int32 = (yy / 40) % 2 == 0 ? 0xF0 : (yy % 7 == 0 ? 0x10 : 0x80)
            memset(taban + yy * satir, deger, en * 4)
        }
        return b
    }
}

#if canImport(ScreenCaptureKit)
@available(iOS 27, *)
final class EkranYakalayiciTestleri: XCTestCase {  // yalnız cihaz derlemesinde derlenir (simülatör SDK'sında ScreenCaptureKit yok)
    func testBaslangicDurumu() {
        let y = EkranYakalayici()
        XCTAssertEqual(y.durum, .bos)
        y.durdur(neden: "web")  // sürmüyorken bir şey yapmaz
        XCTAssertEqual(y.durum, .bos)
    }
}
#endif

// Gerçek WKWebView (ekran dışı): yerelin callAsyncJavaScript'le verdiği base64 kare → BETİK → 'liveink-ekran' (Uint8Array) → web'in
// çözme yolu (createImageBitmap) ve WebKit'in tuval yolu (captureStream + requestFrame — ekran-kopru.js'in üreteçsiz yolu)
@MainActor
final class EkranKareOlayTestleri: XCTestCase {
    func testBase64KareOlayaVeTuvale() async throws {  // betik ekranVar: true ile kurulur (simülatörde de — yerel yakalama gerekmez)
        let web = Self.gorunum(betik: Kopru.betik(denemeModu: false, ekranVar: true))
        web.loadHTMLString("<!doctype html><title>t</title><p>t</p>", baseURL: URL(string: "https://\(EA)/ekran-paylas-testi"))
        try await bekle("sayfa") { !web.isLoading }
        let jpeg = try XCTUnwrap(UIGraphicsImageRenderer(size: CGSize(width: 4, height: 2), format: Self.birOlcek()).image { c in
            UIColor.red.setFill()
            c.fill(CGRect(x: 0, y: 0, width: 4, height: 2))
        }.jpegData(compressionQuality: 0.9))
        var toplam: UInt32 = 0
        for x in jpeg { toplam = toplam &* 31 &+ UInt32(x) }
        _ = try await web.callAsyncJavaScript("window.__olay = null; window.addEventListener('liveink-ekran', function (e) { window.__olay = e.detail; }); return true;", contentWorld: .page)
        let gitti = try await web.callAsyncJavaScript("return window.__liveinkEkranKare(b, en, boy, s, z);",
                                                      arguments: ["b": jpeg.base64EncodedString(), "en": 4, "boy": 2, "s": 7, "z": 123.5], contentWorld: .page) as? Bool
        XCTAssertEqual(gitti, true)
        let metin = try await web.callAsyncJavaScript("""
            const d = window.__olay; if (!d) return null;
            let t = 0; for (const x of d.veri) t = (Math.imul(t, 31) + x) >>> 0;
            const bmp = await createImageBitmap(new Blob([d.veri], { type: 'image/jpeg' }));
            return JSON.stringify({ olay: d.olay, tip: d.veri.constructor.name, boy: d.veri.length, toplam: t, en: d.en, yuk: d.boy, sira: d.sira, zaman: d.zaman, bEn: bmp.width, bBoy: bmp.height });
            """, contentWorld: .page) as? String
        let o = try XCTUnwrap(metin.flatMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any] })
        XCTAssertEqual(o["olay"] as? String, "kare")
        XCTAssertEqual(o["tip"] as? String, "Uint8Array")
        XCTAssertEqual((o["boy"] as? NSNumber)?.intValue, jpeg.count)
        XCTAssertEqual((o["toplam"] as? NSNumber)?.uint32Value, toplam)
        XCTAssertEqual((o["en"] as? NSNumber)?.intValue, 4)
        XCTAssertEqual((o["yuk"] as? NSNumber)?.intValue, 2)
        XCTAssertEqual((o["sira"] as? NSNumber)?.intValue, 7)
        XCTAssertEqual((o["zaman"] as? NSNumber)?.doubleValue, 123.5)
        XCTAssertEqual((o["bEn"] as? NSNumber)?.intValue, 4)
        XCTAssertEqual((o["bBoy"] as? NSNumber)?.intValue, 2)
        let tuval = try await web.callAsyncJavaScript("""
            const c = document.createElement('canvas'); c.width = 2; c.height = 2;
            const g = c.getContext('2d', { alpha: false });
            const iz = c.captureStream(0).getVideoTracks()[0];
            const bmp = await createImageBitmap(new Blob([window.__olay.veri], { type: 'image/jpeg' }));
            if (c.width !== bmp.width || c.height !== bmp.height) { c.width = bmp.width; c.height = bmp.height; }
            g.drawImage(bmp, 0, 0);
            const istek = typeof iz.requestFrame === 'function';
            if (istek) iz.requestFrame();
            const p = g.getImageData(1, 1, 1, 1).data;
            return JSON.stringify({ durum: iz.readyState, tur: iz.kind, istek: istek, kirmizi: p[0] > 200 && p[1] < 60, gdm: typeof (navigator.mediaDevices && navigator.mediaDevices.getDisplayMedia) });
            """, contentWorld: .page) as? String
        let t = try XCTUnwrap(tuval.flatMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any] })
        XCTAssertEqual(t["durum"] as? String, "live")
        XCTAssertEqual(t["tur"] as? String, "video")
        XCTAssertEqual(t["istek"] as? Bool, true)
        XCTAssertEqual(t["kirmizi"] as? Bool, true)
        XCTAssertEqual(t["gdm"] as? String, "undefined")  // WebKit'in kendi getDisplayMedia'sı yok / kaldırıldı → ekran-kopru.js köprüyü kurar
        print("SORU132-OLCUM kare olayı + tuval yolu: \(metin ?? "") \(tuval ?? "")")
    }

    func testWebKitOrtami() async throws {  // yalnız bilgi (BETİKSİZ): iOS'un WKWebView'inde getDisplayMedia / üreteç / tuval / base64
        let web = Self.gorunum(betik: nil)
        web.loadHTMLString("<!doctype html><title>t</title><p>t</p>", baseURL: URL(string: "https://\(EA)/ekran-ortam-testi"))
        try await bekle("sayfa") { !web.isLoading }
        let ortam = try await web.callAsyncJavaScript("""
            return JSON.stringify({ gdm: typeof (navigator.mediaDevices && navigator.mediaDevices.getDisplayMedia),
              uretec: typeof window.MediaStreamTrackGenerator, vtg: typeof window.VideoTrackGenerator, videoFrame: typeof window.VideoFrame,
              audioData: typeof window.AudioData, tuval: typeof HTMLCanvasElement.prototype.captureStream,
              istek: typeof (window.CanvasCaptureMediaStreamTrack && CanvasCaptureMediaStreamTrack.prototype.requestFrame),
              fromBase64: typeof Uint8Array.fromBase64, cib: typeof window.createImageBitmap, ua: navigator.userAgent });
            """, contentWorld: .page) as? String
        XCTAssertNotNil(ortam)
        print("SORU132-OLCUM WKWebView ortamı: \(ortam ?? "?")")
    }

    static func gorunum(betik: String?) -> WKWebView {
        let ayar = WKWebViewConfiguration()
        ayar.allowsInlineMediaPlayback = true
        ayar.mediaTypesRequiringUserActionForPlayback = []
        if let betik = betik {
            ayar.userContentController.addScriptMessageHandler(Kopru(), contentWorld: .page, name: Kopru.ad)
            ayar.userContentController.addUserScript(WKUserScript(source: betik, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        }
        return WKWebView(frame: CGRect(x: 0, y: 0, width: 320, height: 480), configuration: ayar)
    }

    static func birOlcek() -> UIGraphicsImageRendererFormat {
        let f = UIGraphicsImageRendererFormat()
        f.scale = 1
        f.opaque = true
        return f
    }

    private func bekle(_ ne: String, _ kosul: () -> Bool) async throws {
        for _ in 0..<100 {
            if kosul() { return }
            try await Task.sleep(nanoseconds: 50_000_000)
        }
        XCTFail("beklenen gelmedi: \(ne)")
    }
}
