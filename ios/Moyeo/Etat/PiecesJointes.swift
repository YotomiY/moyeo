import CryptoKit
import Foundation
import MoyeoCore

/// Fichiers des professeurs déjà ouverts : relisibles sans réseau.
enum PiecesJointes {
    private static var dossier: URL { URL.cachesDirectory.appending(path: "pieces") }

    static func emplacement(_ f: Fichier, de d: Devoir) -> URL {
        let rang = d.fichiers.firstIndex(of: f) ?? 0
        let cle = SHA256.hash(data: Data("\(d.cle)|\(rang)".utf8)).prefix(12).map { String(format: "%02x", $0) }.joined()
        // Le nom vient de PRONOTE : il ne doit pas pouvoir désigner un autre dossier.
        var nom = f.nom.components(separatedBy: CharacterSet(charactersIn: "/\\:").union(.controlCharacters)).joined(separator: "-")
        while nom.hasPrefix(".") { nom.removeFirst() }
        while nom.utf8.count > 200 { nom.removeFirst() }
        return dossier.appending(path: cle).appending(path: nom.isEmpty ? "fichier" : nom)
    }

    static func recente(_ url: URL) -> Bool {
        let date = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
        return date.map { Date().timeIntervalSince($0) < 86400 } ?? false
    }

    static func ecrire(_ donnees: Data, _ url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try donnees.write(to: url, options: [.atomic, .completeFileProtection])
    }

    static func effacer() { try? FileManager.default.removeItem(at: dossier) }
}
