import Foundation
import MoyeoCore

/// Ce que l'élève ajoute lui-même. Reste sur l'iPhone, même après une
/// déconnexion : PRONOTE ne pourrait pas le rendre.
struct Carnet: Codable, Equatable {
    var taches: [Tache] = []
    var plans: [PlanRevision] = []
    /// Moyenne visée par matière ; à défaut, l'objectif général.
    var objectifs: [String: Double] = [:]
    var reveil = ReglagesReveil()
    var bac = ReglagesBac()

    init() {}

    /// Un champ absent ou illisible ne doit pas faire perdre les autres.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        taches = (try? c.decode([Tache].self, forKey: .taches)) ?? []
        plans = (try? c.decode([PlanRevision].self, forKey: .plans)) ?? []
        objectifs = (try? c.decode([String: Double].self, forKey: .objectifs)) ?? [:]
        reveil = (try? c.decode(ReglagesReveil.self, forKey: .reveil)) ?? ReglagesReveil()
        bac = (try? c.decode(ReglagesBac.self, forKey: .bac)) ?? ReglagesBac()
    }

    /// Oublie ce qui est passé depuis longtemps.
    mutating func ranger(_ base: String) {
        taches.removeAll { $0.date < Jour.ajouter(base, -60) }
        plans.removeAll { $0.date < Jour.ajouter(base, -7) }
        reveil.sautes = reveil.sautes.filter { $0 >= base }
    }
}

extension Stockage {
    private static var fichierCarnets: URL { URL.applicationSupportDirectory.appending(path: "carnets.json") }

    private static func lireCarnets() -> [String: Carnet] {
        guard let donnees = try? Data(contentsOf: fichierCarnets) else { return [:] }
        return (try? JSONDecoder().decode([String: Carnet].self, from: donnees)) ?? [:]
    }

    static func lireCarnet(_ eleve: String) -> Carnet { lireCarnets()[eleve] ?? Carnet() }

    /// `nil` efface le carnet de l'élève.
    static func ecrire(_ carnet: Carnet?, eleve: String) {
        var tous = lireCarnets()
        tous[eleve] = carnet
        guard let donnees = try? JSONEncoder().encode(tous) else { return }
        try? FileManager.default.createDirectory(at: .applicationSupportDirectory, withIntermediateDirectories: true)
        // Lu par la veille, iPhone verrouillé, pour programmer rappels et réveil.
        try? donnees.write(to: fichierCarnets, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
}
