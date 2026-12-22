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

    func testRoulette() {
        ouvrirDemo()
        let note = app.buttons.matching(NSPredicate(format: "label CONTAINS 'lancer la roulette'")).firstMatch
        for _ in 0..<6 where !note.isHittable { app.swipeUp() }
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
        onglet("Amis")
        voir("Serveur Moyeo requis")
        capture("12-sans-serveur")

        // Le trousseau suffit pour revenir.
        app.terminate()
        app.launch()
        voir("Évaluations à venir", 20)

        onglet("Amis")
        app.buttons["Ajouter mon serveur"].tap()
        let serveur = app.textFields["Adresse du serveur Moyeo"]
        XCTAssertTrue(serveur.waitForExistence(timeout: 5))
        remplir(app.secureTextFields["Mot de passe"], "secret")
        remplir(serveur, "127.0.0.1:8765\n")
        let valider = app.buttons.matching(identifier: "valider-connexion").firstMatch
        for _ in 0..<3 where !valider.isHittable { app.swipeUp() }
        valider.tap()
        XCTAssertTrue(app.buttons["Créer un code"].waitForExistence(timeout: 20))

        onglet("Amis")
        app.buttons["Créer un code"].tap()
        XCTAssertTrue(app.buttons["Copier"].waitForExistence(timeout: 10))

        onglet("Plus")
        app.buttons["Réglages"].firstMatch.tap()
        let quitter = app.buttons["Se déconnecter"]
        for _ in 0..<4 where !quitter.isHittable { app.swipeUp() }
        quitter.tap()
        XCTAssertTrue(app.buttons["Essayer la démo"].waitForExistence(timeout: 10))
    }

    private func remplir(_ champ: XCUIElement, _ texte: String) {
        champ.tap()
        champ.typeText(texte)
    }
}
