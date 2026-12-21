import Foundation

// Port de web/js/lib/grades.js.

public struct Moyennes: Equatable, Sendable {
    /// Matières dans leur ordre d'apparition.
    public var matieres: [String]
    public var par: [String: Double]
    public var generale: Double?
}

public func valides(_ notes: [Note]) -> [Note] {
    notes.filter { $0.note != nil && ($0.sur ?? 0) != 0 && !$0.bonus }
}

/// Note ramenée sur 20.
public func sur20(_ n: Note) -> Double? {
    guard let note = n.note, let sur = n.sur, sur != 0 else { return nil }
    return note / sur * 20
}

public func classeSur20(_ n: Note) -> Double? {
    guard let classe = n.classe, let sur = n.sur, sur != 0 else { return nil }
    return classe / sur * 20
}

public func moyennes(_ notes: [Note], valeur: (Note) -> Double? = sur20) -> Moyennes {
    var cumul: [String: (somme: Double, coef: Double)] = [:]
    var ordre: [String] = []
    for n in valides(notes) {
        guard let v = valeur(n), !v.isNaN else { continue }
        if cumul[n.matiere] == nil { ordre.append(n.matiere) }
        let coef = n.coef ?? 1
        let c = cumul[n.matiere] ?? (0, 0)
        cumul[n.matiere] = (c.somme + v * coef, c.coef + coef)
    }
    var par: [String: Double] = [:]
    for (matiere, c) in cumul where c.coef != 0 { par[matiere] = c.somme / c.coef }
    let matieres = ordre.filter { par[$0] != nil }
    let somme = matieres.reduce(0) { $0 + (par[$1] ?? 0) }
    return Moyennes(
        matieres: matieres, par: par, generale: matieres.isEmpty ? nil : somme / Double(matieres.count))
}

public func triees(_ notes: [Note]) -> [Note] {
    valides(notes).enumerated()
        .sorted { ($0.element.date, $0.offset) < ($1.element.date, $1.offset) }
        .map(\.element)
}

private let motifControle = try! NSRegularExpression(
    pattern: #"contr[ôo]le|[ée]valuation|interro|\bDS\b"#, options: .caseInsensitive)

public func estControle(_ d: Devoir) -> Bool {
    motifControle.firstMatch(in: d.texte, range: NSRange(d.texte.startIndex..., in: d.texte)) != nil
}

public func ecartType(_ valeurs: [Double]) -> Double? {
    guard !valeurs.isEmpty else { return nil }
    let n = Double(valeurs.count)
    let moyenne = valeurs.reduce(0, +) / n
    return (valeurs.reduce(0) { $0 + ($1 - moyenne) * ($1 - moyenne) } / n).squareRoot()
}

/// Note à obtenir dans `matiere` pour atteindre `objectif` de moyenne générale.
public func noteCible(_ notes: [Note], matiere: String, coef: Double, objectif: Double) -> Double? {
    func avec(_ x: Double) -> Double? {
        moyennes(notes + [Note(matiere: matiere, note: x, coef: coef)]).generale
    }
    guard let bas = avec(0), let haut = avec(20), abs(haut - bas) >= 1e-9 else { return nil }
    return (objectif - bas) / (haut - bas) * 20
}

/// Moyenne générale cumulée après chaque note, pour la courbe d'accueil.
public func progression(_ notes: [Note]) -> [Double] {
    let ordonnees = triees(notes)
    return ordonnees.indices.compactMap { moyennes(Array(ordonnees[...$0])).generale }
}

public struct MeilleurJour: Equatable, Sendable {
    public var jour: String
    public var moyenne: Double
}

public func meilleurJour(_ notes: [Note]) -> MeilleurJour? {
    Dictionary(grouping: triees(notes).filter { Jour.date($0.date) != nil }) { Jour.semaine($0.date) }
        .map { jour, liste in
            let v = liste.compactMap(sur20)
            return MeilleurJour(jour: jour, moyenne: v.reduce(0, +) / Double(max(v.count, 1)))
        }
        .max { ($0.moyenne, $1.jour) < ($1.moyenne, $0.jour) }
}
