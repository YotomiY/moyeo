import Foundation

// Port de construireJournee et quiEstLibre de web/js/views/planning.js.
// Les heures sont en minutes depuis minuit.

public struct Bloc: Identifiable, Hashable, Sendable {
    public enum Genre: Hashable, Sendable { case cours, libre }
    public var genre: Genre
    public var debut: Int
    public var fin: Int
    public var titre: String
    public var sous: String
    public var annule = false
    public var controle = false
    public var absent = false
    /// Colonne occupée et nombre de colonnes quand des blocs se chevauchent.
    public var col = 0
    public var cols = 1
    /// Cours d'origine, absent pour un trou de l'emploi du temps.
    public var cours: Cours?
    public var duree: Int { fin - debut }
    public var id: String { "\(debut)-\(fin)-\(col)-\(titre)" }
}

public func minutes(_ iso: String) -> Int {
    let h = heure(iso).split(separator: ":").compactMap { Int($0) }
    return h.count == 2 ? h[0] * 60 + h[1] : 0
}

private func bloc(_ c: Cours) -> Bloc {
    let debut = minutes(c.debut)
    return Bloc(
        genre: .cours, debut: debut, fin: max(minutes(c.fin), debut + 15), titre: c.matiere,
        sous: [c.salle, c.prof, c.classe ?? ""].filter { !$0.isEmpty }.joined(separator: " · "),
        annule: c.annule, controle: c.controle, absent: c.absent ?? false, cours: c)
}

/// Range côte à côte les blocs simultanés.
func disposer(_ blocs: [Bloc]) -> [Bloc] {
    var tri = blocs.sorted { ($0.debut, -$0.fin) < ($1.debut, -$1.fin) }
    var debutGroupe = 0
    var finGroupe = Int.min
    var pistes: [Int] = []
    func fermer(_ limite: Int) {
        for i in debutGroupe..<limite { tri[i].cols = max(pistes.count, 1) }
    }
    for i in tri.indices {
        if tri[i].debut >= finGroupe {
            fermer(i)
            debutGroupe = i
            pistes = []
        }
        if let libre = pistes.firstIndex(where: { $0 <= tri[i].debut }) {
            pistes[libre] = tri[i].fin
            tri[i].col = libre
        } else {
            tri[i].col = pistes.count
            pistes.append(tri[i].fin)
        }
        finGroupe = max(finGroupe, tri[i].fin)
    }
    fermer(tri.count)
    return tri
}

public func blocs(_ cours: [Cours], jour: String) -> [Bloc] {
    disposer(cours.filter { $0.jour == jour }.map(bloc))
}

public struct JourneePlanning: Sendable {
    public var debut: Int
    public var fin: Int
    public var blocs: [Bloc]

    public var aDesCours: Bool { blocs.contains { $0.genre == .cours } }
    public var minutesCours: Int { total(.cours) }
    public var minutesLibres: Int { total(.libre) }
    public var controles: Int { blocs.filter { $0.genre == .cours && $0.controle }.count }

    private func total(_ g: Bloc.Genre) -> Int {
        blocs.filter { $0.genre == g }.reduce(0) { $0 + $1.duree }
    }
}

/// Cours et temps libre d'une journée, entre 9 h et 18 h ou plus si des cours
/// débordent. Un cours annulé devient du temps libre.
public func construireJournee(_ cours: [Cours], jour: String) -> JourneePlanning {
    let occupes = cours.filter { $0.jour == jour }.map(bloc).map { b -> Bloc in
        guard b.annule else { return b }
        var libre = b
        libre.genre = .libre
        libre.titre = "Temps libre"
        libre.sous = "\(b.titre) annulé"
        libre.annule = false
        libre.controle = false
        libre.absent = false
        return libre
    }.sorted { $0.debut < $1.debut }

    let premier = occupes.map(\.debut).min() ?? 9 * 60
    let dernier = occupes.map(\.fin).max() ?? 18 * 60
    let debut = min(9 * 60, premier / 60 * 60)
    let fin = max(18 * 60, dernier, min(19 * 60, (dernier + 59) / 60 * 60))

    var trous: [Bloc] = []
    var curseur = debut
    func trou(jusqua limite: Int) {
        guard limite - curseur >= 25 else { return }
        trous.append(Bloc(genre: .libre, debut: curseur, fin: limite, titre: "Temps libre", sous: ""))
    }
    for b in occupes {
        trou(jusqua: b.debut)
        curseur = max(curseur, b.fin)
    }
    trou(jusqua: fin)
    return JourneePlanning(debut: debut, fin: fin, blocs: disposer(occupes + trous))
}

public struct Creneau: Hashable, Sendable {
    public var debut: Int
    public var fin: Int

    public init(debut: Int, fin: Int) {
        self.debut = debut
        self.fin = fin
    }

    public var texte: String { "\(hhmm(debut)) – \(hhmm(fin))" }
}

public struct Disponibilite: Identifiable, Sendable {
    public var id: String
    public var nom: String
    public var erreur: String
    public var creneaux: [Creneau]
    public var occupations: [Bloc]
    /// Libre pendant tout le créneau demandé.
    public var libre: Bool

    public var statut: String {
        if !erreur.isEmpty { return erreur }
        if libre { return "libre" }
        if !creneaux.isEmpty { return "libre " + creneaux.map(\.texte).joined(separator: ", ") }
        guard let o = occupations.first else { return "en cours" }
        return "en cours · \(o.titre) \(hhmm(o.debut)) – \(hhmm(o.fin))"
    }
}

/// Plages réellement libres de chaque ami sur un créneau.
public func quiEstLibre(_ amis: [AmiEmploi], jour: String, debut: Int, fin: Int) -> [Disponibilite] {
    amis.map { ami in
        // Un emploi du temps indisponible ne dit pas que l'ami est libre.
        guard ami.erreur.isEmpty else {
            return Disponibilite(
                id: ami.id, nom: ami.nom, erreur: ami.erreur, creneaux: [], occupations: [], libre: false)
        }
        let occupations = blocs(ami.cours.filter { !$0.annule }, jour: jour)
            .filter { $0.debut < fin && debut < $0.fin }
        var creneaux: [Creneau] = []
        var curseur = debut
        for o in occupations {
            if o.debut > curseur { creneaux.append(Creneau(debut: curseur, fin: min(o.debut, fin))) }
            curseur = max(curseur, o.fin)
        }
        if curseur < fin { creneaux.append(Creneau(debut: curseur, fin: fin)) }
        creneaux.removeAll { $0.fin - $0.debut < 5 }
        return Disponibilite(
            id: ami.id, nom: ami.nom, erreur: "", creneaux: creneaux, occupations: occupations,
            libre: creneaux == [Creneau(debut: debut, fin: fin)])
    }
}

public struct StatutAmi: Equatable, Sendable {
    public enum Etat: Sendable { case libre, cours, prevu, inconnu }
    public var texte: String
    public var etat: Etat
}

/// Où en est un ami dans sa journée. `maintenant` : en minutes si `jour` est aujourd'hui.
public func statutAmi(_ ami: AmiEmploi, jour: String, maintenant: Int? = nil) -> StatutAmi {
    guard ami.erreur.isEmpty else { return StatutAmi(texte: "indisponible", etat: .inconnu) }
    let plages = ami.cours.filter { $0.jour == jour && !$0.annule }
        .map { (debut: minutes($0.debut), fin: minutes($0.fin)) }.sorted { $0.debut < $1.debut }
    guard let debut = plages.first?.debut, let fin = plages.map(\.fin).max() else {
        return StatutAmi(texte: "pas de cours", etat: .libre)
    }
    guard let maintenant, maintenant >= debut else { return StatutAmi(texte: "\(hhmm(debut)) – \(hhmm(fin))", etat: .prevu) }
    if maintenant >= fin { return StatutAmi(texte: "a fini", etat: .libre) }
    if let sortie = plages.filter({ $0.debut <= maintenant && maintenant < $0.fin }).map(\.fin).max() {
        return StatutAmi(texte: "en cours → \(hhmm(sortie))", etat: .cours)
    }
    let suivant = plages.first { $0.debut > maintenant }?.debut ?? fin
    return StatutAmi(texte: "libre → \(hhmm(suivant))", etat: .libre)
}

public struct ProchainCours: Equatable, Sendable {
    public var cours: Cours
    /// Part écoulée si le cours a commencé.
    public var avancement: Double?
    /// Minutes avant le début, ou avant la fin s'il a commencé.
    public var reste: Int
}

/// Cours en cours, ou à défaut le suivant de la journée.
public func prochainCours(_ cours: [Cours], jour: String, maintenant: Int) -> ProchainCours? {
    let restants = cours.filter { $0.jour == jour && !$0.annule && minutes($0.fin) > maintenant }
        .sorted { $0.debut < $1.debut }
    guard let c = restants.first else { return nil }
    let (debut, fin) = (minutes(c.debut), minutes(c.fin))
    guard debut <= maintenant else { return ProchainCours(cours: c, avancement: nil, reste: debut - maintenant) }
    return ProchainCours(
        cours: c, avancement: Double(maintenant - debut) / Double(max(1, fin - debut)), reste: fin - maintenant)
}
