import XCTest

/// Parcourt l'application en mode démo, sans serveur.
@MainActor
final class ParcoursTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(fr)", "-AppleLocale", "fr_FR", "-guides-vus", "amis.bac.decouverte.objectifs"]
        app.launch()
    }

    private func capture(_ nom: String) {
        let image = XCTAttachment(screenshot: app.screenshot())
        image.name = nom
        image.lifetime = .keepAlways
        add(image)
    }

    private func voir(_ texte: String, _ delai: TimeInterval = 5, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element(texte).waitForExistence(timeout: delai), "« \(texte) » absent", file: file, line: line)
    }

    /// Sans tenir compte de la casse : iOS met les titres de section en capitales.
    private func element(_ texte: String) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label ==[c] %@", texte)).firstMatch
    }

    /// Barre du système sur iOS 26, la nôtre avant.
    private func onglet(_ nom: String) {
        let notre = app.buttons["onglet-\(nom)"]
        (notre.exists ? notre : app.tabBars.buttons[nom].firstMatch).tap()
    }

    /// Fait défiler jusqu'à voir l'élément au-dessus de la barre flottante, sinon c'est elle que l'on touche.
    private func montrer(_ e: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        for _ in 0..<16 where !e.exists || !e.isHittable || e.frame.maxY > app.frame.height - 130 { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(e.exists, "\(e) absent", file: file, line: line)
    }

    /// Ouvre une tuile de l'onglet Plus.
    private func tuile(_ nom: String, file: StaticString = #filePath, line: UInt = #line) {
        let t = app.buttons[nom].firstMatch
        _ = t.waitForExistence(timeout: 2)
        montrer(t, file: file, line: line)
        t.tap()
    }

    /// La page des amis s'ouvre depuis le planning.
    private func amis() {
        if app.navigationBars["Amis"].exists { return }
        onglet("Planning")
        let gerer = app.buttons["Gérer mes amis"].firstMatch
        XCTAssertTrue(gerer.waitForExistence(timeout: 5))
        gerer.tap()
        XCTAssertTrue(app.navigationBars["Amis"].waitForExistence(timeout: 5))
    }

    private func ami(_ nom: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", nom + ", ")).firstMatch
    }

    /// Masquée au départ : on l'active dans Réglages, puis on revient à Plus.
    private func activerCantine() {
        tuile("Réglages")
        let option = app.switches["Afficher la cantine"].firstMatch
        XCTAssertTrue(option.waitForExistence(timeout: 5))
        if option.value as? String == "0" {
            option.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
            XCTAssertEqual(option.value as? String, "1")
        }
        app.navigationBars["Réglages"].buttons.firstMatch.tap()
    }

    private func contient(_ texte: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", texte)).firstMatch
    }

    private func ouvrirDemo() {
        let bouton = app.buttons["Essayer la démo"]
        XCTAssertTrue(bouton.waitForExistence(timeout: 20))
        capture("01-bienvenue")
        bouton.tap()
        // Le premier lancement d'un simulateur tout neuf peut être lent.
        voir("Évaluations à venir", 30)
    }

    func testOnglets() {
        ouvrirDemo()
        voir("Mode démo : données fictives")
        capture("02-accueil")

        onglet("Planning")
        voir("Planning")
        capture("03-planning")
        ami("Léa").tap()
        voir("Moi")
        sleep(1)
        capture("60-planning-lea")
        ami("Tom").tap()
        sleep(1)
        capture("61-planning-deux-amis")
        app.buttons["Semaine"].tap()
        sleep(1)
        capture("04-semaine")
        app.buttons["Jour"].tap()
        ami("Tom").tap()
        ami("Léa").tap()
        XCTAssertTrue(element("Moi").waitForNonExistence(timeout: 5))

        onglet("Devoirs")
        voir("Contrôles repérés")
        let coche = app.buttons["Marquer « Lire le chapitre 4 » comme fait"]
        XCTAssertEqual(coche.value as? String, "à faire")
        coche.tap()
        XCTAssertEqual(coche.value as? String, "fait")
        capture("05-devoirs")

        amis()
        for _ in 0..<4 where !element("Léa").exists { app.swipeUp() }
        voir("Léa")
        capture("06-amis")

        onglet("Plus")
        XCTAssertTrue(app.buttons["Classement"].firstMatch.waitForExistence(timeout: 5))
        capture("07-plus")
        for (lien, attendu) in [("Classement", "Démo (toi)"), ("Absences", "Maladie"), ("Réglages", "Apparence")] {
            tuile(lien)
            _ = element(attendu).waitForExistence(timeout: 5)
            capture("07-\(lien.lowercased())")
            voir(attendu)
            app.navigationBars[lien].buttons.firstMatch.tap()
        }
    }

    /// Mode sombre, pendant une journée de cours.
    func testSombre() {
        app.terminate()
        // Fuseau où il est 9 h passées : le cours d'anglais de la démo est en cours.
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        var decalage = 9 - utc.component(.hour, from: Date())
        if decalage < -12 { decalage += 24 }
        // Ces noms comptent à l'envers : « Etc/GMT-5 » est en avance de 5 h.
        app.launchEnvironment["TZ"] = decalage == 0 ? "UTC" : "Etc/GMT\(decalage < 0 ? "+" : "-")\(abs(decalage))"
        app.launchArguments += ["-theme", "sombre"]
        app.launch()
        ouvrirDemo()
        capture("12-sombre-accueil")
        XCTAssertTrue(element("En ce moment").exists || app.buttons.matching(NSPredicate(format: "label CONTAINS 'En ce moment'")).firstMatch.exists)
        app.swipeUp()
        app.swipeUp()
        capture("13-sombre-notes")
        app.swipeUp()
        capture("14-sombre-matieres")
        app.swipeDown()
        onglet("Planning")
        capture("15-sombre-planning")
    }

    func testQuiEstLibre() {
        ouvrirDemo()
        onglet("Planning")
        // 11 h 15 – 14 h : Léa est libre, Tom termine à midi.
        let creneau = app.buttons.matching(NSPredicate(format: "label CONTAINS '11:15 – 14:00'")).firstMatch
        XCTAssertTrue(creneau.waitForExistence(timeout: 5))
        creneau.tap()
        voir("libre 12:00 – 14:00")
        capture("08-qui-est-libre")
    }

    /// Détail d'une matière, puis rubriques de l'établissement.
    func testMatiereEtEtablissement() {
        ouvrirDemo()
        let maths = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Maths' AND label CONTAINS 'depuis la 1re note'")).firstMatch
        for _ in 0..<18 where !maths.isHittable { app.swipeUp(velocity: .slow) }
        maths.tap()
        voir("Notes · 2")
        capture("20-matiere")
        app.navigationBars.buttons.firstMatch.tap()

        onglet("Plus")
        XCTAssertTrue(app.buttons["Informations"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Cantine"].exists)
        activerCantine()
        tuile("Cantine")
        voir("Poulet rôti ou Omelette")
        capture("21-cantine")
        app.navigationBars["Cantine"].buttons.firstMatch.tap()
        tuile("Informations")
        let info = app.buttons.matching(NSPredicate(format: "label CONTAINS 'portes ouvertes'")).firstMatch
        XCTAssertTrue(info.waitForExistence(timeout: 5))
        capture("22-informations")
        info.tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Des volontaires'")).firstMatch.waitForExistence(timeout: 5))
    }

    /// Échange de cartes, la sienne étant affichée : c'est le cas quand deux amis se scannent.
    func testCarte() throws {
        ouvrirDemo()
        amis()
        app.buttons["Ma carte"].tap()
        XCTAssertTrue(app.images["QR code de ta carte"].waitForExistence(timeout: 10))
        capture("23-ma-carte")

        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        let json = #"{"v":1,"i":"zoe","n":"Zoé","d":"\#(f.string(from: Date()))","j":13,"m":["Latin"],"c":[[0,600,60,0]],"y":{"Maths":19}}"#
        let donnees = try (Data(json.utf8) as NSData).compressed(using: .zlib) as Data
        let code = donnees.base64EncodedString().replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
        // Par le système, comme l'appareil photo : `app.open` relancerait l'application.
        XCUIDevice.shared.system.open(URL(string: "moyeo://ami?c=" + code)!)
        // iOS demande parfois s'il faut ouvrir l'application.
        let systeme = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        if systeme.waitForExistence(timeout: 5) { systeme.buttons.element(boundBy: systeme.buttons.count - 1).tap() }
        let alerte = app.alerts["Ajouter Zoé ?"]
        XCTAssertTrue(alerte.waitForExistence(timeout: 10), app.debugDescription)
        capture("24-carte-recue")
        alerte.buttons["Ajouter"].tap()
        app.buttons["Fermer"].tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Zoé'")).firstMatch.waitForExistence(timeout: 5))
        capture("25-amis")

        onglet("Plus")
        tuile("Classement")
        voir("Zoé")
    }

    func testPlanningBalayer() {
        ouvrirDemo()
        onglet("Planning")
        let aujourdhui = app.buttons["Aujourd'hui"]
        XCTAssertFalse(aujourdhui.exists)
        let cours = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Anglais'")).firstMatch
        XCTAssertTrue(cours.waitForExistence(timeout: 5))
        cours.swipeLeft()
        XCTAssertTrue(aujourdhui.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Fermer"].waitForExistence(timeout: 1), "balayer a ouvert le cours")
        capture("26-lendemain")
        aujourdhui.tap()
        XCTAssertTrue(aujourdhui.waitForNonExistence(timeout: 5))
    }

    /// Contrôle de la rentrée, journée sans cours et liste de toutes les notes.
    func testVacancesEtNotes() {
        ouvrirDemo()
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'guerre froide'")).firstMatch.waitForExistence(timeout: 5))
        capture("30-accueil")
        let toutes = app.buttons["Voir toutes mes notes"]
        for _ in 0..<14 where !toutes.isHittable || toutes.frame.maxY > app.frame.height - 130 { app.swipeUp(velocity: .slow) }
        toutes.tap()
        voir("5 notes")
        capture("31-notes")

        onglet("Planning")
        app.buttons["Semaine suivante"].tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Vacances'")).firstMatch.waitForExistence(timeout: 5))
        capture("32-vacances")
        app.buttons["Qui est libre ?"].tap()
        voir("libre")
    }

    /// Contrôle ajouté par l'élève, révisions réparties, puis séance cochée.
    func testTacheEtRevisions() {
        ouvrirDemo()
        XCTAssertTrue(contient("Avant les vacances").waitForExistence(timeout: 5))
        capture("40-accueil")
        onglet("Devoirs")
        app.buttons["Ajouter un devoir ou un contrôle"].tap()
        app.buttons["Contrôle"].firstMatch.tap()
        remplir(app.textFields["Matière"], "Latin")
        remplir(app.textViews.firstMatch.exists ? app.textViews.firstMatch : app.textFields["Sur quoi ? (facultatif)"], "Les déclinaisons")
        capture("41-nouveau-controle")
        app.buttons["Enregistrer"].tap()
        let ligne = app.buttons.matching(NSPredicate(format: "label CONTAINS 'déclinaisons' AND label CONTAINS 'J-1'")).firstMatch
        XCTAssertTrue(ligne.waitForExistence(timeout: 5))
        montrer(ligne)
        ligne.tap()
        // La fiche s'ouvre à mi-hauteur : le bouton peut être plus bas.
        XCTAssertTrue(app.buttons["Fermer"].waitForExistence(timeout: 5))
        let planifier = app.buttons["Planifier mes révisions"]
        for _ in 0..<4 where !planifier.waitForExistence(timeout: 1) || !planifier.isHittable { app.swipeUp() }
        planifier.tap()
        XCTAssertTrue(app.navigationBars["Planifier"].waitForExistence(timeout: 5))
        capture("42-planifier")
        app.navigationBars["Planifier"].buttons["Enregistrer"].tap()
        XCTAssertTrue(app.buttons["Modifier mes révisions"].waitForExistence(timeout: 5))
        app.buttons["Fermer"].tap()

        onglet("Accueil")
        let seance = app.buttons["Séance de Latin, Aujourd'hui"]
        XCTAssertTrue(seance.waitForExistence(timeout: 5))
        montrer(seance)
        seance.tap()
        XCTAssertEqual(seance.value as? String, "faite")
        capture("43-seance")

        onglet("Plus")
        capture("44-plus")
        tuile("Révisions")
        voir("Mes plans")
        app.buttons.matching(NSPredicate(format: "label CONTAINS 'guerre froide'")).firstMatch.tap()
        voir("Tes séances")
        capture("45-planifier-loin")
        app.navigationBars["Planifier"].buttons["Enregistrer"].tap()
        XCTAssertTrue(contient("0/4 séances").waitForExistence(timeout: 5))
        capture("46-revisions")
    }

    func testReveil() {
        ouvrirDemo()
        onglet("Plus")
        tuile("Réveil")
        // La ligne entière est un interrupteur : seul le bord droit réagit.
        let actif = app.switches["Me réveiller selon mes cours"].firstMatch
        XCTAssertTrue(actif.waitForExistence(timeout: 5))
        actif.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap()
        // Maths à 8 h demain : 20 min de trajet et 45 min de préparation.
        XCTAssertTrue(contient("06:55").waitForExistence(timeout: 5))
        app.steppers.firstMatch.buttons.element(boundBy: 1).tap()
        XCTAssertTrue(contient("06:50").waitForExistence(timeout: 5))
        XCTAssertTrue(contient("Départ 07:35").exists)
        capture("47-reveil")
        onglet("Accueil")
        XCTAssertTrue(contient("Réveil à").waitForExistence(timeout: 5))
        capture("48-accueil-reveil")
    }

    func testObjectifsEtBac() {
        ouvrirDemo()
        onglet("Objectifs")
        // Maths : 11 et 16, objectif 14, donc 15 au prochain contrôle.
        XCTAssertTrue(contient("15,00").waitForExistence(timeout: 5))
        capture("49-objectifs")
        onglet("Plus")
        tuile("Bac")
        XCTAssertTrue(contient("Estimé sur").waitForExistence(timeout: 5))
        capture("50-bac")
        let oral = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Grand oral'")).firstMatch
        montrer(oral)
        oral.tap()
        remplir(app.textFields["Note sur 20"], "17")
        app.buttons["Enregistrer la note"].tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Grand oral' AND label CONTAINS '17,00'")).firstMatch.waitForExistence(timeout: 5))
        capture("51-bac-note")
    }

    func testRoulette() {
        ouvrirDemo()
        let note = app.buttons.matching(NSPredicate(format: "label CONTAINS 'lancer la roulette'")).firstMatch
        // Au-dessus de la barre flottante, sinon c'est elle que l'on touche.
        for _ in 0..<16 where !note.isHittable || note.frame.maxY > app.frame.height - 130 { app.swipeUp(velocity: .slow) }
        note.tap()
        let lancer = app.buttons["Lancer la roulette"]
        XCTAssertTrue(lancer.waitForExistence(timeout: 5))
        lancer.tap()
        capture("09-roulette-tourne")
        XCTAssertTrue(app.buttons["Fermer"].waitForExistence(timeout: 30))
        capture("09-roulette")
        app.buttons["Fermer"].tap()
        XCTAssertTrue(note.waitForNonExistence(timeout: 5))
    }

    /// Première ouverture : visite, notes du bac, puis les guides des amis et des objectifs.
    func testPriseEnMain() {
        app.terminate()
        app.launchArguments.removeLast(2)
        app.launch()
        let demo = app.buttons["Essayer la démo"]
        XCTAssertTrue(demo.waitForExistence(timeout: 20))
        demo.tap()
        parcourir(["Ta journée en un coup d'œil", "Découvre tes notes", "Ton planning, et celui de tes amis", "Et pour aller plus loin"], "70-visite")

        XCTAssertTrue(app.navigationBars["Tes notes du bac"].waitForExistence(timeout: 5))
        capture("71-bac-classe")
        app.buttons["Terminale"].tap()
        remplir(app.textFields["Français, écrit"], "12")
        remplir(app.textFields["Français, oral"], "25")
        app.buttons["OK"].tap()
        app.buttons["Enregistrer"].tap()
        XCTAssertTrue(contient("indique une note entre 0 et 20").waitForExistence(timeout: 5))
        let oral = app.textFields["Français, oral"]
        // Au bout du champ : le curseur se place après le « 25 ».
        oral.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.5)).tap()
        oral.typeText(XCUIKeyboardKey.delete.rawValue + XCUIKeyboardKey.delete.rawValue + "14")
        // Le clavier peut cacher la dernière case : « Suivant » y mène et la fait remonter.
        XCTAssertTrue(contient("indique une note entre 0 et 20").waitForNonExistence(timeout: 5))
        app.buttons["Suivant"].tap()
        app.buttons["Suivant"].tap()
        let spe = app.textFields["Spécialité arrêtée en 1re"]
        expectation(for: NSPredicate(format: "hasKeyboardFocus == true"), evaluatedWith: spe)
        waitForExpectations(timeout: 10)
        spe.typeText("15")
        XCTAssertEqual(spe.value as? String, "15")
        app.buttons["OK"].tap()
        capture("72-bac-notes")
        app.buttons["Enregistrer"].tap()
        voir("Évaluations à venir")

        onglet("Objectifs")
        parcourir(["Choisis ton objectif", "Vois la note qu'il te faut", "Essaie une note"], "73-objectifs")
        voir("Il te faut")
        capture("74-objectifs-apres")

        onglet("Plus")
        tuile("Bac")
        // 6 coefficients de la démo, plus 5 + 5 + 8 saisis ici.
        XCTAssertTrue(contient("Estimé sur 24 coefficients").waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Ajouter mes notes de première"].exists)
        capture("75-bac-rempli")
        // Plus bas dans la liste : la ligne n'existe qu'une fois à l'écran.
        montrer(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Français, oral' AND label CONTAINS 'ta note' AND label CONTAINS '14,00'")).firstMatch)

        amis()
        parcourir(["Échangez vos cartes", "Ou donne ton code", "Comparez vos horaires"], "76-amis")
        XCTAssertTrue(app.buttons["Comment ça marche ?"].waitForExistence(timeout: 5))
        capture("77-amis-apres")
    }

    private func parcourir(_ titres: [String], _ nom: String) {
        for (i, titre) in titres.enumerated() {
            voir(titre)
            sleep(1)
            capture("\(nom)-\(i + 1)")
            app.buttons[i + 1 < titres.count ? "Suivant" : "C'est compris"].tap()
        }
    }

    /// Une note imaginaire change la moyenne et la note à viser.
    func testSimulateur() {
        ouvrirDemo()
        onglet("Objectifs")
        let maths = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Maths'")).firstMatch
        XCTAssertTrue(maths.waitForExistence(timeout: 5))
        maths.tap()
        // Le curseur part de 15, la note qui suffit.
        voir("Objectif de 14,0 atteint")
        capture("10-simulateur")
        app.sliders.firstMatch.adjust(toNormalizedSliderPosition: 1)
        XCTAssertTrue(contient("15,67").waitForExistence(timeout: 5))
        app.buttons["Garder cette note imaginaire"].tap()
        XCTAssertTrue(contient("Moyenne simulée").waitForExistence(timeout: 5))
        // 11, 16 et 20 : il ne faut plus que 9.
        XCTAssertTrue(contient("9,00").waitForExistence(timeout: 5))
        capture("62-objectifs-simules")
        app.buttons["Retirer Maths"].tap()
        XCTAssertTrue(contient("Moyenne simulée").waitForNonExistence(timeout: 5))
    }

    /// Vraie connexion à `serveur-factice.py` : PRONOTE en direct, relance, puis
    /// ajout du serveur Moyeo.
    /// Nommé pour passer en dernier : interrompu, il laisserait l'élève connecté pour les autres.
    func testZConnexion() async throws {
        let sante = URL(string: "http://127.0.0.1:8765/api/v1/sante")!
        guard (try? await URLSession.shared.data(from: sante)) != nil else { throw XCTSkip("serveur-factice.py n'est pas lancé") }
        app.terminate()
        app.launchArguments += ["-url-pronote", "http://127.0.0.1:8766/pronote/eleve.html"]
        app.launch()

        app.buttons["Se connecter"].tap()
        XCTAssertTrue(app.textFields["Identifiant"].waitForExistence(timeout: 5))
        capture("10-connexion")
        remplir(app.textFields["Identifiant"], "lea")
        remplir(app.secureTextFields["Mot de passe"], "faux\n")
        voir("Identifiants refusés par PRONOTE.", 20)
        remplir(app.secureTextFields["Mot de passe"], String(repeating: XCUIKeyboardKey.delete.rawValue, count: 4) + "secret\n")
        voir("Évaluations à venir", 20)
        voir("Lea")
        capture("11-connecte")
        onglet("Devoirs")
        let devoir = app.buttons.matching(NSPredicate(format: "label CONTAINS '3 fichiers'")).firstMatch
        XCTAssertTrue(devoir.waitForExistence(timeout: 5))
        montrer(devoir)
        devoir.tap()
        let fiche = app.buttons["Fiche n° 2 (été).pdf"]
        for _ in 0..<4 where !fiche.isHittable { app.swipeUp() }
        fiche.tap()
        XCTAssertTrue(app.navigationBars.matching(NSPredicate(format: "identifier CONTAINS 'Fiche'")).firstMatch.waitForExistence(timeout: 20), app.debugDescription)
        sleep(2)
        capture("34-piece-jointe")
        // La barre de l'aperçu change selon iOS : relancer est plus sûr que la fermer.
        app.terminate()
        app.launch()
        voir("Évaluations à venir", 20)

        onglet("Plus")
        tuile("Mes notes")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label ENDSWITH ' notes'")).firstMatch.waitForExistence(timeout: 15))
        sleep(3)
        capture("33-notes-pronote")
        app.navigationBars["Mes notes"].buttons.firstMatch.tap()

        amis()
        voir("Entre iPhone, sans serveur")
        capture("12-sans-serveur")
        onglet("Plus")
        activerCantine()
        tuile("Cantine")
        voir("Poulet rôti ou Omelette", 15)
        app.navigationBars["Cantine"].buttons.firstMatch.tap()
        tuile("Informations")
        let info = app.buttons.matching(NSPredicate(format: "label CONTAINS 'portes ouvertes'")).firstMatch
        XCTAssertTrue(info.waitForExistence(timeout: 15))
        info.tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Merci de prévenir'")).firstMatch.waitForExistence(timeout: 15))
        app.buttons["Fermer"].tap()

        // Le trousseau suffit pour revenir.
        app.terminate()
        app.launch()
        voir("Évaluations à venir", 20)

        amis()
        let ajouter = app.buttons["Ajouter un serveur Moyeo"]
        for _ in 0..<3 where !ajouter.isHittable { app.swipeUp() }
        ajouter.tap()
        let serveur = app.textFields["Adresse du serveur Moyeo"]
        XCTAssertTrue(serveur.waitForExistence(timeout: 5))
        remplir(app.secureTextFields["Mot de passe"], "secret")
        remplir(serveur, "127.0.0.1:8765\n")
        let valider = app.buttons.matching(identifier: "valider-connexion").firstMatch
        for _ in 0..<3 where !valider.isHittable { app.swipeUp() }
        valider.tap()
        voir("Ton code, par le serveur", 20)

        amis()
        let creer = app.buttons["Créer un code"]
        for _ in 0..<3 where !creer.isHittable { app.swipeUp() }
        creer.tap()
        XCTAssertTrue(app.buttons["Copier"].waitForExistence(timeout: 10))

        onglet("Plus")
        tuile("Réglages")
        let quitter = app.buttons["Se déconnecter"]
        // Au-dessus de la barre flottante, sinon c'est elle que l'on touche.
        for _ in 0..<4 where !quitter.isHittable || quitter.frame.maxY > app.frame.height - 130 { app.swipeUp() }
        quitter.tap()
        XCTAssertTrue(app.buttons["Essayer la démo"].waitForExistence(timeout: 10))
    }

    private func remplir(_ champ: XCUIElement, _ texte: String) {
        champ.tap()
        champ.typeText(texte)
    }
}
