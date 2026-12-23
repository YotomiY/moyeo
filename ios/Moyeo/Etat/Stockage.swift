import Foundation
import MoyeoCore

/// Dernières données connues, pour l'affichage hors ligne et la veille.
struct Cache: Codable {
    var eleve: String
    var periode: Periode?
    var notes: [Note]
    var devoirs: [Devoir]
    /// Dernier jour couvert par `devoirs`.
    var finDevoirs: String?
    var cours: [Cours]
    /// Jours dont l'emploi du temps a été lu, même vide.
    var joursConnus: Set<String>?
    var conges: [Conge]?
    var prefs: Prefs
    var faits: [String: Bool]
}

enum Stockage {
    private static let defauts = UserDefaults.standard
    private static let dossier = URL.applicationSupportDirectory
    private static var fichier: URL { dossier.appending(path: "cache.json") }

    static var serveur: URL? {
        get { defauts.string(forKey: "serveur").flatMap(URL.init(string:)) }
        set { defauts.set(newValue?.absoluteString, forKey: "serveur") }
    }

    static var urlPronote: String {
        get { defauts.string(forKey: "url-pronote") ?? "https://e034040s.index-education.net/pronote/eleve.html" }
        set { defauts.set(newValue, forKey: "url-pronote") }
    }

    static var identifiant: String {
        get { defauts.string(forKey: "identifiant") ?? "" }
        set { defauts.set(newValue, forKey: "identifiant") }
    }

    static var installee: Bool {
        get { defauts.bool(forKey: "installee") }
        set { defauts.set(newValue, forKey: "installee") }
    }

    /// PRONOTE a refusé les identifiants gardés : ne plus les essayer, au
    /// risque de faire bloquer l'adresse IP, tant que l'élève n'en saisit pas d'autres.
    static var pronoteRefuse: Bool {
        get { defauts.bool(forKey: "pronote-refuse") }
        set { defauts.set(newValue, forKey: "pronote-refuse") }
    }

    static func lireCache() -> Cache? {
        guard let donnees = try? Data(contentsOf: fichier) else { return nil }
        return try? JSONDecoder().decode(Cache.self, from: donnees)
    }

    static func ecrire(_ cache: Cache) {
        guard let donnees = try? JSONEncoder().encode(cache) else { return }
        try? FileManager.default.createDirectory(at: dossier, withIntermediateDirectories: true)
        // Lisible par la veille quand l'iPhone est verrouillé, jamais avant le
        // premier déverrouillage.
        try? donnees.write(to: fichier, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    static func effacerCache() { try? FileManager.default.removeItem(at: fichier) }

    // Cartes reçues d'amis, sans serveur.
    private static var fichierCartes: URL { dossier.appending(path: "cartes.json") }

    static func lireCartes() -> [CarteAmi] {
        guard let donnees = try? Data(contentsOf: fichierCartes) else { return [] }
        return (try? JSONDecoder().decode([CarteAmi].self, from: donnees)) ?? []
    }

    static func ecrire(_ cartes: [CarteAmi]) {
        guard let donnees = try? JSONEncoder().encode(cartes) else { return }
        try? FileManager.default.createDirectory(at: dossier, withIntermediateDirectories: true)
        try? donnees.write(to: fichierCartes, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    static func effacerCartes() {
        try? FileManager.default.removeItem(at: fichierCartes)
        defauts.removeObject(forKey: "ma-carte")
    }

    /// Tiré au hasard : dit seulement à mes amis quelle ancienne carte remplacer.
    static var idCarte: String {
        if let id = defauts.string(forKey: "ma-carte") { return id }
        let id = UUID().uuidString.prefix(8).lowercased()
        defauts.set(id, forKey: "ma-carte")
        return id
    }

    static var rappelActif: Bool { defauts.object(forKey: "rappel-soir") as? Bool ?? true }
    static var rappelHeure: Int { defauts.object(forKey: "rappel-heure") as? Int ?? 18 }

    static func revelees(_ eleve: String) -> Set<String>? {
        let tout = defauts.dictionary(forKey: "revelees") as? [String: [String]]
        return tout?[eleve].map(Set.init)
    }

    static func ecrireRevelees(_ signatures: Set<String>, eleve: String) {
        var tout = defauts.dictionary(forKey: "revelees") as? [String: [String]] ?? [:]
        tout[eleve] = signatures.sorted()
        defauts.set(tout, forKey: "revelees")
    }

    static func oublierRevelees(_ eleve: String) {
        var tout = defauts.dictionary(forKey: "revelees") as? [String: [String]] ?? [:]
        tout[eleve] = nil
        defauts.set(tout, forKey: "revelees")
    }

    static func effacerCookies() {
        HTTPCookieStorage.shared.cookies?.forEach(HTTPCookieStorage.shared.deleteCookie)
    }
}
