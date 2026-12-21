import Foundation

enum DosyaAdi {
    static func temizle(_ ad: String) -> String {
        let yasak = CharacterSet(charactersIn: "/\\:?%*|\"<>").union(.controlCharacters).union(.newlines)
        var temiz = ad.components(separatedBy: yasak).joined(separator: "-")
        temiz = temiz.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: ".")))
        if temiz.count > 120 {
            let uzanti = (temiz as NSString).pathExtension
            let govde = String((temiz as NSString).deletingPathExtension.prefix(110))
            temiz = uzanti.isEmpty ? govde : "\(govde).\(uzanti)"
        }
        return temiz.isEmpty ? "dosya" : temiz
    }
}

enum GeciciDosya {
    static func yeniYol(ad: String) throws -> URL {
        let klasor = FileManager.default.temporaryDirectory
            .appendingPathComponent("indirilen", isDirectory: true)
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: klasor, withIntermediateDirectories: true)
        return klasor.appendingPathComponent(DosyaAdi.temizle(ad), isDirectory: false)
    }

    static func yaz(_ veri: Data, ad: String) throws -> URL {
        let yol = try yeniYol(ad: ad)
        try veri.write(to: yol, options: .atomic)
        return yol
    }

    static func eskileriSil() {
        let kok = FileManager.default.temporaryDirectory.appendingPathComponent("indirilen", isDirectory: true)
        try? FileManager.default.removeItem(at: kok)
    }
}

enum Base64Veri {
    static func coz(_ metin: String) -> Data? {
        var govde = metin
        if govde.hasPrefix("data:"), let virgul = govde.firstIndex(of: ",") {
            govde = String(govde[govde.index(after: virgul)...])
        }
        govde = govde.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        let eksik = govde.count % 4
        if eksik > 0 { govde += String(repeating: "=", count: 4 - eksik) }
        return Data(base64Encoded: govde, options: [.ignoreUnknownCharacters])
    }
}
