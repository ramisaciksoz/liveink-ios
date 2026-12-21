import Foundation
import UIKit

enum Sunucu: String {
    case canli
    case deneme

    var adres: URL {
        switch self {
        case .canli: return URL(string: "https://liveink.duckdns.org/")!
        case .deneme: return URL(string: "https://liveink.duckdns.org:4443/")!
        }
    }

    var gorunenAd: String {
        switch self {
        case .canli: return Metin.sec(tr: "Canlı sunucu", en: "Live server")
        case .deneme: return Metin.sec(tr: "Deneme sunucusu", en: "Test server")
        }
    }
}

enum Ayarlar {
    static let alanAdi = "liveink.duckdns.org"
    static let kisayolDeneme = "com.liveink.app.deneme"
    static let kisayolCanli = "com.liveink.app.canli"
    static let geriDonusSemasi = "liveink"
    static let lacivert = UIColor(red: 15 / 255, green: 27 / 255, blue: 51 / 255, alpha: 1)
    static let kirmizi = UIColor(red: 1, green: 59 / 255, blue: 92 / 255, alpha: 1)

    static var surum: String {
        let kisa = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
        let derleme = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "0"
        return "\(kisa).\(derleme)"
    }

    static var kullaniciAraciEki: String { "LiveInkUygulama/\(surum) (ios)" }

    static var incelenebilir: Bool {
        let deger = Bundle.main.object(forInfoDictionaryKey: "LiveinkIncelenebilir") as? String ?? "NO"
        return ["YES", "1", "TRUE"].contains(deger.uppercased())
    }

    static func bizimMi(_ url: URL?) -> Bool {
        guard let host = url?.host?.lowercased() else { return false }
        return host == alanAdi
    }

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
