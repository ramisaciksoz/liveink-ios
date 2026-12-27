import CryptoKit
import Foundation
import YerelSesC

// Yerel ses (S257): bir düet oturumu. hazirla → (sayfa adayları karşıya taşır) → baglan → ses → kapat.
// İş parçacıkları: alım (soket), işçi (0,5 ms: ses gönder, titreşim tamponu, zamanlayıcılar), ses donanımı (SesUcu).

enum Saat {
    static func us() -> UInt64 { DispatchTime.now().uptimeNanoseconds / 1000 }
}

final class YerelSesOturumu {
    enum Durum { case hazir, baglaniyor, bagli, kapandi }

    let soket: UdpSoket
    let oturum = UInt32.random(in: 1...UInt32.max)
    let anahtar = SymmetricKey(size: .bits256)
    let girisHalkasi: OpaquePointer = ys_halka_kur(8192)
    let alici: OpaquePointer = ys_alici_kur(16384)
    let ayar: UnsafeMutablePointer<ys_ayar>
    var olay: (([String: Any]) -> Void)?

    private let pencere: OpaquePointer = ys_pencere_kur()
    private let ses: SesUcu
    private let kilit = NSLock()
    private var durum = Durum.hazir
    private var calisiyor = true
    private var iscininBasladi = false
    private var karsiOturum: UInt32 = 0
    private var karsiAnahtar: SymmetricKey?
    private var karsiAdaylari: [UdpAdres] = []
    private var yerelAdaylar = Set<UdpAdres>()
    private var karsiAdres: UdpAdres?
    private var sayac: UInt64 = 0
    private var sesSaati: UInt32 = 0
    private var sonGecerliUs: UInt64 = 0
    private var baglanmaBasUs: UInt64 = 0
    private var rttMs: Double = 0
    private var karsiRapor = ys_rapor()
    private var kodek = Int32(YS_KODEK_OPUS)
    private var cerceve: Int32 = 120
    private var bitHizi: Int32 = 128000
    private var kodlayici: OpaquePointer?
    private var sesBilgisi = SesBilgisi()
    private var baglanCevabi: (([String: Any]) -> Void)?
    private var stunIslemleri: [[UInt8]] = []
    private var disAdaylar: [UdpAdres] = []

    init(ses: SesUcu) throws {
        soket = try UdpSoket()
        self.ses = ses
        ayar = UnsafeMutablePointer<ys_ayar>.allocate(capacity: 1)
        ayar.initialize(to: ys_ayar(kazanc: 1, dinleme: 1, izleme: 0, mikrofon: 1))
        ses.kesildi = { [weak self] in self?.sesKesildi() }
        let alim = Thread { [self] in alimDongusu() }
        alim.name = "liveink.yerelses.alim"
        alim.qualityOfService = .userInteractive
        alim.start()
    }

    deinit {
        ys_halka_birak(girisHalkasi)
        ys_alici_birak(alici)
        ys_pencere_birak(pencere)
        if let k = kodlayici { ys_kodlayici_birak(k) }
        ayar.deallocate()
    }

    var port: UInt16 { soket.port }

    // MARK: - hazirla

    func hazirla(stun: [String], yerelAdresler: [String], tamam: @escaping ([String: Any]) -> Void) {
        let yerelPort = Int(soket.port)
        let yereller: [[String: Any]] = yerelAdresler.map { ["ip": $0, "port": yerelPort, "tur": "yerel"] }
        var hedefler: [UdpAdres] = []
        for metin in stun.prefix(4) {
            guard let s = Stun.sunucu(metin) else { continue }
            hedefler.append(contentsOf: UdpAdres.coz(s.ad, s.port).prefix(2))
        }
        if hedefler.isEmpty {
            tamam(hazirlaCevabi(yereller))
            return
        }
        let istekler: [(UdpAdres, [UInt8])] = hedefler.map { ($0, Stun.yeniIslem()) }
        kilit.lock()
        stunIslemleri = istekler.map { $0.1 }
        kilit.unlock()
        for (h, islem) in istekler { soket.gonder(Stun.istek(islem: islem), h) }
        DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + 0.3) { [self] in  // kayıp istek için bir kez daha
            for (h, islem) in istekler { soket.gonder(Stun.istek(islem: islem), h) }
        }
        DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + 1.5) { [self] in
            kilit.lock()
            let dislar = disAdaylar
            stunIslemleri = []
            kilit.unlock()
            var adaylar = yereller
            for d in dislar where !adaylar.contains(where: { ($0["ip"] as? String) == d.ipMetni && ($0["port"] as? Int) == Int(d.port) }) {
                adaylar.append(["ip": d.ipMetni, "port": Int(d.port), "tur": "dis"])
            }
            tamam(hazirlaCevabi(adaylar))
        }
    }

    private func hazirlaCevabi(_ adaylar: [[String: Any]]) -> [String: Any] {
        let anahtarMetni = anahtar.withUnsafeBytes { Data($0).base64EncodedString() }
        return ["ok": true, "protokol": 1, "oturum": String(format: "%08x", oturum), "anahtar": anahtarMetni, "adaylar": adaylar]
    }

    // MARK: - baglan

    func baglan(_ g: [String: Any], tamam: @escaping ([String: Any]) -> Void) {
        guard calisiyorMu() else {  // kopmuş ya da kapatılmış oturum: sayfa yeniden hazirla çağırmalı
            tamam(["ok": false, "sebep": "hazirla-yok"])
            return
        }
        guard let oturumMetni = g["oturum"] as? String, let ko = UInt32(oturumMetni, radix: 16),
              let anahtarMetni = g["anahtar"] as? String, let anahtarVerisi = Data(base64Encoded: anahtarMetni), anahtarVerisi.count == 32,
              let liste = g["adaylar"] as? [[String: Any]] else {
            tamam(["ok": false, "sebep": "gecersiz"])
            return
        }
        var adresler: [UdpAdres] = []
        var yereller = Set<UdpAdres>()
        for a in liste {
            guard let ip = a["ip"] as? String, let p = (a["port"] as? NSNumber)?.intValue, p > 0, p < 65536 else { continue }
            for u in UdpAdres.coz(ip, UInt16(p)) where !adresler.contains(u) {
                adresler.append(u)
                if (a["tur"] as? String) == "yerel" { yereller.insert(u) }
            }
        }
        let istenenKodek = (g["kodek"] as? String) == "pcm16" ? Int32(YS_KODEK_PCM16) : Int32(YS_KODEK_OPUS)
        let paketMs = (g["paketMs"] as? NSNumber)?.doubleValue ?? 2.5
        let istenenCerceve: Int32 = paketMs >= 10 ? 480 : (paketMs >= 5 ? 240 : 120)
        let istenenBit = Int32(clamping: (g["bitHizi"] as? NSNumber)?.intValue ?? 128000)  // C 64k–256k aralığına çeker
        guard let yeniKodlayici = ys_kodlayici_kur(istenenKodek, istenenCerceve, istenenBit) else {
            tamam(["ok": false, "sebep": "kodek"])
            return
        }
        let bilgi: SesBilgisi
        do {
            bilgi = try ses.baslat(giris: girisHalkasi, alici: alici, ayar: ayar)
        } catch {
            ys_kodlayici_birak(yeniKodlayici)
            tamam(["ok": false, "sebep": "ses-baslamadi"])
            return
        }
        ys_alici_rt_cerceve(alici, bilgi.rtOrnek)
        kilit.lock()
        if let eski = kodlayici { ys_kodlayici_birak(eski) }
        kodlayici = yeniKodlayici
        kodek = istenenKodek
        cerceve = istenenCerceve
        bitHizi = istenenBit
        karsiOturum = ko
        karsiAnahtar = SymmetricKey(data: anahtarVerisi)
        karsiAdaylari = adresler
        yerelAdaylar = yereller
        sesBilgisi = bilgi
        baglanmaBasUs = Saat.us()
        durum = .baglaniyor
        let oncekiCevap = baglanCevabi
        baglanCevabi = tamam
        let baslat = !iscininBasladi
        iscininBasladi = true
        kilit.unlock()
        oncekiCevap?(["ok": false, "sebep": "yeniden-baglan"])  // her köprü çağrısı bir kez yanıtlanır
        if baslat {
            let isci = Thread { [self] in isciDongusu() }
            isci.name = "liveink.yerelses.isci"
            isci.qualityOfService = .userInteractive
            isci.start()
        }
    }

    // MARK: - ayar, kapat

    func ayarla(_ g: [String: Any]) {
        if let m = g["mikrofon"] as? Bool { ayar.pointee.mikrofon = m ? 1 : 0 }
        if let d = (g["dinleme"] as? NSNumber)?.floatValue, d.isFinite { ayar.pointee.dinleme = max(0, min(1, d)) }
        if let i = g["izleme"] as? Bool { ayar.pointee.izleme = i ? 1 : 0 }
        if let k = (g["kazanc"] as? NSNumber)?.floatValue, k.isFinite { ayar.pointee.kazanc = max(0, min(2, k)) }
    }

    func kapat() {
        kilit.lock()
        let bagliydi = durum == .bagli
        let hedef = karsiAdres
        let cevap = baglanCevabi
        baglanCevabi = nil
        durum = .kapandi
        kilit.unlock()
        cevap?(["ok": false, "sebep": "kapatildi"])
        if bagliydi, let hedef = hedef {
            for k in 0..<3 {
                gonder(YS_BITTI, yuk: Data(), hedef: hedef)
                if k < 2 { usleep(20_000) }
            }
        }
        bitir()
    }

    private func bitir() {
        kilit.lock()
        let zatenDurdu = !calisiyor
        calisiyor = false
        durum = .kapandi
        kilit.unlock()
        if !zatenDurdu { ses.durdur() }
    }

    private func calisiyorMu() -> Bool {
        kilit.lock()
        defer { kilit.unlock() }
        return calisiyor
    }

    // MARK: - gönderme

    @discardableResult
    private func gonder(_ tur: Int, kodek k: Int = 0, saat: UInt32? = nil, yuk: Data, hedef: UdpAdres) -> Bool {
        kilit.lock()
        let s = sayac
        sayac &+= 1
        let st = saat ?? sesSaati
        kilit.unlock()
        var b = ys_baslik(tur: UInt8(tur), kodek: UInt8(k), bayrak: 0, oturum: oturum, sayac: s, saat: st)
        var baslik = [UInt8](repeating: 0, count: Int(YS_BASLIK_BOYU))
        ys_baslik_yaz(&baslik, &b)
        guard let paket = try? YerelSesSifre.muhurle(baslik: Data(baslik), yuk: yuk, anahtar: anahtar, oturum: oturum, sayac: s) else { return false }
        return soket.gonder(paket, hedef)
    }

    private static func u64(_ v: UInt64) -> Data { withUnsafeBytes(of: v.bigEndian) { Data($0) } }
    private static func u32(_ v: UInt32) -> Data { withUnsafeBytes(of: v.bigEndian) { Data($0) } }

    private static func okuU64(_ d: Data, _ i: Int) -> UInt64 {
        var v: UInt64 = 0
        for k in 0..<8 { v = v << 8 | UInt64(d[d.startIndex + i + k]) }
        return v
    }

    private static func okuU32(_ d: Data, _ i: Int) -> UInt32 {
        var v: UInt32 = 0
        for k in 0..<4 { v = v << 8 | UInt32(d[d.startIndex + i + k]) }
        return v
    }

    // MARK: - alım

    private func alimDongusu() {
        let tampon = UnsafeMutableRawPointer.allocate(byteCount: 2048, alignment: 8)
        defer {
            tampon.deallocate()
            soket.kapat()
        }
        while calisiyorMu() {
            guard let sonuc = soket.al(tampon, 2048) else { continue }
            let (n, kaynak) = sonuc
            let bayt = UnsafeRawBufferPointer(start: tampon, count: n)
            if Stun.stunMu(bayt) {
                stunYaniti(Array(bayt))
            } else if n >= Int(YS_BASLIK_BOYU) + Int(YS_ETIKET_BOYU), bayt[0] == UInt8(YS_ISARET) {
                isle(Data(bayt), kaynak)
            }
        }
    }

    private func stunYaniti(_ v: [UInt8]) {
        kilit.lock()
        defer { kilit.unlock() }
        for islem in stunIslemleri {
            if let a = Stun.eslenenAdres(v, islem: islem), !disAdaylar.contains(a) {
                disAdaylar.append(a)
                return
            }
        }
    }

    private func isle(_ veri: Data, _ kaynak: UdpAdres) {
        var b = ys_baslik()
        let okundu = veri.withUnsafeBytes { ys_baslik_oku($0.bindMemory(to: UInt8.self).baseAddress, $0.count, &b) }
        guard okundu == 0 else { return }
        kilit.lock()
        let beklenen = karsiOturum
        let anahtarK = karsiAnahtar
        kilit.unlock()
        guard let karsiAnahtari = anahtarK, b.oturum == beklenen, ys_pencere_yeni_mi(pencere, b.sayac) == 1,
              let yuk = try? YerelSesSifre.ac(paket: veri, anahtar: karsiAnahtari, oturum: b.oturum, sayac: b.sayac) else { return }
        ys_pencere_isle(pencere, b.sayac)
        let simdi = Saat.us()
        kilit.lock()
        karsiAdres = kaynak
        sonGecerliUs = simdi
        let ilkMi = durum == .baglaniyor
        if ilkMi { durum = .bagli }
        let cevap = ilkMi ? baglanCevabi : nil
        if ilkMi { baglanCevabi = nil }
        let yol = yerelAdaylar.contains(kaynak) ? "yerel" : "dis"
        kilit.unlock()
        if ilkMi {
            cevap?(["ok": true, "adres": kaynak.description, "yol": yol])
            olay?(["olay": "baglandi", "adres": kaynak.description, "yol": yol])
        }
        switch Int(b.tur) {
        case YS_SES:
            yuk.withUnsafeBytes {
                ys_alici_paket(alici, b.saat, Int32(b.kodek), $0.bindMemory(to: UInt8.self).baseAddress, Int32($0.count), simdi)
            }
        case YS_DELIK:
            if yuk.count >= 9, yuk[yuk.startIndex] == 0 {  // soru → aynı saatle yanıt
                var y = Data([1])
                y.append(yuk[(yuk.startIndex + 1)...])
                gonder(YS_DELIK, yuk: y, hedef: kaynak)
            }
        case YS_YOKLAMA:
            if yuk.count >= 8 {
                var y = Data(yuk.prefix(8))
                let bekletme = UInt32(min(UInt64(UInt32.max), Saat.us() - simdi))
                y.append(YerelSesOturumu.u32(bekletme))
                gonder(YS_YANIT, yuk: y, hedef: kaynak)
            }
        case YS_YANIT:
            if yuk.count >= 12 {
                let t = YerelSesOturumu.okuU64(yuk, 0)
                let bekletme = UInt64(YerelSesOturumu.okuU32(yuk, 8))
                if t < simdi, bekletme < simdi - t {  // taşma yok: değerler karşıdan gelir
                    let olcum = Double(simdi - t - bekletme) / 1000
                    kilit.lock()
                    rttMs = rttMs == 0 ? olcum : rttMs * 0.8 + olcum * 0.2
                    kilit.unlock()
                }
            }
        case YS_RAPOR:
            var r = ys_rapor()
            let tamam = yuk.withUnsafeBytes { ys_rapor_oku($0.bindMemory(to: UInt8.self).baseAddress, $0.count, &r) }
            if tamam == 0 {
                kilit.lock()
                karsiRapor = r
                kilit.unlock()
            }
        case YS_BITTI:
            kopar("karsi-kapatti")
        default:
            break
        }
    }

    private func sesKesildi() {  // kulaklık / ses yolu değişti ve ses motoru geri gelmedi
        olay?(["olay": "hata", "sebep": "ses-kesildi"])
        kopar("kapatildi")
    }

    private func kopar(_ sebep: String) {
        kilit.lock()
        let zaten = durum == .kapandi
        durum = .kapandi
        let cevap = baglanCevabi
        baglanCevabi = nil
        kilit.unlock()
        guard !zaten else { return }
        cevap?(["ok": false, "sebep": sebep == "zaman-asimi" ? "delik-acilamadi" : sebep])
        olay?(["olay": "koptu", "sebep": sebep])
        bitir()
    }

    // MARK: - işçi

    private func isciDongusu() {
        let kare = UnsafeMutablePointer<Float>.allocate(capacity: Int(YS_EN_COK_CERCEVE))
        let paketTampon = UnsafeMutablePointer<UInt8>.allocate(capacity: Int(YS_EN_COK_YUK))
        defer {
            kare.deallocate()
            paketTampon.deallocate()
        }
        var sonDelik: UInt64 = 0
        var sonYoklama: UInt64 = 0
        var sonRapor: UInt64 = 0
        while calisiyorMu() {
            let simdi = Saat.us()
            kilit.lock()
            let d = durum
            let adaylar = karsiAdaylari
            let hedef = karsiAdres
            let bas = baglanmaBasUs
            let son = sonGecerliUs
            kilit.unlock()
            switch d {
            case .baglaniyor:
                if simdi - sonDelik >= 20_000 {
                    sonDelik = simdi
                    let soru = Data([0]) + YerelSesOturumu.u64(simdi)
                    for a in adaylar { gonder(YS_DELIK, yuk: soru, hedef: a) }
                }
                _ = ys_halka_at(girisHalkasi, ys_halka_dolu(girisHalkasi))  // bağlanmadan mikrofon birikmesin
                if simdi > bas && simdi - bas > 3_000_000 { baglanamadi() }  // baglan bu turda yeniden çağrıldıysa bas > simdi olabilir
            case .bagli:
                if let hedef = hedef { sesGonder(kare, paketTampon, hedef) }
                ys_alici_isle(alici, simdi)
                if let hedef = hedef, simdi - sonYoklama >= 500_000 {
                    sonYoklama = simdi
                    gonder(YS_YOKLAMA, yuk: YerelSesOturumu.u64(simdi), hedef: hedef)
                }
                if simdi - sonRapor >= 1_000_000 {
                    sonRapor = simdi
                    raporVeOlcum(hedef)
                }
                if simdi > son && simdi - son > 5_000_000 { kopar("zaman-asimi") }
            default:
                break
            }
            usleep(500)
        }
    }

    private func baglanamadi() {
        kilit.lock()
        guard durum == .baglaniyor else {
            kilit.unlock()
            return
        }
        durum = .hazir
        let cevap = baglanCevabi
        baglanCevabi = nil
        kilit.unlock()
        ses.durdur()
        cevap?(["ok": false, "sebep": "delik-acilamadi"])
    }

    private func sesGonder(_ kare: UnsafeMutablePointer<Float>, _ paketTampon: UnsafeMutablePointer<UInt8>, _ hedef: UdpAdres) {
        kilit.lock()
        let cer = UInt32(cerceve)
        let k = kodek
        let kodlayici = self.kodlayici
        kilit.unlock()
        guard let kodlayici = kodlayici else { return }
        if ys_halka_dolu(girisHalkasi) > cer * 8 { _ = ys_halka_at(girisHalkasi, ys_halka_dolu(girisHalkasi) - cer * 2) }  // takıldıysa eski sesi at
        var tur = 0
        while ys_halka_dolu(girisHalkasi) >= cer && tur < 8 {
            tur += 1
            _ = ys_halka_oku(girisHalkasi, kare, cer)
            let kazanc = ayar.pointee.kazanc
            let acik = ayar.pointee.mikrofon != 0
            for i in 0..<Int(cer) { kare[i] = acik ? max(-1, min(1, kare[i] * kazanc)) : 0 }
            let n = ys_kodla(kodlayici, kare, paketTampon, Int32(YS_EN_COK_YUK))
            guard n > 0 else { continue }
            kilit.lock()
            let saat = sesSaati
            sesSaati &+= cer
            kilit.unlock()
            gonder(YS_SES, kodek: Int(k), saat: saat, yuk: Data(bytes: paketTampon, count: Int(n)), hedef: hedef)
        }
    }

    private func raporVeOlcum(_ hedef: UdpAdres?) {
        var d = ys_alici_durum()
        ys_alici_durum_al(alici, &d, 1)
        kilit.lock()
        let rtt = rttMs
        let kr = karsiRapor
        let bilgi = sesBilgisi
        let cer = cerceve
        let k = kodek
        let bit = bitHizi
        kilit.unlock()
        let girisMs = bilgi.girisMs + bilgi.tamponMs
        let cikisMs = bilgi.cikisMs + bilgi.tamponMs
        if let hedef = hedef {
            var r = ys_rapor(alinan: d.alinan, kayip: d.kayip, tampon_x10: YerelSesOturumu.x10(Double(d.tampon_ms)), gec: UInt16(clamping: d.gec),
                             kayma_ppm: Int16(clamping: Int(d.kayma_ppm.isFinite ? d.kayma_ppm : 0)), giris_x10: YerelSesOturumu.x10(girisMs), cikis_x10: YerelSesOturumu.x10(cikisMs))
            var rb = [UInt8](repeating: 0, count: Int(YS_RAPOR_BOYU))
            ys_rapor_yaz(&rb, &r)
            gonder(YS_RAPOR, yuk: Data(rb), hedef: hedef)
        }
        let paketMs = Double(cer) * 1000 / 48000
        let kodekMs = k == Int32(YS_KODEK_OPUS) ? 2.5 : 0
        let toplam = Double(kr.giris_x10) / 10 + paketMs + kodekMs + rtt / 2 + Double(d.tampon_ms) + cikisMs
        let giden = girisMs + paketMs + kodekMs + rtt / 2 + Double(kr.tampon_x10) / 10 + Double(kr.cikis_x10) / 10
        let beklenen = Double(d.alinan + d.kayip)
        olay?([
            "olay": "olcum",
            "rttMs": YerelSesOturumu.yuvarla(rtt),
            "kayipYuzde": beklenen > 0 ? YerelSesOturumu.yuvarla(Double(d.kayip) * 100 / beklenen) : 0,
            "tamponMs": YerelSesOturumu.yuvarla(Double(d.tampon_ms)),
            "atilan": Int(d.gec),
            "gizlenen": Int(d.gizlenen),
            "saatKaymasiPpm": YerelSesOturumu.yuvarla(Double(d.kayma_ppm)),
            "girisGecikmeMs": YerelSesOturumu.yuvarla(girisMs),
            "cikisGecikmeMs": YerelSesOturumu.yuvarla(cikisMs),
            "toplamGecikmeMs": YerelSesOturumu.yuvarla(toplam),
            "gidenGecikmeMs": YerelSesOturumu.yuvarla(giden),
            "bitHizi": Int(bit),
        ])
    }

    private static func x10(_ ms: Double) -> UInt16 { ms.isFinite ? UInt16(clamping: Int(max(0, ms * 10))) : 0 }
    private static func yuvarla(_ x: Double) -> Double { x.isFinite ? (x * 10).rounded() / 10 : 0 }
}
