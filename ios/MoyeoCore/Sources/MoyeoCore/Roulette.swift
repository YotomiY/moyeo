import Foundation

// Port de web/js/lib/roulette.js.

/// Écrit un nombre comme JavaScript : « 14 », « 14.5 », ou rien.
private func texteJS(_ v: Double?) -> String {
    guard let v else { return "" }
    return v == v.rounded() && abs(v) < 1e15 ? String(Int64(v)) : String(v)
}

/// Identifiant d'une note révélée. Partagé avec le web par `/notes/revelees` :
/// le format doit rester identique à `signature` de roulette.js.
public func signature(_ n: Note) -> String {
    [n.matiere, n.date, texteJS(n.note), texteJS(n.sur), texteJS(n.coef ?? 1)].joined(separator: "|")
}

public func estVerrouillee(_ n: Note, revelees: Set<String>) -> Bool {
    n.note != nil && !revelees.contains(signature(n))
}

private func demi(_ v: Double) -> Double { (v * 2).rounded() / 2 }

/// Note sur 20 arrondie au demi-point, pour les cartes de la roulette.
public func valeurRoulette(_ n: Note) -> Double {
    let sur = (n.sur ?? 0) == 0 ? 20 : n.sur!
    return max(0, min(20, demi((n.note ?? 0) / sur * 20)))
}

public struct Bande: Equatable, Sendable {
    public var valeurs: [Double]
    public var cible: Double
    public var index: Int
}

/// Des notes plausibles autour de la vraie, celle-ci étant placée à `index`.
public func bandeRoulette<G: RandomNumberGenerator>(_ n: Note, taille: Int = 26, hasard: inout G) -> Bande {
    let cible = valeurRoulette(n)
    let index = max(0, taille - 5)
    let pool = stride(from: -3.0, through: 3.0, by: 0.5)
        .filter { $0 != 0 }
        .map { cible + $0 }
        .filter { (0...20).contains($0) }
    let valeurs = (0..<taille).map { $0 == index ? cible : pool.randomElement(using: &hasard) ?? cible }
    return Bande(valeurs: valeurs, cible: cible, index: index)
}

/// Mouvement de la roulette : lancée vite, elle ralentit jusqu'à s'arrêter.
public enum Elan {
    public static let duree = 13.0
    static let puissance = 2.8

    /// Position en cartes, entre 0 et `cible`, après `temps` secondes.
    public static func position(_ temps: Double, cible: Double) -> Double {
        let t = min(1, max(0, temps / duree))
        return cible * (1 - pow(1 - t, puissance))
    }
}
