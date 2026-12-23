import Foundation

public struct ReglagesReveil: Codable, Equatable, Sendable {
    public var actif = false
    /// Minutes pour se préparer.
    public var preparation = 45
    /// Minutes de trajet jusqu'à l'établissement.
    public var trajet = 20
    /// Prévenir quand il faut partir.
    public var depart = true
    /// Jours où l'élève ne veut pas être réveillé.
    public var sautes: Set<String> = []

    public init() {}
}

/// Un matin de cours, calculé à partir du premier cours maintenu.
public struct Matinee: Hashable, Identifiable, Sendable {
    public var jour: String
    public var cours: Cours
    /// Minutes depuis minuit.
    public var reveil: Int
    public var depart: Int
    public var id: String { jour }
}

public func matinees(_ cours: [Cours], du base: String, jours: Int = 7, reglages r: ReglagesReveil) -> [Matinee] {
    let fin = Jour.ajouter(base, jours - 1)
    let retenus = cours.filter { !$0.annule && $0.jour >= base && $0.jour <= fin }
    return Dictionary(grouping: retenus, by: \.jour).compactMap { jour, liste -> Matinee? in
        guard let premier = liste.min(by: { $0.debut < $1.debut }) else { return nil }
        let h = heure(premier.debut).split(separator: ":").compactMap { Int($0) }
        guard h.count == 2 else { return nil }
        let depart = max(0, h[0] * 60 + h[1] - r.trajet)
        return Matinee(jour: jour, cours: premier, reveil: max(0, depart - r.preparation), depart: depart)
    }
    .sorted { $0.jour < $1.jour }
}
