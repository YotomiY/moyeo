import Foundation

/// Vacances ou jour férié annoncés par PRONOTE. `fin` est le dernier jour sans cours.
public struct Conge: Codable, Hashable, Sendable {
    public var nom: String
    public var debut: String
    public var fin: String

    public init(nom: String, debut: String, fin: String) {
        self.nom = nom
        self.debut = debut
        self.fin = fin
    }

    /// Un pont ou un jour férié ne fait pas des vacances.
    var vacances: Bool { Jour.ecart(de: debut, a: fin) >= 4 }
}

public enum Decompte: Equatable, Sendable {
    /// En vacances : les cours reprennent ce jour-là.
    case reprise(String)
    /// En période de cours : les prochaines vacances. Le nom peut manquer.
    case vacances(nom: String?, jour: String)
}

private func finDeSemaine(_ jour: String) -> Bool { Jour.ecart(de: Jour.lundi(jour), a: jour) >= 5 }

/// Jours restants avant les vacances, ou avant la reprise. PRONOTE donne le
/// calendrier de l'établissement ; à défaut, on le déduit de l'emploi du temps.
public func decompte(conges: [Conge], cours: [Cours], base: String, connu: (String) -> Bool) -> Decompte? {
    let vacances = conges.filter(\.vacances).sorted { $0.debut < $1.debut }
    /// Le week-end qui précède en fait partie, sauf s'il y a cours.
    func debut(_ c: Conge) -> String {
        var j = c.debut
        while finDeSemaine(Jour.ajouter(j, -1)), sansCours(cours, jour: Jour.ajouter(j, -1)) { j = Jour.ajouter(j, -1) }
        return j
    }
    /// Premier jour de classe ensuite : lu dans l'emploi du temps s'il est connu.
    func rentree(_ c: Conge) -> String {
        // Dès le dernier jour annoncé, au cas où ce serait déjà celui de la reprise.
        if let j = reprise(cours, apres: Jour.ajouter(c.fin, -1), connu: connu), Jour.ecart(de: c.fin, a: j) <= 7 { return j }
        var j = Jour.ajouter(c.fin, 1)
        while finDeSemaine(j) { j = Jour.ajouter(j, 1) }
        return j
    }
    if sansCours(cours, jour: base) {
        if let c = vacances.last(where: { debut($0) <= base }), base < rentree(c) { return .reprise(rentree(c)) }
        // Sans calendrier : au moins cinq jours de suite sans cours.
        if connu(base), let retour = reprise(cours, apres: base, connu: connu) {
            var veille = Jour.ajouter(base, -1)
            while connu(veille), sansCours(cours, jour: veille), Jour.ecart(de: veille, a: base) < 7 { veille = Jour.ajouter(veille, -1) }
            if Jour.ecart(de: veille, a: retour) > 5 { return .reprise(retour) }
        }
    }
    if let c = vacances.first(where: { debut($0) > base }) { return .vacances(nom: c.nom.isEmpty ? nil : c.nom, jour: debut(c)) }
    var suite = 0
    for i in 1...35 {
        let j = Jour.ajouter(base, i)
        guard connu(j) else { return nil }
        suite = sansCours(cours, jour: j) ? suite + 1 : 0
        if suite == 5, suite < i { return .vacances(nom: nil, jour: Jour.ajouter(j, -4)) }
    }
    return nil
}
