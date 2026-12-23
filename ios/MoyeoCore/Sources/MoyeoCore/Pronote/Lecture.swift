import Foundation

// Accès tolérant au JSON de PRONOTE, où presque tout est rangé sous « V ».

func chemin(_ d: [String: Any], _ cles: String...) -> Any? {
    var valeur: Any? = d
    for cle in cles { valeur = (valeur as? [String: Any])?[cle] }
    return valeur
}

func liste(_ brut: Any?) -> [[String: Any]] {
    let contenu = (brut as? [String: Any])?["V"] ?? brut
    return (contenu as? [Any])?.compactMap { $0 as? [String: Any] } ?? []
}

func texte(_ v: Any?) -> String? { v as? String ?? (v as? NSNumber)?.stringValue }
func entier(_ v: Any?) -> Int? { (v as? NSNumber)?.intValue ?? (v as? String).flatMap(Int.init) }
func vrai(_ v: Any?) -> Bool { (v as? NSNumber)?.boolValue ?? !((v as? String) ?? "").isEmpty }
private func reel(_ v: Any?) -> Double? {
    // « |1 » (absent), « |2 » (dispensé)… ne sont pas des nombres.
    texte(v).flatMap { Double($0.replacingOccurrences(of: ",", with: ".").trimmingCharacters(in: .whitespaces)) }
}
private func motifs(_ d: [String: Any]) -> [String] { liste(d["listeMotifs"]).compactMap { texte($0["L"]) } }

/// Date de PRONOTE : « 21/12/2026 », « 21/12/2026 09:00:00 » ou « 21/12/26 09h00 ».
struct Moment {
    let jour: String
    /// « HH:mm:ss », vide pour une date seule.
    let heure: String

    init?(_ brut: String?) {
        guard let brut else { return nil }
        let morceaux = brut.split(separator: " ")
        let d = morceaux.first?.split(separator: "/").compactMap { Int($0) } ?? []
        guard d.count == 3, (1...31).contains(d[0]), (1...12).contains(d[1]) else { return nil }
        jour = String(format: "%04d-%02d-%02d", d[2] < 100 ? 2000 + d[2] : d[2], d[1], d[0])
        if morceaux.count > 1 {
            let h = morceaux[1].split(whereSeparator: { $0 == ":" || $0 == "h" }).compactMap { Int($0) }
            guard h.count >= 2 else { return nil }
            heure = String(format: "%02d:%02d:%02d", h[0], h[1], h.count > 2 ? h[2] : 0)
        } else { heure = "" }
    }

    init(jour: String) {
        self.jour = jour
        heure = ""
    }

    var iso: String { "\(jour)T\(heure.isEmpty ? "00:00:00" : heure)" }
    var texte: String { "\(jour) \(heure.isEmpty ? "00:00:00" : heure)" }
    var pronote: String {
        let j = jour.split(separator: "-")
        return "\(j[2])/\(j[1])/\(j[0]) \(heure.isEmpty ? "00:00:00" : heure)"
    }
}

/// Heure d'une « place » de la grille, au format « HH:mm:ss ».
private func heureDePlace(_ heures: [[String: Any]], _ place: Int) -> String? {
    var place = place
    if place > heures.count, heures.count > 1 { place %= heures.count - 1 }
    guard let l = texte(heures.first { entier($0["G"]) == place }?["L"]) else { return nil }
    let h = l.split(separator: "h").compactMap { Int($0) }
    return h.count == 2 ? String(format: "%02d:%02d:00", h[0], h[1]) : nil
}

/// Conversions vers les modèles, identiques à celles de moyeo/pronote.py.
enum Lecture {
    static func note(_ d: [String: Any]) -> Note? {
        guard let id = texte(d["N"]), let jour = Moment(texte(chemin(d, "date", "V")))?.jour,
            let matiere = texte(chemin(d, "service", "V", "L"))
        else { return nil }
        return Note(
            id: id, matiere: normaliserMatiere(matiere), note: reel(chemin(d, "note", "V")), sur: reel(chemin(d, "bareme", "V")),
            coef: reel(d["coefficient"]), date: jour, bonus: vrai(d["estBonus"]) || vrai(d["estFacultatif"]),
            classe: reel(chemin(d, "moyenne", "V")),
            commentaire: (texte(d["commentaire"]) ?? "").trimmingCharacters(in: .whitespacesAndNewlines))
    }

    static func absence(_ d: [String: Any]) -> Absence? {
        guard let debut = Moment(texte(chemin(d, "dateDebut", "V"))), let fin = Moment(texte(chemin(d, "dateFin", "V")))
        else { return nil }
        return Absence(
            debut: debut.iso, fin: fin.iso, justifiee: vrai(d["justifie"]), heures: texte(d["NbrHeures"]) ?? "",
            jours: entier(d["NbrJours"]) ?? 0, motifs: motifs(d))
    }

    static func retard(_ d: [String: Any]) -> Retard? {
        guard let date = Moment(texte(chemin(d, "date", "V"))) else { return nil }
        return Retard(date: date.iso, minutes: entier(d["duree"]) ?? 0, justifie: vrai(d["justifie"]), motifs: motifs(d))
    }

    static func punition(_ d: [String: Any], heures: [[String: Any]]) -> Punition? {
        guard let date = Moment(texte(chemin(d, "dateDemande", "V"))) else { return nil }
        let heure = vrai(d["horsCours"]) ? nil : entier(d["placeDemande"]).flatMap { heureDePlace(heures, $0) }
        return Punition(date: date.jour + (heure.map { "T" + $0 } ?? ""), motifs: motifs(d), fait: false)
    }

    static func devoir(_ d: [String: Any], _ c: Connexion) -> Devoir? {
        guard let jour = Moment(texte(chemin(d, "PourLe", "V")))?.jour, let matiere = texte(chemin(d, "Matiere", "V", "L"))
        else { return nil }
        return Devoir(
            matiere: normaliserMatiere(matiere), texte: sansHTML(texte(chemin(d, "descriptif", "V")) ?? ""), date: jour,
            fait: vrai(d["TAFFait"]), fichiers: liste(d["ListePieceJointe"]).compactMap { fichier($0, c) })
    }

    private static func fichier(_ d: [String: Any], _ c: Connexion) -> Fichier? {
        guard let id = texte(d["N"]) else { return nil }
        let nom = texte(d["L"]) ?? ""
        if entier(d["G"]) == 0 { return Fichier(nom: nom, url: texte(d["url"]) ?? nom) }
        // PRONOTE attend un remplissage déjà fait avant celui du chiffrement.
        var jeton = Data("{\"N\":\"\(id)\",\"Actif\":true}".utf8)
        let manque = 16 - jeton.count % 16
        jeton.append(contentsOf: [UInt8](repeating: UInt8(manque), count: manque))
        let permis = CharacterSet(
            charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_.-~()*!'")
        let nomURL = nom.addingPercentEncoding(withAllowedCharacters: permis) ?? ""
        return Fichier(
            nom: nom, url: "\(c.racine)/FichiersExternes/\(c.chiffrement.chiffrer(jeton).hexa)/\(nomURL)?Session=\(c.numeroSession)")
    }

    static func repas(_ d: [String: Any], date: String) -> Repas? {
        // Entrée, plat, accompagnement, autre, fromage, dessert.
        let plats = [0, 1, 2, 3, 5, 4].compactMap { genre -> [String]? in
            let aliments = liste(d["ListePlats"]).filter { entier($0["G"]) == genre }
                .flatMap { liste($0["ListeAliments"]) }
                .compactMap { texte($0["L"])?.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            return aliments.isEmpty ? nil : aliments
        }
        return plats.isEmpty ? nil : Repas(date: date, soir: entier(d["G"]) == 1, plats: plats)
    }

    static func information(_ d: [String: Any]) -> Information? {
        guard let id = texte(d["N"]) else { return nil }
        return Information(
            id: id, titre: texte(d["L"]) ?? "", auteur: texte(d["auteur"]) ?? "",
            date: (Moment(texte(chemin(d, "dateDebut", "V"))) ?? Moment(texte(chemin(d, "dateCreation", "V"))))?.jour ?? "",
            lue: vrai(d["lue"]), sondage: vrai(d["estSondage"]))
    }

    static func texteInformation(_ questions: Any?) -> String {
        let brut = liste(questions).compactMap { texte(chemin($0, "texte", "V")) }.joined(separator: "\n\n")
        // Les paragraphes disparaîtraient avec les balises.
        let lignes = brut.replacingOccurrences(
            of: "<br ?/?>|</p>|</div>|</li>", with: "\n", options: [.regularExpression, .caseInsensitive])
        return sansHTML(lignes).replacingOccurrences(of: "\u{A0}", with: " ")
            .replacingOccurrences(of: "[ \t]*\n\\s*\n\\s*", with: "\n\n", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func cours(_ d: [String: Any], fins: [[String: Any]]) -> Cours? {
        guard let debut = Moment(texte(chemin(d, "DateDuCours", "V"))) else { return nil }
        let fin: String
        if let m = Moment(texte(chemin(d, "DateDuCoursFin", "V"))) {
            fin = m.iso
        } else {
            guard fins.count > 1, let place = entier(d["place"]), let duree = entier(d["duree"]),
                let heure = heureDePlace(fins, place % (fins.count - 1) + duree - 1)
            else { return nil }
            fin = "\(debut.jour)T\(heure)"
        }
        func contenus(_ genre: Int) -> [String] {
            liste(d["ListeContenus"]).filter { entier($0["G"]) == genre }.compactMap { texte($0["L"]) }
        }
        return Cours(
            matiere: contenus(16).last.map(normaliserMatiere) ?? "Cours", debut: debut.iso, fin: fin,
            salle: contenus(17).joined(separator: ", "), annule: vrai(d["estAnnule"]),
            controle: vrai(chemin(d, "cahierDeTextes", "V", "estDevoir")), prof: contenus(3).joined(separator: ", "))
    }
}
