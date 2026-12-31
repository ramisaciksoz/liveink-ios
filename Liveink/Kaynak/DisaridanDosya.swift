import CryptoKit
import Foundation

// SORU127 (Hat UE, LiveInk İŞLER 5): "LIVEINK İLE AÇ" — Dosyalar / WhatsApp / Mail'de bir PDF → Paylaş → "Liveink" (ya da "Liveink'e kopyala").
// Info.plist › CFBundleDocumentTypes (com.adobe.pdf, LSHandlerRank Alternate) + LSSupportsOpeningDocumentsInPlace = NO: iOS dosyayı uygulamanın
// Documents/Inbox'ına KOPYALAR ve sahneye adresini verir (SceneDelegate › willConnectTo / openURLContexts). Bu sınıf onu KENDİ klasörüne alır
// (Application Support/disaridan — Inbox'takini taşır; dışarıdaki adres gelirse güvenlik kapsamıyla kopyalar), listesini diske yazar (uygulama
// kapansa, telefon kapansa da kaybolmaz; 24 saat bekler) ve sayfaya verir. Web tarafı public/js/disaridan-dosya.js ("Bu PDF nereye?").
// Köprü (Android'le AYNI — şartname Bölüm 8): dosyaBekleyen() · dosyaParca(kimlik, bas, boy) · dosyaBitti(kimlik) · olay 'liveink-dosya'.
// Baytlar YALNIZ köprüden base64 parça (≤ 4 MiB): WKWebView özel şemayı güvensiz sayıp https sayfadan fetch'i engellediği için (karışık içerik)
// WKURLSchemeHandler yolu kullanılmadı. 500 MiB'tan büyük dosya alınmaz (hata 'boyut'). Aynı dosya (SHA-256) zaten bekliyorsa ikinci kopya tutulmaz.
// UIKit / WebKit'e bağlı değil (birim testleri: LiveinkTestleri/DisaridanDosyaTestleri.swift); sayfa bağlantısı DisaridanDosyaSayfa.swift'te.
final class DisaridanDosya {
    static let ortak = DisaridanDosya()

    struct Kayit: Codable, Equatable {
        let kimlik: String
        let ad: String
        let boy: Int64
        let zaman: Int64  // ms (Date.now gibi)
        let ozet: String
        let hata: String?
    }

    static let sinir: Int64 = 500 * 1024 * 1024  // LiveInk'in PDF sınırı (web upload.js PDF_SINIR_MB, sunucu MAX_PDF)
    static let parcaEnCok = 4 * 1024 * 1024
    static let beklemeSuresi: TimeInterval = 24 * 60 * 60
    static let enCokDosya = 20

    let klasor: URL
    let gelenKutusu: URL?  // iOS'un kopyaladığı yer (Documents/Inbox): oradan TAŞINIR, kopya kalmaz
    var olay: (([String: Any]) -> Void)?  // yeni dosya hazır (ana iş parçacığında çağrılır) — sayfaya 'liveink-dosya'
    private let kilit = NSLock()
    private var kayitlar: [String: Kayit] = [:]
    private var sira: [String] = []
    private let kopyaci = DispatchQueue(label: "liveink.disaridan.kopya")
    private let okuyucu = DispatchQueue(label: "liveink.disaridan.parca")
    private let dosyalar = FileManager.default

    init(klasor: URL? = nil, gelenKutusu: URL? = nil) {
        let destek = (try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)) ?? FileManager.default.temporaryDirectory
        self.klasor = klasor ?? destek.appendingPathComponent("disaridan", isDirectory: true)
        self.gelenKutusu = gelenKutusu ?? FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first?.appendingPathComponent("Inbox", isDirectory: true)
        dizinOku()
        kopyaci.async { self.temizle() }
    }

    // ---------- sahneden gelen adresler (SceneDelegate) ----------
    func al(_ adresler: [URL], bitince: (([Kayit]) -> Void)? = nil) {
        let L = adresler.filter { $0.isFileURL }.prefix(Self.enCokDosya)
        guard !L.isEmpty else { bitince?([]); return }
        kopyaci.async {
            let gelen = L.compactMap { self.kopyala($0) }
            DispatchQueue.main.async {
                for k in gelen { self.olay?(Self.sozluk(k)) }
                bitince?(gelen)
            }
        }
    }

    private func kopyala(_ u: URL) -> Kayit? {
        let erisim = u.startAccessingSecurityScopedResource()
        defer { if erisim { u.stopAccessingSecurityScopedResource() } }
        let ad = Self.guvenliAd(u.lastPathComponent)
        let kimlik = Self.yeniKimlik(12)
        let simdi = Int64(Date().timeIntervalSince1970 * 1000)
        let kutuda = gelenKutusu.map { u.standardizedFileURL.path.hasPrefix($0.standardizedFileURL.path + "/") } ?? false
        defer { if kutuda { try? dosyalar.removeItem(at: u) } }  // Inbox'ta kopya bırakılmaz (taşınamadıysa da)
        let boy = (try? u.resourceValues(forKeys: [.fileSizeKey]).fileSize).map { Int64($0) } ?? -1
        if boy > Self.sinir { return ekle(Kayit(kimlik: kimlik, ad: ad, boy: boy, zaman: simdi, ozet: "", hata: "boyut")) }
        do {
            try dosyalar.createDirectory(at: klasor, withIntermediateDirectories: true)
        } catch {
            return ekle(Kayit(kimlik: kimlik, ad: ad, boy: max(boy, 0), zaman: simdi, ozet: "", hata: "okunamadi"))
        }
        let hedef = klasor.appendingPathComponent(kimlik + ".pdf")
        let yarim = klasor.appendingPathComponent(kimlik + ".yarim")
        var n: Int64 = 0
        var ozetci = SHA256()
        do {
            if kutuda {  // iOS'un kendi kopyası: taşınır (büyük dosyada da anında), özeti okunarak çıkarılır
                try dosyalar.moveItem(at: u, to: yarim)
                let g = try FileHandle(forReadingFrom: yarim)
                defer { try? g.close() }
                while let parca = try g.read(upToCount: 256 * 1024), !parca.isEmpty {
                    n += Int64(parca.count)
                    if n > Self.sinir { throw DisaridanHata.buyuk }
                    ozetci.update(data: parca)
                }
            } else {
                guard dosyalar.createFile(atPath: yarim.path, contents: nil) else { throw CocoaError(.fileWriteUnknown) }
                let g = try FileHandle(forReadingFrom: u)
                defer { try? g.close() }
                let c = try FileHandle(forWritingTo: yarim)
                defer { try? c.close() }
                while let parca = try g.read(upToCount: 256 * 1024), !parca.isEmpty {
                    n += Int64(parca.count)
                    if n > Self.sinir { throw DisaridanHata.buyuk }
                    ozetci.update(data: parca)
                    try c.write(contentsOf: parca)
                }
                try c.synchronize()  // diske girmeden "bekliyor" denmez
            }
        } catch DisaridanHata.buyuk {
            try? dosyalar.removeItem(at: yarim)
            return ekle(Kayit(kimlik: kimlik, ad: ad, boy: n, zaman: simdi, ozet: "", hata: "boyut"))
        } catch {
            try? dosyalar.removeItem(at: yarim)
            return ekle(Kayit(kimlik: kimlik, ad: ad, boy: max(boy, 0), zaman: simdi, ozet: "", hata: "okunamadi"))
        }
        if n == 0 {
            try? dosyalar.removeItem(at: yarim)
            return ekle(Kayit(kimlik: kimlik, ad: ad, boy: 0, zaman: simdi, ozet: "", hata: "okunamadi"))
        }
        let ozet = ozetci.finalize().map { String(format: "%02x", $0) }.joined()
        kilit.lock()
        let ayni = kayitlar.values.first { $0.hata == nil && $0.ozet == ozet }
        kilit.unlock()
        if let ayni = ayni {  // aynı dosya zaten bekliyor (iki kez paylaşıldı)
            try? dosyalar.removeItem(at: yarim)
            return ayni
        }
        do {
            try dosyalar.moveItem(at: yarim, to: hedef)
        } catch {
            try? dosyalar.removeItem(at: yarim)
            return ekle(Kayit(kimlik: kimlik, ad: ad, boy: n, zaman: simdi, ozet: "", hata: "okunamadi"))
        }
        return ekle(Kayit(kimlik: kimlik, ad: ad, boy: n, zaman: simdi, ozet: ozet, hata: nil))
    }

    // ---------- köprü (Kopru.swift) ----------
    func bekleyen() -> [[String: Any]] {
        kilit.lock()
        defer { kilit.unlock() }
        return sira.compactMap { kayitlar[$0] }.map(Self.sozluk)
    }

    func parca(kimlik: String, bas: Int64, boy: Int, bitti: @escaping (String?) -> Void) {
        okuyucu.async {
            let s = self.parcaOku(kimlik: kimlik, bas: bas, boy: boy)
            DispatchQueue.main.async { bitti(s) }
        }
    }

    func parcaOku(kimlik: String, bas: Int64, boy: Int) -> String? {
        kilit.lock()
        let k = kayitlar[kimlik]
        kilit.unlock()
        guard let k = k, k.hata == nil, bas >= 0 else { return nil }
        let yol = klasor.appendingPathComponent(k.kimlik + ".pdf")
        guard let g = try? FileHandle(forReadingFrom: yol) else { return nil }
        defer { try? g.close() }
        do {
            try g.seek(toOffset: UInt64(bas))
            let veri = try g.read(upToCount: min(max(boy, 0), Self.parcaEnCok)) ?? Data()
            return veri.base64EncodedString()
        } catch {
            return nil
        }
    }

    @discardableResult
    func bitti(kimlik: String) -> Bool {  // sayfa dosyayı aldı ya da vazgeçildi: kopya silinir
        kilit.lock()
        guard let k = kayitlar.removeValue(forKey: kimlik) else { kilit.unlock(); return false }
        sira.removeAll { $0 == kimlik }
        dizinYaz()
        kilit.unlock()
        try? dosyalar.removeItem(at: klasor.appendingPathComponent(k.kimlik + ".pdf"))
        return true
    }

    // ---------- yardımcılar ----------
    static func sozluk(_ k: Kayit) -> [String: Any] {
        var d: [String: Any] = ["kimlik": k.kimlik, "ad": k.ad, "boy": k.boy, "tur": "application/pdf", "zaman": k.zaman]
        if let h = k.hata { d["hata"] = h } else { d["parca"] = true }  // iOS'ta adres yok (yukarıdaki not)
        return d
    }

    static func guvenliAd(_ ad0: String) -> String {
        let yasak = CharacterSet(charactersIn: "/\\:?*|\"<>").union(.controlCharacters).union(CharacterSet(charactersIn: "\u{2028}\u{2029}"))
        var s = ad0.components(separatedBy: yasak).joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
        if s.isEmpty { s = "belge.pdf" }
        if s.count > 180 { s = String(s.prefix(180)) }
        if !s.lowercased().hasSuffix(".pdf") { s += ".pdf" }
        return s
    }

    static func yeniKimlik(_ bayt: Int) -> String {
        var b = [UInt8](repeating: 0, count: bayt)
        for i in b.indices { b[i] = UInt8.random(in: 0...255) }  // SystemRandomNumberGenerator (güvenli)
        return Data(b).base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }

    private func ekle(_ k: Kayit) -> Kayit {
        kilit.lock()
        if kayitlar[k.kimlik] == nil { sira.append(k.kimlik) }
        kayitlar[k.kimlik] = k
        dizinYaz()
        kilit.unlock()
        return k
    }

    private var dizin: URL { klasor.appendingPathComponent("bekleyen.json") }

    private func dizinYaz() {  // kilit altında: .atomic (önce geçici, sonra yer değiştirme — yarım liste olmaz)
        do {
            try dosyalar.createDirectory(at: klasor, withIntermediateDirectories: true)
            let veri = try JSONEncoder().encode(sira.compactMap { kayitlar[$0] })
            try veri.write(to: dizin, options: .atomic)
        } catch {
            NSLog("Liveink: bekleyen dosya listesi yazılamadı: %@", String(describing: error))
        }
    }

    private func dizinOku() {
        guard let veri = try? Data(contentsOf: dizin) else { return }
        guard let L = try? JSONDecoder().decode([Kayit].self, from: veri) else {
            NSLog("Liveink: bekleyen dosya listesi okunamadı")  // okunamayan liste silinmez; dosyalar 24 saatte temizlenir
            return
        }
        kilit.lock()
        for k in L where k.hata != nil || dosyalar.fileExists(atPath: klasor.appendingPathComponent(k.kimlik + ".pdf").path) {
            if kayitlar[k.kimlik] == nil { sira.append(k.kimlik) }
            kayitlar[k.kimlik] = k
        }
        kilit.unlock()
    }

    func temizle(simdi: Date = Date()) {  // 24 saatten eski kayıtlar ve listede olmayan (yarım kalmış) dosyalar
        let esik = Int64((simdi.timeIntervalSince1970 - Self.beklemeSuresi) * 1000)
        kilit.lock()
        let eskiler = kayitlar.values.filter { $0.zaman < esik }.map(\.kimlik)
        for k in eskiler { kayitlar.removeValue(forKey: k) }
        sira.removeAll { eskiler.contains($0) }
        if !eskiler.isEmpty { dizinYaz() }
        let kalan = Set(kayitlar.keys)
        kilit.unlock()
        for f in (try? dosyalar.contentsOfDirectory(atPath: klasor.path)) ?? [] where f != "bekleyen.json" {
            let kimlik = String(f.split(separator: ".").first ?? "")
            if f.hasSuffix(".yarim") || !kalan.contains(kimlik) { try? dosyalar.removeItem(at: klasor.appendingPathComponent(f)) }
        }
    }
}

private enum DisaridanHata: Error { case buyuk }
