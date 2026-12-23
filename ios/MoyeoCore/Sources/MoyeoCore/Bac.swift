import Foundation

// Coefficients de la session 2027 : épreuve anticipée de mathématiques (2),
// grand oral à 8 en voie générale et 12 en voie technologique (arrêté du 10 juin 2025).

public enum VoieBac: String, Codable, CaseIterable, Sendable { case generale, technologique }
public enum ClasseBac: String, Codable, CaseIterable, Sendable { case premiere, terminale }

public struct EpreuveBac: Hashable, Identifiable, Sendable {
    public var id: String
    public var nom: String
    public var coef: Double
    public var continu: Bool
    public var classe: ClasseBac
    /// Débuts de mots qui désignent la matière dans PRONOTE. Vide : à choisir.
    var motifs: [String] = []
    var exclus: [String] = []
}

public struct ReglagesBac: Codable, Equatable, Sendable {
    public var voie = VoieBac.generale
    public var classe = ClasseBac.terminale
    public var options = 0
    /// Notes saisies, par épreuve.
    public var notes: [String: Double] = [:]
    /// Matière dont la moyenne sert d'estimation. Vide : aucune.
    public var matieres: [String: String] = [:]

    public init() {}
}

public func epreuvesBac(_ r: ReglagesBac) -> [EpreuveBac] {
    let generale = r.voie == .generale
    var liste: [EpreuveBac] = []
    /// Contrôle continu : une moitié en première, l'autre en terminale.
    func deuxAnnees(_ id: String, _ nom: String, _ coef: Double, _ motifs: [String], exclus: [String] = []) {
        liste.append(EpreuveBac(id: id + "-1", nom: "\(nom) (1re)", coef: coef, continu: true, classe: .premiere, motifs: motifs, exclus: exclus))
        liste.append(EpreuveBac(id: id + "-t", nom: "\(nom) (terminale)", coef: coef, continu: true, classe: .terminale, motifs: motifs, exclus: exclus))
    }
    func finale(_ id: String, _ nom: String, _ coef: Double, _ classe: ClasseBac, _ motifs: [String] = [], exclus: [String] = []) {
        liste.append(EpreuveBac(id: id, nom: nom, coef: coef, continu: false, classe: classe, motifs: motifs, exclus: exclus))
    }
    finale("francais-ecrit", "Français, écrit", 5, .premiere, ["franc", "lettres"])
    finale("francais-oral", "Français, oral", 5, .premiere, ["franc", "lettres"])
    finale("maths", "Mathématiques, épreuve anticipée", 2, .premiere, ["math"])
    finale("philo", "Philosophie", generale ? 8 : 4, .terminale, ["philo"])
    finale("oral", "Grand oral", generale ? 8 : 12, .terminale)
    finale("spe-1", "Spécialité 1", 16, .terminale)
    finale("spe-2", "Spécialité 2", 16, .terminale)

    deuxAnnees("histoire", "Histoire-géographie", 3, ["hist"], exclus: ["geopol"])
    deuxAnnees("lva", "Langue vivante A", 3, ["angl"])
    deuxAnnees("lvb", "Langue vivante B", 3, ["espagn", "allem", "ital", "portug", "chinois", "arabe", "russe", "occitan", "catalan"])
    if generale {
        deuxAnnees("scientifique", "Enseignement scientifique", 3, ["enseignement scient", "ens. scient", "ens scient", "scientifique"])
    } else {
        deuxAnnees("maths-cc", "Mathématiques", 3, ["math"])
    }
    liste.append(EpreuveBac(id: "eps", nom: "EPS (terminale)", coef: 6, continu: true, classe: .terminale, motifs: ["eps", "e.p.s", "education phys", "ed. phys", "ed.phys", "sport"]))
    deuxAnnees("emc", "Enseignement moral et civique", 1, ["emc", "enseignement moral", "ens. moral", "education civ"])
    liste.append(EpreuveBac(id: "abandonnee", nom: "Spécialité arrêtée en 1re", coef: 8, continu: true, classe: .premiere))
    for i in 0..<max(0, r.options) {
        liste.append(EpreuveBac(id: "option-\(i + 1)", nom: "Option \(i + 1)", coef: 2, continu: true, classe: .terminale))
    }
    return liste
}

/// Ce qu'un élève de terminale a déjà : épreuves anticipées et spécialité arrêtée.
public let notesDePremiere = epreuvesBac(ReglagesBac()).filter {
    ["francais-ecrit", "francais-oral", "maths", "abandonnee"].contains($0.id)
}

public struct LigneBac: Hashable, Identifiable, Sendable {
    public var epreuve: EpreuveBac
    public var valeur: Double?
    /// Matière dont vient l'estimation ; absente pour une note saisie.
    public var matiere: String?
    public var id: String { epreuve.id }
}

public struct ResultatBac: Sendable {
    public var lignes: [LigneBac]
    public var moyenne: Double?
    /// Coefficients déjà remplis, et leur total.
    public var remplis: Double
    public var total: Double
    var points: Double

    /// Moyenne à obtenir sur tout ce qui n'est pas rempli pour finir à `seuil`.
    public func necessaire(_ seuil: Double) -> Double? {
        total > remplis ? (seuil * total - points) / (total - remplis) : nil
    }
}

public func resultatBac(_ r: ReglagesBac, moyennes: [String: Double]) -> ResultatBac {
    let lignes = epreuvesBac(r).map { e -> LigneBac in
        if let n = r.notes[e.id] { return LigneBac(epreuve: e, valeur: n) }
        if let choix = r.matieres[e.id] {
            return LigneBac(epreuve: e, valeur: moyennes[choix], matiere: choix.isEmpty ? nil : choix)
        }
        // Les moyennes de l'année en cours ne disent rien de l'autre année.
        guard e.classe == r.classe else { return LigneBac(epreuve: e) }
        let trouvee = moyennes.keys.filter { m in
            let nom = sansAccents(m)
            func contient(_ motif: String) -> Bool { nom.hasPrefix(motif) || nom.contains(" " + motif) }
            return e.motifs.contains(where: contient) && !e.exclus.contains { nom.contains($0) }
        }
        // « Mathématiques » plutôt que « Mathématiques expertes ».
        .min { ($0.count, $0) < ($1.count, $1) }
        return LigneBac(epreuve: e, valeur: trouvee.flatMap { moyennes[$0] }, matiere: trouvee)
    }
    let remplies = lignes.filter { $0.valeur != nil }
    let coefs = remplies.reduce(0) { $0 + $1.epreuve.coef }
    let points = remplies.reduce(0) { $0 + $1.epreuve.coef * $1.valeur! }
    return ResultatBac(
        lignes: lignes, moyenne: coefs > 0 ? points / coefs : nil, remplis: coefs,
        total: lignes.reduce(0) { $0 + $1.epreuve.coef }, points: points)
}

public func mentionBac(_ moyenne: Double) -> String {
    switch moyenne {
    case 18...: "Très bien, félicitations du jury"
    case 16...: "Mention très bien"
    case 14...: "Mention bien"
    case 12...: "Mention assez bien"
    case 10...: "Admis, sans mention"
    case 8...: "Rattrapage"
    default: "Non admis"
    }
}
