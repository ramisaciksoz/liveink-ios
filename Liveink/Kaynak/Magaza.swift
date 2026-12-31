import StoreKit
import UIKit

// SORU125 (Hat MG — İŞLER 6.2): App Store'dan abonelik satın alma (StoreKit 2) — sayfanın window.LiveInkUygulama.magaza'sı (Kopru.swift)
// buraya gelir. Sözleşme web'in public/js/magaza.js başında (Android'le AYNI adlar):
//   urunler · satinAl (appAccountToken = sunucunun verdiği hesap anahtarı) · bitir (Transaction.finish — YALNIZ sunucu doğruladıktan sonra) ·
//   bekleyenler (Transaction.unfinished) · mevcutlar (Transaction.currentEntitlements — şifre sormaz) · geriYukle (AppStore.sync + mevcutlar;
//   "Satın alımları geri yükle", Apple şifre sorabilir) · yonet (AppStore.showManageSubscriptions).
// İmzalı işlem (jwsRepresentation) olduğu gibi sayfaya, oradan sunucuya gider; doğrulamayı SUNUCU yapar (srv/magaza-apple.js).
// Transaction.updates uygulama açılınca dinlenir (Uygulama.swift): satın alma dışından gelen işlem (yenileme, Ask to Buy onayı, başka cihaz)
// bitirilmeden tutulur ve sayfaya 'liveink-magaza' olayı gider (sayfa sunucuya verir, sonra bitir der).
@MainActor
final class Magaza {
    static let paylasilan = Magaza()
    static let paketler = ["notdefteri", "ogrenci", "hoca", "hocapro"]
    static let sureler = ["aylik", "yillik", "6ay", "1yil"]

    var olayGonder: (([String: Any]) -> Void)?  // AnaGorunumDenetleyici kurar: window › 'liveink-magaza'
    private var dinleyici: Task<Void, Never>?
    private var urunler: [String: Product] = [:]
    private var islemler: [UInt64: Transaction] = [:]  // bitirilmeyi bekleyenler (kimlik → işlem)

    static func urunGecerli(_ kimlik: String) -> Bool {
        let p = kimlik.split(separator: ".", omittingEmptySubsequences: false).map(String.init)
        return p.count == 3 && p[0] == "liveink" && paketler.contains(p[1]) && sureler.contains(p[2])
    }

    static func donem(birim: Product.SubscriptionPeriod.Unit, deger: Int) -> (iso: String, gun: Int) {  // P2W → 14 (ay 30, yıl 365 — magaza.js ile aynı)
        switch birim {
        case .day: return ("P\(deger)D", deger)
        case .week: return ("P\(deger)W", deger * 7)
        case .month: return ("P\(deger)M", deger * 30)
        case .year: return ("P\(deger)Y", deger * 365)
        @unknown default: return ("", 0)
        }
    }

    func dinlemeyeBasla() {
        guard dinleyici == nil else { return }
        dinleyici = Task { [weak self] in
            for await sonuc in Transaction.updates {
                self?.guncelleme(sonuc)
            }
        }
    }

    private func guncelleme(_ sonuc: VerificationResult<Transaction>) {
        let islem = sonuc.unsafePayloadValue
        guard islem.productType == .autoRenewable, Magaza.urunGecerli(islem.productID) else { return }
        islemler[islem.id] = islem
        olayGonder?(["tur": "islem"])
    }

    func islem(_ govde: [String: Any], sahne: UIWindowScene?, _ cevap: @escaping (Any?, String?) -> Void) {
        let ad = govde["islem"] as? String ?? ""
        Task { @MainActor in
            switch ad {
            case "urunler":
                cevap(await self.urunSatirlari((govde["urunler"] as? [Any] ?? []).compactMap { $0 as? String }), nil)
            case "satinAl":
                cevap(await self.satinAl(urun: govde["urun"] as? String ?? "", anahtar: govde["anahtar"] as? String ?? "", sahne: sahne), nil)
            case "bitir":
                cevap(["ok": await self.bitir(govde["kimlik"] as? String ?? "")], nil)
            case "bekleyenler":
                cevap(await self.liste(Transaction.unfinished), nil)
            case "mevcutlar":
                cevap(await self.liste(Transaction.currentEntitlements), nil)
            case "geriYukle":
                try? await AppStore.sync()  // kişi Apple hesabına girmekten vazgeçse de eldekiler döner
                cevap(await self.liste(Transaction.currentEntitlements), nil)
            case "yonet":
                cevap(["ok": await self.yonet(sahne)], nil)
            default:
                cevap(nil, "bilinmeyen işlem")
            }
        }
    }

    func urunSatirlari(_ kimlikler: [String]) async -> [[String: Any]] {
        let gecerli = Array(Set(kimlikler.filter { Magaza.urunGecerli($0) })).prefix(20)
        guard !gecerli.isEmpty, let liste = try? await Product.products(for: Array(gecerli)) else { return [] }
        var satirlar: [[String: Any]] = []
        for urun in liste where urun.type == .autoRenewable {
            urunler[urun.id] = urun
            var s: [String: Any] = ["urun": urun.id, "fiyatYazi": urun.displayPrice, "denemeVar": false]
            if let teklif = urun.subscription?.introductoryOffer, teklif.paymentMode == .freeTrial {
                let uygun = await urun.subscription?.isEligibleForIntroOffer ?? false  // Apple: abonelik grubunda kişi başına TOPLAM 1 deneme
                if uygun {
                    let d = Magaza.donem(birim: teklif.period.unit, deger: teklif.period.value)
                    s["denemeVar"] = true
                    s["denemeDonem"] = d.iso
                    s["denemeGun"] = d.gun
                }
            }
            satirlar.append(s)
        }
        return satirlar
    }

    func satinAl(urun kimlik: String, anahtar: String, sahne: UIWindowScene?) async -> [String: Any] {
        guard Magaza.urunGecerli(kimlik) else { return ["durum": "hata", "hata": "urun"] }
        guard let hesap = UUID(uuidString: anahtar) else { return ["durum": "hata", "hata": "anahtar"] }
        var urun = urunler[kimlik]
        if urun == nil, let bulunan = try? await Product.products(for: [kimlik]).first {
            urun = bulunan
            urunler[kimlik] = bulunan
        }
        guard let urun else { return ["durum": "hata", "hata": "urun"] }
        let secenekler: Set<Product.PurchaseOption> = [.appAccountToken(hesap)]
        let sonuc: Product.PurchaseResult
        do {
            if #available(iOS 17.0, *), let sahne {
                sonuc = try await urun.purchase(confirmIn: sahne, options: secenekler)
            } else {
                sonuc = try await urun.purchase(options: secenekler)
            }
        } catch {
            return ["durum": "hata", "hata": "magaza"]
        }
        switch sonuc {
        case .success(let dogrulama):
            let islem = dogrulama.unsafePayloadValue
            islemler[islem.id] = islem  // bitir gelene dek BİTİRİLMEZ (sunucu doğrulamazsa bir sonraki açılışta yeniden denenir)
            return ["durum": "tamam", "veri": ["jws": dogrulama.jwsRepresentation], "kimlik": String(islem.id)]
        case .userCancelled:
            return ["durum": "vazgecti"]
        case .pending:
            return ["durum": "bekliyor"]  // Ask to Buy / ödeme onayı: sonuç Transaction.updates'ten gelir
        @unknown default:
            return ["durum": "hata", "hata": "bilinmeyen"]
        }
    }

    func bitir(_ kimlik: String) async -> Bool {
        guard let id = UInt64(kimlik) else { return false }
        if let islem = islemler.removeValue(forKey: id) {
            await islem.finish()
            return true
        }
        for await sonuc in Transaction.unfinished {
            let islem = sonuc.unsafePayloadValue
            if islem.id == id {
                await islem.finish()
                return true
            }
        }
        return false
    }

    func liste(_ dizi: Transaction.Transactions) async -> [[String: Any]] {
        var sonuc: [[String: Any]] = []
        for await dogrulama in dizi {
            let islem = dogrulama.unsafePayloadValue
            guard islem.productType == .autoRenewable, Magaza.urunGecerli(islem.productID) else { continue }
            islemler[islem.id] = islem
            sonuc.append(["veri": ["jws": dogrulama.jwsRepresentation], "kimlik": String(islem.id)])
            if sonuc.count >= 20 { break }
        }
        return sonuc
    }

    private func yonet(_ sahne: UIWindowScene?) async -> Bool {
        guard let sahne else { return false }
        do {
            try await AppStore.showManageSubscriptions(in: sahne)
            return true
        } catch {
            return false
        }
    }
}
