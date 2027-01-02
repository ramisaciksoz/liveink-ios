import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

// SORU133 (Hat HMI — LiveInk iOS) DENEME — HIZLI MÜREKKEP: Android'deki HizliMurekkep.kt'nin (g648) iOS eşi. Parmakla (iPhone) ya da Apple
// Pencil'la (iPad) yazarken çizginin ucunu WKWebView'in ekran akışını (iPhone'da sayfa 60 Hz — WebKit'in "60 fps'e yakın sayfa güncellemesi")
// beklemeden yerel ve GEÇİCİ bir katmana çizer (Metal, 120 Hz — HizliMurekkepKatmani.swift). Vuruşu sayfa YİNE KENDİSİ çizer (tele, kayda,
// kopyaya giden tek şey o); bu katman yalnız önden koşar: sayfa kalem kalkınca kendi çizgisini ekrana koyduğunu bildirince ('bitti', 3 kare
// sonra) silinir. Sayfa istemedikçe (köprü: LiveInkUygulama.hizliMurekkep.ayar({ acik: true, … }) — yalnız deneme anahtarıyla: web
// 'kalemTahmin' = '1') hiçbir şey kurulmaz: uygulama bugünkü gibi.
// Güvenceler (Android'dekiyle AYNI): yalnız sayfanın bildirdiği alanın içinde başlayan vuruş; sayfa 150 ms içinde "bu bir vuruş" demezse
// (düğmeye dokunuş, jest) silinir; kalkıştan sonra 'bitti' 600 ms içinde gelmezse yine silinir; iptal / ikinci parmak / uygulamadan çıkış
// → silinir. Dokunuşları ASLA yutmaz (UIWindow.sendEvent yalnız bakar, olay WKWebView'e aynen gider). Bir şey olmazsa susar: sayfa
// bugünkü gibi çizer. iOS farkları: (1) parmak da çizer (iPhone'da kalem yok) — sayfanın parmak kuralıyla: 60 ms / 5 CSS px niyet penceresi
// (input.js dokunBekle: iki parmağın ilki vuruş açmaz), ikinci parmak → iptal, "Sadece kalem" açıkken (ayar.parmak false) parmak çizmez;
// (2) kalem vuruşunu ikinci temas (avuç) SİLMEZ — sayfanın g27 kuralı (avuç kalemin çizgisini öldürmez); (3) önceki vuruşun ıslak kopyası
// 'bitti'sine dek kalır (hızlı yazışta bir önceki çizginin ucu yanıp sönmesin). Bu dosyada UIKit / Metal YOK (birim testlerle sınanır).

// MARK: - Nokta ve eğri

struct HMNokta: Equatable {
    var x: Double  // katman pikseli
    var y: Double
    var p: Double  // basınç (0…1 — basınçsız vuruşta 0,5)
}

enum HMEgri {
    // web public/js/egri.js egriAc'ın birebir eşi (Android HizliMurekkep.kt sonundaki de) — katman pikselinde; sanal = 1200 px'lik sanal
    // sayfanın bir katman pikseline düşen boyu. cik: P[i0] ile başlar, P[i1] ile biter (aradaki alt noktalar Catmull-Rom; köşe köşe kalır).
    static func ac(_ P: [HMNokta], _ i0: Int, _ i1: Int, sanal: Double, _ cik: inout [HMNokta]) {
        guard i0 >= 0, i0 < P.count else { return }
        cik.append(P[i0])
        if i1 <= i0 || i1 >= P.count { return }
        func kose(_ p0: HMNokta, _ p1: HMNokta, _ p2: HMNokta) -> Bool {
            let ux = (p1.x - p0.x) * sanal, uy = (p1.y - p0.y) * sanal
            let vx = (p2.x - p1.x) * sanal, vy = (p2.y - p1.y) * sanal
            let lu = hypot(ux, uy), lv = hypot(vx, vy)
            if lu < 0.5 || lv < 0.5 { return true }
            return (ux * vx + uy * vy) / (lu * lv) < 0.55  // cos 56,6°
        }
        for k in i0..<i1 {
            let a = P[k], b = P[k + 1]
            let dx = (b.x - a.x) * sanal, dy = (b.y - a.y) * sanal
            let L = hypot(dx, dy)
            let subs = L <= 9 ? 1 : min(16, Int((L / 5).rounded()))  // (JS Math.round — artı sayıda aynı)
            if subs <= 1 { cik.append(b); continue }
            let once: HMNokta? = k > 0 ? P[k - 1] : nil
            let sonra: HMNokta? = k + 2 <= P.count - 1 ? P[k + 2] : nil
            var m1x = dx, m1y = dy, m2x = dx, m2y = dy
            if let o = once, !kose(o, a, b) { m1x = (b.x - o.x) * sanal / 2; m1y = (b.y - o.y) * sanal / 2 }
            if let s = sonra, !kose(a, b, s) { m2x = (s.x - a.x) * sanal / 2; m2y = (s.y - a.y) * sanal / 2 }
            let l1 = hypot(m1x, m1y), l2 = hypot(m2x, m2y)
            if l1 > L { m1x *= L / l1; m1y *= L / l1 }
            if l2 > L { m2x *= L / l2; m2y *= L / l2 }
            for j in 1..<subs {
                let t = Double(j) / Double(subs), t2 = t * t, t3 = t2 * t
                let h00 = 2 * t3 - 3 * t2 + 1, h10 = t3 - 2 * t2 + t
                let h01 = -2 * t3 + 3 * t2, h11 = t3 - t2
                let x = (h00 * a.x * sanal + h10 * m1x + h01 * b.x * sanal + h11 * m2x) / sanal
                let y = (h00 * a.y * sanal + h10 * m1y + h01 * b.y * sanal + h11 * m2y) / sanal
                cik.append(HMNokta(x: x, y: y, p: a.p + (b.p - a.p) * t))
            }
            cik.append(b)
        }
    }
}

// MARK: - Ayar (köprü: hizliMurekkep.ayar) — sayfanın CSS pikseli → katman noktası / pikseli

struct HMRenk: Equatable {
    var r: Double
    var g: Double
    var b: Double

    init(r: Double, g: Double, b: Double) { self.r = r; self.g = g; self.b = b }

    init?(onaltilik s: String) {  // web hmRenk: yalnız OPAK '#rrggbb'
        let t = s.trimmingCharacters(in: .whitespaces)
        guard t.count == 7, t.hasPrefix("#"), let v = UInt32(t.dropFirst(), radix: 16) else { return nil }
        r = Double((v >> 16) & 0xFF) / 255
        g = Double((v >> 8) & 0xFF) / 255
        b = Double(v & 0xFF) / 255
    }
}

struct HMGeometri: Equatable {  // sayfanın istemci (0, 0) noktasının katmandaki yeri (pt) · olcek: CSS px → pt (zoomScale) · piksel: pt → katman pikseli
    var koken: CGPoint
    var olcek: Double
    var piksel: Double
}

enum HMSayi {  // köprüden gelen değerler (iOS'ta NSNumber, birim testte Swift sayısı)
    static func ondalik(_ v: Any?) -> Double? {
        if let x = v as? Double { return x.isFinite ? x : nil }
        if let x = v as? Int { return Double(x) }
        if let x = v as? NSNumber { let d = x.doubleValue; return d.isFinite ? d : nil }
        return nil
    }

    static func tam(_ v: Any?) -> Int {
        guard let d = ondalik(v), abs(d) < 1e15 else { return 0 }
        return Int(d.rounded())
    }

    static func evet(_ v: Any?) -> Bool? { v as? Bool }
}

struct HMAyar: Equatable {
    static let tahminEnCokCss = 30.0  // (CSS px) tahminin en uzun boyu — ani durmada fırlamasın (Android TAHMIN_EN_COK)

    var renk: HMRenk
    var w: Double  // ekrandaki kalınlık — katman PİKSELİ
    var bas: Bool  // basınç ayarı (yalnız kalem vuruşunda)
    var alan: CGRect  // sayfanın ekrandaki yeri ∩ tahta — katman NOKTASI (pt)
    var sanal: Double  // 1200 px'lik sanal sayfanın bir katman pikseline düşen boyu
    var tahmin: Bool
    var tahminMs: Int
    var tahminPx: Double
    var parmak: Bool  // parmak şu an çiziyor mu ("Sadece kalem" kapalı — web SORU133)
    var olcek: Double  // CSS px → pt
    var piksel: Double  // pt → katman pikseli

    // Android ayarla(j)'nin eşi: oran (devicePixelRatio) yerine WKWebView'in geometrisi (g) — CSS px → pt → katman pikseli
    static func coz(_ o: [String: Any], _ g: HMGeometri) -> HMAyar? {
        guard HMSayi.evet(o["acik"]) == true else { return nil }
        guard let renk = HMRenk(onaltilik: (o["renk"] as? String) ?? "#000000") else { return nil }
        guard let al = o["alan"] as? [Any], al.count >= 4, let x = HMSayi.ondalik(al[0]), let y = HMSayi.ondalik(al[1]),
              let en = HMSayi.ondalik(al[2]), let boy = HMSayi.ondalik(al[3]), en >= 10, boy >= 10 else { return nil }
        let z = g.olcek > 0 && g.olcek.isFinite ? g.olcek : 1
        let px = g.piksel > 0 && g.piksel.isFinite ? g.piksel : 1
        let oran = z * px
        let tahminMs = Int(min(1000, max(0, (HMSayi.ondalik(o["tahminMs"]) ?? 1000).rounded())))
        return HMAyar(
            renk: renk,
            w: min(400, max(0.5, (HMSayi.ondalik(o["w"]) ?? 2) * oran)),
            bas: HMSayi.evet(o["bas"]) ?? false,
            alan: CGRect(x: g.koken.x + CGFloat(x * z), y: g.koken.y + CGFloat(y * z), width: CGFloat(en * z), height: CGFloat(boy * z)),
            sanal: min(100, max(0.001, (HMSayi.ondalik(o["sanal"]) ?? 1) / oran)),
            tahmin: (HMSayi.evet(o["tahmin"]) ?? true) && tahminMs > 0,
            tahminMs: tahminMs,
            tahminPx: tahminEnCokCss * oran,
            parmak: HMSayi.evet(o["parmak"]) ?? false,
            olcek: z,
            piksel: px
        )
    }
}

struct HMCizimAyari: Equatable {  // bir vuruşun çizim ayarı (vuruş başında donar) — katman pikselinde
    var renk: HMRenk
    var w: Double
    var bas: Bool
    var alanPx: CGRect
    var sanal: Double
    var tahminPx: Double
}

// MARK: - Dokunuşlar (UIKit'ten bağımsız — HizliMurekkepKatmani.swift UIEvent'i buna çevirir)

enum HMTur { case kalem, parmak, diger }

enum HMAsama { case basladi, surdu, durdu, bitti, iptal }  // durdu: .stationary (ekranda, kımıldamadı — sayfaya pointermove gitmez)

struct HMOrnek: Equatable {
    var x: Double  // katman noktası (pt)
    var y: Double
    var p: Double  // ham basınç 0…1 (kalem: force / maximumPossibleForce; parmak: 0)
    var t: TimeInterval  // sn (UITouch.timestamp — sistem açılışından beri)
}

struct HMDokunus {
    var kimlik: Int
    var asama: HMAsama
    var tur: HMTur
    var ornekler: [HMOrnek] = []  // coalescedTouches (yalnız izlenen / yeni başlayan dokunuşta)
    var tahmin: [HMOrnek] = []  // predictedTouches (yalnız tahminli kipte)
}

// MARK: - Çizici ve saat (gerçekleri HizliMurekkepKatmani.swift'te; birim testlerde sahteleri)

protocol HMCizici: AnyObject {
    func basla(_ no: Int, _ a: HMCizimAyari, _ ilk: HMNokta)
    func noktalar(_ no: Int, _ yeni: [HMNokta], tahmin: [HMNokta]?)  // tahmin: son gerçek noktanın ötesi (her olayda yenilenir; nil → uç yok)
    func bitir(_ no: Int)  // vuruş bitti: tahmini uç silinir
    func sil(_ no: Int)  // o vuruşun ıslak kopyası silinir
    func hepsiniSil()
    var kareSayisi: Int { get }
}

protocol HMSaat: AnyObject {
    var simdi: TimeInterval { get }
    func sonra(_ sn: TimeInterval, _ is_: @escaping () -> Void) -> AnyObject
    func iptalEt(_ belirtec: AnyObject?)
}

final class HMAnaSaat: HMSaat {  // ana kuyruk (UITouch.timestamp ile aynı saat: sistem açılışından beri, uykuyu saymaz)
    var simdi: TimeInterval { ProcessInfo.processInfo.systemUptime }

    func sonra(_ sn: TimeInterval, _ is_: @escaping () -> Void) -> AnyObject {
        let w = DispatchWorkItem(block: is_)
        DispatchQueue.main.asyncAfter(deadline: .now() + sn, execute: w)
        return w
    }

    func iptalEt(_ belirtec: AnyObject?) { (belirtec as? DispatchWorkItem)?.cancel() }
}

// MARK: - Köprü (Kopru.betik'in içinde: window.LiveInkUygulama.hizliMurekkep)

struct HMKopruBayrak: Equatable {
    var kalem: Bool  // Apple Pencil olabilir mi (iPad) — iPhone'da false: web kör testinde 'e' (yalnız kalemde çizen tahmin) aday olmaz
}

extension HizliMurekkep {
    static let kanalAdi = "liveinkHm"  // cevapsız iletiler (HizliMurekkepKanali) — ayar / vurus / bitti / iptal

    // Kopru.betik'e giren JS ifadesi (BETİK'in içinde: 'gonder' orada tanımlı). Sözleşme Android'le AYNI adlar (web public/js/input.js
    // 'y' bölümü) + iOS bayrakları: parmak (parmak vuruşu da katmanın — web SORU133 kancası), tahmin (Apple'ın tahmini var — kör testte 'y8'),
    // kalem (iPad). ayar / vurus / bitti / iptal CEVAPSIZ (hız — Promise yok), durum cevaplı.
    static func betikParcasi(_ b: HMKopruBayrak?) -> String {
        guard let b = b else { return "null" }
        return """
        (function () {
            var k = window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.\(kanalAdi);
            if (!k) return null;
            var y = function (m) { try { k.postMessage(m); return true; } catch (h) { return false; } };
            return Object.freeze({
              parmak: true, tahmin: true, kalem: \(b.kalem ? "true" : "false"),
              ayar: function (o) { return y({ y: 'ayar', o: (o && typeof o === 'object') ? o : {} }); },
              vurus: function (n) { return y({ y: 'vurus', n: Number(n) || 0 }); },
              bitti: function (n) { return y({ y: 'bitti', n: Number(n) || 0 }); },
              iptal: function (n) { return y({ y: 'iptal', n: Number(n) || 0 }); },
              durum: function () { return gonder('hmDurum'); }
            });
          })()
        """
    }
}

// MARK: - Durum makinesi (ana iş parçacığı)

final class HizliMurekkep {
    static let onaySn = 0.150
    static let bittiSn = 0.600
    static let niyetSn = 0.060  // parmak: input.js dokunBekle — 60 ms / 5 CSS px
    static let niyetCss = 5.0
    static var destekli = false  // Metal var mı (HizliMurekkepKatmani.swift kurar) — köprü bayrağı da bu

    var cizici: HMCizici?  // ilk 'acik' ayarda kurulur (Android: if (katman == null) kur())
    var katmanKur: (() -> HMCizici?)?
    var geometri: (() -> HMGeometri?)?
    var gorunurluk: ((Bool) -> Void)?  // katman görünsün mü (ayar kapalıyken gizli — hiç maliyet yok)
    var hizIste: ((Bool) -> Void)?  // vuruş sürerken ekran 120 Hz'de kalsın (CADisplayLink)
    var olculenHz: (() -> Double?)?
    let saat: HMSaat
    private(set) var ayar: HMAyar?

    private struct Vurus {
        let no: Int
        let tur: HMTur
        let bas: Bool
        let tahmin: Bool
        let tahminMs: Int
        let baslaT: TimeInterval
        var webNo = -1  // sayfanın onayı (vurus n); -1 = yok
        var surer = true  // dokunuş ekranda, katman çiziyor
        var onayIs: AnyObject?
        var bittiIs: AnyObject?
        var piksel: Double
    }

    private struct Bekleyen {  // parmak: niyet penceresi (60 ms / 5 CSS px) — henüz çizilmedi
        let kimlik: Int
        let ilk: HMOrnek
        var ornekler: [HMOrnek]
        var is_: AnyObject?
        var webNo = -1
    }

    private var vuruslar: [Vurus] = []  // ıslak kopyası ekranda olanlar (sonuncusu şimdiki)
    private var izlenen: Int?  // şimdiki vuruşun dokunuşu
    private var bekleyen: Bekleyen?
    private var yoksay = false  // ikinci parmak: bütün dokunuşlar kalkana dek yeni vuruş yok
    private var no = 0
    private var gorunur = false

    // sayaçlar (durum — sayfanın tanı rozeti ve ölçüm için; Android'le AYNI adlar)
    private(set) var sVurus = 0
    private(set) var sOnay = 0
    private(set) var sBitti = 0
    private(set) var sZaman = 0
    private(set) var sIptal = 0
    private(set) var sOnaysiz = 0
    private(set) var sAyar = 0
    private(set) var sonHata: String?
    private var tahminTuru: String?

    init(saat: HMSaat = HMAnaSaat()) { self.saat = saat }

    var dinliyor: Bool { ayar != nil || !vuruslar.isEmpty || bekleyen != nil || izlenen != nil || yoksay }  // false → olaylara hiç bakılmaz
    var tahminIsteniyor: Bool { vuruslar.last.map { $0.surer && $0.tahmin } ?? false }
    func izleniyor(_ kimlik: Int) -> Bool { izlenen == kimlik || bekleyen?.kimlik == kimlik }  // (örnekler yalnız bu dokunuş için toplanır)

    // ---------------- köprü (sayfadan) ----------------

    func ayarla(_ o: [String: Any]) {
        sAyar += 1
        guard Self.destekli, let g = geometri?() else { ayar = nil; gorunurlukGuncelle(); return }
        guard let a = HMAyar.coz(o, g) else { ayar = nil; gorunurlukGuncelle(); return }
        if cizici == nil { cizici = katmanKur?() }
        guard cizici != nil else {
            if sonHata == nil { sonHata = "katman kurulamadı" }
            ayar = nil
            return
        }
        ayar = a
        gorunurlukGuncelle()
    }

    func onay(_ n: Int) {  // sayfa bu vuruşu kendi vuruşu olarak başlattı
        if var b = bekleyen, b.webNo < 0 { b.webNo = n; bekleyen = b; cizmeyeBasla(); return }  // (parmak penceresi: sayfa vuruşu açtı — beklenmez)
        guard let i = vuruslar.indices.last, vuruslar[i].webNo < 0, saat.simdi - vuruslar[i].baslaT <= Self.onaySn + 0.002 else { return }
        vuruslar[i].webNo = n
        sOnay += 1
        saat.iptalEt(vuruslar[i].onayIs)
        vuruslar[i].onayIs = nil
        if !vuruslar[i].surer { bittiBekle(i) }
    }

    func bitti(_ n: Int) {  // sayfanın çizgisi ekranda: ıslak kopya silinir
        guard n > 0, let i = vuruslar.firstIndex(where: { $0.webNo == n }) else { return }
        sBitti += 1
        kaldir(i)
    }

    func iptal(_ n: Int) {  // n 0: şimdiki (onaysız) vuruş · n > 0: o vuruş (sayfa vuruşu bıraktı)
        if n == 0, bekleyen != nil { bekleyenBirak(); return }
        if n > 0, let i = vuruslar.firstIndex(where: { $0.webNo == n }) { sIptal += 1; kaldir(i); return }
        if let i = vuruslar.indices.last, vuruslar[i].webNo < 0 { sIptal += 1; kaldir(i) }
    }

    func durakla() {  // uygulamadan çıkış: ıslak çizgi ekranda kalmasın
        bekleyenBirak()
        while !vuruslar.isEmpty { kaldir(vuruslar.count - 1) }
        izlenen = nil
        yoksay = false
        cizici?.hepsiniSil()
        gorunurlukGuncelle()
    }

    func sayfaDegisti() {  // yeni sayfa / içerik süreci kapandı: eski sayfanın ayarı geçmez (yenisi gelince kurulur)
        durakla()
        ayar = nil
        gorunurlukGuncelle()
    }

    func hataBildir(_ metin: String) { sonHata = String(metin.prefix(240)) }

    func durum() -> [String: Any] {
        var d: [String: Any] = [
            "destekli": Self.destekli, "kurulu": cizici != nil, "acik": ayar != nil,
            "vurus": sVurus, "onay": sOnay, "bitti": sBitti, "zamanAsimi": sZaman, "iptal": sIptal, "onaysiz": sOnaysiz, "ayar": sAyar,
            "platform": "ios", "parmak": ayar?.parmak ?? false, "kare": cizici?.kareSayisi ?? 0,
        ]
        if let a = ayar { d["tahminMs"] = a.tahmin ? a.tahminMs : 0 } else { d["tahminMs"] = NSNull() }
        d["tahminci"] = tahminTuru ?? NSNull()
        d["hata"] = sonHata ?? NSNull()
        if let hz = olculenHz?() { d["hz"] = (hz * 10).rounded() / 10 } else { d["hz"] = NSNull() }
        return d
    }

    // ---------------- dokunuşlar (UIWindow.sendEvent — WKWebView'den ÖNCE bakılır; olay yutulmaz) ----------------

    func dokunuslar(_ L: [HMDokunus]) {
        guard dinliyor else { return }
        let ekranda = L.filter { $0.asama == .basladi || $0.asama == .surdu || $0.asama == .durdu }
        // 1) ikinci temas: parmak vuruşu (ve niyet penceresi) biter — kalem vuruşu sürer (sayfanın g27 kuralı: avuç kalemin çizgisini öldürmez)
        if let iz = bekleyen?.kimlik ?? izlenen, L.contains(where: { $0.asama == .basladi && $0.kimlik != iz }) {
            let parmakVurusu = bekleyen != nil || (vuruslar.last.map { $0.surer && $0.tur == .parmak } ?? false)
            if parmakVurusu {
                if bekleyen != nil { bekleyenBirak() }
                if let i = vuruslar.indices.last, vuruslar[i].surer { sIptal += 1; kaldir(i) }
                izlenen = nil
                yoksay = true
            }
        }
        // 2) izlenen dokunuş
        if let b = bekleyen, let d = L.first(where: { $0.kimlik == b.kimlik }) {
            bekleyenIsle(d)
        } else if let iz = izlenen, let d = L.first(where: { $0.kimlik == iz }) {
            vurusIsle(d)
        }
        // 3) yeni vuruş
        if izlenen == nil, bekleyen == nil, !yoksay, let d = L.first(where: { $0.asama == .basladi }) {
            switch d.tur {
            case .kalem: if ekranda.filter({ $0.tur == .kalem }).count == 1 { baslat(d) }  // (avuç / parmak ekrandayken de kalem başlar)
            case .parmak: if ekranda.count == 1 { baslat(d) }  // (başka bir şey ekrandayken parmak vuruşu yok — sayfa da açmaz)
            case .diger: break
            }
        }
        if ekranda.isEmpty { yoksay = false }
    }

    private func baslat(_ d: HMDokunus) {
        guard let a = ayar, cizici != nil, let ilk = d.ornekler.first else { return }
        guard a.alan.contains(CGPoint(x: ilk.x, y: ilk.y)) else { return }
        switch d.tur {
        case .kalem:
            izlenen = d.kimlik
            vurusAc(.kalem, d.ornekler, webNo: -1)
        case .parmak:
            guard a.parmak else { return }
            let kimlik = d.kimlik
            var b = Bekleyen(kimlik: kimlik, ilk: ilk, ornekler: d.ornekler)
            b.is_ = saat.sonra(Self.niyetSn) { [weak self] in
                guard let self = self, self.bekleyen?.kimlik == kimlik else { return }
                self.cizmeyeBasla()
            }
            bekleyen = b
        case .diger:
            break
        }
    }

    private func bekleyenIsle(_ d: HMDokunus) {
        guard var b = bekleyen else { return }
        switch d.asama {
        case .surdu:
            b.ornekler += d.ornekler
            bekleyen = b
            if let son = d.ornekler.last, let a = ayar, hypot(son.x - b.ilk.x, son.y - b.ilk.y) / max(a.olcek, 0.01) >= Self.niyetCss {
                cizmeyeBasla()
            }
        case .bitti:  // pencere dolmadan kalktı = nokta (sayfa da kalkışta vuruşu açıp kapatır)
            cizmeyeBasla()
            if let i = vuruslar.indices.last, vuruslar[i].surer { vurusBitti(i) }
        case .iptal:
            bekleyenBirak()
        case .basladi, .durdu:
            break
        }
    }

    private func bekleyenBirak() {
        guard let b = bekleyen else { return }
        saat.iptalEt(b.is_)
        bekleyen = nil
        gorunurlukGuncelle()
    }

    private func cizmeyeBasla() {  // parmak: niyet penceresi doldu (ya da sayfa vuruşu açtı)
        guard let b = bekleyen else { return }
        saat.iptalEt(b.is_)
        bekleyen = nil
        izlenen = b.kimlik
        vurusAc(.parmak, b.ornekler, webNo: b.webNo)
    }

    private func vurusAc(_ tur: HMTur, _ ornekler: [HMOrnek], webNo: Int) {
        guard let a = ayar, let cz = cizici, let ilk = ornekler.first else { izlenen = nil; return }
        no += 1
        sVurus += 1
        let bas = a.bas && tur == .kalem && ilk.p > 0  // (input.js startStroke: basınç yalnız kalemde ve ilk basınç > 0)
        let px = a.piksel
        let ca = HMCizimAyari(renk: a.renk, w: a.w, bas: bas,
                              alanPx: CGRect(x: a.alan.minX * CGFloat(px), y: a.alan.minY * CGFloat(px), width: a.alan.width * CGFloat(px), height: a.alan.height * CGFloat(px)),
                              sanal: a.sanal, tahminPx: a.tahminPx)
        var v = Vurus(no: no, tur: tur, bas: bas, tahmin: a.tahmin, tahminMs: a.tahminMs, baslaT: saat.simdi, piksel: px)
        v.webNo = webNo
        let bu = no
        if webNo >= 0 { sOnay += 1 } else {
            v.onayIs = saat.sonra(Self.onaySn) { [weak self] in self?.onaySuresiDoldu(bu) }
        }
        vuruslar.append(v)
        gorunurlukGuncelle()
        hizIste?(true)
        cz.basla(bu, ca, HMNokta(x: ilk.x * px, y: ilk.y * px, p: bas ? Self.basinc(ilk.p, ilk: true) : 0.5))
        if ornekler.count > 1 { cz.noktalar(bu, ornekler.dropFirst().map { nokta($0, v) }, tahmin: nil) }
    }

    private func vurusIsle(_ d: HMDokunus) {
        guard let i = vuruslar.indices.last, vuruslar[i].surer else { izlenen = nil; return }
        let v = vuruslar[i]
        switch d.asama {
        case .surdu:
            guard !d.ornekler.isEmpty else { return }
            cizici?.noktalar(v.no, d.ornekler.map { nokta($0, v) }, tahmin: tahminNoktalari(d, v))
        case .bitti:  // (sayfa da kalkışta nokta eklemez: finishStroke)
            vurusBitti(i)
        case .iptal:
            sIptal += 1
            kaldir(i)
        case .basladi, .durdu:
            break
        }
    }

    private func vurusBitti(_ i: Int) {
        vuruslar[i].surer = false
        izlenen = nil
        cizici?.bitir(vuruslar[i].no)  // tahmini uç silinir
        if vuruslar[i].webNo >= 0 { bittiBekle(i) }  // (onaysızsa: onay süresi dolunca silinir — kısa parmak vuruşunda onay kalkıştan sonra gelebilir)
    }

    private func bittiBekle(_ i: Int) {
        let bu = vuruslar[i].no
        saat.iptalEt(vuruslar[i].bittiIs)
        vuruslar[i].bittiIs = saat.sonra(Self.bittiSn) { [weak self] in self?.bittiSuresiDoldu(bu) }
    }

    private func onaySuresiDoldu(_ n: Int) {
        guard let i = vuruslar.firstIndex(where: { $0.no == n }), vuruslar[i].webNo < 0 else { return }
        sOnaysiz += 1
        kaldir(i)
    }

    private func bittiSuresiDoldu(_ n: Int) {
        guard let i = vuruslar.firstIndex(where: { $0.no == n }), !vuruslar[i].surer else { return }
        sZaman += 1
        kaldir(i)
    }

    private func kaldir(_ i: Int) {
        guard vuruslar.indices.contains(i) else { return }
        let v = vuruslar.remove(at: i)
        saat.iptalEt(v.onayIs)
        saat.iptalEt(v.bittiIs)
        if v.surer { izlenen = nil }
        cizici?.sil(v.no)
        gorunurlukGuncelle()
    }

    private func nokta(_ o: HMOrnek, _ v: Vurus) -> HMNokta {
        HMNokta(x: o.x * v.piksel, y: o.y * v.piksel, p: v.bas ? Self.basinc(o.p, ilk: false) : 0.5)
    }

    static func basinc(_ p: Double, ilk: Bool) -> Double {  // input.js: ilk nokta Math.round(p × 100) / 100 · sonrakiler Math.round((p || 0,5) × 100) / 100
        let q = (!ilk && p <= 0) ? 0.5 : min(1, max(0, p))
        return (q * 100).rounded() / 100
    }

    // Apple'ın tahmini (predictedTouches): yalnız son gerçek örnekten en çok tahminMs ilerisine kadarki örnekler; sınırı aşan ilk örneğe doğru
    // tam sınıra dek ara değer (Android tahminAl'ın eşi). Boy sınırı (30 CSS px) çizicide.
    private func tahminNoktalari(_ d: HMDokunus, _ v: Vurus) -> [HMNokta]? {
        guard v.tahmin, let son = d.ornekler.last, !d.tahmin.isEmpty else { return nil }
        if tahminTuru == nil { tahminTuru = "apple" }
        let sinir = son.t + Double(v.tahminMs) / 1000
        var L: [HMNokta] = []
        var onceki = son
        for q in d.tahmin {
            if q.t <= sinir + 0.0005 { L.append(HMNokta(x: q.x * v.piksel, y: q.y * v.piksel, p: 0.5)); onceki = q; continue }
            let u = q.t > onceki.t ? (sinir - onceki.t) / (q.t - onceki.t) : 0
            if u > 0, sinir - onceki.t > 0.0005 {  // (sınıra 0,5 ms'den az kaldıysa ara nokta eklenmez — öncekinin üstüne düşerdi)
                let k = min(1, u)
                L.append(HMNokta(x: (onceki.x + (q.x - onceki.x) * k) * v.piksel, y: (onceki.y + (q.y - onceki.y) * k) * v.piksel, p: 0.5))
            }
            break
        }
        return L.isEmpty ? nil : L
    }

    private func gorunurlukGuncelle() {
        let olsun = ayar != nil || !vuruslar.isEmpty
        if vuruslar.isEmpty && bekleyen == nil { hizIste?(false) }
        guard olsun != gorunur else { return }
        gorunur = olsun
        gorunurluk?(olsun)
    }
}
