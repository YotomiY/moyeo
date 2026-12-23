import Foundation

/// Emploi du temps donné à un ami sans serveur : tout tient dans un lien, donc
/// dans un QR code. Ni professeur, ni salle, ni note ; les moyennes par matière
/// seulement si l'élève l'a choisi.
public struct CarteAmi: Codable, Equatable, Identifiable, Sendable {
    /// Tiré au hasard sur chaque iPhone : une nouvelle carte remplace l'ancienne.
    public var id: String
    public var nom: String
    public var debut: String
    public var fin: String
    public var cours: [Cours]
    public var moyennes: [String: Double]

    public init(id: String, nom: String, debut: String, fin: String, cours: [Cours], moyennes: [String: Double] = [:]) {
        self.id = id
        self.nom = nom
        self.debut = debut
        self.fin = fin
        self.moyennes = moyennes
        // On oublie ce qui n'a pas à être partagé.
        self.cours = cours.filter { ($0.jour >= debut) && ($0.jour <= fin) && !$0.annule }
            .map { Cours(matiere: $0.matiere, debut: $0.debut, fin: $0.fin) }
            .sorted { $0.debut < $1.debut }
    }

    /// Forme compacte : jours, minutes et numéros de matière plutôt que du texte.
    private struct Compacte: Codable {
        var v = 1
        var i: String
        var n: String
        var d: String
        var j: Int
        var m: [String]
        var c: [[Int]]
        var y: [String: Double]?
    }

    static let maximum = 6000
    static let prefixe = "moyeo://ami?c="

    public var lien: String? {
        let matieres = Array(Set(cours.map(\.matiere))).sorted()
        let lignes = cours.map { c in
            [Jour.ecart(de: debut, a: c.jour), minutes(c.debut), minutes(c.fin) - minutes(c.debut), matieres.firstIndex(of: c.matiere)!]
        }
        let compacte = Compacte(
            i: id, n: nom, d: debut, j: Jour.ecart(de: debut, a: fin), m: matieres, c: lignes,
            y: moyennes.isEmpty ? nil : moyennes.mapValues { ($0 * 100).rounded() / 100 })
        let encodeur = JSONEncoder()
        encodeur.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        guard let json = try? encodeur.encode(compacte), let petit = Deflate.compresser(json) else { return nil }
        return Self.prefixe
            + petit.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    /// Lit un lien reçu. Son contenu vient d'un inconnu : tout est vérifié et borné.
    public init?(lien: String) {
        let lien = lien.trimmingCharacters(in: .whitespacesAndNewlines)
        guard lien.hasPrefix(Self.prefixe), lien.utf8.count <= Self.maximum else { return nil }
        var b64 = lien.dropFirst(Self.prefixe.count)
            .replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        b64 += String(repeating: "=", count: (4 - b64.count % 4) % 4)
        guard let petit = Data(base64Encoded: b64), let json = Deflate.decompresser(petit), json.count < 200_000,
            let c = try? JSONDecoder().decode(Compacte.self, from: json), c.v == 1,
            (1...64).contains(c.i.count), !c.n.trimmingCharacters(in: .whitespaces).isEmpty,
            c.d.count == 10, Jour.ajouter(c.d, 0) == c.d, (0...60).contains(c.j), c.c.count <= 600, c.m.count <= 100
        else { return nil }
        var lus: [Cours] = []
        for l in c.c {
            guard l.count == 4, (0...c.j).contains(l[0]), (0..<1440).contains(l[1]), (1...1440).contains(l[2]),
                l[1] + l[2] < 1440, c.m.indices.contains(l[3])
            else { return nil }
            let jour = Jour.ajouter(c.d, l[0])
            lus.append(
                Cours(
                    matiere: String(c.m[l[3]].prefix(60)), debut: "\(jour)T\(hhmm(l[1])):00",
                    fin: "\(jour)T\(hhmm(l[1] + l[2])):00"))
        }
        let notes = (c.y ?? [:]).filter { (0...20).contains($0.value) && $0.key.count <= 60 }
        self.init(id: c.i, nom: String(c.n.prefix(40)), debut: c.d, fin: Jour.ajouter(c.d, c.j), cours: lus, moyennes: notes)
    }

    /// Pour les vues du planning. Hors de la carte, on ne sait pas : ce n'est pas « libre ».
    public func emploi(le jour: String) -> AmiEmploi {
        let couvert = jour >= debut && jour <= fin
        return AmiEmploi(
            id: "carte-" + id, libelle: nom, eleve: nom,
            erreur: couvert ? "" : jour > fin ? "carte à renouveler" : "jour non partagé", cours: cours)
    }

    public func perimee(_ aujourdhui: String = Jour.aujourdhui()) -> Bool { fin < aujourdhui }
}

/// Ajoute au classement du serveur, s'il existe, les amis ajoutés par carte.
public func classementLocal(eleve: String, notes: [Note], cartes: [CarteAmi], serveur: Classement? = nil) -> Classement {
    let miennes = moyennes(notes)
    let avec = cartes.filter { !$0.moyennes.isEmpty }
    var parMatiere: [String: [RangLigne]] = [:]
    for m in serveur?.matieres ?? [] { parMatiere[m.matiere] = m.rangs }
    for c in avec {
        for (matiere, moyenne) in c.moyennes {
            if parMatiere[matiere] == nil {
                guard let moi = miennes.par[matiere] else { continue }
                parMatiere[matiere] = [RangLigne(nom: eleve, moyenne: moi, moi: true)]
            }
            parMatiere[matiere]!.append(RangLigne(nom: c.nom, moyenne: moyenne, moi: false))
        }
    }
    return Classement(
        matieres: parMatiere.map { matiere, rangs in
            ClassementMatiere(matiere: matiere, rangs: rangs.sorted { ($0.moyenne ?? -1, $1.nom) > ($1.moyenne ?? -1, $0.nom) })
        }.sorted { $0.matiere < $1.matiere },
        ignores: (serveur?.ignores ?? []) + cartes.filter(\.moyennes.isEmpty).map(\.nom))
}
