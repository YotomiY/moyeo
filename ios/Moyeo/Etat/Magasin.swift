import Foundation
import MoyeoCore
import Observation

/// État de l'application, équivalent de state.js et main.js côté web.
@MainActor @Observable
final class Magasin {
    enum Phase { case demarrage, accueil, application }
    enum Liaison: Equatable { case aJour, horsLigne, sessionExpiree }

    private(set) var phase = Phase.demarrage
    private(set) var liaison = Liaison.aJour
    private(set) var demo = false
    /// Message affiché brièvement en bas de l'écran.
    var toast: String?

    private(set) var eleve = ""
    private(set) var periode: Periode?
    private(set) var periodes: [PeriodeItem] = []
    private(set) var notes: [Note] = []
    private(set) var revelees: Set<String> = []
    private(set) var devoirs: [Devoir] = []
    private(set) var cours: [Cours] = []
    private(set) var prefs = Prefs()
    private(set) var faits: [String: Bool] = [:]
    var simulees: [Note] = []
    private(set) var vieScolaire: VieScolaire?
    private(set) var partages: [Partage] = []
    private(set) var amis: [Ami] = []
    private(set) var amisCours: [AmiEmploi] = []
    private(set) var classement: Classement?

    @ObservationIgnored private var joursCharges: Set<String> = []
    @ObservationIgnored private var periodeChoisie = ""
    @ObservationIgnored private var minuteur: Task<Void, Never>?
    @ObservationIgnored private var dernierRafraichissement = Date.distantPast
    @ObservationIgnored private var demandeAmis = 0
    @ObservationIgnored private var chargeLe: [String: Date] = [:]
    @ObservationIgnored private var finDevoirs: String?

    var connecte: Bool { phase == .application && !demo }
    var api: ClientAPI? { Stockage.serveur.map { ClientAPI(serveur: $0) } }

    func fait(_ d: Devoir) -> Bool { faits[d.cle] ?? d.fait }
    func verrouillee(_ n: Note) -> Bool { estVerrouillee(n, revelees: revelees) }

    // MARK: Session

    func demarrer() async {
        guard phase == .demarrage else { return }
        guard let api else { return phase = .accueil }
        do {
            try await ouvrir(api.sessionCourante())
        } catch let erreur as ErreurAPI where erreur.sessionExpiree {
            phase = .accueil
        } catch {
            if !restaurerCache() {
                phase = .accueil
                toast = erreurLisible(error)
            }
        }
    }

    func connecter(serveur: URL, url: String, identifiant: String, mdp: String) async throws {
        let api = ClientAPI(serveur: serveur)
        // Vérifie que c'est bien un serveur Moyeo avant de lui confier un mot de passe.
        _ = try await api.sante()
        let session = try await api.connexion(url: url, identifiant: identifiant, mdp: mdp)
        if session.eleve != eleve { viderDonnees() }
        Stockage.serveur = serveur
        Stockage.urlPronote = url
        Stockage.identifiant = identifiant
        demo = false
        try await ouvrir(session)
    }

    private func ouvrir(_ session: SessionReponse) async throws {
        eleve = session.eleve
        do { try await charger() } catch {
            guard !(error is ErreurAPI && (error as? ErreurAPI)?.sessionExpiree == true),
                restaurerCache()
            else { throw error }
        }
        phase = .application
        demarrerMinuteur()
    }

    func demarrerDemo() {
        viderDonnees()
        let d = Demo()
        demo = true
        liaison = .aJour
        eleve = d.eleve
        periode = d.periode
        notes = d.notes
        revelees = d.revelees
        devoirs = d.devoirs
        cours = d.cours
        vieScolaire = d.vieScolaire
        amis = d.amis
        amisCours = d.amisCours
        classement = d.classement
        phase = .application
    }

    func quitter() async {
        if !demo, let api { try? await api.deconnexion() }
        fermerLocalement()
    }

    func supprimerCompte() async {
        guard let api, !demo else { return fermerLocalement() }
        await tenter("Suppression impossible") {
            try await api.supprimerCompte()
            Stockage.oublierRevelees(eleve)
            Stockage.identifiant = ""
            fermerLocalement()
        }
    }

    private func fermerLocalement() {
        minuteur?.cancel()
        if !demo {
            Stockage.effacerCache()
            Stockage.effacerCookies()
            Veille.annuler()
        }
        viderDonnees()
        demo = false
        phase = .accueil
    }

    private func viderDonnees() {
        liaison = .aJour
        eleve = ""
        periode = nil
        periodes = []
        notes = []
        revelees = []
        devoirs = []
        cours = []
        prefs = Prefs()
        faits = [:]
        simulees = []
        vieScolaire = nil
        partages = []
        amis = []
        amisCours = []
        classement = nil
        joursCharges = []
        periodeChoisie = ""
    }

    // MARK: Chargement

    private func charger() async throws {
        guard let api else { return }
        let base = Jour.aujourdhui()
        async let n = api.notes()
        async let d = api.devoirs(base, Jour.ajouter(base, 14))
        async let e = api.etat()
        async let p = try? api.periodes()
        async let r = try? api.notesRevelees()
        let (reponse, listeDevoirs, etat) = try await (n, d, e)
        let (listePeriodes, distantes) = await (p, r)

        notes = reponse.notes
        periode = reponse.periode
        periodeChoisie = ""
        periodes = listePeriodes?.periodes ?? []
        devoirs = listeDevoirs
        finDevoirs = Jour.ajouter(base, 14)
        prefs = etat.prefs
        faits = etat.devoirs_faits
        // Premier passage sur cet iPhone : les notes déjà là comptent comme vues.
        let locales = Stockage.revelees(eleve) ?? Set(notes.filter { $0.note != nil }.map(signature))
        revelees = locales.union(distantes?.signatures ?? [])
        Stockage.ecrireRevelees(revelees, eleve: eleve)
        liaison = .aJour
        dernierRafraichissement = Date()
        joursCharges = []
        try? await assurerCours(base)
        sauver()
    }

    @discardableResult
    private func restaurerCache() -> Bool {
        guard let cache = Stockage.lireCache(), eleve.isEmpty || cache.eleve == eleve else { return false }
        eleve = cache.eleve
        periode = cache.periode
        notes = cache.notes
        devoirs = cache.devoirs
        finDevoirs = cache.finDevoirs
        cours = cache.cours
        prefs = cache.prefs
        faits = cache.faits
        revelees = Stockage.revelees(eleve) ?? Set(notes.filter { $0.note != nil }.map(signature))
        liaison = .horsLigne
        phase = .application
        demarrerMinuteur()
        return true
    }

    private func sauver() {
        // Le cache sert de référence à la veille : seulement la période courante.
        guard !demo, periodeChoisie.isEmpty else { return }
        Stockage.ecrire(
            Cache(
                eleve: eleve, periode: periode, notes: notes, devoirs: devoirs, finDevoirs: finDevoirs,
                cours: cours, prefs: prefs, faits: faits))
    }

    func rafraichir(manuel: Bool = false) async {
        guard connecte, let api else { return }
        let base = Jour.aujourdhui()
        do {
            async let n = api.notes(periode: periodeChoisie)
            async let d = api.devoirs(base, Jour.ajouter(base, 14))
            let (reponse, listeDevoirs) = try await (n, d)
            guard connecte else { return }
            let connues = Set(notes.map(signature))
            let nouvelles = reponse.notes.contains { !connues.contains(signature($0)) }
            notes = reponse.notes
            periode = reponse.periode
            devoirs = listeDevoirs
            finDevoirs = Jour.ajouter(base, 14)
            liaison = .aJour
            dernierRafraichissement = Date()
            joursCharges = []
            try? await assurerCours(base)
            sauver()
            if nouvelles {
                toast = "Du nouveau dans tes notes"
            } else if manuel {
                toast = "Données à jour"
            }
        } catch {
            signaler(error, "Rafraîchissement impossible", discret: !manuel)
        }
    }

    func retourAuPremierPlan() async {
        guard connecte, Date().timeIntervalSince(dernierRafraichissement) > 300 else { return }
        await rafraichir()
    }

    private func demarrerMinuteur() {
        minuteur?.cancel()
        minuteur = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(900))
                guard !Task.isCancelled else { return }
                await self?.rafraichir()
            }
        }
    }

    func choisirPeriode(_ nom: String) async {
        guard let api, !demo else { return }
        await tenter("Période indisponible") {
            let reponse = try await api.notes(periode: nom)
            notes = reponse.notes
            periode = reponse.periode
            let courante = periodes.first(where: \.courante)?.nom
            periodeChoisie = nom == courante ? "" : nom
        }
    }

    /// Charge les cours autour de `jour` s'ils ne le sont pas déjà.
    private func assurerCours(_ jour: String) async throws {
        guard let api, !demo, !joursCharges.contains(jour) else { return }
        let debut = Jour.ajouter(jour, -7)
        let fin = Jour.ajouter(jour, 13)
        let liste = try await api.cours(debut, fin)
        cours = cours.filter { $0.jour < debut || $0.jour > fin } + liste
        joursCharges.formUnion((0...20).map { Jour.ajouter(debut, $0) })
    }

    func chargerPlanning(_ jour: String) async {
        guard connecte else { return }
        do {
            try await assurerCours(jour)
            sauver()
        } catch { signaler(error, "Emploi du temps indisponible") }
        if prefs.modeAmis != .seul { await chargerEmploisAmis(jour) }
    }

    func chargerEmploisAmis(_ jour: String) async {
        guard let api, !demo else { return }
        demandeAmis += 1
        let demande = demandeAmis
        do {
            let liste = try await api.emploisAmis(Jour.ajouter(jour, -3), Jour.ajouter(jour, 10))
            // Une réponse plus ancienne ne doit pas remplacer le jour affiché.
            if demande == demandeAmis { amisCours = liste }
        } catch { signaler(error, "Emplois des amis indisponibles") }
    }

    func chargerVieScolaire(force: Bool = false) async {
        guard let api, !demo, force || vieScolaire == nil || perime("absences") else { return }
        await tenter("Absences indisponibles") {
            vieScolaire = try await api.absences()
            chargeLe["absences"] = Date()
        }
    }

    /// Vrai si la donnée date de plus de 10 minutes : inutile de redemander avant.
    private func perime(_ cle: String) -> Bool {
        Date().timeIntervalSince(chargeLe[cle] ?? .distantPast) > 600
    }

    func chargerClassement(force: Bool = false) async {
        guard let api, !demo, force || classement == nil || perime("classement") else { return }
        let base = Jour.aujourdhui()
        await tenter("Classement indisponible") {
            classement = try await api.classement(base, Jour.ajouter(base, 14))
            chargeLe["classement"] = Date()
        }
    }

    // MARK: Actions

    func cocher(_ d: Devoir, _ valeur: Bool) async {
        faits[d.cle] = valeur
        sauver()
        guard let api, !demo else { return }
        do { try await api.devoirFait(d.cle, valeur) } catch {
            toast = "Coché sur cet iPhone seulement."
        }
    }

    func changerObjectif(_ valeur: Double) async {
        prefs.objectif = min(20, max(0.5, valeur))
        await enregistrerPrefs()
    }

    func changerModeAmis(_ mode: ModeAmis, jour: String) async {
        prefs.modeAmis = mode
        async let ecriture: Void = enregistrerPrefs()
        if mode != .seul { await chargerEmploisAmis(jour) }
        await ecriture
    }

    private func enregistrerPrefs() async {
        sauver()
        guard let api, !demo else { return }
        do { try await api.ecrire(prefs) } catch { toast = "Réglage gardé sur cet iPhone seulement." }
    }

    func reveler(_ n: Note) {
        let marque = signature(n)
        revelees.insert(marque)
        guard let api, !demo else { return }
        Stockage.ecrireRevelees(revelees, eleve: eleve)
        Task { try? await api.reveler([marque]) }
    }

    /// Construit sur l'iPhone, avec la période affichée.
    func exporterCSV() -> URL? {
        let url = URL.temporaryDirectory.appending(path: "moyeo-notes.csv")
        do {
            try csvNotes(notes).write(to: url, options: [.atomic, .completeFileProtection])
            return url
        } catch {
            signaler(error, "Export impossible")
            return nil
        }
    }

    // MARK: Partage

    func chargerPartage() async {
        guard let api, !demo else { return }
        await tenter("Partages indisponibles") {
            async let p = api.partages()
            async let a = api.amis()
            (partages, amis) = try await (p, a)
        }
    }

    func creerCode(jours: Int, notes: Bool) async {
        guard let api, !demo else { return toast = "Le partage nécessite une vraie connexion PRONOTE" }
        await tenter("Création impossible") {
            let cree = try await api.creerPartage(jours: jours, notes: notes)
            partages.insert(cree, at: 0)
            toast = "Code \(cree.code) créé"
            partages = try await api.partages()
        }
    }

    func revoquer(_ p: Partage) async {
        guard let api, !demo else { return }
        await tenter("Révocation impossible") {
            try await api.revoquerPartage(p.id)
            partages = try await api.partages()
            toast = "Code révoqué"
        }
    }

    /// Renvoie vrai si l'ami a été ajouté.
    func ajouterAmi(code: String, notes: Bool) async -> Bool {
        guard let api, !demo else {
            toast = "Les amis nécessitent une vraie connexion PRONOTE"
            return false
        }
        return await tenter("Ajout impossible") {
            let ami = try await api.ajouterAmi(code: code, notes: notes)
            amisCours = []
            chargeLe["classement"] = nil
            toast = "\(ami.libelle) ajouté"
            amis = try await api.amis()
        }
    }

    func basculerNotes(_ ami: Ami) async {
        guard let api, !demo else { return }
        await tenter("Modification impossible") {
            try await api.modifierAmi(ami.id, notes: !ami.notes)
            amis = try await api.amis()
            chargeLe["classement"] = nil
        }
    }

    func retirer(_ ami: Ami) async {
        guard let api, !demo else { return }
        await tenter("Retrait impossible") {
            try await api.supprimerAmi(ami.id)
            amis.removeAll { $0.id == ami.id }
            amisCours.removeAll { $0.id == ami.id }
            chargeLe["classement"] = nil
            toast = "Ami retiré"
        }
    }

    // MARK: Erreurs

    @discardableResult
    private func tenter(_ contexte: String, _ action: () async throws -> Void) async -> Bool {
        do {
            try await action()
            return true
        } catch {
            signaler(error, contexte)
            return false
        }
    }

    private func signaler(_ erreur: Error, _ contexte: String, discret: Bool = false) {
        if erreur is CancellationError { return }
        if let e = erreur as? ErreurAPI {
            if e.sessionExpiree {
                liaison = .sessionExpiree
                return
            }
            if e.statut == 0 {
                let deja = liaison == .horsLigne
                liaison = .horsLigne
                if deja && discret { return }
            }
        }
        toast = "\(contexte) : \(erreurLisible(erreur))"
    }
}

func erreurLisible(_ erreur: Error) -> String {
    (erreur as? ErreurAPI)?.message ?? erreur.localizedDescription
}
