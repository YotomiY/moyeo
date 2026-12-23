import Foundation

public struct Alerte: Equatable, Sendable {
    public var id: String
    public var titre: String
    public var corps: String
}

/// Ce qui a changé dans l'emploi du temps entre deux lectures, de `debut` à `fin`.
public func changements(avant: [Cours], apres: [Cours], debut: String, fin: String, base: String) -> [Alerte] {
    func cle(_ c: Cours) -> String { "\(c.debut)-\(c.matiere)" }
    let plage = debut...max(debut, fin)
    // Un jour absent de la lecture précédente n'est pas un changement.
    let joursConnus = Set(avant.map(\.jour))
    let connus = Dictionary(avant.map { (cle($0), $0) }) { a, _ in a }
    return apres.filter { plage.contains($0.jour) && joursConnus.contains($0.jour) }
        .sorted { $0.debut < $1.debut }
        .compactMap { c in
            let quand = "\(urgence(c.jour, base: base).texte) à \(heure(c.debut))"
            guard let ancien = connus[cle(c)] else {
                return c.annule ? nil : Alerte(id: "cours-\(cle(c))-ajout", titre: "Cours ajouté", corps: "\(c.matiere), \(quand)")
            }
            if c.annule != ancien.annule {
                return Alerte(
                    id: "cours-\(cle(c))-\(c.annule)", titre: c.annule ? "Cours annulé" : "Cours rétabli",
                    corps: "\(c.matiere), \(quand)")
            }
            if c.salle != ancien.salle, !c.salle.isEmpty, !c.annule {
                return Alerte(id: "cours-\(cle(c))-\(c.salle)", titre: "Changement de salle", corps: "\(c.matiere), \(quand) : salle \(c.salle)")
            }
            return nil
        }
}

/// Rappel du soir pour le lendemain. Rien s'il n'y a rien à préparer.
public func rappel(pour jour: String, devoirs: [Devoir], faits: [String: Bool], cours: [Cours]) -> Alerte? {
    let aFaire = devoirs.filter { $0.date == jour && !(faits[$0.cle] ?? $0.fait) }
    let controles = evaluations(devoirs: aFaire, cours: cours, debut: jour, fin: jour).map(\.matiere)
    let simples = aFaire.filter { !estControle($0) }
    var morceaux: [String] = []
    var vus = Set<String>()
    let matieres = controles.filter { vus.insert($0).inserted }
    if !matieres.isEmpty { morceaux.append("Contrôle : " + matieres.joined(separator: ", ")) }
    if !simples.isEmpty {
        var vues = Set<String>()
        let noms = simples.map(\.matiere).filter { vues.insert($0).inserted }
        morceaux.append("\(pluriel(simples.count, "devoir")) à rendre : \(noms.joined(separator: ", "))")
    }
    guard !morceaux.isEmpty else { return nil }
    let premier = cours.filter { $0.jour == jour && !$0.annule }.map(\.debut).min()
    if let premier { morceaux.append("Premier cours à \(heure(premier))") }
    return Alerte(id: "rappel-\(jour)", titre: "Pour demain", corps: morceaux.joined(separator: ". ") + ".")
}

/// Réponse de Siri à « Quel est mon prochain cours ? ».
public func phraseProchainCours(_ cours: [Cours], jour: String, maintenant: Int) -> String {
    func lieu(_ c: Cours) -> String { c.salle.isEmpty ? "" : ", salle \(c.salle)" }
    if let p = prochainCours(cours, jour: jour, maintenant: maintenant) {
        return p.avancement == nil
            ? "\(p.cours.matiere) à \(heure(p.cours.debut))\(lieu(p.cours))."
            : "\(p.cours.matiere) jusqu'à \(heure(p.cours.fin))\(lieu(p.cours))."
    }
    guard let c = cours.filter({ $0.jour > jour && !$0.annule }).min(by: { $0.debut < $1.debut }) else {
        return "Aucun cours prévu."
    }
    return "Plus de cours aujourd'hui. Ensuite, \(c.matiere) \(Jour.long(c.jour)) à \(heure(c.debut))\(lieu(c))."
}

/// Emploi du temps au format iCalendar, lu par Calendrier, Google Agenda, etc.
public func calendrierICS(_ cours: [Cours], maintenant: Date = Date()) -> Data {
    let utc = DateFormatter()
    utc.locale = Locale(identifier: "en_US_POSIX")
    utc.timeZone = TimeZone(identifier: "UTC")
    utc.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
    func echapper(_ s: String) -> String {
        s.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: ";", with: "\\;")
            .replacingOccurrences(of: ",", with: "\\,").replacingOccurrences(of: "\n", with: "\\n")
    }
    // La norme limite les lignes à 75 octets ; la suite commence par une espace.
    func plier(_ ligne: String) -> String {
        var (sortie, taille) = ("", 0)
        for c in ligne {
            let n = String(c).utf8.count
            if taille + n > 74 {
                sortie += "\r\n "
                taille = 1
            }
            sortie.append(c)
            taille += n
        }
        return sortie
    }
    func date(_ iso: String) -> String { iso.prefix(19).filter { $0 != "-" && $0 != ":" } }
    var lignes = ["BEGIN:VCALENDAR", "VERSION:2.0", "PRODID:-//Moyeo//iOS//FR", "X-WR-CALNAME:Cours"]
    for c in cours.sorted(by: { $0.debut < $1.debut }) where !c.annule {
        let id = Data("\(c.matiere)\(c.debut)".utf8).hexa.suffix(60)
        lignes += [
            "BEGIN:VEVENT", "UID:\(id)@moyeo", "DTSTAMP:\(utc.string(from: maintenant))",
            // Sans fuseau : l'heure du lycée, telle quelle.
            "DTSTART:\(date(c.debut))", "DTEND:\(date(c.fin))",
            "SUMMARY:" + echapper(c.controle ? "Contrôle · \(c.matiere)" : c.matiere),
        ]
        if !c.salle.isEmpty { lignes.append("LOCATION:" + echapper(c.salle)) }
        if !c.prof.isEmpty { lignes.append("DESCRIPTION:" + echapper(c.prof)) }
        lignes.append("END:VEVENT")
    }
    return Data((lignes + ["END:VCALENDAR"]).map { plier($0) + "\r\n" }.joined().utf8)
}
