import UIKit

enum SunucuSecimi {
    static func kisayoldan(_ kisayol: UIApplicationShortcutItem) -> Sunucu? {
        switch kisayol.type {
        case Ayarlar.kisayolDeneme: return .deneme
        case Ayarlar.kisayolCanli: return .canli
        default: return nil
        }
    }

    static func kisayollariGuncelle(simdiki: Sunucu) {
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
            UIApplication.shared.shortcutItems = []
        }
    }
}
