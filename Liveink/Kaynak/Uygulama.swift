import UIKit

@main
final class AppDelegate: UIResponder, UIApplicationDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?) -> Bool {
        Magaza.paylasilan.dinlemeyeBasla()  // SORU125: App Store işlemleri (yenileme, Ask to Buy, başka cihaz) uygulama açılınca dinlenir
        return true
    }

    func application(_ application: UIApplication, configurationForConnecting connectingSceneSession: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let ayar = UISceneConfiguration(name: "Default", sessionRole: connectingSceneSession.role)
        ayar.delegateClass = SceneDelegate.self
        return ayar
    }
}

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    private var ana: AnaGorunumDenetleyici?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        guard let sahne = scene as? UIWindowScene else { return }
        let deneme = DenemeModu.argumanlardan()
        var sunucu = Sunucu.canli
        if let kisayol = connectionOptions.shortcutItem, let secilen = SunucuSecimi.kisayoldan(kisayol) { sunucu = secilen }
        if let secilen = deneme?.sunucu { sunucu = secilen }
        let denetleyici = AnaGorunumDenetleyici(sunucu: sunucu, denemeModu: deneme)
        let pencere = LiveinkPencere(windowScene: sahne)  // SORU133 (Hat HMI): dokunuşlara WKWebView'den önce bakar — olay yutulmaz
        pencere.dokunusGozcusu = { [weak denetleyici] e in denetleyici?.hmOlay(e) }
        pencere.rootViewController = denetleyici
        pencere.makeKeyAndVisible()
        window = pencere
        ana = denetleyici
        denetleyici.disaridanBagla()  // SORU127 (Hat UE): "LiveInk ile aç" — PDF hazır olunca sayfaya 'liveink-dosya'
        DisaridanDosya.ortak.al(connectionOptions.urlContexts.map(\.url))  // uygulama "Liveink'e kopyala" ile açıldıysa
    }

    func scene(_ scene: UIScene, openURLContexts URLContexts: Set<UIOpenURLContext>) {  // SORU127: uygulama açıkken gelen PDF
        DisaridanDosya.ortak.al(URLContexts.map(\.url))
    }

    func windowScene(_ windowScene: UIWindowScene, performActionFor shortcutItem: UIApplicationShortcutItem, completionHandler: @escaping (Bool) -> Void) {
        guard let secilen = SunucuSecimi.kisayoldan(shortcutItem) else {
            completionHandler(false)
            return
        }
        ana?.yukle(secilen)
        completionHandler(true)
    }
}
