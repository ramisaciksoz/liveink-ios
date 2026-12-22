import Foundation

enum Yonlendirme: Equatable {
    case icerde
    case disarida(URL)
    case googleDevri
    case appleDevri
    case engelle
}

enum YonlendirmeKarari {
    static let disaridaAcilanSemalar: Set<String> = ["mailto", "tel", "sms", "facetime", "facetime-audio", "itms-apps", "maps"]
    static let icerdeKalanSemalar: Set<String> = ["about", "blob", "data", "javascript"]

    static func karar(url: URL?, anaCerceve: Bool, yeniPencere: Bool) -> Yonlendirme {
        guard let url = url, let sema = url.scheme?.lowercased() else { return .engelle }
        if sema == "http" || sema == "https" {
            if yeniPencere { return .disarida(url) }
            if Ayarlar.bizimMi(url) {
                if anaCerceve && googleIstegiMi(url) { return .googleDevri }
                if anaCerceve && appleIstegiMi(url) { return .appleDevri }
                return .icerde
            }
            return anaCerceve ? .disarida(url) : .icerde
        }
        if icerdeKalanSemalar.contains(sema) { return yeniPencere ? .engelle : .icerde }
        if disaridaAcilanSemalar.contains(sema) { return .disarida(url) }
        return .engelle
    }

    static func appleIstegiMi(_ url: URL) -> Bool {
        Ayarlar.bizimMi(url) && url.path == "/api/apple"
    }

    static func googleIstegiMi(_ url: URL) -> Bool {
        guard Ayarlar.bizimMi(url), url.path == "/api/google" else { return false }
        let ogeler = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        return !ogeler.contains { $0.name == "uygulama" && $0.value == "1" }
    }
}
