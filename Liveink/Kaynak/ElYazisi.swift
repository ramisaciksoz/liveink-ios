import Foundation
import Network
import os
#if !targetEnvironment(simulator)
import MLKitCommon
import MLKitDigitalInkRecognition
#endif

/// SORU123 (Hat U-MK): internetsiz el yazısı okuma — Google ML Kit Digital Ink Recognition, CİHAZDA.
/// Web'in yedeği için köprü sözleşmesi (CEVAP-SORU122 §8; web tarafı kopru/yazi-tani.js):
///   LiveInkUygulama.elYazisiModel({ dil, indir })                → { var }
///   LiveInkUygulama.elYazisiTani({ dil, vuruslar, alan, onceki }) → { adaylar: [{ metin, puan?, ham? }], ms }
/// Yazı cihazda okunur, Google'a gitmez; yalnız dil paketi bir kez Google'dan iner (tr-TR ≈ 14 MB, en ≈ +10 MB).
/// Ramis 30 Ara (SORU123 soru 1 = B): paket metin kalemi ilk seçilince iner, MOBİL VERİDE DE (sormadan).
/// İnternet yokken paket istenirse beklemeden { var: false } döner; internet gelince kendiliğinden iner.
/// Simülatörde ML Kit YOK (Google'ın çerçevelerinde arm64 simülatör dilimi yok; Podfile simülatörde bağlamaz): orada { var: false }.
/// Bütün durum ana iş parçacığında; ML Kit'in işleri kendi kuyruğunda, ana iş parçacığı beklemez.
final class ElYazisi {
    static let beklemeSn: TimeInterval = 30  // indirmeyi en çok bu kadar bekle (sonra { var: false }, indirme arkada sürer)
    static let okumaSn: TimeInterval = 20  // bir satırın okunması bundan uzun sürerse hata
    private let gunluk = Logger(subsystem: Ayarlar.kimlik, category: "elyazisi")
    private let agIzleyici = NWPathMonitor()
    private var agVar = true
    private var bekleyenDiller = Set<String>()  // internet yokken istendi ya da inemedi: internet gelince yeniden
    private var inenler: [String: [(Bool) -> Void]] = [:]  // inmekte olan paket → bekleyenler
    private var gozlemciler: [NSObjectProtocol] = []
    #if !targetEnvironment(simulator)
    private var modeller: [String: DigitalInkRecognitionModel] = [:]  // ML Kit etiketi → model
    private var adlar: [String: String] = [:]  // modelin adı (bildirimdeki) → etiket
    private var taniyicilar: [String: DigitalInkRecognizer] = [:]  // önbellek: her çağrıda yeniden kurulmaz
    private var baslangic: [String: Date] = [:]
    #endif

    init() {
        #if !targetEnvironment(simulator)
        let merkez = NotificationCenter.default
        gozlemciler.append(merkez.addObserver(forName: .mlkitModelDownloadDidSucceed, object: nil, queue: .main) { [weak self] n in self?.indirmeBitti(n, tamam: true) })
        gozlemciler.append(merkez.addObserver(forName: .mlkitModelDownloadDidFail, object: nil, queue: .main) { [weak self] n in self?.indirmeBitti(n, tamam: false) })
        #endif
        agIzleyici.pathUpdateHandler = { [weak self] yol in
            let var_ = yol.status == .satisfied
            DispatchQueue.main.async { self?.agDegisti(var_) }
        }
        agIzleyici.start(queue: DispatchQueue(label: Ayarlar.kimlik + ".elyazisi.ag"))
    }

    deinit {
        agIzleyici.cancel()
        gozlemciler.forEach { NotificationCenter.default.removeObserver($0) }
    }

    /// Paket cihazda mı; indir=true ise yoksa indirir (internet yoksa beklemez).
    func model(dil: String, indir: Bool, cevap: @escaping (Bool) -> Void) {
        #if targetEnvironment(simulator)
        cevap(false)
        #else
        let bir = Self.birKez(sure: Self.beklemeSn, yedek: false, cevap)
        let etiket = ElYazisiGirdi.etiket(dil)
        guard let m = modelAl(etiket) else { return bir(false) }
        if ModelManager.modelManager().isModelDownloaded(m) { return bir(true) }
        guard indir else { return bir(false) }
        guard agVar else {
            bekleyenDiller.insert(etiket)  // sözleşme: internet yokken bekletme
            return bir(false)
        }
        indirBaslat(etiket, m, bir)
        #endif
    }

    /// Bir satırı okur. Paket yoksa hata ("model yok"); boş satır → boş aday listesi (web el yazısını bırakır).
    func tani(_ govde: [String: Any], cevap: @escaping ([String: Any]?, String?) -> Void) {
        #if targetEnvironment(simulator)
        cevap(nil, "simülatörde yok")
        #else
        var bitti = false
        let bir: ([String: Any]?, String?) -> Void = { s, h in
            DispatchQueue.main.async {
                guard !bitti else { return }
                bitti = true
                cevap(s, h)
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + Self.okumaSn) { bir(nil, "zaman aşımı") }
        let etiket = ElYazisiGirdi.etiket(govde["dil"] as? String ?? "")
        guard let m = modelAl(etiket) else { return bir(nil, "dil yok") }
        let vuruslar = ElYazisiGirdi.vuruslar(govde["vuruslar"])
        guard !vuruslar.isEmpty else { return bir(["adaylar": [Any](), "ms": 0], nil) }
        guard ModelManager.modelManager().isModelDownloaded(m) else { return bir(nil, "model yok") }
        let zamanli = vuruslar.allSatisfy { $0.allSatisfy { $0.t != nil } }
        let ink = Ink(strokes: vuruslar.map { v in
            Stroke(points: v.map { p in zamanli ? StrokePoint(x: p.x, y: p.y, t: p.t ?? 0) : StrokePoint(x: p.x, y: p.y) })
        })
        var alan: WritingArea?
        if let a = govde["alan"] as? [String: Any], let w = (a["w"] as? NSNumber)?.floatValue, let h = (a["h"] as? NSNumber)?.floatValue,
           w.isFinite, h.isFinite, w > 0, h > 0 {
            alan = WritingArea(width: w, height: h)
        }
        let baglam = DigitalInkRecognitionContext(preContext: ElYazisiGirdi.onceki(govde["onceki"] as? String ?? ""), writingArea: alan)
        let t0 = Date()
        taniyici(etiket, m).recognize(ink: ink, context: baglam) { sonuc, hata in
            guard let sonuc = sonuc, hata == nil else {
                return bir(nil, "okunamadı: " + ((hata as NSError?)?.localizedDescription ?? "?"))
            }
            let adaylar = sonuc.candidates
            let puan = ElYazisiGirdi.puanlar(adaylar.map { $0.score?.doubleValue })
            var liste: [[String: Any]] = []
            for (i, a) in adaylar.enumerated() {
                var o: [String: Any] = ["metin": a.text]
                if let puan = puan, let ham = a.score?.doubleValue {
                    o["puan"] = puan[i]
                    o["ham"] = ham
                }
                liste.append(o)
            }
            bir(["adaylar": liste, "ms": Int(Date().timeIntervalSince(t0) * 1000)], nil)
        }
        #endif
    }

    // MARK: - iç işler (ana iş parçacığı)

    private func agDegisti(_ var_: Bool) {
        let geldi = var_ && !agVar
        agVar = var_
        guard geldi, !bekleyenDiller.isEmpty else { return }
        #if !targetEnvironment(simulator)
        for etiket in bekleyenDiller {
            if let m = modelAl(etiket) { indirBaslat(etiket, m) { _ in } }
        }
        #endif
    }

    #if !targetEnvironment(simulator)
    private func indirBaslat(_ etiket: String, _ m: DigitalInkRecognitionModel, _ cevap: @escaping (Bool) -> Void) {
        if inenler[etiket] != nil {
            inenler[etiket]?.append(cevap)
            return
        }
        inenler[etiket] = [cevap]
        bekleyenDiller.remove(etiket)
        baslangic[etiket] = Date()
        gunluk.info("el yazısı paketi \(etiket, privacy: .public) iniyor")
        let kosul = ModelDownloadConditions(allowsCellularAccess: true, allowsBackgroundDownloading: true)  // Ramis 30 Ara: mobil veride de
        _ = ModelManager.modelManager().download(m, conditions: kosul)
    }

    private func indirmeBitti(_ n: Notification, tamam: Bool) {
        guard let m = n.userInfo?[ModelDownloadUserInfoKey.remoteModel.rawValue] as? RemoteModel, let etiket = adlar[m.name] else { return }
        let sure = baslangic[etiket].map { Int(Date().timeIntervalSince($0) * 1000) } ?? -1
        if tamam {
            gunluk.info("el yazısı paketi \(etiket, privacy: .public) indi — \(sure) ms")
        } else {
            let hata = (n.userInfo?[ModelDownloadUserInfoKey.error.rawValue] as? NSError)?.localizedDescription ?? "?"
            gunluk.error("el yazısı paketi \(etiket, privacy: .public) inmedi: \(hata, privacy: .public)")
            bekleyenDiller.insert(etiket)
        }
        let bekleyenler = inenler.removeValue(forKey: etiket) ?? []
        bekleyenler.forEach { $0(tamam) }
    }

    private func modelAl(_ etiket: String) -> DigitalInkRecognitionModel? {
        if let m = modeller[etiket] { return m }
        guard let kim = DigitalInkRecognitionModelIdentifier(forLanguageTag: etiket) ?? (try? DigitalInkRecognitionModelIdentifier.from(languageTag: etiket)) else { return nil }
        let m = DigitalInkRecognitionModel(modelIdentifier: kim)
        modeller[etiket] = m
        adlar[m.name] = etiket
        return m
    }

    private func taniyici(_ etiket: String, _ m: DigitalInkRecognitionModel) -> DigitalInkRecognizer {
        if let r = taniyicilar[etiket] { return r }
        let secenek = DigitalInkRecognizerOptions(model: m)
        secenek.maxResultCount = 5
        let r = DigitalInkRecognizer.digitalInkRecognizer(options: secenek)
        taniyicilar[etiket] = r
        return r
    }
    #endif

    /// Söz bir kez çözülür; süre dolarsa yedek değerle — web hiç asılı kalmaz.
    private static func birKez(sure: TimeInterval, yedek: Bool, _ f: @escaping (Bool) -> Void) -> (Bool) -> Void {
        var bitti = false
        let g: (Bool) -> Void = { v in
            DispatchQueue.main.async {
                guard !bitti else { return }
                bitti = true
                f(v)
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + sure) { g(yedek) }
        return g
    }
}

/// ML Kit'e bağlı olmayan, birim testli parçalar (simülatörde de derlenir).
enum ElYazisiGirdi {
    struct Nokta: Equatable {
        let x: Float
        let y: Float
        let t: Int?
    }

    /// 'tr-TR' | 'en' (web) → ML Kit etiketi. Otomatik / boş → Türkçe. Bilinmeyen etiket olduğu gibi denenir.
    static func etiket(_ dil: String) -> String {
        switch dil.trimmingCharacters(in: .whitespaces) {
        case "", "tr", "tr-TR", "tr_TR", "otomatik": return "tr-TR"
        case "en", "en-US", "en_US": return "en"
        case let d: return d
        }
    }

    /// ML Kit ön bağlamı: son ≤ 20 harf.
    static func onceki(_ s: String) -> String { String(s.suffix(20)) }

    /// vuruslar: [[[x, y, t?], …], …] (satır kutusuna göre 0..1000; t varsa ms). Bozuk nokta atlanır, boş vuruş atılır.
    static func vuruslar(_ deger: Any?, enCokVurus: Int = 2000, enCokNokta: Int = 200_000) -> [[Nokta]] {
        guard let liste = deger as? [Any] else { return [] }
        var sonuc: [[Nokta]] = []
        var sayi = 0
        for v in liste.prefix(enCokVurus) {
            guard let noktalar = v as? [Any] else { continue }
            var vurus: [Nokta] = []
            for p in noktalar {
                guard let d = p as? [Any], d.count >= 2, let x = sayiAl(d[0]), let y = sayiAl(d[1]), x.isFinite, y.isFinite else { continue }
                sayi += 1
                if sayi > enCokNokta { break }
                let t = d.count >= 3 ? sayiAl(d[2]).flatMap { $0.isFinite ? Int($0) : nil } : nil
                vurus.append(Nokta(x: Float(x), y: Float(y), t: t))
            }
            if !vurus.isEmpty { sonuc.append(vurus) }
            if sayi > enCokNokta { break }
        }
        return sonuc
    }

    /// ML Kit'in puanı: küçük = daha olası. puan = adaylar arasında göreli olasılık (0..1, büyük = daha olası, toplam 1; 3 basamak).
    /// Bir adayın puanı yoksa nil.
    static func puanlar(_ ham: [Double?]) -> [Double]? {
        guard !ham.isEmpty, ham.allSatisfy({ $0 != nil && $0!.isFinite }) else { return nil }
        let h = ham.map { $0! }
        let enKucuk = h.min()!
        let g = h.map { exp(-($0 - enKucuk)) }
        let toplam = g.reduce(0, +)
        guard toplam > 0 else { return nil }
        return g.map { ($0 / toplam * 1000).rounded() / 1000 }
    }

    private static func sayiAl(_ d: Any) -> Double? {
        if let n = d as? NSNumber { return n.doubleValue }
        if let n = d as? Double { return n }
        if let n = d as? Int { return Double(n) }
        return nil
    }
}
