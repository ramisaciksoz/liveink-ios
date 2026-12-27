import AVFoundation
import Network

// Yerel ses (S257): sayfanın LiveInkUygulama.yerelSes çağrılarını oturuma bağlar; olayları 'liveink-yerel-ses' olarak geri verir.

enum AgTuru {
    private static let izleyici: NWPathMonitor = {
        let m = NWPathMonitor()
        m.start(queue: DispatchQueue(label: "liveink.yerelses.ag"))
        return m
    }()

    static func baslat() { _ = izleyici }

    static func simdiki() -> String {
        let yol = izleyici.currentPath
        if yol.usesInterfaceType(.wifi) || yol.usesInterfaceType(.wiredEthernet) { return "wifi" }
        if yol.usesInterfaceType(.cellular) { return "hucresel" }
        return "bilinmiyor"
    }
}

enum Mikrofon {
    static func izin(_ tamam: @escaping (Bool) -> Void) {
        if #available(iOS 17.0, *) {
            switch AVAudioApplication.shared.recordPermission {
            case .granted: tamam(true)
            case .denied: tamam(false)
            default: AVAudioApplication.requestRecordPermission { tamam($0) }
            }
        } else {
            let oturum = AVAudioSession.sharedInstance()
            switch oturum.recordPermission {
            case .granted: tamam(true)
            case .denied: tamam(false)
            default: oturum.requestRecordPermission { tamam($0) }
            }
        }
    }
}

final class YerelSesYoneticisi {
    var olayGonder: (([String: Any]) -> Void)?  // ana iş parçacığında
    private let sesUcuYap: () -> SesUcu
    private var oturum: YerelSesOturumu?
    private let kuyruk = DispatchQueue(label: "liveink.yerelses.yonetici")

    init(sesUcuYap: @escaping () -> SesUcu = { AVSesUcu() }) {
        self.sesUcuYap = sesUcuYap
        AgTuru.baslat()
    }

    func islem(_ g: [String: Any], _ cevap: @escaping ([String: Any]) -> Void) {
        let ana: ([String: Any]) -> Void = { d in DispatchQueue.main.async { cevap(d) } }
        switch g["islem"] as? String ?? "" {
        case "durum":
            durum(ana)
        case "hazirla":
            kuyruk.async { self.hazirla(g, ana) }
        case "baglan":
            kuyruk.async { self.baglan(g, ana) }
        case "ayar":
            kuyruk.async {
                guard let o = self.oturum else { return ana(["ok": false, "sebep": "hazirla-yok"]) }
                o.ayarla(g)
                ana(["ok": true])
            }
        case "kapat":
            kuyruk.async {
                self.kapat()
                ana(["ok": true])
            }
        default:
            ana(["ok": false, "sebep": "bilinmeyen-islem"])
        }
    }

    func sayfaDegisti() {  // sayfa yenilendi / başka sayfaya geçildi: açık düet kapanır
        kuyruk.async { if self.oturum != nil { self.kapat() } }
    }

    private func durum(_ cevap: @escaping ([String: Any]) -> Void) {
        Mikrofon.izin { izin in
            guard izin else { return cevap(["ok": false, "sebep": "mikrofon-izni-yok"]) }
            let b = AVSesUcu.oturumBilgisi()
            cevap([
                "ok": true,
                "protokol": 1,
                "kodekler": ["opus", "pcm16"],
                "ag": AgTuru.simdiki(),
                "ornekleme": b.ornekleme,
                "tamponMs": (b.tamponMs * 10).rounded() / 10,
                "girisGecikmeMs": ((b.girisMs + b.tamponMs) * 10).rounded() / 10,
                "cikisGecikmeMs": ((b.cikisMs + b.tamponMs) * 10).rounded() / 10,
                "aramaIleBirlikte": NSNull(),  // ilk cihaz ölçümünde belli olacak
            ])
        }
    }

    private func hazirla(_ g: [String: Any], _ cevap: @escaping ([String: Any]) -> Void) {
        kapat()
        do {
            let yeni = try YerelSesOturumu(ses: sesUcuYap())
            yeni.olay = { [weak self, weak yeni] d in
                self?.kuyruk.async { [weak self] in
                    guard let self = self, let yeni = yeni, self.oturum === yeni else { return }  // kapatılan ya da yerine yenisi gelen oturumun olayı sayfaya gitmez
                    DispatchQueue.main.async { self.olayGonder?(d) }
                }
            }
            oturum = yeni
            let stun = (g["stun"] as? [Any])?.compactMap { $0 as? String } ?? []
            yeni.hazirla(stun: stun, yerelAdresler: UdpAdres.arayuzAdresleri(), tamam: cevap)
        } catch {
            cevap(["ok": false, "sebep": "soket"])
        }
    }

    private func baglan(_ g: [String: Any], _ cevap: @escaping ([String: Any]) -> Void) {
        guard let o = oturum else { return cevap(["ok": false, "sebep": "hazirla-yok"]) }
        o.baglan(g, tamam: cevap)
    }

    private func kapat() {
        guard let o = oturum else { return }
        oturum = nil
        o.kapat()
    }
}
