import Darwin
import Foundation

// Yerel ses (S257): tek UDP soketi. Çift yığınlı IPv6 soket; IPv4 adresler ::ffff:a.b.c.d olarak tutulur.

struct UdpAdres: Hashable, CustomStringConvertible {
    let ip: [UInt8]  // 16 bayt
    let port: UInt16

    private static let v4OnEki: [UInt8] = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0xFF, 0xFF]

    init(ip16: [UInt8], port: UInt16) {
        ip = ip16.count == 16 ? ip16 : [UInt8](repeating: 0, count: 16)
        self.port = port
    }

    init(ipv4: in_addr, port: UInt16) {
        let bayt = withUnsafeBytes(of: ipv4.s_addr) { Array($0) }  // ağ sırası
        self.init(ip16: UdpAdres.v4OnEki + bayt, port: port)
    }

    init(ipv6: in6_addr, port: UInt16) {
        self.init(ip16: withUnsafeBytes(of: ipv6) { Array($0) }, port: port)
    }

    init?(metin: String, port: UInt16) {  // sayısal IPv4 ya da IPv6
        var v4 = in_addr()
        if inet_pton(AF_INET, metin, &v4) == 1 {
            self.init(ipv4: v4, port: port)
            return
        }
        var v6 = in6_addr()
        if inet_pton(AF_INET6, metin, &v6) == 1 {
            self.init(ipv6: v6, port: port)
            return
        }
        return nil
    }

    init?(sockaddr adres: UnsafePointer<sockaddr>) {
        switch Int32(adres.pointee.sa_family) {
        case AF_INET:
            let a = UnsafeRawPointer(adres).assumingMemoryBound(to: sockaddr_in.self).pointee
            self.init(ipv4: a.sin_addr, port: UInt16(bigEndian: a.sin_port))
        case AF_INET6:
            let a = UnsafeRawPointer(adres).assumingMemoryBound(to: sockaddr_in6.self).pointee
            self.init(ipv6: a.sin6_addr, port: UInt16(bigEndian: a.sin6_port))
        default:
            return nil
        }
    }

    var ipv4Mu: Bool { Array(ip[0..<12]) == UdpAdres.v4OnEki }
    var yerelBaglantiMi: Bool { !ipv4Mu && ip[0] == 0xFE && (ip[1] & 0xC0) == 0x80 }  // fe80::/10

    var ipMetni: String {
        if ipv4Mu { return "\(ip[12]).\(ip[13]).\(ip[14]).\(ip[15])" }
        var v6 = in6_addr()
        withUnsafeMutableBytes(of: &v6) { $0.copyBytes(from: ip) }
        var tampon = [CChar](repeating: 0, count: Int(INET6_ADDRSTRLEN))
        _ = inet_ntop(AF_INET6, &v6, &tampon, socklen_t(tampon.count))
        return tampon.withUnsafeBufferPointer { String(cString: $0.baseAddress!) }
    }

    var description: String { ipv4Mu ? "\(ipMetni):\(port)" : "[\(ipMetni)]:\(port)" }

    func sockaddr6() -> sockaddr_in6 {
        var a = sockaddr_in6()
        a.sin6_len = UInt8(MemoryLayout<sockaddr_in6>.size)
        a.sin6_family = sa_family_t(AF_INET6)
        a.sin6_port = port.bigEndian
        withUnsafeMutableBytes(of: &a.sin6_addr) { $0.copyBytes(from: ip) }
        return a
    }

    static func coz(_ ad: String, _ port: UInt16) -> [UdpAdres] {  // ad ya da IPv4 / IPv6 metni → adresler (IPv6-only ağda NAT64 karşılığı da gelir)
        var ipucu = addrinfo()
        ipucu.ai_family = AF_UNSPEC
        ipucu.ai_socktype = SOCK_DGRAM
        ipucu.ai_flags = AI_V4MAPPED_CFG | AI_ADDRCONFIG
        var sonuc: UnsafeMutablePointer<addrinfo>?
        guard getaddrinfo(ad, String(port), &ipucu, &sonuc) == 0, let ilk = sonuc else { return [] }
        defer { freeaddrinfo(ilk) }
        var liste: [UdpAdres] = []
        var p: UnsafeMutablePointer<addrinfo>? = ilk
        while let a = p {
            if let sa = a.pointee.ai_addr, let u = UdpAdres(sockaddr: UnsafePointer(sa)), !liste.contains(u) { liste.append(u) }
            p = a.pointee.ai_next
        }
        return liste
    }

    static func arayuzAdresleri() -> [String] {  // açık arayüzlerin adresleri (loopback ve fe80:: hariç)
        var ilk: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ilk) == 0, let bas = ilk else { return [] }
        defer { freeifaddrs(bas) }
        var liste: [String] = []
        var p: UnsafeMutablePointer<ifaddrs>? = bas
        while let a = p {
            p = a.pointee.ifa_next
            let bayrak = a.pointee.ifa_flags
            guard bayrak & UInt32(IFF_UP) != 0, bayrak & UInt32(IFF_LOOPBACK) == 0, let sa = a.pointee.ifa_addr,
                  let u = UdpAdres(sockaddr: UnsafePointer(sa)), !u.yerelBaglantiMi else { continue }
            let metin = u.ipMetni
            if !liste.contains(metin) { liste.append(metin) }
        }
        return liste
    }
}

enum UdpHatasi: Error {
    case acilamadi
    case baglanamadi
}

final class UdpSoket {
    let fd: Int32
    let port: UInt16
    private let kilit = NSLock()
    private var kapali = false

    init() throws {
        let s = socket(AF_INET6, SOCK_DGRAM, IPPROTO_UDP)
        guard s >= 0 else { throw UdpHatasi.acilamadi }
        var hayir: Int32 = 0
        _ = setsockopt(s, IPPROTO_IPV6, IPV6_V6ONLY, &hayir, socklen_t(MemoryLayout<Int32>.size))
        var bekleme = timeval(tv_sec: 0, tv_usec: 200_000)  // al() en geç 200 ms'de döner (kapatma için)
        _ = setsockopt(s, SOL_SOCKET, SO_RCVTIMEO, &bekleme, socklen_t(MemoryLayout<timeval>.size))
        var adres = sockaddr_in6()
        adres.sin6_len = UInt8(MemoryLayout<sockaddr_in6>.size)
        adres.sin6_family = sa_family_t(AF_INET6)
        adres.sin6_addr = in6addr_any
        adres.sin6_port = 0
        let bagla = withUnsafePointer(to: &adres) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(s, $0, socklen_t(MemoryLayout<sockaddr_in6>.size)) }
        }
        guard bagla == 0 else {
            close(s)
            throw UdpHatasi.baglanamadi
        }
        var gercek = sockaddr_in6()
        var boy = socklen_t(MemoryLayout<sockaddr_in6>.size)
        _ = withUnsafeMutablePointer(to: &gercek) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { getsockname(s, $0, &boy) }
        }
        fd = s
        port = UInt16(bigEndian: gercek.sin6_port)
    }

    deinit { kapat() }

    @discardableResult
    func gonder(_ veri: Data, _ hedef: UdpAdres) -> Bool {
        kilit.lock()
        defer { kilit.unlock() }
        guard !kapali else { return false }  // kapanmış tanımlayıcı başka bir dosyaya verilmiş olabilir
        var a = hedef.sockaddr6()
        let giden = veri.withUnsafeBytes { tampon in
            withUnsafePointer(to: &a) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                    sendto(fd, tampon.baseAddress, tampon.count, 0, $0, socklen_t(MemoryLayout<sockaddr_in6>.size))
                }
            }
        }
        return giden == veri.count
    }

    func al(_ tampon: UnsafeMutableRawPointer, _ boy: Int) -> (Int, UdpAdres)? {
        var kaynak = sockaddr_storage()
        var kaynakBoy = socklen_t(MemoryLayout<sockaddr_storage>.size)
        let n = withUnsafeMutablePointer(to: &kaynak) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { recvfrom(fd, tampon, boy, 0, $0, &kaynakBoy) }
        }
        guard n > 0 else { return nil }
        let adres = withUnsafePointer(to: &kaynak) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { UdpAdres(sockaddr: $0) }
        }
        guard let adres = adres else { return nil }
        return (n, adres)
    }

    func kapat() {
        kilit.lock()
        defer { kilit.unlock() }
        guard !kapali else { return }
        kapali = true
        close(fd)
    }
}
