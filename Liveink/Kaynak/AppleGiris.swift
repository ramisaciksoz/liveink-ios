import AuthenticationServices
import CryptoKit
import Foundation
import Security
import UIKit

final class AppleGiris: NSObject, ASAuthorizationControllerDelegate, ASAuthorizationControllerPresentationContextProviding {
    enum Sonuc {
        case kod(String, dogrula: String, koken: URL)
        case hata(String)
        case vazgecildi
    }

    struct Kimlik {
        let kimlik: String
        let yetki: String
        let ad: String
    }

    private var denetleyici: ASAuthorizationController?
    private weak var pencere: UIWindow?
    private var hamNonce = ""
    private var koken = Sunucu.canli.adres
    private var bitti: ((Sonuc) -> Void)?

    static func nonceOzeti(_ ham: String) -> String {
        SHA256.hash(data: Data(ham.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    static func istekGovdesi(kimlik: Kimlik, nonce: String, kanit: String) -> [String: String] {
        ["kimlik": kimlik.kimlik, "yetki": kimlik.yetki, "nonce": nonce, "kanit": kanit, "ad": kimlik.ad]
    }

    static func ucAdresi(koken: URL) -> URL {
        koken.appendingPathComponent("api/uygulama/apple")
    }

    static func cevabiCoz(durum: Int, veri: Data?) -> (kod: String?, hata: String) {
        let json = veri.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
        if durum == 200, let kod = json?["kod"] as? String, !kod.isEmpty { return (kod, "") }
        if let hata = json?["hata"] as? String, !hata.isEmpty { return (nil, hata) }
        return (nil, "tamamlanamadi")
    }

    static func hataMetni(_ kod: String) -> String? {
        switch kod {
        case "iptal":
            return nil
        case "kurulu-degil":
            return Metin.sec(tr: "Apple ile giriş bu sunucuda henüz açık değil.", en: "Sign in with Apple is not available on this server yet.")
        case "dogrulanamadi":
            return Metin.sec(tr: "Apple girişi doğrulanamadı. Yeniden dene.", en: "Sign in with Apple could not be verified. Please try again.")
        default:
            return Metin.sec(tr: "Apple ile giriş tamamlanamadı. Yeniden dene.", en: "Sign in with Apple could not be completed. Please try again.")
        }
    }

    func baslat(istek: URL, pencere: UIWindow?, bitti: @escaping (Sonuc) -> Void) {
        guard denetleyici == nil else { return }
        self.pencere = pencere
        self.koken = Ayarlar.koken(istek)
        self.bitti = bitti
        hamNonce = PKCE.dogrulayiciUret()
        let saglayici = ASAuthorizationAppleIDProvider()
        let talep = saglayici.createRequest()
        talep.requestedScopes = [.fullName, .email]
        talep.nonce = AppleGiris.nonceOzeti(hamNonce)
        let yeni = ASAuthorizationController(authorizationRequests: [talep])
        yeni.delegate = self
        yeni.presentationContextProvider = self
        denetleyici = yeni
        yeni.performRequests()
    }

    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        if let pencere = pencere { return pencere }
        let sahne = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        return sahne?.keyWindow ?? ASPresentationAnchor()
    }

    func authorizationController(controller: ASAuthorizationController, didCompleteWithAuthorization authorization: ASAuthorization) {
        guard let bilgi = authorization.credential as? ASAuthorizationAppleIDCredential,
              let kimlikVerisi = bilgi.identityToken, let kimlik = String(data: kimlikVerisi, encoding: .utf8),
              let yetkiVerisi = bilgi.authorizationCode, let yetki = String(data: yetkiVerisi, encoding: .utf8) else {
            bitir(.hata("tamamlanamadi"))
            return
        }
        var ad = ""
        if let parcalar = bilgi.fullName {
            ad = PersonNameComponentsFormatter.localizedString(from: parcalar, style: .default, options: [])
        }
        sunucuyaGonder(Kimlik(kimlik: kimlik, yetki: yetki, ad: ad))
    }

    func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: Error) {
        if let hata = error as? ASAuthorizationError, hata.code == .canceled {
            bitir(.vazgecildi)
        } else {
            bitir(.hata("tamamlanamadi"))
        }
    }

    private func sunucuyaGonder(_ kimlik: Kimlik) {
        let dogrula = PKCE.dogrulayiciUret()
        let govde = AppleGiris.istekGovdesi(kimlik: kimlik, nonce: hamNonce, kanit: PKCE.kanit(dogrula))
        var istek = URLRequest(url: AppleGiris.ucAdresi(koken: koken), timeoutInterval: 30)
        istek.httpMethod = "POST"
        istek.setValue("application/json", forHTTPHeaderField: "Content-Type")
        istek.setValue("application/json", forHTTPHeaderField: "Accept")
        istek.setValue(Ayarlar.kullaniciAraciEki, forHTTPHeaderField: "User-Agent")
        istek.httpBody = try? JSONSerialization.data(withJSONObject: govde)
        let koken = self.koken
        URLSession.shared.dataTask(with: istek) { [weak self] veri, yanit, hata in
            let durum = (yanit as? HTTPURLResponse)?.statusCode ?? 0
            let cozum: (kod: String?, hata: String) = hata == nil ? AppleGiris.cevabiCoz(durum: durum, veri: veri) : (nil, "tamamlanamadi")
            DispatchQueue.main.async {
                if let kod = cozum.kod {
                    self?.bitir(.kod(kod, dogrula: dogrula, koken: koken))
                } else {
                    self?.bitir(.hata(cozum.hata))
                }
            }
        }.resume()
    }

    private func bitir(_ sonuc: Sonuc) {
        denetleyici = nil
        let geri = bitti
        bitti = nil
        geri?(sonuc)
    }
}
