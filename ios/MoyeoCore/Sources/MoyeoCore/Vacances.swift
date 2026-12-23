import Foundation

/// Vrai si aucun cours n'a lieu ce jour-là. Un cours annulé ne compte pas.
public func sansCours(_ cours: [Cours], jour: String) -> Bool {
    !cours.contains { $0.jour == jour && !$0.annule }
}

/// Premier jour de cours après `jour`. S'arrête au premier jour inconnu,
/// plutôt que d'annoncer une date de reprise fausse.
public func reprise(_ cours: [Cours], apres jour: String, connu: (String) -> Bool) -> String? {
    let jours = Set(cours.filter { !$0.annule }.map(\.jour))
    for i in 1...90 {
        let j = Jour.ajouter(jour, i)
        if jours.contains(j) { return j }
        if !connu(j) { return nil }
    }
    return nil
}

/// Vrai si les deux semaines à partir de `base` ont au moins cinq jours de
/// suite sans cours : la rentrée peut alors tomber après.
public func pauseProche(_ cours: [Cours], base: String) -> Bool {
    var suite = 0
    for i in 0..<14 {
        suite = sansCours(cours, jour: Jour.ajouter(base, i)) ? suite + 1 : 0
        if suite >= 5 { return true }
    }
    return false
}

/// Réunit les notes de plusieurs périodes, de la plus récente à la plus
/// ancienne. Trimestres, semestres et année se recoupent : une note présente
/// dans plusieurs périodes n'est gardée qu'une fois, mais deux notes
/// identiques d'une même période restent deux.
public func fusionner(_ periodes: [[Note]]) -> [Note] {
    var gardees: [String: Int] = [:]
    var sortie: [Note] = []
    for notes in periodes {
        var vues: [String: Int] = [:]
        for n in notes {
            let s = signature(n)
            vues[s, default: 0] += 1
            guard vues[s]! > gardees[s, default: 0] else { continue }
            gardees[s] = vues[s]!
            sortie.append(n)
        }
    }
    return sortie.enumerated()
        .sorted { ($1.element.date, $0.offset) < ($0.element.date, $1.offset) }
        .map(\.element)
}
