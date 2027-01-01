import CoreImage
import CoreImage.CIFilterBuiltins
import CoreMedia
import CoreVideo
import Foundation
import ImageIO
import QuartzCore
import ScreenCaptureKit

// SORU132 (Hat EP2): iPhone / iPad'de ekran paylaşma — iOS 27+ ScreenCaptureKit, uygulamanın KENDİ sürecinde (yayın eklentisi,
// App Group, yerel WebRTC YOK). Akış: sistemin seçici penceresi (SCContentSharingPicker — tüm ekran; mikrofon / kamera düğmesi kapalı,
// konuşma bugünkü WebRTC aramasından gider) → seçilen süzgeçle SCStream (.screen) → her kare: CVPixelBuffer → (Lanczos ile küçült) → JPEG.
// iOS SDK'sında minimumFrameInterval / queueDepth YOK (Apple forumu 848296) → kare hızı burada sınırlanır; ekran durgunken sistem kare
// vermez → son kare saniyede bir yeniden verilir (yeni izleyiciye ilk kare — Android'deki gibi). Arkada sürmesi için Info.plist ›
// UIBackgroundModes ← screen-capture (yoksa akış -3824 missingBackgroundMode ile biter — Apple forumu 840821).
// Bu dosya uygulamanın başka türlerine BAĞLI DEĞİL (araclar/ekran-sdk-yokla.sh tek başına tür denetimi yapar); köprü EkranPaylas.swift'te.
@available(iOS 27, *)
final class EkranYakalayici: NSObject {
    struct Kare {
        let jpeg: Data
        let en: Int
        let boy: Int
        let sira: UInt32
        let zaman: Double  // yakalandığı an, ms (Date.now() eşi)
    }

    enum Durum: String {
        case bos, seciliyor, basliyor, suruyor
    }

    // kod sayıları SCStreamError.Code'dan (adları iOS / macOS SDK'larında değişebildiği için sayıyla)
    static let kullaniciDurdurdu = -3817  // userStopped — iOS'un kırmızı göstergesi / Denetim Merkezi
    static let sistemDurdurdu = -3821  // systemStoppedStream
    static let arkaPlanKipiYok = -3824  // missingBackgroundMode (Info.plist › UIBackgroundModes ← screen-capture)

    var kareGeldi: ((Kare) -> Void)?  // yakalama kuyruğunda
    var basladi: ((Int, Int) -> Void)?  // ana iş parçacığında: beklenen en, boy
    var basarisiz: ((String) -> Void)?  // ana iş parçacığında: 'reddedildi' | 'desteklenmiyor' | 'hata' | 'zaman aşımı'
    var bitti: ((String) -> Void)?  // ana iş parçacığında: 'sistem' | 'hata' | verilen neden

    private(set) var durum: Durum = .bos
    private let kuyruk = DispatchQueue(label: "liveink.ekran.yakalama", qos: .userInitiated)
    private let ci = CIContext(options: [.cacheIntermediates: false])
    private let renkUzayi = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
    private var akis: SCStream?
    private var aralik: CFTimeInterval = 0.125
    private var enUzun = 1280
    private var beklenen = CGSize(width: 0, height: 0)
    private var zamanAsimi: DispatchWorkItem?
    // yakalama kuyruğunda kullanılanlar
    private var sonGonderim: CFTimeInterval = 0
    private var sonKare: Kare?
    private var sira: UInt32 = 0
    private var tazeleyici: DispatchSourceTimer?
    private(set) var sayac = (gelen: 0, gonderilen: 0, atlanan: 0, hata: 0)

    static let zamanAsimiSn: TimeInterval = 180  // seçici pencerede uzun durulabilir (Android'deki gibi)
    static let jpegKalitesi: CGFloat = 0.75

    static func uzunKenar(istenen: Int, ipad: Bool) -> Int {  // telefonda 1280, tablette 1600 (Android'le aynı); web daha azını isterse o
        let varsayilan = ipad ? 1600 : 1280
        return istenen > 0 ? min(istenen, varsayilan) : varsayilan
    }

    static func kucukBoyut(en: Int, boy: Int, enUzun: Int) -> (Int, Int) {  // oran korunur; küçükse dokunulmaz; çift sayı (JPEG / görüntü kodlayıcıları sever)
        guard en > 0, boy > 0, enUzun > 1, max(en, boy) > enUzun else { return (en, boy) }
        if en >= boy { return (enUzun & ~1, max(2, (boy * enUzun / en) & ~1)) }
        return (max(2, (en * enUzun / boy) & ~1), enUzun & ~1)
    }

    static func neden(hataKodu: Int) -> String {
        switch hataKodu {
        case kullaniciDurdurdu, sistemDurdurdu, arkaPlanKipiYok: return "sistem"
        default: return "hata"
        }
    }

    var seciciVar: Bool { SCContentSharingPicker.shared.isAvailable }

    // ana iş parçacığında çağrılır
    func baslat(kareHizi: Int, enUzun uzun: Int, ekran: CGSize, ipad: Bool) {
        guard durum == .bos else {
            basarisiz?("suruyor")
            return
        }
        aralik = 1.0 / CFTimeInterval(max(1, min(15, kareHizi)))
        enUzun = Self.uzunKenar(istenen: uzun, ipad: ipad)
        let (en, boy) = Self.kucukBoyut(en: Int(ekran.width), boy: Int(ekran.height), enUzun: enUzun)
        beklenen = CGSize(width: en, height: boy)
        let secici = SCContentSharingPicker.shared
        guard secici.isAvailable else {
            basarisiz?("desteklenmiyor")
            return
        }
        durum = .seciliyor
        var ayar = SCContentSharingPickerConfiguration()
        ayar.showsMicrophoneControl = false  // konuşma bugünkü WebRTC aramasından gider (Android'de de öyle)
        ayar.showsCameraControl = false
        secici.defaultConfiguration = ayar
        secici.add(self)
        secici.isActive = true
        let is_ = DispatchWorkItem { [weak self] in self?.secimBitti(hata: "zaman aşımı") }
        zamanAsimi = is_
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.zamanAsimiSn, execute: is_)
        secici.present()
    }

    // ana iş parçacığında çağrılır; neden yalnız kayıt için (bitti'ye verilir)
    func durdur(neden: String) {
        switch durum {
        case .bos:
            return
        case .seciliyor, .basliyor:
            secimBitti(hata: "iptal")
            if let a = akis { akis = nil; a.stopCapture { _ in } }
        case .suruyor:
            kapat(neden: neden)
        }
    }

    private func secimBitti(hata: String) {  // seçim / başlatma başarısız ya da vazgeçildi
        guard durum == .seciliyor || durum == .basliyor else { return }
        zamanAsimi?.cancel()
        zamanAsimi = nil
        durum = .bos
        seciciyiBirak()
        basarisiz?(hata)
    }

    private func seciciyiBirak() {
        let secici = SCContentSharingPicker.shared
        secici.remove(self)
        secici.isActive = false
    }

    private func akisiKur(_ suzgec: SCContentFilter) {
        guard durum == .seciliyor else { return }
        durum = .basliyor
        let ayar = SCStreamConfiguration()
        let yeni = SCStream(filter: suzgec, configuration: ayar, delegate: self)
        do {
            try yeni.addStreamOutput(self, type: .screen, sampleHandlerQueue: kuyruk)
        } catch {
            secimBitti(hata: "hata")
            return
        }
        akis = yeni
        yeni.startCapture { [weak self] hata in
            DispatchQueue.main.async {
                guard let self = self, self.akis === yeni else { return }
                if hata != nil {
                    self.akis = nil
                    self.secimBitti(hata: "hata")
                    return
                }
                guard self.durum == .basliyor else { return }
                self.zamanAsimi?.cancel()
                self.zamanAsimi = nil
                self.durum = .suruyor
                self.kuyruk.async { self.tazeleyiciyiKur() }
                self.basladi?(Int(self.beklenen.width), Int(self.beklenen.height))
            }
        }
    }

    private func kapat(neden: String) {  // ana iş parçacığında
        guard durum == .suruyor else { return }
        durum = .bos
        let a = akis
        akis = nil
        a?.stopCapture { _ in }
        seciciyiBirak()
        kuyruk.async {
            self.tazeleyici?.cancel()
            self.tazeleyici = nil
            self.sonKare = nil
        }
        bitti?(neden)
    }

    // ---- yakalama kuyruğunda ----
    private func tazeleyiciyiKur() {
        tazeleyici?.cancel()
        let t = DispatchSource.makeTimerSource(queue: kuyruk)
        t.schedule(deadline: .now() + 1, repeating: 1, leeway: .milliseconds(100))
        t.setEventHandler { [weak self] in
            guard let self = self, let k = self.sonKare, CACurrentMediaTime() - self.sonGonderim >= 0.95 else { return }
            self.gonder(jpeg: k.jpeg, en: k.en, boy: k.boy, zaman: Date().timeIntervalSince1970 * 1000)  // ekran durgun: son kare yeniden
        }
        tazeleyici = t
        t.resume()
    }

    private func gonder(jpeg: Data, en: Int, boy: Int, zaman: Double) {
        sira &+= 1
        let k = Kare(jpeg: jpeg, en: en, boy: boy, sira: sira, zaman: zaman)
        sonKare = k
        sonGonderim = CACurrentMediaTime()
        sayac.gonderilen += 1
        kareGeldi?(k)
    }

    private func isle(_ ornek: CMSampleBuffer) {
        guard ornek.isValid else { return }
        if let ekler = CMSampleBufferGetSampleAttachmentsArray(ornek, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]],
           let ham = ekler.first?[.status] as? Int, let kareDurumu = SCFrameStatus(rawValue: ham), kareDurumu != .complete {
            return  // boşta / boş kare: görüntü yok (durgun ekranda tazeleyici son kareyi verir)
        }
        guard let piksel = CMSampleBufferGetImageBuffer(ornek) else { return }
        var yon = CGImagePropertyOrientation.up  // iOS 27: kare cihazın doğal yönünde gelir, yönü ekte (SCStreamFrameInfo.videoOrientation — CGImagePropertyOrientation)
        if let ekler = CMSampleBufferGetSampleAttachmentsArray(ornek, createIfNecessary: false) as? [[SCStreamFrameInfo: Any]],
           let ham = (ekler.first?[.videoOrientation] as? NSNumber)?.uint32Value, let y = CGImagePropertyOrientation(rawValue: ham) {
            yon = y
        }
        sayac.gelen += 1
        let simdi = CACurrentMediaTime()
        guard simdi - sonGonderim >= aralik * 0.9 else {
            sayac.atlanan += 1
            return
        }
        let zaman = Self.yakalamaZamani(ornek)
        guard let (jpeg, en, boy) = jpegYap(piksel, yon: yon, enUzun: enUzun) else {
            sayac.hata += 1
            return
        }
        gonder(jpeg: jpeg, en: en, boy: boy, zaman: zaman)
    }

    static func yakalamaZamani(_ ornek: CMSampleBuffer) -> Double {  // örneğin sunum zamanı (ana saat) → duvar saati, ms
        let duvar = Date().timeIntervalSince1970 * 1000
        let pts = CMSampleBufferGetPresentationTimeStamp(ornek)
        guard pts.isValid, pts.isNumeric else { return duvar }
        let fark = CMTimeGetSeconds(CMTimeSubtract(CMClockGetTime(CMClockGetHostTimeClock()), pts))
        guard fark.isFinite, fark >= 0, fark < 2 else { return duvar }
        return duvar - fark * 1000
    }

    func jpegYap(_ piksel: CVPixelBuffer, yon: CGImagePropertyOrientation = .up, enUzun uzun: Int) -> (Data, Int, Int)? {  // yakalama kuyruğunda (birim testi de çağırır)
        var resim = CIImage(cvPixelBuffer: piksel)
        if yon != .up { resim = resim.oriented(yon) }  // izleyen doğru yönde görsün (yatay tutulan telefon / tablet)
        let kok = resim.extent
        resim = resim.transformed(by: CGAffineTransform(translationX: -kok.origin.x, y: -kok.origin.y))
        let en = Int(kok.width.rounded()), boy = Int(kok.height.rounded())
        guard en > 0, boy > 0 else { return nil }
        let (hEn, hBoy) = Self.kucukBoyut(en: en, boy: boy, enUzun: uzun)
        if hEn != en || hBoy != boy {
            let f = CIFilter.lanczosScaleTransform()  // yazı keskin kalsın (doğrusal küçültme harfleri bulandırır)
            f.inputImage = resim
            f.scale = Float(Double(hBoy) / Double(boy))
            f.aspectRatio = Float((Double(hEn) / Double(en)) / (Double(hBoy) / Double(boy)))
            guard let cikti = f.outputImage else { return nil }
            let e = cikti.extent
            resim = cikti.transformed(by: CGAffineTransform(translationX: -e.origin.x, y: -e.origin.y))
                .cropped(to: CGRect(x: 0, y: 0, width: CGFloat(hEn), height: CGFloat(hBoy)))
        }
        let secenek: [CIImageRepresentationOption: Any] = [kCGImageDestinationLossyCompressionQuality as CIImageRepresentationOption: Self.jpegKalitesi]
        guard let veri = ci.jpegRepresentation(of: resim, colorSpace: renkUzayi, options: secenek) else { return nil }
        return (veri, hEn, hBoy)
    }
}

@available(iOS 27, *)
extension EkranYakalayici: SCContentSharingPickerObserver {
    func contentSharingPicker(_ picker: SCContentSharingPicker, didCancelFor stream: SCStream?) {
        DispatchQueue.main.async { [weak self] in self?.secimBitti(hata: "reddedildi") }
    }

    func contentSharingPicker(_ picker: SCContentSharingPicker, didUpdateWith filter: SCContentFilter, for stream: SCStream?) {
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            if let s = stream, let a = self.akis, s === a { return }  // süren akışın içeriği: iOS'ta updateContentFilter YOK (SDK) — paylaşım olduğu gibi sürer
            self.akisiKur(filter)
        }
    }

    func contentSharingPickerStartDidFailWithError(_ error: Error) {
        DispatchQueue.main.async { [weak self] in self?.secimBitti(hata: "hata") }
    }
}

@available(iOS 27, *)
extension EkranYakalayici: SCStreamDelegate {
    func stream(_ stream: SCStream, didStopWithError error: Error) {
        let kod = (error as NSError).code
        DispatchQueue.main.async { [weak self] in
            guard let self = self, self.akis === stream else { return }
            if self.durum == .suruyor {
                self.kapat(neden: Self.neden(hataKodu: kod))
            } else {
                self.akis = nil
                self.secimBitti(hata: "hata")
            }
        }
    }
}

@available(iOS 27, *)
extension EkranYakalayici: SCStreamOutput {
    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .screen else { return }
        isle(sampleBuffer)
    }
}
