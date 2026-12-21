import Foundation

// Port de web/js/lib/priorite.js.

public func rang(_ matiere: String) -> Int {
    let nom = matiere.lowercased()
    if nom.contains("math") { return 0 }
    if nom.contains("physi") || nom.contains("chimie") { return 1 }
    if nom.contains("philo") { return 2 }
    return 3
}

public func etiquette(_ matiere: String) -> String {
    ["Priorité 1", "Priorité 2", "Priorité 3", "Autre"][rang(matiere)]
}

public struct Urgence: Equatable, Sendable {
    public var texte: String
    public var reste: Int
    public var urgent: Bool { reste <= 2 }
}

public func urgence(_ date: String, base: String) -> Urgence {
    let reste = Jour.ecart(de: base, a: date)
    let texte: String
    switch reste {
    case ..<0: texte = "échéance passée"
    case 0: texte = "aujourd'hui"
    case 1: texte = "demain"
    default: texte = "dans \(reste) jours"
    }
    return Urgence(texte: texte, reste: reste)
}

public struct Journee: Identifiable, Sendable {
    public var jour: String
    public var devoirs: [Devoir]
    public var id: String { jour }
}

/// Regroupe les devoirs par jour, dans l'ordre chronologique puis par priorité.
public func grouper(_ devoirs: [Devoir], limite: String? = nil) -> [Journee] {
    let retenus = devoirs.filter { limite == nil || $0.date <= limite! }
    return Dictionary(grouping: retenus, by: \.date)
        .map { jour, liste in
            Journee(
                jour: jour,
                devoirs: liste.sorted {
                    let (a, b) = (rang($0.matiere), rang($1.matiere))
                    return a != b ? a < b : $0.texte.localizedCompare($1.texte) == .orderedAscending
                })
        }
        .sorted { $0.jour < $1.jour }
}

/// Contrôle annoncé, soit par un devoir, soit par l'emploi du temps.
public struct Evaluation: Identifiable, Hashable, Sendable {
    public enum Source: Hashable, Sendable {
        case devoir(Devoir)
        case cours(Cours)
    }
    public var source: Source
    public var matiere: String
    public var date: String
    public var texte: String
    public var id: Source { source }
}

public func evaluations(devoirs: [Devoir], cours: [Cours], debut: String, fin: String? = nil) -> [Evaluation] {
    func dansPlage(_ jour: String) -> Bool { jour >= debut && (fin == nil || jour <= fin!) }
    let deDevoirs = devoirs.filter { estControle($0) && dansPlage($0.date) }
        .map { Evaluation(source: .devoir($0), matiere: $0.matiere, date: $0.date, texte: $0.texte) }
    let deCours = cours.filter { $0.controle && dansPlage($0.jour) }
        .map { Evaluation(source: .cours($0), matiere: $0.matiere, date: $0.jour, texte: "Contrôle en cours") }
    return (deDevoirs + deCours).sorted { ($0.date, rang($0.matiere)) < ($1.date, rang($1.matiere)) }
}
