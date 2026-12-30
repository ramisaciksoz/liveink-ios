import Foundation
import os
import WebKit

final class DenemeModu {
    let sunucu: Sunucu?
    let tur: String
    let yol: String?
    let tikla: String?
    let betik: String?  // ekran görüntüsü kipi: yüklenince çalışan sayfa betiği (-liveinkJS)
    private var calisti = false
    private var tiklandi = false
    private var iframeYuklendi = false
    private var olaylar: [[String: String]] = []
    private let baslangic = Date()
    private var altCerceveler: [[String: Any]] = []
    private let gunluk = Logger(subsystem: Ayarlar.kimlik, category: "deneme")

    init(sunucu: Sunucu?, tur: String, yol: String? = nil, tikla: String? = nil, betik: String? = nil) {
        self.sunucu = sunucu
        self.tur = tur
        self.yol = yol
        self.tikla = tikla
        self.betik = betik
    }

    static func argumanlardan() -> DenemeModu? {
        let ayar = UserDefaults.standard
        guard ayar.bool(forKey: "liveinkDeneme") else { return nil }
        let sunucu = ayar.string(forKey: "liveinkSunucu").flatMap(Sunucu.init(rawValue:))
        let tur = ayar.string(forKey: "liveinkTur") ?? "canli"
        let yol = ayar.string(forKey: "liveinkYol").flatMap { $0.isEmpty ? nil : $0 }
        let tikla = ayar.string(forKey: "liveinkTikla").flatMap { $0.isEmpty ? nil : $0 }
        let betik = ayar.string(forKey: "liveinkJS").flatMap { $0.isEmpty ? nil : $0 }
        return DenemeModu(sunucu: sunucu, tur: tur, yol: yol, tikla: tikla, betik: betik)
    }

    func kaydet(olay: String, deger: String) {
        gunluk.info("\(olay, privacy: .public): \(deger, privacy: .public)")
        olaylar.append(["olay": olay, "deger": deger, "zaman": String(format: "%.1f", Date().timeIntervalSince(baslangic))])
        if tur == "baglanti" { yaz(["tur": tur, "olaylar": olaylar]) }  // bağlantı ekranı denemesi: sayfa hiç yüklenmez, her olayda yazılır
    }

    func altCerceveIstegi(_ url: URL) {
        altCerceveler.append(["tur": "istek", "adres": url.absoluteString])
    }

    func altCerceveYaniti(_ url: URL, durum: Int) {
        altCerceveler.append(["tur": "yanit", "adres": url.absoluteString, "durum": durum])
    }

    func sayfaYuklendi(_ denetleyici: AnaGorunumDenetleyici) {
        if tur == "ekran" {  // mağaza ekran görüntüsü: ölçüm yok (paylaş penceresi açmasın), yalnız betik
            guard !calisti else { return }
            calisti = true
            guard let betik = betik else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self, weak denetleyici] in
                guard let self = self, let gorunum = denetleyici?.webView else { return }
                gorunum.callAsyncJavaScript(betik, arguments: [:], in: nil, in: .page) { sonuc in
                    switch sonuc {
                    case let .success(deger): self.kaydet(olay: "betik", deger: String(describing: deger))
                    case let .failure(hata): self.kaydet(olay: "betik", deger: "HATA \(hata)")
                    }
                    self.yaz(["tur": self.tur, "olaylar": self.olaylar])
                }
            }
            return
        }
        if tur == "iframe" {
            if !iframeYuklendi {
                iframeYuklendi = true
                denetleyici.webView.loadHTMLString(DenemeModu.iframeSayfasi, baseURL: Sunucu.canli.adres)
                return
            }
        }
        if let tikla = tikla, !tiklandi {
            tiklandi = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self, weak denetleyici] in
                guard let self = self, let gorunum = denetleyici?.webView else { return }
                gorunum.callAsyncJavaScript(DenemeModu.tiklaBetigi, arguments: ["metinler": tikla], in: nil, in: .page) { sonuc in
                    switch sonuc {
                    case let .success(deger): self.kaydet(olay: "tikla", deger: String(describing: deger))
                    case let .failure(hata): self.kaydet(olay: "tikla", deger: "HATA \(hata)")
                    }
                }
            }
        }
        guard !calisti else { return }
        calisti = true
        DispatchQueue.main.asyncAfter(deadline: .now() + (tur == "iframe" ? 5 : 6)) { [weak self, weak denetleyici] in
            guard let self = self, let gorunum = denetleyici?.webView else { return }
            self.olc(gorunum)
        }
    }

    private func olc(_ gorunum: WKWebView) {
        gorunum.callAsyncJavaScript(DenemeModu.olcumBetigi, arguments: ["tur": tur], in: nil, in: .page) { [weak self] sonuc in
            guard let self = self else { return }
            var kayit: [String: Any] = [
                "tur": self.tur,
                "sunucu": self.sunucu?.rawValue ?? "canli",
                "surum": Ayarlar.surum,
                "zaman": ISO8601DateFormatter().string(from: Date()),
            ]
            switch sonuc {
            case let .success(deger):
                kayit["sayfa"] = deger
            case let .failure(hata):
                kayit["hata"] = String(describing: hata)
            }
            kayit["olaylar"] = self.olaylar
            kayit["altCerceveler"] = self.altCerceveler
            self.yaz(kayit)
        }
    }

    private func yaz(_ kayit: [String: Any]) {
        let klasor = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let yol = klasor.appendingPathComponent("deneme-\(tur).json")
        let gecerli = JSONSerialization.isValidJSONObject(kayit) ? kayit : ["ham": String(describing: kayit)]
        if let veri = try? JSONSerialization.data(withJSONObject: gecerli, options: [.prettyPrinted, .sortedKeys]) {
            try? veri.write(to: yol, options: .atomic)
            gunluk.info("deneme sonucu yazıldı: \(yol.path, privacy: .public)")
        }
    }

    static let tiklaBetigi = """
    const istenen = metinler.split('|').map(m => m.trim().toLowerCase());
    const seciciler = ['[role="tab"]', 'button', 'a', 'label', 'span', 'div'];
    for (const secici of seciciler) {
      const hedef = Array.from(document.querySelectorAll(secici)).find(e => istenen.includes((e.textContent || '').trim().toLowerCase()) && e.offsetParent !== null);
      if (hedef) { hedef.click(); return 'tıklandı: ' + secici + ' ' + (hedef.id || '') + ' ' + (hedef.textContent || '').trim(); }
    }
    return 'bulunamadı';
    """

    static let iframeSayfasi = """
    <!doctype html><html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"></head>
    <body style="margin:0;background:#0F1B33;color:#fff;font:17px -apple-system,sans-serif">
    <p style="padding:16px 16px 4px">iframe denemesi (YouTube)</p>
    <iframe id="yt" src="https://www.youtube-nocookie.com/embed/aqz-KE-bpKQ" style="width:100%;height:240px;border:0" allow="autoplay; encrypted-media; picture-in-picture" allowfullscreen></iframe>
    <p style="padding:4px 16px">iframe denemesi (başka site)</p>
    <iframe id="dis" src="https://example.com/" style="width:100%;height:200px;border:0;background:#fff"></iframe>
    </body></html>
    """

    static let olcumBetigi = """
    const r = {};
    r.ua = navigator.userAgent;
    r.adres = location.href;
    r.baslik = document.title;
    const K = window.LiveInkUygulama;
    r.kopru = (K && typeof K === 'object') ? { platform: K.platform, surum: K.surum, yontemler: Object.keys(K) } : null;
    try { r.kopruDene = (K && K._dene) ? await K._dene('merhaba') : 'yok'; } catch (e) { r.kopruDene = 'HATA: ' + e; }
    try { r.arkaSes = K ? await K.arkaSes(true) : 'yok'; } catch (e) { r.arkaSes = 'HATA: ' + e; }
    try { r.indir = K ? await K.indir('deneme.txt', 'text/plain', btoa('Liveink deneme')) : 'yok'; } catch (e) { r.indir = 'HATA: ' + e; }
    try { r.elYazisiModel = (K && K.elYazisiModel) ? await K.elYazisiModel({ dil: 'tr-TR', indir: false }) : 'yok'; } catch (e) { r.elYazisiModel = 'HATA: ' + e; }
    try { r.elYazisiTani = (K && K.elYazisiTani) ? await K.elYazisiTani({ dil: 'tr-TR', vuruslar: [[[0, 0], [500, 500], [1000, 0]]], alan: { w: 1000, h: 500 }, onceki: '' }) : 'yok'; } catch (e) { r.elYazisiTani = 'HATA: ' + e; }
    r.swApi = 'serviceWorker' in navigator;
    if (r.swApi) {
      try {
        const kayit = await Promise.race([navigator.serviceWorker.getRegistration(), new Promise(res => setTimeout(() => res('zaman-asimi'), 4000))]);
        r.swKayit = kayit === 'zaman-asimi' ? kayit : (kayit ? { aktif: !!kayit.active, bekleyen: !!kayit.waiting, kuruluyor: !!kayit.installing, kapsam: kayit.scope } : 'yok');
        r.swDenetleyici = !!navigator.serviceWorker.controller;
      } catch (e) { r.swKayit = 'HATA: ' + e; }
    }
    r.cacheApi = 'caches' in window;
    if (r.cacheApi) { try { r.cacheAdlari = await caches.keys(); } catch (e) { r.cacheAdlari = 'HATA: ' + e; } }
    r.indexedDB = typeof indexedDB;
    try { localStorage.setItem('lvkDeneme', '1'); r.localStorage = localStorage.getItem('lvkDeneme') === '1'; localStorage.removeItem('lvkDeneme'); } catch (e) { r.localStorage = 'HATA: ' + e; }
    r.ekran = { gen: innerWidth, yuk: innerHeight, dpr: devicePixelRatio, yon: (screen.orientation && screen.orientation.type) || '' };
    try {
      const d = document.createElement('div');
      d.style.cssText = 'position:fixed;top:env(safe-area-inset-top);left:env(safe-area-inset-left);bottom:env(safe-area-inset-bottom);right:env(safe-area-inset-right);visibility:hidden';
      document.documentElement.appendChild(d);
      const cs = getComputedStyle(d);
      r.guvenliAlan = { ust: cs.top, sol: cs.left, alt: cs.bottom, sag: cs.right };
      d.remove();
    } catch (e) { r.guvenliAlan = 'HATA: ' + e; }
    r.getUserMedia = !!(navigator.mediaDevices && navigator.mediaDevices.getUserMedia);
    r.rtc = typeof RTCPeerConnection;
    try {
      const Ac = window.AudioContext || window.webkitAudioContext;
      const ac = new Ac();
      await new Promise(res => setTimeout(res, 400));
      r.sesBaglami = ac.state;
      await ac.close();
    } catch (e) { r.sesBaglami = 'HATA: ' + e; }
    r.pointer = typeof PointerEvent;
    r.offscreen = typeof OffscreenCanvas;
    r.audioWorklet = typeof AudioWorkletNode;
    r.dil = navigator.language;
    r.cerezler = document.cookie.split(';').map(s => s.trim().split('=')[0]).filter(Boolean);
    if (tur === 'canli') { document.cookie = 'lvkDenemeCerez=1; Max-Age=86400; Path=/; Secure; SameSite=Lax'; r.cerezYazildi = true; }
    const cerceveler = Array.from(document.querySelectorAll('iframe')).map(f => ({ id: f.id, src: f.src, gen: f.clientWidth, yuk: f.clientHeight }));
    if (cerceveler.length) r.iframeler = cerceveler;
    return r;
    """
}
