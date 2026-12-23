import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Ce qu'il faut pour se reconnecter à PRONOTE. À garder dans le trousseau.
public struct IdentifiantsPronote: Codable, Equatable, Sendable {
    public var url: String
    public var identifiant: String
    public var mdp: String
    /// Donné par PRONOTE : lui permet de reconnaître cet iPhone ensuite.
    public var navigateur: String?

    public init(url: String, identifiant: String, mdp: String, navigateur: String? = nil) {
        self.url = url
        self.identifiant = identifiant
        self.mdp = mdp
        self.navigateur = navigateur
    }
}

/// Une source de données scolaires : PRONOTE en direct ou le serveur Moyeo.
public protocol SourceScolaire: Sendable {
    func notes(periode: String) async throws -> NotesReponse
    func periodes() async throws -> PeriodesReponse
    func absences() async throws -> VieScolaire
    func devoirs(_ debut: String, _ fin: String) async throws -> [Devoir]
    func cours(_ debut: String, _ fin: String) async throws -> [Cours]
}

extension SourceScolaire {
    public func notes() async throws -> NotesReponse { try await notes(periode: "") }
}

extension ClientAPI: SourceScolaire {}

extension ErreurAPI {
    /// PRONOTE demande le code PIN de la double authentification.
    public var pinRequis: Bool { statut == 428 }
    /// PRONOTE a répondu quelque chose d'inattendu : le protocole a pu changer.
    public var protocole: Bool { statut == 502 }
}

/// Complète la saisie : « lycee.index-education.net/pronote » suffit.
public func adressePronote(_ saisie: String) -> URL? {
    let brut = saisie.trimmingCharacters(in: .whitespacesAndNewlines)
    guard var c = URLComponents(string: brut.contains("://") ? brut : "https://" + brut),
        let hote = c.host, !hote.isEmpty
    else { return nil }
    c.scheme = c.scheme?.lowercased()
    // Le mot de passe ne part jamais en clair hors du réseau local.
    guard c.scheme == "https" || (c.scheme == "http" && estLocal(hote)) else { return nil }
    c.user = nil
    c.password = nil
    c.fragment = nil
    if !c.path.lowercased().hasSuffix(".html") {
        c.path = (c.path.hasSuffix("/") ? c.path : c.path + "/") + "eleve.html"
        c.query = nil
    }
    c.path = c.path.replacingOccurrences(of: "/mobile.", with: "/")
    return c.url
}

/// Client direct de PRONOTE, espace Élèves. Reprend le protocole de pronotepy
/// (licence MIT, https://github.com/bain3/pronotepy).
///
/// PRONOTE numérote les requêtes : elles partent donc une par une.
public actor ClientPronote: SourceScolaire {
    private var identifiants: IdentifiantsPronote
    private let page: URL
    private var connexion: Connexion?
    private var file: Task<Void, Never>?
    /// Après un refus, on n'insiste pas : PRONOTE bloque les adresses qui le font.
    private var refus: ErreurAPI?

    public init?(_ identifiants: IdentifiantsPronote) {
        guard let page = adressePronote(identifiants.url) else { return nil }
        self.identifiants = identifiants
        self.page = page
    }

    // MARK: Accès public

    /// Ouvre la session. Renvoie le prénom de l'élève et les identifiants à garder.
    public func connecter(pin: String? = nil) async throws -> (eleve: String, identifiants: IdentifiantsPronote) {
        try await enFile { try await self.rouvrir(pin: pin) }
    }

    private func rouvrir(pin: String?) async throws -> (eleve: String, identifiants: IdentifiantsPronote) {
        refus = nil
        connexion = nil
        let c = try await ouvrir(pin: pin)
        return (c.eleve, identifiants)
    }

    public func notes(periode: String) async throws -> NotesReponse {
        try await avecSession { c in
            guard let p = periode.isEmpty ? c.periodeCourante : c.periodes.first(where: { $0.nom == periode }) else {
                return NotesReponse(periode: nil, notes: [])
            }
            let r = try await c.appeler("DernieresNotes", onglet: 198, ["Periode": ["N": p.id, "L": p.nom]])
            let notes = try lire(r["listeDevoirs"], obligatoire: true, Lecture.note)
            return NotesReponse(periode: Periode(nom: p.nom, debut: p.debut.texte, fin: p.fin.texte), notes: notes)
        }
    }

    public func periodes() async throws -> PeriodesReponse {
        try await avecSession { c in
            PeriodesReponse(
                periodes: c.periodes.map {
                    PeriodeItem(nom: $0.nom, debut: $0.debut.texte, fin: $0.fin.texte, courante: $0.id == c.periodeCourante?.id)
                })
        }
    }

    public func absences() async throws -> VieScolaire {
        try await avecSession { c in
            guard let p = c.periodeCourante else { return VieScolaire() }
            let r = try await c.appeler(
                "PagePresence", onglet: 19,
                [
                    "periode": ["N": p.id, "L": p.nom, "G": 2] as [String: Any],
                    "DateDebut": ["_T": 7, "V": p.debut.pronote] as [String: Any],
                    "DateFin": ["_T": 7, "V": p.fin.pronote] as [String: Any],
                ])
            let tout = liste(r["listeAbsences"])
            func genre(_ g: Int) -> [[String: Any]] { tout.filter { entier($0["G"]) == g } }
            return VieScolaire(
                absences: genre(13).compactMap(Lecture.absence), retards: genre(14).compactMap(Lecture.retard),
                punitions: genre(41).compactMap { Lecture.punition($0, heures: c.heuresDebut) })
        }
    }

    public func devoirs(_ debut: String, _ fin: String) async throws -> [Devoir] {
        try await avecSession { c in try await lireDevoirs(c, debut, fin) }
    }

    /// Fichier joint à un devoir. Son adresse ne vaut que pour la session qui l'a
    /// donnée : si elle a changé depuis, on relit le devoir pour avoir la nouvelle.
    public func telecharger(_ fichier: Fichier, de devoir: Devoir) async throws -> Data {
        try await avecSession { c in
            if fichier.url.hasSuffix("?Session=\(c.numeroSession)") { return try await c.fichier(fichier.url) }
            let actuel = try await lireDevoirs(c, devoir.date, devoir.date).first { $0.cle == devoir.cle }
            let homonymes = (actuel?.fichiers ?? []).filter { $0.nom == fichier.nom && $0.depose }
            let rang = devoir.fichiers.prefix { $0 != fichier }.filter { $0.nom == fichier.nom && $0.depose }.count
            return try await c.fichier((homonymes.indices.contains(rang) ? homonymes[rang] : homonymes.first)?.url ?? "")
        }
    }

    /// Vacances et jours fériés de l'établissement, donnés à l'ouverture de la session.
    public func conges() async throws -> [Conge] { try await avecSession { $0.conges } }

    public func cours(_ debut: String, _ fin: String) async throws -> [Cours] {
        try await avecSession { c in
            var sortie: [Cours] = []
            for semaine in c.semaine(debut)...max(c.semaine(debut), c.semaine(fin)) {
                let r = try await c.appeler(
                    "PageEmploiDuTemps", onglet: 16,
                    [
                        "ressource": c.ressource, "Ressource": c.ressource, "avecAbsencesEleve": false,
                        "avecConseilDeClasse": true, "estEDTPermanence": false, "avecAbsencesRessource": true,
                        "avecDisponibilites": true, "avecInfosPrefsGrille": true, "NumeroSemaine": semaine,
                        "numeroSemaine": semaine,
                    ])
                sortie += try lire(r["ListeCours"], obligatoire: true) { Lecture.cours($0, fins: c.heuresFin) }
            }
            return sortie.filter { (debut...fin).contains($0.jour) }
        }
    }

    /// Menus de la semaine qui contient `jour`.
    public func menus(_ jour: String) async throws -> [Repas] {
        let lundi = Moment(jour: Jour.lundi(jour))
        return try await avecSession { c in
            let r = try await c.appeler("PageMenus", onglet: 10, ["date": ["_T": 7, "V": lundi.pronote] as [String: Any]])
            return liste(r["ListeJours"]).flatMap { j -> [Repas] in
                guard let date = Moment(texte(chemin(j, "Date", "V")))?.jour else { return [] }
                return liste(j["ListeRepas"]).compactMap { Lecture.repas($0, date: date) }
            }
            .sorted { ($0.date, $0.soir ? 1 : 0) < ($1.date, $1.soir ? 1 : 0) }
        }
    }

    /// Informations et sondages, du plus récent au plus ancien. Lecture seule :
    /// rien n'est marqué comme lu dans PRONOTE.
    public func informations() async throws -> [Information] {
        try await avecSession { c in
            let r = try await c.appeler("PageActualites", onglet: 8, ["modesAffActus": ["_T": 26, "V": "[0..3]"] as [String: Any]])
            guard r["listeModesAff"] != nil else { throw ErreurAPI.inattendue }
            var vues = Set<String>()
            return liste(r["listeModesAff"]).flatMap { liste($0["listeActualites"]) }
                .compactMap(Lecture.information)
                .filter { vues.insert($0.id).inserted }
                .sorted { $0.date > $1.date }
        }
    }

    public func texteInformation(_ information: Information) async throws -> String {
        try await avecSession { c in
            let r = try await c.appeler(
                "PageActualites", onglet: 8,
                [
                    "actualite": [
                        "N": information.id, "genrePublic": 4,
                        "public": ["N": c.ressource["N"] ?? "", "G": 4] as [String: Any],
                    ] as [String: Any],
                    "genreRequeteActualite": 1, "modeAffActu": 0,
                ])
            guard let questions = chemin(r, "detailsActualite", "listeQuestions") else { throw ErreurAPI.inattendue }
            return Lecture.texteInformation(questions)
        }
    }

    // MARK: Session

    private func enFile<T: Sendable>(_ action: @escaping @Sendable () async throws -> T) async throws -> T {
        let precedente = file
        let tache = Task {
            await precedente?.value
            return try await action()
        }
        file = Task { _ = try? await tache.value }
        return try await tache.value
    }

    /// Exécute l'action et, si PRONOTE a fermé la session, la rouvre une fois.
    private func avecSession<T: Sendable>(_ action: @escaping @Sendable (Connexion) async throws -> T) async throws -> T {
        try await enFile {
            if let refus = await self.refus { throw refus }
            if let ancienne = await self.connexion {
                do { return try await action(ancienne) } catch let erreur as ErreurAPI where erreur.statut == 403 {
                    throw erreur
                } catch {
                    // Le numéro de requête n'est plus sûr : cette session est perdue.
                    await self.oublier()
                    if (error as? ErreurAPI)?.statut == 0 { throw error }
                }
            }
            let neuve = try await self.ouvrir(pin: nil)
            do { return try await action(neuve) } catch {
                // Rubrique fermée ou fichier absent : la session reste bonne.
                if ![403, 404].contains((error as? ErreurAPI)?.statut) { await self.oublier() }
                throw error
            }
        }
    }

    private func oublier() { connexion = nil }

    private func ouvrir(pin: String?) async throws -> Connexion {
        do {
            let c = try await Connexion.ouvrir(page: page, identifiants: identifiants, pin: pin)
            identifiants.navigateur = c.navigateur
            connexion = c
            return c
        } catch let erreur as ErreurAPI {
            if erreur.sessionExpiree || erreur.pinRequis { refus = erreur }
            throw erreur
        }
    }
}

private func lireDevoirs(_ c: Connexion, _ debut: String, _ fin: String) async throws -> [Devoir] {
    let domaine = "[\(c.semaine(debut))..\(c.semaine(fin))]"
    let r = try await c.appeler("PageCahierDeTexte", onglet: 88, ["domaine": ["_T": 8, "V": domaine] as [String: Any]])
    return try lire(r["ListeTravauxAFaire"], obligatoire: true) { Lecture.devoir($0, c) }
        .filter { (debut...fin).contains($0.date) }
}

/// Lit une liste en écartant les entrées illisibles, sauf si toutes le sont.
private func lire<T>(_ brut: Any?, obligatoire: Bool, _ convertir: ([String: Any]) -> T?) throws -> [T] {
    if obligatoire, brut == nil { throw ErreurAPI.inattendue }
    let entrees = liste(brut)
    let sortie = entrees.compactMap(convertir)
    if !entrees.isEmpty && sortie.isEmpty { throw ErreurAPI.inattendue }
    return sortie
}
