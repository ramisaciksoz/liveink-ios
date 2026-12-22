import AuthenticationServices
import CryptoKit
import Foundation
import Security
import UIKit

enum PKCE {
    static func dogrulayiciUret() -> String {
        var baytlar = [UInt8](repeating: 0, count: 32)
        let durum = SecRandomCopyBytes(kSecRandomDefault, baytlar.count, &baytlar)
        if durum != errSecSuccess {
            var uretec = SystemRandomNumberGenerator()
            baytlar = (0..<32).map { _ in UInt8.random(in: 0...255, using: &uretec) }
        }
        return base64url(Data(baytlar))
    }

    static func kanit(_ dogrula: String) -> String {
        base64url(Data(SHA256.hash(data: Data(dogrula.utf8))))
    }

    static func base64url(_ veri: Data) -> String {
        veri.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}

final class GoogleGiris: NSObject, ASWebAuthenticationPresentationContextProviding {
    enum Sonuc {
        case kod(String, dogrula: String, koken: URL)
        case hata(String)
        case vazgecildi
    }

    private var oturum: ASWebAuthenticationSession?
    private weak var pencere: UIWindow?

    static func baslangicAdresi(koken: URL, kanit: String) -> URL {
        var parca = URLComponents(url: koken.appendingPathComponent("api/google"), resolvingAgainstBaseURL: false)!
        parca.queryItems = [URLQueryItem(name: "uygulama", value: "1"), URLQueryItem(name: "kanit", value: kanit)]
        return parca.url!
    }

    static func girisAdresi(koken: URL, kod: String, dogrula: String) -> URL {
        var parca = URLComponents(url: koken.appendingPathComponent("api/uygulama/giris"), resolvingAgainstBaseURL: false)!
        parca.queryItems = [URLQueryItem(name: "kod", value: kod), URLQueryItem(name: "dogrula", value: dogrula)]
        return parca.url!
    }

    static func donusuCoz(_ donus: URL?) -> (kod: String?, hata: String?) {
        guard let donus = donus, donus.scheme?.lowercased() == Ayarlar.geriDonusSemasi,
              let parca = URLComponents(url: donus, resolvingAgainstBaseURL: false) else { return (nil, "donus-yok") }
        let ogeler = parca.queryItems ?? []
        if let kod = ogeler.first(where: { $0.name == "kod" })?.value, !kod.isEmpty { return (kod, nil) }
        return (nil, ogeler.first(where: { $0.name == "hata" })?.value ?? "bilinmiyor")
    }

    static func hataMetni(_ kod: String) -> String? {
        switch kod {
        case "iptal":
            return nil
        case "kurulu-degil":
            return Metin.sec(tr: "Google ile giriş bu sunucuda açık değil.", en: "Google sign-in is not available on this server.")
        case "dogrulanamadi":
            return Metin.sec(tr: "Google girişi doğrulanamadı. Yeniden dene.", en: "Google sign-in could not be verified. Please try again.")
        case "tamamlanamadi":
            return Metin.sec(tr: "Google girişi tamamlanamadı. Yeniden dene.", en: "Google sign-in could not be completed. Please try again.")
        default:
            return Metin.sec(tr: "Google ile giriş olmadı (\(kod)).", en: "Google sign-in failed (\(kod)).")
        }
    }

    func baslat(istek: URL, pencere: UIWindow?, bitti: @escaping (Sonuc) -> Void) {
        guard oturum == nil else { return }
        self.pencere = pencere
        let koken = Ayarlar.koken(istek)
        let dogrula = PKCE.dogrulayiciUret()
        let adres = GoogleGiris.baslangicAdresi(koken: koken, kanit: PKCE.kanit(dogrula))
        let yeni = ASWebAuthenticationSession(url: adres, callbackURLScheme: Ayarlar.geriDonusSemasi) { [weak self] donus, hata in
            DispatchQueue.main.async {
                self?.oturum = nil
                if let hata = hata as? ASWebAuthenticationSessionError, hata.code == .canceledLogin {
                    bitti(.vazgecildi)
                    return
                }
                if hata != nil {
                    bitti(.hata("oturum"))
                    return
                }
                let cozum = GoogleGiris.donusuCoz(donus)
                if let kod = cozum.kod {
                    bitti(.kod(kod, dogrula: dogrula, koken: koken))
                } else if cozum.hata == "iptal" {
                    bitti(.vazgecildi)
                } else {
                    bitti(.hata(cozum.hata ?? "bilinmiyor"))
                }
            }
        }
        yeni.presentationContextProvider = self
        yeni.prefersEphemeralWebBrowserSession = false
        oturum = yeni
        if !yeni.start() {
            oturum = nil
            bitti(.hata("baslamadi"))
        }
    }

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        if let pencere = pencere { return pencere }
        let sahne = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        return sahne?.keyWindow ?? ASPresentationAnchor()
    }
}
