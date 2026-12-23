import Foundation

public struct SeanceRevision: Codable, Hashable, Sendable {
    public var jour: String
    public var faite: Bool
    public init(jour: String, faite: Bool = false) {
        self.jour = jour
        self.faite = faite
    }
}

/// Révisions réparties avant un contrôle.
public struct PlanRevision: Codable, Hashable, Identifiable, Sendable {
    public var matiere: String
    public var texte: String
    /// Jour du contrôle.
    public var date: String
    /// Durée d'une séance.
    public var minutes: Int
    /// Heure du rappel, en minutes depuis minuit.
    public var heure: Int
    public var seances: [SeanceRevision]
    public var id: String { cleExamen(matiere, date) }

    public init(matiere: String, texte: String, date: String, minutes: Int = 30, heure: Int = 18 * 60, seances: [SeanceRevision]) {
        self.matiere = matiere
        self.texte = texte
        self.date = date
        self.minutes = minutes
        self.heure = heure
        self.seances = seances
    }

    public var faites: Int { seances.filter(\.faite).count }
    /// Séances passées sans être cochées.
    public func manquees(_ base: String) -> Int { seances.filter { !$0.faite && $0.jour < base }.count }

    /// Répartit de nouveau ce qui reste à faire entre aujourd'hui et le contrôle.
    public func replanifie(_ base: String) -> PlanRevision {
        var plan = self
        let faites = seances.filter(\.faite)
        let debut = faites.contains { $0.jour == base } ? Jour.ajouter(base, 1) : base
        let jours = joursDeRevision(du: debut, examen: date, nombre: seances.count - faites.count)
        // Trop tard pour déplacer quoi que ce soit : le plan ne change pas.
        guard !jours.isEmpty else { return self }
        plan.seances = (faites + jours.map { SeanceRevision(jour: $0) }).sorted { $0.jour < $1.jour }
        return plan
    }
}

/// Le texte n'y figure pas : le professeur peut le corriger, et un contrôle
/// peut venir à la fois des devoirs et de l'emploi du temps.
public func cleExamen(_ matiere: String, _ date: String) -> String { "\(matiere)|\(date)" }

extension Evaluation {
    public var cle: String { cleExamen(matiere, date) }
}

/// Jours conseillés, du premier au dernier, au plus un par jour. S'il y a le
/// temps, les séances s'espacent (J-1, J-3, J-6, J-10…) : revoir plusieurs fois
/// de loin en loin retient mieux que tout la veille. Sinon elles sont réparties.
public func joursDeRevision(du base: String, examen: String, nombre: Int) -> [String] {
    let dispo = Jour.ecart(de: base, a: examen)
    guard dispo > 0, nombre > 0 else { return [] }
    let n = min(nombre, dispo)
    var ecarts = (1...n).map { $0 * ($0 + 1) / 2 }
    if ecarts.last! > dispo {
        ecarts = n == 1 ? [1] : (0..<n).map { 1 + Int((Double($0 * (dispo - 1)) / Double(n - 1)).rounded()) }
    }
    return ecarts.reversed().map { Jour.ajouter(examen, -$0) }
}

/// Nombre de séances proposé selon le temps qui reste.
public func seancesConseillees(du base: String, examen: String) -> Int {
    switch Jour.ecart(de: base, a: examen) {
    case ..<1: 0
    case 1, 2: 1
    case 3...5: 2
    case 6...9: 3
    case 10...14: 4
    default: 5
    }
}
