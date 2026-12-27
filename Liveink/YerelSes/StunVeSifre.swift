import CryptoKit
import Foundation

// Yerel ses (S257): STUN Binding (RFC 5389) ve paket şifrelemesi (ChaCha20-Poly1305, RFC 8439). Ayrıntı: YEREL-SES-tel-protokolu-v1.md

enum Stun {
    static let cerez: [UInt8] = [0x21, 0x12, 0xA4, 0x42]

    static func yeniIslem() -> [UInt8] { (0..<12).map { _ in UInt8.random(in: 0...255) } }

    static func istek(islem: [UInt8]) -> Data {
        var d = Data([0x00, 0x01, 0x00, 0x00])  // Binding Request, öznitelik yok
        d.append(contentsOf: cerez)
        d.append(contentsOf: islem)
        return d
    }

    static func stunMu(_ b: UnsafeRawBufferPointer) -> Bool {
        b.count >= 20 && (b[0] & 0xC0) == 0 && b[4] == cerez[0] && b[5] == cerez[1] && b[6] == cerez[2] && b[7] == cerez[3]
    }

    static func eslenenAdres(_ v: [UInt8], islem: [UInt8]) -> UdpAdres? {  // Binding Success → XOR-MAPPED-ADDRESS (yoksa MAPPED-ADDRESS)
        guard v.count >= 20, v[0] == 0x01, v[1] == 0x01, Array(v[4..<8]) == cerez, Array(v[8..<20]) == islem else { return nil }
        let uzunluk = Int(v[2]) << 8 | Int(v[3])
        guard v.count >= 20 + uzunluk else { return nil }
        var i = 20
        var duz: UdpAdres?
        while i + 4 <= 20 + uzunluk {
            let tur = Int(v[i]) << 8 | Int(v[i + 1])
            let boy = Int(v[i + 2]) << 8 | Int(v[i + 3])
            let deger = i + 4
            guard deger + boy <= v.count else { break }
            if tur == 0x0020, let a = adres(v, deger, boy, xor: true, islem: islem) { return a }
            if tur == 0x0001, duz == nil { duz = adres(v, deger, boy, xor: false, islem: islem) }
            i = deger + (boy + 3) / 4 * 4
        }
        return duz
    }

    private static func adres(_ v: [UInt8], _ i: Int, _ boy: Int, xor: Bool, islem: [UInt8]) -> UdpAdres? {
        guard boy >= 8 else { return nil }
        let aile = v[i + 1]
        var port = UInt16(v[i + 2]) << 8 | UInt16(v[i + 3])
        if xor { port ^= 0x2112 }
        let anahtar: [UInt8] = cerez + islem
        if aile == 0x01 {
            var b = Array(v[(i + 4)..<(i + 8)])
            if xor { for k in 0..<4 { b[k] ^= anahtar[k] } }
            let onEk: [UInt8] = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0xFF, 0xFF]
            return UdpAdres(ip16: onEk + b, port: port)
        }
        if aile == 0x02, boy >= 20 {
            var b = Array(v[(i + 4)..<(i + 20)])
            if xor { for k in 0..<16 { b[k] ^= anahtar[k] } }
            return UdpAdres(ip16: b, port: port)
        }
        return nil
    }

    static func sunucu(_ adres: String) -> (ad: String, port: UInt16)? {  // "stun:ad:port" · "stun:ad" · "stun:[v6]:port" (?transport=… atılır)
        guard adres.lowercased().hasPrefix("stun:") else { return nil }
        var geri = String(adres.dropFirst(5))
        if let soru = geri.firstIndex(of: "?") { geri = String(geri[..<soru]) }
        if geri.hasPrefix("[") {
            guard let kapa = geri.firstIndex(of: "]") else { return nil }
            let ad = String(geri[geri.index(after: geri.startIndex)..<kapa])
            let kalan = geri[geri.index(after: kapa)...]
            let port = kalan.hasPrefix(":") ? UInt16(kalan.dropFirst()) : 3478
            guard let p = port, !ad.isEmpty else { return nil }
            return (ad, p)
        }
        let parca = geri.split(separator: ":", omittingEmptySubsequences: false)
        if parca.count == 1, !parca[0].isEmpty { return (String(parca[0]), 3478) }
        if parca.count == 2, !parca[0].isEmpty, let p = UInt16(parca[1]) { return (String(parca[0]), p) }
        return nil
    }
}

enum YerelSesSifre {
    static func nonce(_ oturum: UInt32, _ sayac: UInt64) -> Data {
        var d = Data(capacity: 12)
        withUnsafeBytes(of: oturum.bigEndian) { d.append(contentsOf: $0) }
        withUnsafeBytes(of: sayac.bigEndian) { d.append(contentsOf: $0) }
        return d
    }

    static func muhurle(baslik: Data, yuk: Data, anahtar: SymmetricKey, oturum: UInt32, sayac: UInt64) throws -> Data {
        let kutu = try ChaChaPoly.seal(yuk, using: anahtar, nonce: ChaChaPoly.Nonce(data: nonce(oturum, sayac)), authenticating: baslik)
        var paket = baslik
        paket.append(kutu.ciphertext)
        paket.append(kutu.tag)
        return paket
    }

    static func ac(paket: Data, anahtar: SymmetricKey, oturum: UInt32, sayac: UInt64) throws -> Data {
        let bas = paket.startIndex
        let baslik = paket[bas..<(bas + 20)]
        let sifreli = paket[(bas + 20)..<(paket.endIndex - 16)]
        let etiket = paket[(paket.endIndex - 16)...]
        let kutu = try ChaChaPoly.SealedBox(nonce: ChaChaPoly.Nonce(data: nonce(oturum, sayac)), ciphertext: sifreli, tag: etiket)
        return try ChaChaPoly.open(kutu, using: anahtar, authenticating: baslik)
    }
}
