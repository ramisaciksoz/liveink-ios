import Foundation
import UIKit

enum Sunucu: String {
    case canli
    case deneme

    var adres: URL {
        var parca = URLComponents()
        parca.scheme = "https"
        parca.host = Ayarlar.alanAdi
        parca.port = self == .deneme ? Ayarlar.denemePortu : nil
        parca.path = "/"
        guard let adres = parca.url else { preconditionFailure("Sunucu adresi kurulamadı") }
        return adres
    }

    var gorunenAd: String {
        switch self {
        case .canli: return Metin.sec(tr: "Canlı sunucu", en: "Live server")
        case .deneme: return Metin.sec(tr: "Deneme sunucusu", en: "Test server")
        }
    }
}

enum Ayarlar {
    static let alanAdi = bilgi("LiveinkAlanAdi").lowercased()  // project.yml › LIVEINK_ALAN_ADI
    static let denemePortu: Int = {
        guard let port = Int(bilgi("LiveinkDenemePortu")) else { preconditionFailure("LiveinkDenemePortu sayı değil") }
        return port
    }()
    static let bizimAdlar: Set<String> = {
        let liste = Bundle.main.object(forInfoDictionaryKey: "WKAppBoundDomains") as? [String] ?? []
        return Set(liste.map { $0.lowercased() }.filter { !$0.isEmpty && !$0.contains("$(") }).union([alanAdi])
    }()  // Info.plist › WKAppBoundDomains: ana ad, www ve geçiş bitene dek eski ad
    static let kimlik = Bundle.main.bundleIdentifier ?? "Liveink"  // project.yml › LIVEINK_KIMLIK
    static let kisayolDeneme = kimlik + ".deneme"
    static let kisayolCanli = kimlik + ".canli"
    static let geriDonusSemasi = "liveink"
    static let lacivert = UIColor(red: 15 / 255, green: 27 / 255, blue: 51 / 255, alpha: 1)
    static let kirmizi = UIColor(red: 1, green: 59 / 255, blue: 92 / 255, alpha: 1)

    static var surum: String {
        let kisa = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
        let derleme = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "0"
        return "\(kisa).\(derleme)"
    }

    static var kullaniciAraciEki: String { "LiveInkUygulama/\(surum) (ios)" }

    static var incelenebilir: Bool { evet("LiveinkIncelenebilir") }
    static var denemeKisayolu: Bool { evet("LiveinkDenemeKisayolu") }  // mağaza derlemesinde kapalı (TestFlight'ta açık)

    private static func evet(_ anahtar: String) -> Bool {
        let deger = Bundle.main.object(forInfoDictionaryKey: anahtar) as? String ?? "NO"
        return ["YES", "1", "TRUE"].contains(deger.uppercased())
    }

    private static func bilgi(_ anahtar: String) -> String {
        guard let deger = Bundle.main.object(forInfoDictionaryKey: anahtar) as? String, !deger.isEmpty, !deger.contains("$(") else {
            preconditionFailure("Info.plist'te \(anahtar) yok; project.yml'e bak")
        }
        return deger
    }

    static func bizimMi(_ url: URL?) -> Bool {
        guard let host = url?.host else { return false }
        return bizimAd(host)
    }

    static func bizimAd(_ host: String) -> Bool { bizimAdlar.contains(host.lowercased()) }

    static func koken(_ url: URL) -> URL {
        var parca = URLComponents()
        parca.scheme = url.scheme
        parca.host = url.host
        parca.port = url.port
        parca.path = "/"
        return parca.url ?? Sunucu.canli.adres
    }
}

enum Metin {
    static var turkceMi: Bool {
        (Locale.preferredLanguages.first ?? "tr").lowercased().hasPrefix("tr")
    }

    static func sec(tr: String, en: String) -> String { turkceMi ? tr : en }
}

extension UIColor {
    var parlaklik: CGFloat {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        guard getRed(&r, green: &g, blue: &b, alpha: &a) else { return 0 }
        return 0.2126 * r + 0.7152 * g + 0.0722 * b
    }
}
