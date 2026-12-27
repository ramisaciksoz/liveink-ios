import UIKit

// Ana sayfa hiç yüklenemezse çıkan "Bağlantı bekleniyor" ekranının kuralları (ANA CHAT, TEMEL GÜVENCE 2, 27 Ara 2026)

enum YenidenDenemePlani {
    static let beklemeler: [TimeInterval] = [1, 3, 7, 15]  // sonra hep 15 sn

    static func bekleme(sonrakiDeneme sira: Int) -> TimeInterval {
        beklemeler[min(max(sira, 0), beklemeler.count - 1)]
    }
}

enum YuklemeHatasi {
    static func sayilir(_ hata: NSError) -> Bool {
        if hata.domain == NSURLErrorDomain && hata.code == NSURLErrorCancelled { return false }  // −999: yeni yükleme eskisini kesti
        if hata.domain == "WebKitErrorDomain" && (hata.code == 102 || hata.code == 204) { return false }  // 102: liveink:// dönüşü, indirme, kesilen yanıt; 204: eklenti
        return true
    }

    static func sunucuHatasiMi(durum: Int, host: String?) -> Bool {
        guard let host = host, Ayarlar.bizimAd(host) else { return false }
        return (500...599).contains(durum)  // sunucu yeniden başlarken 502 / 503
    }
}

enum BaglantiMetni {
    static var baslik: String { Metin.sec(tr: "Bağlantı bekleniyor", en: "Waiting for connection") }
    static var aciklama: String { Metin.sec(tr: "Sayfa yüklenemedi. Bağlantı gelince kendiliğinden açılacak.", en: "The page couldn't load. It will open by itself when the connection is back.") }
    static var dugme: String { Metin.sec(tr: "Yeniden dene", en: "Try again") }
    static var deneniyor: String { Metin.sec(tr: "Yeniden deneniyor…", en: "Trying again…") }
}

enum BaglantiRenkleri {  // web'deki ders dışı ekranlarla aynı (açık / koyu)
    static let zemin = UIColor.ikiTema(acik: 0xF4F5F7, koyu: 0x111216)
    static let kart = UIColor.ikiTema(acik: 0xFFFFFF, koyu: 0x1B1C22)
    static let baslik = UIColor.ikiTema(acik: 0x16171C, koyu: 0xECEEF3)
    static let yazi = UIColor.ikiTema(acik: 0x4A4D58, koyu: 0xC7C9D3)
    static let dugme = UIColor.ikiTema(acik: 0x4F46E5, koyu: 0x918AFF)
    static let simgeZemini = UIColor { $0.userInterfaceStyle == .dark ? UIColor(onaltilik: 0x918AFF, saydamlik: 0.16) : UIColor(onaltilik: 0x4F46E5, saydamlik: 0.10) }
}

extension UIColor {
    convenience init(onaltilik: UInt32, saydamlik: CGFloat = 1) {
        self.init(red: CGFloat((onaltilik >> 16) & 0xFF) / 255, green: CGFloat((onaltilik >> 8) & 0xFF) / 255, blue: CGFloat(onaltilik & 0xFF) / 255, alpha: saydamlik)
    }

    static func ikiTema(acik: UInt32, koyu: UInt32) -> UIColor {
        let acikRenk = UIColor(onaltilik: acik)
        let koyuRenk = UIColor(onaltilik: koyu)
        return UIColor { $0.userInterfaceStyle == .dark ? koyuRenk : acikRenk }
    }
}
