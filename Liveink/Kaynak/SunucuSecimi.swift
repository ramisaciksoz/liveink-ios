import UIKit

enum SunucuSecimi {
    static func kisayoldan(_ kisayol: UIApplicationShortcutItem) -> Sunucu? {
        switch kisayol.type {
        case Ayarlar.kisayolDeneme: return Ayarlar.denemeKisayolu ? .deneme : nil
        case Ayarlar.kisayolCanli: return .canli
        default: return nil
        }
    }

    static func kisayollariGuncelle(simdiki: Sunucu) {
        guard Ayarlar.denemeKisayolu else {
            UIApplication.shared.shortcutItems = []
            return
        }
        if simdiki == .deneme {
            let canli = UIApplicationShortcutItem(
                type: Ayarlar.kisayolCanli,
                localizedTitle: Sunucu.canli.gorunenAd,
                localizedSubtitle: nil,
                icon: UIApplicationShortcutIcon(systemImageName: "bolt.horizontal"),
                userInfo: nil
            )
            UIApplication.shared.shortcutItems = [canli]
        } else {
            let deneme = UIApplicationShortcutItem(
                type: Ayarlar.kisayolDeneme,
                localizedTitle: Sunucu.deneme.gorunenAd,
                localizedSubtitle: nil,
                icon: UIApplicationShortcutIcon(systemImageName: "testtube.2"),
                userInfo: nil
            )
            UIApplication.shared.shortcutItems = [deneme]
        }
    }
}
