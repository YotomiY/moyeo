import XCTest

/// Parcourt l'application en mode démo, sans serveur.
@MainActor
final class ParcoursTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(fr)", "-AppleLocale", "fr_FR"]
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

    private func ouvrirDemo() {
        let bouton = app.buttons["Essayer la démo"]
        XCTAssertTrue(bouton.waitForExistence(timeout: 20))
        capture("01-bienvenue")
        bouton.tap()
        voir("Évaluations à venir")
    }

    func testOnglets() {
        ouvrirDemo()
        voir("Mode démo : données fictives")
        capture("02-accueil")

        onglet("Planning")
        voir("Planning")
        capture("03-planning")
        app.buttons["Semaine"].tap()
        capture("04-semaine")

        onglet("Devoirs")
        voir("Contrôles repérés")
        let coche = app.buttons["Marquer « Lire le chapitre 4 » comme fait"]
        XCTAssertEqual(coche.value as? String, "à faire")
        coche.tap()
        XCTAssertEqual(coche.value as? String, "fait")
        capture("05-devoirs")

        onglet("Amis")
        for _ in 0..<4 where !element("Léa").exists { app.swipeUp() }
        voir("Léa")
        capture("06-amis")

        onglet("Plus")
        XCTAssertTrue(app.buttons["Classement"].firstMatch.waitForExistence(timeout: 5))
        capture("07-plus")
        for (lien, attendu) in [("Classement", "Démo (toi)"), ("Absences", "Maladie"), ("Réglages", "Apparence")] {
            app.buttons[lien].firstMatch.tap()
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
        for _ in 0..<14 where !maths.isHittable { app.swipeUp(velocity: .slow) }
        maths.tap()
        voir("Notes · 2")
        capture("20-matiere")
        app.navigationBars.buttons.firstMatch.tap()

        onglet("Plus")
        app.buttons["Cantine"].firstMatch.tap()
        voir("Poulet rôti ou Omelette")
        capture("21-cantine")
        app.navigationBars["Cantine"].buttons.firstMatch.tap()
        app.buttons["Informations"].firstMatch.tap()
        let info = app.buttons.matching(NSPredicate(format: "label CONTAINS 'portes ouvertes'")).firstMatch
        XCTAssertTrue(info.waitForExistence(timeout: 5))
        capture("22-informations")
        info.tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Des volontaires'")).firstMatch.waitForExistence(timeout: 5))
    }

    /// Échange de cartes, la sienne étant affichée : c'est le cas quand deux amis se scannent.
    func testCarte() throws {
        ouvrirDemo()
        onglet("Amis")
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
        app.buttons["Classement"].firstMatch.tap()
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
        for _ in 0..<8 where !toutes.isHittable || toutes.frame.maxY > app.frame.height - 130 { app.swipeUp(velocity: .slow) }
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

    func testRoulette() {
        ouvrirDemo()
        let note = app.buttons.matching(NSPredicate(format: "label CONTAINS 'lancer la roulette'")).firstMatch
        // Au-dessus de la barre flottante, sinon c'est elle que l'on touche.
        for _ in 0..<12 where !note.isHittable || note.frame.maxY > app.frame.height - 130 { app.swipeUp(velocity: .slow) }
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

    func testSimulateur() {
        ouvrirDemo()
        onglet("Plus")
        app.buttons["Simulateur"].firstMatch.tap()
        let note = app.textFields["15"]
        XCTAssertTrue(note.waitForExistence(timeout: 5))
        note.tap()
        note.typeText("20")
        app.buttons["Ajouter"].tap()
        XCTAssertTrue(app.keyboards.firstMatch.waitForNonExistence(timeout: 5))
        capture("10-simulateur")
        voir("Avant → après")
    }

    /// Vraie connexion à `serveur-factice.py` : PRONOTE en direct, relance, puis
    /// ajout du serveur Moyeo.
    func testConnexion() async throws {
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
        onglet("Plus")
        app.buttons["Mes notes"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label ENDSWITH ' notes'")).firstMatch.waitForExistence(timeout: 15))
        sleep(3)
        capture("33-notes-pronote")
        app.navigationBars["Mes notes"].buttons.firstMatch.tap()

        onglet("Amis")
        voir("Entre iPhone, sans serveur")
        capture("12-sans-serveur")
        onglet("Plus")
        app.buttons["Cantine"].firstMatch.tap()
        voir("Poulet rôti ou Omelette", 15)
        app.navigationBars["Cantine"].buttons.firstMatch.tap()
        app.buttons["Informations"].firstMatch.tap()
        let info = app.buttons.matching(NSPredicate(format: "label CONTAINS 'portes ouvertes'")).firstMatch
        XCTAssertTrue(info.waitForExistence(timeout: 15))
        info.tap()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Merci de prévenir'")).firstMatch.waitForExistence(timeout: 15))
        app.buttons["Fermer"].tap()

        // Le trousseau suffit pour revenir.
        app.terminate()
        app.launch()
        voir("Évaluations à venir", 20)

        onglet("Amis")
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

        onglet("Amis")
        let creer = app.buttons["Créer un code"]
        for _ in 0..<3 where !creer.isHittable { app.swipeUp() }
        creer.tap()
        XCTAssertTrue(app.buttons["Copier"].waitForExistence(timeout: 10))

        onglet("Plus")
        app.buttons["Réglages"].firstMatch.tap()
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
