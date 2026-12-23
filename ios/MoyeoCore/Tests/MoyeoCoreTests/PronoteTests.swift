import XCTest
@testable import MoyeoCore

final class PronoteTests: XCTestCase {
    // Mêmes cas que tests/test_matiere.py.
    func testMatieres() {
        for (brut, attendu) in [
            ("PHILOSOPHIE", "Philosophie"), ("PHILOSOPHIE > PHILOSOPHIE", "Philosophie"),
            ("philosophie > PHILOSOPHIE", "philosophie"), ("  MATHEMATIQUES  ", "Mathematiques"),
            ("MATHEMATIQUES > MATHEMATIQUES SPECIALITE", "Mathematiques Specialite"), ("EPS", "EPS"), ("LV1", "LV1"),
            ("Histoire-Géographie", "Histoire-Géographie"),
            ("SCIENCES DE LA VIE ET DE LA TERRE", "Sciences de la Vie et de la Terre"), ("", "Cours"), ("   ", "Cours"),
            ("FRANCAIS | FRANCAIS", "Francais"), ("Anglais » Anglais", "Anglais"), ("Maths", "Maths"),
        ] { XCTAssertEqual(normaliserMatiere(brut), attendu, brut) }
        XCTAssertEqual(normaliserMatiere(nil), "Cours")
    }

    func testTextes() {
        XCTAssertEqual(sansHTML("<p>L&#39;&eacute;t&eacute; &amp;lt; &nbsp;1</p>"), "L'été &lt; \u{A0}1")
        XCTAssertEqual(decoderEntites("a & b &foo; &#x20AC; &#128; &notit;"), "a & b &foo; € € ¬it;")
        XCTAssertEqual(prenom("CHACUN Léo"), "Léo")
        XCTAssertEqual(prenom("DE LA TOUR Jean-PIERRE marie"), "Jean-Pierre Marie")
        XCTAssertEqual(prenom("DUPONT"), "Dupont")
    }

    func testAdresse() {
        XCTAssertEqual(adressePronote("x.index-education.net/pronote")?.absoluteString, "https://x.index-education.net/pronote/eleve.html")
        XCTAssertEqual(
            adressePronote("https://x.fr/pronote/mobile.eleve.html?login=true")?.absoluteString, "https://x.fr/pronote/eleve.html?login=true")
        XCTAssertNil(adressePronote("http://x.fr/pronote/eleve.html"))
        XCTAssertNil(adressePronote(""))
    }

    func testPage() {
        let a = Connexion.attributs("<body onload=\"try { Start ({h:'123',a:3,CrA:true}) } catch(e){}\">")
        XCTAssertEqual(a, ["h": "123", "a": "3", "CrA": "true"])
        XCTAssertNil(Connexion.attributs("<html>ENT</html>"))
    }

    func testChiffrement() {
        let c = Chiffrement()
        // Valeurs calculées avec PyCryptodome.
        XCTAssertEqual(c.chiffrer(Data("1".utf8)).hexa, "3fa959b13967e0ef176069e01e23c8d7")
        XCTAssertEqual(c.dechiffrer(c.chiffrer(Data("été".utf8))), Data("été".utf8))
        XCTAssertNil(c.dechiffrer(Data(count: 15)))
        #if canImport(CommonCrypto)
        XCTAssertEqual(Chiffrement.rsa(Data(count: 16))?.count, 128)
        #endif
    }

    // MARK: Contre `python ios/serveur-factice.py`

    private func client(_ identifiant: String, _ mdp: String = "secret", port: Int? = nil, navigateur: String? = nil) throws -> ClientPronote {
        let env = ProcessInfo.processInfo.environment
        guard let adresse = env["MOYEO_TEST_SERVEUR"], let hote = adresseServeur(adresse)?.host else {
            throw XCTSkip("MOYEO_TEST_SERVEUR absent")
        }
        return ClientPronote(
            IdentifiantsPronote(
                url: "http://\(hote):\(port ?? 8766)/pronote/eleve.html", identifiant: identifiant, mdp: mdp, navigateur: navigateur))!
    }

    func testParcoursDirect() async throws {
        for port in [8766, 8767, 8768] {
            let c = try client("LEA", port: port)
            let session = try await c.connecter()
            XCTAssertEqual(session.eleve, "Lea")
            XCTAssertNotNil(session.identifiants.navigateur)
            // En parallèle : PRONOTE refuserait des requêtes mal numérotées.
            let base = Jour.aujourdhui()
            async let n = c.notes()
            async let d = c.devoirs(base, Jour.ajouter(base, 14))
            async let e = c.cours(base, Jour.ajouter(base, 14))
            async let a = c.absences()
            let (notes, devoirs, cours, absences) = try await (n, d, e, a)
            XCTAssertEqual(notes.notes.map(\.note), [14.5, 16, nil])
            XCTAssertEqual(devoirs.count, 2)
            XCTAssertEqual(cours.count, 45)
            XCTAssertEqual(absences.punitions.count, 2)
            let menus = try await c.menus(base)
            XCTAssertEqual(menus.count, 5)
            XCTAssertEqual(menus[0], Repas(date: Jour.lundi(base), plats: [["Carottes râpées"], ["Poulet rôti", "Omelette"], ["Riz"], ["Compote"]]))
            let infos = try await c.informations()
            XCTAssertEqual(infos.map(\.titre), ["Journée portes ouvertes"])
            XCTAssertFalse(infos[0].lue)
            let texte = try await c.texteInformation(infos[0])
            XCTAssertEqual(texte, "Les portes ouvrent à 9 h.\nMerci de prévenir.")
            // Le calendrier et les fichiers des professeurs.
            let conges = try await c.conges()
            XCTAssertEqual(conges, [Conge(nom: "Vacances d'essai", debut: Jour.ajouter(base, 30), fin: Jour.ajouter(base, 44))])
            let devoir = try XCTUnwrap(devoirs.first { !$0.fichiers.isEmpty })
            XCTAssertEqual(devoir.fichiers.map(\.depose), [true, false, false])
            let pdf = try await c.telecharger(devoir.fichiers[0], de: devoir)
            XCTAssertTrue(pdf.starts(with: Data("%PDF".utf8)))
            // Une autre session : l'ancienne adresse ne vaut plus rien, la nouvelle est retrouvée.
            let autre = try client("LEA", port: port)
            let retrouve = try await autre.telecharger(devoir.fichiers[0], de: devoir)
            XCTAssertEqual(retrouve, pdf)
            var disparu = devoir
            disparu.texte = "Effacé depuis"
            await XCTAssertStatut(404) { _ = try await autre.telecharger(devoir.fichiers[0], de: disparu) }
            let ancienne = try await c.notes(periode: "Trimestre 1 + été")
            XCTAssertEqual(ancienne.notes.count, 2)
        }
    }

    func testRefus() async throws {
        let c = try client("lea", "faux")
        await XCTAssertStatut(401) { _ = try await c.connecter() }
        await XCTAssertStatut(401) { _ = try await c.notes() }
        let ent = ClientPronote(IdentifiantsPronote(url: "http://127.0.0.1:1/pronote/", identifiant: "a", mdp: "b"))!
        await XCTAssertStatut(0) { _ = try await ent.connecter() }
    }

    func testDoubleAuthentification() async throws {
        let c = try client("pin")
        await XCTAssertStatut(428) { _ = try await c.connecter() }
        await XCTAssertStatut(428) { _ = try await c.connecter(pin: "0000") }
        let session = try await c.connecter(pin: "1234")
        // L'appareil est reconnu ensuite, sans redemander le code.
        let suivante = try client("pin", navigateur: session.identifiants.navigateur)
        let notes = try await suivante.notes()
        XCTAssertEqual(notes.notes.count, 3)
    }

    func testSessionFermeeParPronote() async throws {
        let c = try client("coupe")
        _ = try await c.connecter()
        for _ in 0..<12 {
            let notes = try await c.notes()
            XCTAssertEqual(notes.notes.count, 3)
        }
    }

    /// Contre un vrai PRONOTE : MOYEO_TEST_PRONOTE="adresse identifiant mot-de-passe".
    func testVraiPronote() async throws {
        let p = (ProcessInfo.processInfo.environment["MOYEO_TEST_PRONOTE"] ?? "").split(separator: " ").map(String.init)
        guard p.count == 3 else { throw XCTSkip("MOYEO_TEST_PRONOTE absent") }
        let c = ClientPronote(IdentifiantsPronote(url: p[0], identifiant: p[1], mdp: p[2]))!
        let base = Jour.aujourdhui()
        let eleve = try await c.connecter().eleve
        let periodes = try await c.periodes().periodes
        XCTAssertFalse(eleve.isEmpty || periodes.isEmpty)
        var notes: [String: Int] = [:]
        var listes: [[Note]] = []
        for p in periodes {
            listes.append(try await c.notes(periode: p.nom).notes)
            notes[p.nom] = listes.last!.count
        }
        let toutes = fusionner(listes)
        print("PRONOTE toutes les notes:", toutes.count, "dont distinctes:", Set(listes.joined().map(signature)).count)
        XCTAssertEqual(Set(toutes.map(signature)), Set(listes.joined().map(signature)))
        let devoirs = try await c.devoirs(Jour.ajouter(base, -60), Jour.ajouter(base, 60))
        let cours = try await c.cours(Jour.ajouter(base, -28), Jour.ajouter(base, 28))
        var lus = 0
        for d in devoirs {
            for f in d.fichiers where f.depose { if let octets = try? await c.telecharger(f, de: d), !octets.isEmpty { lus += 1 } }
        }
        print("PRONOTE fichiers téléchargés:", lus, "sur", devoirs.flatMap(\.fichiers).filter(\.depose).count, "congés:", try await c.conges().count)
        let vie = try await c.absences()
        var menus = 0
        for s in -4...1 { menus += try await c.menus(Jour.ajouter(base, 7 * s)).count }
        print("PRONOTE menus:", menus, "informations:", try await c.informations().count)
        XCTAssertGreaterThan(menus, 0)
        print("PRONOTE:", eleve, notes, devoirs.count, cours.count, vie.absences.count, vie.retards.count, vie.punitions.count)
        XCTAssertFalse(cours.isEmpty)
    }

    /// Le direct et le serveur (donc pronotepy) doivent donner la même chose.
    func testIdentiqueAuServeur() async throws {
        #if !canImport(CommonCrypto)
        throw XCTSkip("session du serveur non retenue sous Linux : voir ContratTests")
        #else
        let c = try client("lea")
        let api = ClientAPI(serveur: adresseServeur(ProcessInfo.processInfo.environment["MOYEO_TEST_SERVEUR"]!)!)
        _ = try await api.connexion(url: "https://exemple.fr/", identifiant: "lea", mdp: "secret")
        let base = Jour.aujourdhui()
        let notes = try await c.notes(), attendues = try await api.notes()
        XCTAssertEqual(notes.notes, attendues.notes)
        XCTAssertEqual(notes.periode, attendues.periode)
        let periodes = try await c.periodes(), periodesAttendues = try await api.periodes()
        XCTAssertEqual(periodes.periodes, periodesAttendues.periodes)
        let vie = try await c.absences(), attendue = try await api.absences()
        XCTAssertEqual(vie.absences, attendue.absences)
        XCTAssertEqual(vie.retards, attendue.retards)
        XCTAssertEqual(vie.punitions, attendue.punitions)
        // L'adresse d'un fichier contient la session : on compare tout le reste.
        func sansSession(_ l: [Devoir]) -> [Devoir] {
            l.map { d in
                var d = d
                d.fichiers = d.fichiers.map { Fichier(nom: $0.nom, url: String($0.url.split(separator: "/").last!.split(separator: "?")[0])) }
                return d
            }
        }
        let devoirs = try await c.devoirs(base, Jour.ajouter(base, 14))
        let devoirsAttendus = try await api.devoirs(base, Jour.ajouter(base, 14))
        XCTAssertEqual(sansSession(devoirs), sansSession(devoirsAttendus))
        let cours = try await c.cours(base, Jour.ajouter(base, 14))
        let coursAttendus = try await api.cours(base, Jour.ajouter(base, 14))
        XCTAssertEqual(cours, coursAttendus)
        #endif
    }
}

func XCTAssertStatut(_ statut: Int, file: StaticString = #filePath, line: UInt = #line, _ action: () async throws -> Void) async {
    do {
        try await action()
        XCTFail("aucune erreur", file: file, line: line)
    } catch { XCTAssertEqual((error as? ErreurAPI)?.statut, statut, "\(error)", file: file, line: line) }
}
