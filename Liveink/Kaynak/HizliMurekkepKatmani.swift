import Metal
import QuartzCore
import UIKit
import WebKit

// SORU133 (Hat HMI) DENEME — hızlı mürekkebin iOS parçaları (durum makinesi ve eğri: HizliMurekkep.swift):
// - HizliMurekkepKatmani: WKWebView'in ÜSTÜNDE şeffaf CAMetalLayer; dokunuş ALMAZ (hitTest nil → dokunuş altındaki WKWebView'e gider).
//   Android'in LowLatencyCanvasView'i (ön tampona doğrudan çizim) iOS'ta üçüncü taraf uygulamaya açık değil; en az gecikmeli yol: CA işlemini
//   beklemeden sunulan Metal (presentsWithTransaction = false), çift tampon (maximumDrawableCount = 2), dokunuş gelir gelmez kendi kuyruğunda
//   çiz + sun (nextDrawable beklerse ana iş parçacığı değil çizim kuyruğu bekler). Vuruş sürerken ekran 120 Hz'de kalsın diye CADisplayLink
//   (Info.plist › CADisableMinimumFrameDurationOnPhone olmadan iPhone 60 Hz'e kısılır). Sayfa (WKWebView) iPhone'da 60 Hz'de çizer.
// - HMCizer: her karede vuruşların bütün parçaları yeniden — yuvarlak uçlu kapsüller (SDF, örnekli çizim), aynı renkte MAX karışım
//   (eklemlerde koyulaşma yok — canvas'ın tek yol çizgisi gibi), makas = sayfanın ekrandaki yeri (Android clipRect).
// - LiveinkPencere: sendEvent dokunuşlara WKWebView'den ÖNCE bakar (Android'in dispatchTouchEvent'i) — olay YUTULMAZ, aynen gönderilir.
// - HizliMurekkepKanali: köprünün CEVAPSIZ iletileri (ayar / vurus / bitti / iptal — Promise yok, hız için); durum Kopru'da (hmDurum).

// MARK: - Metal çizici (kendi kuyruğunda)

struct HMParcaGPU {  // (x0, y0, x1, y1) katman pikseli · ek.x = kalınlık (px)
    var uc: SIMD4<Float>
    var ek: SIMD4<Float>
}

struct HMOrtakGPU {
    var boyut: SIMD2<Float>
    var bos: SIMD2<Float>
    var renk: SIMD4<Float>
}

final class HMCizer: HMCizici {
    static let golgelendirici = """
    #include <metal_stdlib>
    using namespace metal;
    struct Parca { float4 uc; float4 ek; };
    struct Ortak { float2 boyut; float2 bos; float4 renk; };
    struct Cik { float4 konum [[position]]; float2 a [[flat]]; float2 b [[flat]]; float r [[flat]]; };
    vertex Cik hm_tepe(uint vid [[vertex_id]], uint iid [[instance_id]], const device Parca *P [[buffer(0)]], constant Ortak &O [[buffer(1)]]) {
        Parca q = P[iid];
        float2 a = q.uc.xy, b = q.uc.zw;
        float r = max(q.ek.x * 0.5, 0.25);
        float2 d = b - a;
        float L = length(d);
        float2 u = L > 0.0001 ? d / L : float2(1.0, 0.0);
        float2 n = float2(-u.y, u.x);
        float m = r + 1.5;
        float2 k;
        if (vid == 0) k = a - u * m - n * m;
        else if (vid == 1) k = a - u * m + n * m;
        else if (vid == 2) k = b + u * m - n * m;
        else k = b + u * m + n * m;
        Cik c;
        c.konum = float4(k.x / O.boyut.x * 2.0 - 1.0, 1.0 - k.y / O.boyut.y * 2.0, 0.0, 1.0);
        c.a = a; c.b = b; c.r = r;
        return c;
    }
    fragment float4 hm_parca(Cik c [[stage_in]], constant Ortak &O [[buffer(1)]]) {
        float2 p = c.konum.xy;
        float2 pa = p - c.a, ba = c.b - c.a;
        float h = clamp(dot(pa, ba) / max(dot(ba, ba), 0.000001), 0.0, 1.0);
        float uz = length(pa - ba * h);
        float kapsam = clamp(c.r - uz + 0.5, 0.0, 1.0);
        if (kapsam <= 0.0) discard_fragment();
        return O.renk * kapsam;
    }
    """

    private enum Komut {
        case basla(Int, HMCizimAyari, HMNokta)
        case noktalar(Int, [HMNokta], [HMNokta]?)
        case bitir(Int)
        case sil(Int)
        case hepsiniSil
        case tazele
    }

    private final class CizimVurusu {
        let ayar: HMCizimAyari
        var P: [HMNokta] = []
        var parcalar: [HMParcaGPU] = []
        var tahmin: [HMParcaGPU] = []
        init(_ a: HMCizimAyari) { ayar = a }
    }

    let aygit: MTLDevice
    let sira = DispatchQueue(label: "com.liveink.hizli-murekkep", qos: .userInteractive)
    weak var katman: CAMetalLayer?
    var hataOldu: ((String) -> Void)?
    private let komutKuyrugu: MTLCommandQueue
    private let boruHatti: MTLRenderPipelineState
    private let kilit = NSLock()
    private var bekleyenKomutlar: [Komut] = []
    private var planli = false
    private var kare = 0
    // (yalnız çizim kuyruğunda)
    private var vuruslar: [(no: Int, v: CizimVurusu)] = []
    private var tamponlar: [MTLBuffer?] = [nil, nil, nil]
    private var tamponSirasi = 0
    private let ucusta = DispatchSemaphore(value: 3)
    private var egri: [HMNokta] = []

    init?(aygit: MTLDevice) {
        guard let kk = aygit.makeCommandQueue() else { return nil }
        let kutuphane: MTLLibrary
        do { kutuphane = try aygit.makeLibrary(source: Self.golgelendirici, options: nil) } catch { return nil }
        guard let tf = kutuphane.makeFunction(name: "hm_tepe"), let pf = kutuphane.makeFunction(name: "hm_parca") else { return nil }
        let t = MTLRenderPipelineDescriptor()
        t.vertexFunction = tf
        t.fragmentFunction = pf
        guard let c = t.colorAttachments[0] else { return nil }
        c.pixelFormat = .bgra8Unorm
        c.isBlendingEnabled = true
        c.rgbBlendOperation = .max
        c.alphaBlendOperation = .max
        c.sourceRGBBlendFactor = .one
        c.destinationRGBBlendFactor = .one
        c.sourceAlphaBlendFactor = .one
        c.destinationAlphaBlendFactor = .one
        guard let bh = try? aygit.makeRenderPipelineState(descriptor: t) else { return nil }
        self.aygit = aygit
        komutKuyrugu = kk
        boruHatti = bh
    }

    var kareSayisi: Int {
        kilit.lock()
        defer { kilit.unlock() }
        return kare
    }

    func basla(_ no: Int, _ a: HMCizimAyari, _ ilk: HMNokta) { ekle(.basla(no, a, ilk)) }
    func noktalar(_ no: Int, _ yeni: [HMNokta], tahmin: [HMNokta]?) { ekle(.noktalar(no, yeni, tahmin)) }
    func bitir(_ no: Int) { ekle(.bitir(no)) }
    func sil(_ no: Int) { ekle(.sil(no)) }
    func hepsiniSil() { ekle(.hepsiniSil) }
    func tazele() { ekle(.tazele) }  // boyut değişti: yeniden çiz

    private func ekle(_ k: Komut) {
        kilit.lock()
        bekleyenKomutlar.append(k)
        let planla = !planli
        planli = true
        kilit.unlock()
        if planla { sira.async { [weak self] in self?.isle() } }
    }

    private func isle() {  // (çizim kuyruğu) birikmiş komutlar → tek kare
        guard komutlariUygula(), let k = katman, let cizilecek = k.nextDrawable() else { return }
        kareyiCiz(hedef: cizilecek.texture, sun: cizilecek)
    }

    @discardableResult
    func komutlariUygula() -> Bool {  // (çizim kuyruğu)
        kilit.lock()
        let L = bekleyenKomutlar
        bekleyenKomutlar.removeAll(keepingCapacity: true)
        planli = false
        kilit.unlock()
        var degisti = false
        for k in L where uygula(k) { degisti = true }
        return degisti
    }

    private func uygula(_ k: Komut) -> Bool {
        switch k {
        case let .basla(no, a, ilk):
            let v = CizimVurusu(a)
            v.P.append(ilk)
            parcaEkle(v, ilk, HMNokta(x: ilk.x + 0.01, y: ilk.y, p: ilk.p), kalinlik(a, ilk.p))  // ilk nokta: yuvarlak nokta (draw.js: tek noktalı vuruş x + 0,01'e çizgi)
            vuruslar.removeAll { $0.no == no }
            vuruslar.append((no: no, v: v))
            return true
        case let .noktalar(no, yeni, tahmin):
            guard let v = vuruslar.last(where: { $0.no == no })?.v else { return false }
            let ilkYeni = v.P.count
            v.P.append(contentsOf: yeni)
            if ilkYeni > 0, v.P.count > ilkYeni {  // input.js drawSegmentsFrom(s, fromIdx): fromIdx − 1'den egriAc ile
                egri.removeAll(keepingCapacity: true)
                HMEgri.ac(v.P, ilkYeni - 1, v.P.count - 1, sanal: v.ayar.sanal, &egri)
                if egri.count > 1 {
                    for i in 1..<egri.count { parcaEkle(v, egri[i - 1], egri[i], kalinlik(v.ayar, (egri[i - 1].p + egri[i].p) / 2)) }
                }
            }
            v.tahmin.removeAll(keepingCapacity: true)
            if let t = tahmin, let son = v.P.last { tahminEkle(v, son, t) }
            return true
        case let .bitir(no):
            guard let v = vuruslar.last(where: { $0.no == no })?.v, !v.tahmin.isEmpty else { return false }
            v.tahmin.removeAll()
            return true
        case let .sil(no):
            let n = vuruslar.count
            vuruslar.removeAll { $0.no == no }
            return vuruslar.count != n
        case .hepsiniSil:
            vuruslar.removeAll()
            return true
        case .tazele:
            return true
        }
    }

    private func kalinlik(_ a: HMCizimAyari, _ p: Double) -> Double { a.bas ? a.w * (0.35 + 1.1 * p) : a.w }  // cizim-cekirdek.js segW

    private func parcaEkle(_ v: CizimVurusu, _ a: HMNokta, _ b: HMNokta, _ w: Double) {
        v.parcalar.append(HMParcaGPU(uc: SIMD4<Float>(Float(a.x), Float(a.y), Float(b.x), Float(b.y)), ek: SIMD4<Float>(Float(w), 0, 0, 0)))
    }

    private func tahminEkle(_ v: CizimVurusu, _ son: HMNokta, _ t: [HMNokta]) {  // son gerçek noktadan tahmin edilen noktalara düz, son noktanın kalınlığıyla (en çok tahminPx)
        let w = kalinlik(v.ayar, son.p)
        var x = son.x, y = son.y, kalan = v.ayar.tahminPx
        for q in t {
            guard kalan > 0.01 else { break }
            var qx = q.x, qy = q.y
            let d = hypot(qx - x, qy - y)
            if d < 0.01 { continue }
            if d > kalan { qx = x + (qx - x) * kalan / d; qy = y + (qy - y) * kalan / d }
            v.tahmin.append(HMParcaGPU(uc: SIMD4<Float>(Float(x), Float(y), Float(qx), Float(qy)), ek: SIMD4<Float>(Float(w), 0, 0, 0)))
            kalan -= min(d, kalan)
            x = qx
            y = qy
        }
    }

    // (çizim kuyruğu) vuruşların bütün parçaları hedefe — gerçek yolda hedef = ekranın çizilebilir tamponu (sun); ekran dışı dokuya da çizer
    func kareyiCiz(hedef: MTLTexture, sun cizilecek: CAMetalDrawable?, bitince: ((MTLCommandBuffer) -> Void)? = nil) {
        let W = hedef.width, H = hedef.height
        let rp = MTLRenderPassDescriptor()
        rp.colorAttachments[0].texture = hedef
        rp.colorAttachments[0].loadAction = .clear
        rp.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        rp.colorAttachments[0].storeAction = .store
        guard let cb = komutKuyrugu.makeCommandBuffer(), let enc = cb.makeRenderCommandEncoder(descriptor: rp) else {
            hataOldu?("Metal komut tamponu kurulamadı")
            return
        }
        var tum: [HMParcaGPU] = []
        var dilimler: [(bas: Int, n: Int, a: HMCizimAyari)] = []
        for (_, v) in vuruslar {
            let bas = tum.count
            tum += v.parcalar
            tum += v.tahmin
            if tum.count > bas { dilimler.append((bas: bas, n: tum.count - bas, a: v.ayar)) }
        }
        var tamponVar = false
        if !tum.isEmpty, W > 0, H > 0 {
            ucusta.wait()
            if let tb = tamponAl(tum.count * MemoryLayout<HMParcaGPU>.stride) {
                tamponVar = true
                tum.withUnsafeBytes { kaynak in
                    if let k = kaynak.baseAddress { tb.contents().copyMemory(from: k, byteCount: kaynak.count) }
                }
                enc.setRenderPipelineState(boruHatti)
                for d in dilimler {
                    guard let kes = Self.makas(d.a.alanPx, W, H) else { continue }
                    enc.setScissorRect(kes)
                    var o = HMOrtakGPU(boyut: SIMD2<Float>(Float(W), Float(H)), bos: SIMD2<Float>(0, 0),
                                       renk: SIMD4<Float>(Float(d.a.renk.r), Float(d.a.renk.g), Float(d.a.renk.b), 1))
                    enc.setVertexBuffer(tb, offset: d.bas * MemoryLayout<HMParcaGPU>.stride, index: 0)
                    enc.setVertexBytes(&o, length: MemoryLayout<HMOrtakGPU>.stride, index: 1)
                    enc.setFragmentBytes(&o, length: MemoryLayout<HMOrtakGPU>.stride, index: 1)
                    enc.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: d.n)
                }
            } else {
                ucusta.signal()
                hataOldu?("Metal tamponu ayrılamadı")
            }
        }
        enc.endEncoding()
        if let c = cizilecek { cb.present(c) }
        let sem: DispatchSemaphore? = tamponVar ? ucusta : nil
        let hata = hataOldu
        cb.addCompletedHandler { c in
            sem?.signal()
            if c.status == .error { hata?("GPU: " + (c.error.map { String(describing: $0) } ?? "?")) }
            bitince?(c)
        }
        cb.commit()
        kilit.lock()
        kare += 1
        kilit.unlock()
    }

    private func tamponAl(_ bayt: Int) -> MTLBuffer? {
        tamponSirasi = (tamponSirasi + 1) % tamponlar.count
        if let t = tamponlar[tamponSirasi], t.length >= bayt { return t }
        var boy = 64 * 1024
        while boy < bayt { boy *= 2 }
        let t = aygit.makeBuffer(length: boy, options: .storageModeShared)
        tamponlar[tamponSirasi] = t
        return t
    }

    static func makas(_ r: CGRect, _ W: Int, _ H: Int) -> MTLScissorRect? {
        guard r.minX.isFinite, r.minY.isFinite, r.maxX.isFinite, r.maxY.isFinite else { return nil }
        let x0 = max(0, min(W, Int(r.minX.rounded(.down)))), y0 = max(0, min(H, Int(r.minY.rounded(.down))))
        let x1 = max(0, min(W, Int(r.maxX.rounded(.up)))), y1 = max(0, min(H, Int(r.maxY.rounded(.up))))
        guard x1 > x0, y1 > y0 else { return nil }
        return MTLScissorRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0)
    }
}

// MARK: - Katman görünümü (WKWebView'in üstünde, dokunuş almaz)

final class HizliMurekkepKatmani: UIView {
    static let metalVar: Bool = MTLCreateSystemDefaultDevice() != nil

    override class var layerClass: AnyClass { CAMetalLayer.self }

    let cizer: HMCizer

    init?(aygit: MTLDevice? = MTLCreateSystemDefaultDevice()) {
        guard let a = aygit, let c = HMCizer(aygit: a) else { return nil }
        cizer = c
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        isOpaque = false
        backgroundColor = .clear
        isAccessibilityElement = false
        accessibilityElementsHidden = true
        guard let m = layer as? CAMetalLayer else { return nil }
        m.device = a
        m.pixelFormat = .bgra8Unorm
        m.framebufferOnly = true
        m.isOpaque = false
        m.presentsWithTransaction = false
        m.maximumDrawableCount = 2
        m.allowsNextDrawableTimeout = true
        m.colorspace = CGColorSpace(name: CGColorSpace.sRGB)  // (sayfanın tuvali sRGB)
        c.katman = m
    }

    required init?(coder: NSCoder) { return nil }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if let s = window?.screen.scale, s > 0 { contentScaleFactor = s }
        boyutGuncelle()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        boyutGuncelle()
    }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? { nil }  // dokunuşları HİÇ almaz: altındaki WKWebView'e gider

    override func point(inside point: CGPoint, with event: UIEvent?) -> Bool { false }

    private func boyutGuncelle() {
        guard let m = layer as? CAMetalLayer else { return }
        let s = contentScaleFactor > 0 ? contentScaleFactor : 1
        m.contentsScale = s
        let boyut = CGSize(width: max(1, (bounds.width * s).rounded()), height: max(1, (bounds.height * s).rounded()))
        if m.drawableSize != boyut {
            m.drawableSize = boyut
            cizer.tazele()
        }
    }
}

// MARK: - Ekran hızı (vuruş sürerken 120 Hz iste; ölçülen kare hızı durum'da 'hz')

final class HMEkranHizi: NSObject {
    private var bag: CADisplayLink?
    private var basT: CFTimeInterval = 0
    private var sayac = 0
    private(set) var olculenHz: Double?

    func ac() {
        if bag == nil {
            let b = CADisplayLink(target: HMZayifHedef(self), selector: #selector(HMZayifHedef.tik(_:)))
            b.preferredFrameRateRange = CAFrameRateRange(minimum: 80, maximum: 120, preferred: 120)
            b.isPaused = true
            b.add(to: .main, forMode: .common)
            bag = b
        }
        guard let b = bag, b.isPaused else { return }
        basT = 0
        sayac = 0
        b.isPaused = false
    }

    func kapat() { bag?.isPaused = true }

    fileprivate func tik(_ b: CADisplayLink) {
        if basT == 0 { basT = b.timestamp; sayac = 0; return }
        sayac += 1
        let gecen = b.timestamp - basT
        if gecen >= 0.2 { olculenHz = Double(sayac) / gecen }
    }

    deinit { bag?.invalidate() }
}

private final class HMZayifHedef: NSObject {  // (CADisplayLink hedefini güçlü tutar — döngü olmasın)
    weak var sahip: HMEkranHizi?
    init(_ s: HMEkranHizi) { sahip = s }
    @objc func tik(_ b: CADisplayLink) { sahip?.tik(b) }
}

// MARK: - Pencere (dokunuşlara WKWebView'den ÖNCE bakılır — olay YUTULMAZ)

final class LiveinkPencere: UIWindow {
    var dokunusGozcusu: ((UIEvent) -> Void)?

    override func sendEvent(_ event: UIEvent) {
        if event.type == .touches { dokunusGozcusu?(event) }  // (yalnız bakar — olay aşağıda AYNEN gönderilir)
        super.sendEvent(event)
    }
}

// MARK: - Köprünün cevapsız iletileri (window.webkit.messageHandlers.liveinkHm)

final class HizliMurekkepKanali: NSObject, WKScriptMessageHandler {
    weak var hm: HizliMurekkep?

    init(_ hm: HizliMurekkep) {
        self.hm = hm
        super.init()
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.frameInfo.isMainFrame, Ayarlar.bizimAd(message.frameInfo.securityOrigin.host),
              let g = message.body as? [String: Any], let y = g["y"] as? String, let hm = hm else { return }
        switch y {
        case "ayar": hm.ayarla(g["o"] as? [String: Any] ?? [:])
        case "vurus": hm.onay(HMSayi.tam(g["n"]))
        case "bitti": hm.bitti(HMSayi.tam(g["n"]))
        case "iptal": hm.iptal(HMSayi.tam(g["n"]))
        default: break
        }
    }
}

// MARK: - UIKit uyarlayıcı: UIEvent → HMDokunus (coalesced + predicted), geometri

extension HizliMurekkep {
    @MainActor
    func olay(_ e: UIEvent, gorunum: UIView) {
        guard dinliyor, let tum = e.allTouches, !tum.isEmpty else { return }
        let tahminli = tahminIsteniyor
        var L: [HMDokunus] = []
        L.reserveCapacity(tum.count)
        for t in tum {
            let asama: HMAsama
            switch t.phase {
            case .began: asama = .basladi
            case .moved: asama = .surdu
            case .stationary: asama = .durdu
            case .ended: asama = .bitti
            case .cancelled: asama = .iptal
            default: continue
            }
            let tur: HMTur = t.type == .pencil ? .kalem : (t.type == .direct ? .parmak : .diger)
            var d = HMDokunus(kimlik: ObjectIdentifier(t).hashValue, asama: asama, tur: tur)
            if asama == .basladi || (asama == .surdu && izleniyor(d.kimlik)) {
                for c in e.coalescedTouches(for: t) ?? [t] { d.ornekler.append(Self.ornek(c, gorunum, tur)) }
                if asama == .surdu, tahminli {
                    for c in e.predictedTouches(for: t) ?? [] { d.tahmin.append(Self.ornek(c, gorunum, tur)) }
                }
            }
            L.append(d)
        }
        dokunuslar(L)
    }

    @MainActor
    static func ornek(_ c: UITouch, _ g: UIView, _ tur: HMTur) -> HMOrnek {
        let p = c.location(in: g)
        var f = 0.0
        if tur == .kalem, c.maximumPossibleForce > 0 { f = Double(c.force / c.maximumPossibleForce) }  // (WebKit'in PointerEvent.pressure'ı — iPad'de ölçülecek)
        return HMOrnek(x: Double(p.x), y: Double(p.y), p: f, t: c.timestamp)
    }

    // sayfanın istemci (CSS px) koordinatı → WKWebView noktası: görünen alanın sol üstü (contentOffset + adjustedContentInset — güvenli alan)
    // + istemci × zoomScale. Katman WKWebView'le aynı çerçevede (aynı kısıtlar).
    @MainActor
    static func geometri(webView w: WKWebView) -> HMGeometri {
        let sv = w.scrollView
        let z = sv.zoomScale > 0 ? Double(sv.zoomScale) : 1
        let ic = sv.adjustedContentInset
        let koken = sv.convert(CGPoint(x: sv.contentOffset.x + ic.left, y: sv.contentOffset.y + ic.top), to: w)
        let s = w.window?.screen.scale ?? w.traitCollection.displayScale
        return HMGeometri(koken: koken, olcek: z, piksel: Double(s > 0 ? s : 1))
    }
}

// MARK: - Ana görünüme kısa kancalar (AnaGorunumDenetleyici viewDidLoad → hmBagla; Uygulama.swift → hmOlay)

extension AnaGorunumDenetleyici {
    func hmBagla() {
        HizliMurekkep.destekli = HizliMurekkepKatmani.metalVar
        let hm = hizliMurekkep
        hm.geometri = { [weak self] in
            guard let w = self?.webView else { return nil }
            return HizliMurekkep.geometri(webView: w)
        }
        hm.katmanKur = { [weak self] in self?.hmKatmaniKur() }
        let hiz = HMEkranHizi()
        hm.hizIste = { acik in if acik { hiz.ac() } else { hiz.kapat() } }
        hm.olculenHz = { hiz.olculenHz }
        NotificationCenter.default.addObserver(self, selector: #selector(hmArkayaGitti), name: UIApplication.willResignActiveNotification, object: nil)
    }

    func hmOlay(_ e: UIEvent) {
        guard let w = webView else { return }
        hizliMurekkep.olay(e, gorunum: w)
    }

    @objc private func hmArkayaGitti() { hizliMurekkep.durakla() }  // uygulamadan çıkış: ıslak çizgi ekranda kalmasın (Android onPause)

    private func hmKatmaniKur() -> HMCizici? {
        guard let w = webView, let k = HizliMurekkepKatmani() else {
            hizliMurekkep.hataBildir("Metal katmanı kurulamadı")
            return nil
        }
        k.translatesAutoresizingMaskIntoConstraints = false
        k.isHidden = true
        view.insertSubview(k, aboveSubview: w)
        NSLayoutConstraint.activate([
            k.topAnchor.constraint(equalTo: w.topAnchor),
            k.bottomAnchor.constraint(equalTo: w.bottomAnchor),
            k.leadingAnchor.constraint(equalTo: w.leadingAnchor),
            k.trailingAnchor.constraint(equalTo: w.trailingAnchor),
        ])
        view.layoutIfNeeded()
        hizliMurekkep.gorunurluk = { [weak k] acik in k?.isHidden = !acik }
        k.cizer.hataOldu = { [weak self] m in DispatchQueue.main.async { self?.hizliMurekkep.hataBildir(m) } }
        return k.cizer
    }
}
