import Foundation
import MoyeoCore
import Observation
import UserNotifications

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
    private var devoirsPronote: [Devoir] = []
    /// Ceux de PRONOTE et ceux ajoutés par l'élève.
    var devoirs: [Devoir] {
        let base = Jour.aujourdhui()
        return devoirsPronote + carnet.taches.filter { $0.actuelle(base) }.map(\.devoir)
    }
    private(set) var carnet = Carnet()
    private var conges: [Conge] = []
    private(set) var cours: [Cours] = []
    /// Jours dont l'emploi du temps a été lu : vides, ils sont vraiment sans cours.
    private var joursConnus: Set<String> = []
    /// Notes de toutes les périodes, une fois demandées.
    private(set) var toutesNotes: [Note]?
    private(set) var prefs = Prefs()
    private(set) var faits: [String: Bool] = [:]
    var simulees: [Note] = []
    private(set) var vieScolaire: VieScolaire?
    private(set) var partages: [Partage] = []
    private(set) var amis: [Ami] = []
    /// Emplois du temps reçus par le serveur ou de la démo.
    private var emploisServeur: [AmiEmploi] = []
    private var classementServeur: Classement?
    /// Cartes reçues d'amis, sans serveur.
    private(set) var cartes: [CarteAmi] = []
    /// Carte ouverte, en attente de l'accord de l'élève.
    var carteProposee: CarteAmi?

    @ObservationIgnored private var joursCharges: Set<String> = []
    @ObservationIgnored private var periodeChoisie = ""
    @ObservationIgnored private var minuteur: Task<Void, Never>?
    @ObservationIgnored private var rappels: Task<Void, Never>?
    @ObservationIgnored private var dernierRafraichissement = Date.distantPast
    @ObservationIgnored private var demandeAmis = 0
    /// Lundi de la première semaine lue dans `emploisServeur`.
    @ObservationIgnored private var semaineAmis = ""
    @ObservationIgnored private var chargeLe: [String: Date] = [:]
    @ObservationIgnored private var finDevoirs: String?

    var connecte: Bool { phase == .application && !demo }
    /// Serveur Moyeo, facultatif : amis, classement et version web.
    private(set) var serveur = Stockage.serveur
    /// Connexion directe à PRONOTE.
    private(set) var pronote: ClientPronote?
    var api: ClientAPI? { serveur.map { ClientAPI(serveur: $0) } }
    private var source: Source { Source(pronote: pronote, serveur: api) }

    func amisCours(_ jour: String) -> [AmiEmploi] { emploisServeur + cartes.map { $0.emploi(le: jour) } }
    /// Absent tant que le serveur, s'il y en a un, n'a pas répondu.
    var classement: Classement? {
        if serveur != nil, !demo, classementServeur == nil, cartes.isEmpty { return nil }
        return classementLocal(eleve: eleve, notes: notes, cartes: cartes, serveur: classementServeur)
    }

    /// Vrai si l'on sait qu'il n'y a pas cours ce jour-là, et non qu'il reste à charger.
    func enVacances(_ jour: String) -> Bool { connu(jour) && sansCours(cours, jour: jour) }
    func connu(_ jour: String) -> Bool { demo || joursConnus.contains(jour) || cours.contains { $0.jour == jour } }
    /// Jours avant les vacances, ou avant la reprise.
    func compteARebours(_ jour: String) -> Decompte? { decompte(conges: conges, cours: cours, base: jour, connu: { connu($0) }) }
    func prochaineReprise(apres jour: String) -> String? {
        if case .reprise(let retour) = compteARebours(jour) { return retour }
        return reprise(cours, apres: jour, connu: { connu($0) })
    }

    func fait(_ d: Devoir) -> Bool { faits[d.cle] ?? d.fait }
    func verrouillee(_ n: Note) -> Bool { estVerrouillee(n, revelees: revelees) }

    // MARK: Session

    func demarrer() async {
        guard phase == .demarrage else { return }
        // Le trousseau survit à la suppression de l'application : une nouvelle
        // installation repart de zéro.
        if !Stockage.installee {
            Trousseau.effacer()
            Stockage.installee = true
        }
        if let identifiants = Trousseau.lire(), let client = ClientPronote(identifiants) {
            pronote = client
            await demarrerDirect(client)
            return
        }
        guard let api else { return phase = .accueil }
        do {
            try await ouvrir(api.sessionCourante().eleve)
        } catch let erreur as ErreurAPI where erreur.sessionExpiree {
            phase = .accueil
        } catch {
            if !restaurerCache() {
                phase = .accueil
                toast = erreurLisible(error)
            }
        }
    }

    /// Affiche tout de suite les dernières données, puis les met à jour.
    private func demarrerDirect(_ client: ClientPronote) async {
        if restaurerCache() {
            liaison = .aJour
            do { try await charger() } catch { signaler(error, "Actualisation impossible") }
            return
        }
        do {
            eleve = try await source.lire { _ in try await client.connecter().eleve }
            try await ouvrir(eleve)
        } catch {
            phase = .accueil
            toast = erreurLisible(error)
        }
    }

    /// Se connecte à PRONOTE depuis l'iPhone et, si une adresse est donnée, au
    /// serveur Moyeo pour les amis.
    func connecter(serveur: URL?, identifiants: IdentifiantsPronote, pin: String?) async throws {
        guard let client = ClientPronote(identifiants), let page = adressePronote(identifiants.url) else {
            throw ErreurAPI("L'adresse de PRONOTE n'est pas valide. Elle doit commencer par https://.", statut: 422)
        }
        var direct: (eleve: String, identifiants: IdentifiantsPronote)?
        do { direct = try await client.connecter(pin: pin) } catch let erreur as ErreurAPI where erreur.protocole && serveur != nil {
            // PRONOTE a changé : on passe par le serveur.
        }
        var parServeur: String?
        if let serveur {
            let api = ClientAPI(serveur: serveur)
            do {
                // Vérifie que c'est bien un serveur Moyeo avant de lui confier un mot de passe.
                _ = try await api.sante()
                parServeur = try await api.connexion(
                    url: page.absoluteString, identifiant: identifiants.identifiant, mdp: identifiants.mdp).eleve
            } catch let erreur as ErreurAPI {
                guard direct != nil else { throw erreur }
                throw ErreurAPI(
                    "PRONOTE a accepté, mais pas le serveur Moyeo : \(erreur.message) Efface son adresse pour continuer sans lui.",
                    statut: 503)
            }
        }
        guard let nom = direct?.eleve ?? parServeur else { throw ErreurAPI.inattendue }

        if nom != eleve || identifiants.identifiant != Stockage.identifiant { viderDonnees() }
        if let ancien = Stockage.lireCache()?.eleve, ancien != nom { Stockage.effacerCartes() }
        Stockage.serveur = serveur
        self.serveur = serveur
        if serveur == nil { Stockage.effacerCookies() }
        Stockage.urlPronote = page.absoluteString
        Stockage.identifiant = identifiants.identifiant
        Stockage.pronoteRefuse = false
        Trousseau.effacer()
        pronote = nil
        var memorise = true
        if let direct {
            pronote = client
            memorise = Trousseau.ecrire(direct.identifiants)
        }
        demo = false
        try await ouvrir(nom)
        if !memorise { toast = "Mot de passe non mémorisé : il faudra te reconnecter au prochain lancement." }
    }

    private func ouvrir(_ nom: String) async throws {
        eleve = nom
        ouvrirCarnet()
        do { try await charger() } catch {
            guard (error as? ErreurAPI)?.sessionExpiree != true, restaurerCache() else { throw error }
        }
        phase = .application
        cartes = Stockage.lireCartes()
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
        devoirsPronote = d.devoirs
        conges = d.conges
        cours = d.cours
        vieScolaire = d.vieScolaire
        amis = d.amis
        emploisServeur = d.amisCours
        classementServeur = d.classement
        phase = .application
    }

    func quitter() async {
        if !demo, let api { try? await api.deconnexion() }
        fermerLocalement()
    }

    func supprimerCompte() async {
        guard let api, !demo else {
            Stockage.oublierRevelees(eleve)
            if !demo { Stockage.ecrire(nil, eleve: eleve) }
            Stockage.identifiant = ""
            return fermerLocalement()
        }
        await tenter("Suppression impossible", serveur: true) {
            try await api.supprimerCompte()
            Stockage.oublierRevelees(eleve)
            Stockage.ecrire(nil, eleve: eleve)
            Stockage.identifiant = ""
            fermerLocalement()
        }
    }

    private func fermerLocalement() {
        minuteur?.cancel()
        rappels?.cancel()
        if !demo {
            Stockage.effacerCache()
            Stockage.effacerCartes()
            PiecesJointes.effacer()
            Rappels.annuler()
            Stockage.effacerCookies()
            Stockage.pronoteRefuse = false
            Trousseau.effacer()
            pronote = nil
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
        devoirsPronote = []
        carnet = Carnet()
        conges = []
        cours = []
        joursConnus = []
        toutesNotes = nil
        chargeLe = [:]
        prefs = Prefs()
        faits = [:]
        simulees = []
        vieScolaire = nil
        partages = []
        amis = []
        emploisServeur = []
        classementServeur = nil
        cartes = []
        joursCharges = []
        periodeChoisie = ""
    }

    // MARK: Chargement

    private func charger() async throws {
        let (base, source, api) = (Jour.aujourdhui(), source, api)
        let fin = Jour.ajouter(base, horizonDevoirs)
        async let n = source.lire { try await $0.notes(periode: "") }
        async let d = source.lire { try await $0.devoirs(base, fin) }
        async let e = lireEtat(api)
        async let p = try? source.lire { try await $0.periodes() }
        async let r = try? api?.notesRevelees()
        let (reponse, listeDevoirs, etat) = try await (n, d, e)
        let (listePeriodes, distantes) = await (p, r)

        notes = reponse.notes
        periode = reponse.periode
        periodeChoisie = ""
        periodes = listePeriodes?.periodes ?? []
        devoirsPronote = listeDevoirs
        finDevoirs = fin
        if let etat {
            prefs = etat.prefs
            faits = etat.devoirs_faits
        } else if let cache = Stockage.lireCache(), cache.eleve == eleve {
            prefs = cache.prefs
            faits = cache.faits
        }
        // Premier passage sur cet iPhone : les notes déjà là comptent comme vues.
        let locales = Stockage.revelees(eleve) ?? Set(notes.filter { $0.note != nil }.map(signature))
        revelees = locales.union(distantes?.signatures ?? [])
        Stockage.ecrireRevelees(revelees, eleve: eleve)
        liaison = .aJour
        dernierRafraichissement = Date()
        joursCharges = []
        try? await assurerAvenir(base)
        await lireConges()
        sauver()
    }

    /// Réglages gardés par le serveur. Facultatifs quand PRONOTE est joint en direct.
    private func lireEtat(_ api: ClientAPI?) async throws -> EtatReponse? {
        guard let api else { return nil }
        do { return try await api.etat() } catch {
            if pronote == nil { throw error }
            return nil
        }
    }

    @discardableResult
    private func restaurerCache() -> Bool {
        guard let cache = Stockage.lireCache(), eleve.isEmpty || cache.eleve == eleve else { return false }
        eleve = cache.eleve
        ouvrirCarnet()
        conges = cache.conges ?? []
        periode = cache.periode
        notes = cache.notes
        devoirsPronote = cache.devoirs
        finDevoirs = cache.finDevoirs
        cours = cache.cours
        joursConnus = cache.joursConnus ?? []
        prefs = cache.prefs
        faits = cache.faits
        revelees = Stockage.revelees(eleve) ?? Set(notes.filter { $0.note != nil }.map(signature))
        liaison = .horsLigne
        phase = .application
        cartes = Stockage.lireCartes()
        demarrerMinuteur()
        return true
    }

    private func sauver() {
        // Le cache sert de référence à la veille : seulement la période courante.
        guard !demo, periodeChoisie.isEmpty else { return }
        let cache = Cache(
            eleve: eleve, periode: periode, notes: notes, devoirs: devoirsPronote, finDevoirs: finDevoirs,
            cours: cours, joursConnus: joursConnus, conges: conges, prefs: prefs, faits: faits)
        Stockage.ecrire(cache)
        programmerRappels(cache)
    }

    /// Une seule programmation à la fois, pour les cochages rapides.
    private func programmerRappels(_ cache: Cache) {
        rappels?.cancel()
        rappels = Task {
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled, connecte else { return }
            await Rappels.programmer(cache)
        }
    }

    /// Après un changement de réglage.
    func reprogrammerRappels() {
        if let cache = Stockage.lireCache() { programmerRappels(cache) }
    }

    // MARK: Carnet de l'élève

    private func ouvrirCarnet() {
        carnet = Stockage.lireCarnet(eleve)
        carnet.ranger(Jour.aujourdhui())
    }

    func modifierCarnet(_ action: (inout Carnet) -> Void) {
        action(&carnet)
        guard !demo else { return }
        Stockage.ecrire(carnet, eleve: eleve)
        reprogrammerRappels()
    }

    func objectif(_ matiere: String) -> Double { carnet.objectifs[matiere] ?? prefs.objectif }

    /// Moyennes de toute l'année si elles sont chargées, sinon de la période affichée.
    var moyennesAnnee: [String: Double] { moyennes(toutesNotes ?? notes).par }

    var matieresConnues: [String] {
        Set(cours.map(\.matiere) + notes.map(\.matiere) + devoirs.map(\.matiere)).sorted { $0.localizedCompare($1) == .orderedAscending }
    }

    func reveiller(_ jour: String, _ oui: Bool) {
        var sautes = carnet.reveil.sautes
        if oui { sautes.remove(jour) } else { sautes.insert(jour) }
        modifierCarnet { $0.reveil.sautes = sautes }
    }

    /// Une révision planifiée sans notification passerait inaperçue.
    func demanderNotifications() async {
        guard !demo else { return }
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
        reprogrammerRappels()
    }

    func enregistrer(_ t: Tache) {
        modifierCarnet { c in
            if let i = c.taches.firstIndex(where: { $0.id == t.id }) { c.taches[i] = t } else { c.taches.append(t) }
        }
    }

    func supprimer(_ t: Tache) { modifierCarnet { $0.taches.removeAll { $0.id == t.id } } }

    func tache(_ d: Devoir) -> Tache? { d.tache.flatMap { id in carnet.taches.first { $0.id == id } } }

    func plan(_ cle: String) -> PlanRevision? { carnet.plans.first { $0.id == cle } }

    func enregistrer(_ p: PlanRevision) {
        modifierCarnet { c in
            c.plans.removeAll { $0.id == p.id }
            c.plans.append(p)
            c.plans.sort { $0.date < $1.date }
        }
    }

    func supprimer(_ p: PlanRevision) { modifierCarnet { $0.plans.removeAll { $0.id == p.id } } }

    func cocher(_ p: PlanRevision, jour: String) {
        modifierCarnet { c in
            guard let i = c.plans.firstIndex(where: { $0.id == p.id }), let s = c.plans[i].seances.firstIndex(where: { $0.jour == jour }) else { return }
            c.plans[i].seances[s].faite.toggle()
        }
    }

    // MARK: PRONOTE en direct

    /// Déjà donnés à l'ouverture de la session : aucune requête de plus.
    private func lireConges() async {
        if let pronote, let liste = try? await pronote.conges() { conges = liste }
    }

    /// Télécharge un fichier joint et renvoie sa copie sur l'iPhone.
    func ouvrirFichier(_ f: Fichier, de d: Devoir) async throws -> URL {
        let copie = PiecesJointes.emplacement(f, de: d)
        if PiecesJointes.recente(copie) { return copie }
        do {
            let donnees = try await direct { try await $0.telecharger(f, de: d) }
            try PiecesJointes.ecrire(donnees, copie)
        } catch let erreur as ErreurAPI {
            // Hors ligne, une copie ancienne vaut mieux que rien.
            guard erreur.statut == 0, FileManager.default.fileExists(atPath: copie.path) else { throw erreur }
        }
        return copie
    }

    private func direct<T: Sendable>(_ action: @Sendable (ClientPronote) async throws -> T) async throws -> T {
        guard let pronote, !Stockage.pronoteRefuse else { throw ErreurAPI.refusee }
        do { return try await action(pronote) } catch let erreur as ErreurAPI {
            if erreur.sessionExpiree || erreur.pinRequis {
                Stockage.pronoteRefuse = true
                liaison = .sessionExpiree
            }
            throw erreur
        }
    }

    func menus(_ jour: String) async throws -> [Repas] {
        if demo { return jour == Jour.lundi(Jour.aujourdhui()) ? Demo().menus : [] }
        return try await direct { try await $0.menus(jour) }
    }

    func informations() async throws -> [Information] {
        if demo { return Demo().informations }
        return try await direct { try await $0.informations() }
    }

    func texteInformation(_ i: Information) async throws -> String {
        if demo { return Demo().texteInformation }
        return try await direct { try await $0.texteInformation(i) }
    }

    // MARK: Cartes d'amis

    /// Ma carte pour les deux semaines à venir.
    func maCarte(avecMoyennes: Bool) async throws -> CarteAmi {
        let base = Jour.aujourdhui()
        try await assurerCours(base)
        return CarteAmi(
            id: demo ? "demo" : Stockage.idCarte, nom: eleve, debut: base, fin: Jour.ajouter(base, 13), cours: cours,
            moyennes: avecMoyennes ? moyennes(notes).par : [:])
    }

    /// Lien ou fichier `.moyeo` ouvert depuis l'appareil photo, AirDrop, un message…
    func recevoir(_ url: URL) {
        var lien = url.absoluteString
        if url.isFileURL {
            let acces = url.startAccessingSecurityScopedResource()
            defer { if acces { url.stopAccessingSecurityScopedResource() } }
            guard let taille = try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize, taille < 20_000,
                let texte = try? String(contentsOf: url, encoding: .utf8)
            else { return toast = "Fichier illisible." }
            lien = texte
        }
        guard let carte = CarteAmi(lien: lien) else { return toast = "Cette carte n'est pas valide." }
        if !demo, carte.id == Stockage.idCarte { return toast = "C'est ta propre carte." }
        carteProposee = carte
    }

    func accepter(_ carte: CarteAmi) {
        let connue = cartes.contains { $0.id == carte.id }
        cartes = (cartes.filter { $0.id != carte.id } + [carte]).sorted { $0.nom < $1.nom }
        if !demo { Stockage.ecrire(cartes) }
        toast = connue ? "Carte de \(carte.nom) mise à jour" : "\(carte.nom) est dans tes amis"
    }

    func retirer(_ carte: CarteAmi) {
        cartes.removeAll { $0.id == carte.id }
        if !demo { Stockage.ecrire(cartes) }
    }

    /// Les deux semaines à venir, pour l'application Calendrier.
    func exporterCalendrier() async -> URL? {
        let base = Jour.aujourdhui()
        let url = URL.temporaryDirectory.appending(path: "Cours.ics")
        do {
            try await assurerCours(base)
            let fin = Jour.ajouter(base, 13)
            try calendrierICS(cours.filter { $0.jour >= base && $0.jour <= fin }).write(to: url, options: [.atomic, .completeFileProtection])
            return url
        } catch {
            signaler(error, "Export impossible")
            return nil
        }
    }

    func rafraichir(manuel: Bool = false) async {
        guard connecte else { return }
        let (base, source, choisie) = (Jour.aujourdhui(), source, periodeChoisie)
        let fin = Jour.ajouter(base, horizonDevoirs)
        do {
            async let n = source.lire { try await $0.notes(periode: choisie) }
            async let d = source.lire { try await $0.devoirs(base, fin) }
            let (reponse, listeDevoirs) = try await (n, d)
            guard connecte else { return }
            let connues = Set(notes.map(signature))
            let nouvelles = reponse.notes.contains { !connues.contains(signature($0)) }
            if nouvelles { chargeLe["toutes-notes"] = nil }
            notes = reponse.notes
            periode = reponse.periode
            devoirsPronote = listeDevoirs
            finDevoirs = fin
            liaison = .aJour
            dernierRafraichissement = Date()
            joursCharges = []
            try? await assurerAvenir(base)
            await lireConges()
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
        guard !demo else { return }
        await tenter("Période indisponible") {
            let reponse = try await source.lire { try await $0.notes(periode: nom) }
            notes = reponse.notes
            periode = reponse.periode
            let courante = periodes.first(where: \.courante)?.nom
            if nom != courante { considererVues(reponse.notes, sauf: Stockage.lireCache()?.notes ?? []) }
            periodeChoisie = nom == courante ? "" : nom
        }
    }

    /// Les notes d'anciennes périodes ne sont pas nouvelles : pas de roulette pour elles.
    private func considererVues(_ anciennes: [Note], sauf courantes: [Note]) {
        let exclues = Set(courantes.map(signature))
        let vues = anciennes.filter { $0.note != nil }.map(signature).filter { !exclues.contains($0) }
        guard !revelees.isSuperset(of: vues) else { return }
        revelees.formUnion(vues)
        Stockage.ecrireRevelees(revelees, eleve: eleve)
    }

    /// Toutes les notes de l'année, période par période.
    func chargerToutesNotes(force: Bool = false) async {
        guard !demo else { return toutesNotes = fusionner([notes]) }
        guard connecte, force || toutesNotes == nil || perime("toutes-notes") else { return }
        let (source, proprietaire) = (source, eleve)
        await tenter("Notes indisponibles") {
            if periodes.isEmpty { periodes = try await source.lire { try await $0.periodes() }.periodes }
            var (listes, courantes): ([[Note]], [Note]) = ([], [])
            var echec: Error?
            // Même les périodes à venir : un professeur peut y ranger une note en avance.
            for p in periodes {
                do {
                    let lues = try await source.lire { try await $0.notes(periode: p.nom) }.notes
                    listes.append(lues)
                    if p.courante { courantes = lues }
                } catch {
                    if error is CancellationError || (error as? ErreurAPI)?.sessionExpiree == true { throw error }
                    echec = error
                }
            }
            if listes.isEmpty, let echec { throw echec }
            // La déconnexion a pu avoir lieu pendant l'appel.
            guard connecte, eleve == proprietaire else { return }
            considererVues(listes.flatMap { $0 }, sauf: courantes + (periodeChoisie.isEmpty ? notes : Stockage.lireCache()?.notes ?? []))
            toutesNotes = fusionner(listes)
            if echec == nil { chargeLe["toutes-notes"] = Date() } else { toast = "Certaines périodes n'ont pas pu être lues." }
        }
    }

    /// Les deux semaines à venir, et trois de plus si des vacances approchent :
    /// les contrôles de la rentrée doivent se voir.
    private func assurerAvenir(_ base: String) async throws {
        try await assurerCours(base)
        if !demo, pauseProche(cours, base: base) { try await assurerCours(Jour.ajouter(base, 21)) }
    }

    /// Charge les cours autour de `jour` s'ils ne le sont pas déjà.
    private func assurerCours(_ jour: String) async throws {
        guard !demo, !joursCharges.contains(jour) else { return }
        let debut = Jour.ajouter(jour, -7)
        let fin = Jour.ajouter(jour, 13)
        let liste = try await source.lire { try await $0.cours(debut, fin) }
        cours = cours.filter { $0.jour < debut || $0.jour > fin } + liste
        let lus = (0...20).map { Jour.ajouter(debut, $0) }
        joursCharges.formUnion(lus)
        joursConnus.formUnion(lus)
    }

    func chargerPlanning(_ jour: String, force: Bool = false) async {
        guard connecte else { return }
        do {
            try await assurerCours(jour)
            sauver()
        } catch { signaler(error, "Emploi du temps indisponible") }
        await chargerEmploisAmis(jour, force: force)
    }

    /// Lit deux semaines à la fois : changer de jour ne redemande rien.
    private func chargerEmploisAmis(_ jour: String, force: Bool) async {
        let lundi = Jour.lundi(jour)
        guard let api, !demo, force || semaineAmis != lundi || perime("amis") else { return }
        demandeAmis += 1
        let demande = demandeAmis
        do {
            let liste = try await api.emploisAmis(lundi, Jour.ajouter(lundi, 13))
            // Une réponse plus ancienne ne doit pas remplacer le jour affiché.
            guard demande == demandeAmis else { return }
            emploisServeur = liste
            semaineAmis = lundi
            chargeLe["amis"] = Date()
        } catch { signaler(error, "Emplois des amis indisponibles", serveur: true) }
    }

    func chargerVieScolaire(force: Bool = false) async {
        guard !demo, force || vieScolaire == nil || perime("absences") else { return }
        await tenter("Absences indisponibles") {
            vieScolaire = try await source.lire { try await $0.absences() }
            chargeLe["absences"] = Date()
        }
    }

    /// Vrai si la donnée date de plus de 10 minutes : inutile de redemander avant.
    private func perime(_ cle: String) -> Bool {
        Date().timeIntervalSince(chargeLe[cle] ?? .distantPast) > 600
    }

    func chargerClassement(force: Bool = false) async {
        guard let api, !demo, force || classementServeur == nil || perime("classement") else { return }
        let base = Jour.aujourdhui()
        await tenter("Classement indisponible", serveur: true) {
            classementServeur = try await api.classement(base, Jour.ajouter(base, 14))
            chargeLe["classement"] = Date()
        }
    }

    // MARK: Actions

    func cocher(_ d: Devoir, _ valeur: Bool) async {
        if var t = tache(d) {
            t.fait = valeur
            return enregistrer(t)
        }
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
        await tenter("Partages indisponibles", serveur: true) {
            async let p = api.partages()
            async let a = api.amis()
            (partages, amis) = try await (p, a)
        }
    }

    func creerCode(jours: Int, notes: Bool) async {
        guard let api, !demo else { return toast = demo ? "Le partage nécessite une vraie connexion PRONOTE" : "Le partage nécessite un serveur Moyeo" }
        await tenter("Création impossible", serveur: true) {
            let cree = try await api.creerPartage(jours: jours, notes: notes)
            partages.insert(cree, at: 0)
            toast = "Code \(cree.code) créé"
            partages = try await api.partages()
        }
    }

    func revoquer(_ p: Partage) async {
        guard let api, !demo else { return }
        await tenter("Révocation impossible", serveur: true) {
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
        return await tenter("Ajout impossible", serveur: true) {
            let ami = try await api.ajouterAmi(code: code, notes: notes)
            semaineAmis = ""
            chargeLe["classement"] = nil
            toast = "\(ami.libelle) ajouté"
            amis = try await api.amis()
        }
    }

    func basculerNotes(_ ami: Ami) async {
        guard let api, !demo else { return }
        await tenter("Modification impossible", serveur: true) {
            try await api.modifierAmi(ami.id, notes: !ami.notes)
            amis = try await api.amis()
            chargeLe["classement"] = nil
        }
    }

    func retirer(_ ami: Ami) async {
        guard let api, !demo else { return }
        await tenter("Retrait impossible", serveur: true) {
            try await api.supprimerAmi(ami.id)
            amis.removeAll { $0.id == ami.id }
            emploisServeur.removeAll { $0.id == ami.id }
            chargeLe["classement"] = nil
            toast = "Ami retiré"
        }
    }

    // MARK: Erreurs

    @discardableResult
    private func tenter(_ contexte: String, serveur: Bool = false, _ action: () async throws -> Void) async -> Bool {
        do {
            try await action()
            return true
        } catch {
            signaler(error, contexte, serveur: serveur)
            return false
        }
    }

    /// - Parameter serveur: l'erreur vient du serveur Moyeo et non des données scolaires.
    private func signaler(_ erreur: Error, _ contexte: String, discret: Bool = false, serveur: Bool = false) {
        if erreur is CancellationError { return }
        // En connexion directe, le serveur peut manquer sans que PRONOTE manque.
        if serveur, pronote != nil {
            let expiree = (erreur as? ErreurAPI)?.sessionExpiree == true
            toast = "\(contexte) : " + (expiree ? "reconnecte-toi au serveur dans Réglages." : erreurLisible(erreur))
            return
        }
        if let e = erreur as? ErreurAPI {
            if e.sessionExpiree || e.pinRequis {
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
