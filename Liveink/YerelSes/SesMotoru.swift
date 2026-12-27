import AVFoundation
import YerelSesC

// Yerel ses (S257): mikrofon → giriş halkası, alıcı → hoparlör / kulaklık. Kısa G/Ç tamponlu AVAudioEngine; ses iş parçacığı kilitsiz C halkalarıyla çalışır.

struct SesBilgisi {
    var ornekleme: Double = 48000
    var tamponMs: Double = 0
    var girisMs: Double = 0
    var cikisMs: Double = 0
    var rtOrnek: UInt32 = 256
}

enum SesHatasi: Error {
    case ornekleme(Double)
    case baslamadi
}

protocol SesUcu: AnyObject {
    var kesildi: (() -> Void)? { get set }  // ses donanımı geri gelmedi (yol değişti, kesinti): oturum kapanır
    func baslat(giris: OpaquePointer, alici: OpaquePointer, ayar: UnsafeMutablePointer<ys_ayar>) throws -> SesBilgisi
    func durdur()
    func bilgi() -> SesBilgisi
}

final class AVSesUcu: SesUcu {
    var kesildi: (() -> Void)?
    private let sira = DispatchQueue(label: "liveink.yerelses.ses")  // motor yalnız bu sırada değişir
    private var motor: AVAudioEngine?
    private var lavabo: AVAudioSinkNode?
    private var izlemeHalkasi: OpaquePointer?
    private var gecici: UnsafeMutablePointer<Float>?
    private var gozlemciler: [NSObjectProtocol] = []

    static func oturumBilgisi() -> SesBilgisi {
        let o = AVAudioSession.sharedInstance()
        let rt = UInt32(max(32, min(4096, (o.ioBufferDuration * o.sampleRate).rounded())))
        return SesBilgisi(ornekleme: o.sampleRate, tamponMs: o.ioBufferDuration * 1000, girisMs: o.inputLatency * 1000, cikisMs: o.outputLatency * 1000, rtOrnek: rt)
    }

    func bilgi() -> SesBilgisi { AVSesUcu.oturumBilgisi() }

    func baslat(giris: OpaquePointer, alici: OpaquePointer, ayar: UnsafeMutablePointer<ys_ayar>) throws -> SesBilgisi {
        try sira.sync { try baslatIc(giris: giris, alici: alici, ayar: ayar) }
    }

    func durdur() {
        sira.sync { durdurIc() }
    }

    deinit { durdurIc() }  // başka başvuru kalmadı: sıraya gerek yok

    private func baslatIc(giris: OpaquePointer, alici: OpaquePointer, ayar: UnsafeMutablePointer<ys_ayar>) throws -> SesBilgisi {
        durdurIc()
        let oturum = AVAudioSession.sharedInstance()
        if oturum.category != .playAndRecord {  // aramada WebKit zaten playAndRecord kurmuştur; kipine dokunma
            try oturum.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .allowBluetoothA2DP])
        }
        try? oturum.setPreferredSampleRate(48000)
        try? oturum.setPreferredIOBufferDuration(0.0025)
        try oturum.setActive(true)

        let motor = AVAudioEngine()
        let girisBicimi = motor.inputNode.inputFormat(forBus: 0)
        guard girisBicimi.sampleRate == 48000 else { throw SesHatasi.ornekleme(girisBicimi.sampleRate) }
        guard let tekKanal = AVAudioFormat(standardFormatWithSampleRate: 48000, channels: 1) else { throw SesHatasi.baslamadi }

        let izleme: OpaquePointer = ys_halka_kur(8192)
        let ara = UnsafeMutablePointer<Float>.allocate(capacity: 4096)
        ara.initialize(repeating: 0, count: 4096)
        izlemeHalkasi = izleme
        gecici = ara

        let lavabo = AVAudioSinkNode { _, sayi, liste -> OSStatus in  // ses iş parçacığı: yalnız C halkaları
            let bl = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: liste))
            guard let ilk = bl.first, let veri = ilk.mData?.assumingMemoryBound(to: Float.self) else { return noErr }
            _ = ys_halka_yaz(giris, veri, sayi)
            if ayar.pointee.izleme != 0 { _ = ys_halka_yaz(izleme, veri, sayi) }
            return noErr
        }
        let kaynak = AVAudioSourceNode(format: tekKanal) { _, _, sayi, liste -> OSStatus in
            let bl = UnsafeMutableAudioBufferListPointer(liste)
            guard let ilk = bl.first, let veri = ilk.mData?.assumingMemoryBound(to: Float.self) else { return noErr }
            let n = Int(sayi)
            _ = ys_alici_cal(alici, veri, sayi)
            let dinleme = ayar.pointee.dinleme
            if dinleme != 1 { for i in 0..<n { veri[i] *= dinleme } }
            if ayar.pointee.izleme != 0 {
                let m = Int(ys_halka_oku(izleme, ara, UInt32(min(n, 4096))))
                for i in 0..<m { veri[i] += ara[i] }
            } else {
                _ = ys_halka_at(izleme, ys_halka_dolu(izleme))
            }
            return noErr
        }
        motor.attach(lavabo)
        motor.attach(kaynak)
        motor.connect(motor.inputNode, to: lavabo, format: nil)
        motor.connect(kaynak, to: motor.mainMixerNode, format: tekKanal)
        motor.prepare()
        try motor.start()
        self.motor = motor
        self.lavabo = lavabo

        let merkez = NotificationCenter.default
        gozlemciler = [  // kulaklık takıldı / çıkarıldı, arama bitti: motoru yeniden kur; ses hizmeti sıfırlandı: kapat
            merkez.addObserver(forName: .AVAudioEngineConfigurationChange, object: motor, queue: nil) { [weak self] _ in
                self?.siradaYenidenBaslat()
            },
            merkez.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: nil) { [weak self] bildirim in
                let tur = (bildirim.userInfo?[AVAudioSessionInterruptionTypeKey] as? NSNumber)?.uintValue
                if tur == AVAudioSession.InterruptionType.ended.rawValue { self?.siradaYenidenBaslat() }
            },
            merkez.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification, object: nil, queue: nil) { [weak self] _ in
                self?.siradaVazgec()
            },
        ]
        return AVSesUcu.oturumBilgisi()
    }

    private func siradaYenidenBaslat() { sira.async { [weak self] in self?.yenidenBaslat() } }
    private func siradaVazgec() { sira.async { [weak self] in self?.vazgec() } }

    private func yenidenBaslat() {  // sira üstünde
        guard let motor = motor, let lavabo = lavabo, !motor.isRunning else { return }
        let bicim = motor.inputNode.inputFormat(forBus: 0)
        guard bicim.sampleRate == 48000, bicim.channelCount > 0 else { return vazgec() }
        motor.disconnectNodeInput(lavabo)
        motor.connect(motor.inputNode, to: lavabo, format: nil)
        motor.connect(motor.mainMixerNode, to: motor.outputNode, format: nil)
        motor.prepare()
        do {
            try AVAudioSession.sharedInstance().setActive(true)
            try motor.start()
        } catch {
            vazgec()
        }
    }

    private func vazgec() {  // sira üstünde
        guard motor != nil else { return }
        durdurIc()
        let bildir = kesildi
        DispatchQueue.global(qos: .userInitiated).async { bildir?() }  // oturum kapanırken durdur() bu sırayı bekler: ayrı iş parçacığından bildir
    }

    private func durdurIc() {
        for g in gozlemciler { NotificationCenter.default.removeObserver(g) }
        gozlemciler = []
        if let motor = motor {
            motor.stop()
            self.motor = nil
        }
        lavabo = nil
        if let h = izlemeHalkasi {
            ys_halka_birak(h)
            izlemeHalkasi = nil
        }
        if let g = gecici {
            g.deallocate()
            gecici = nil
        }
    }
}
