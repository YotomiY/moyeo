import XCTest
@testable import MoyeoCore

/// Vérifie le client contre un vrai serveur FastAPI, lancé par
/// `python ios/serveur-factice.py`. Ignoré si MOYEO_TEST_SERVEUR est absent.
/// À lancer sur Mac : sous Linux, URLSession ignore l'en-tête `set-cookie` écrit
/// en minuscules par uvicorn, et la session n'est jamais retenue.
final class ContratTests: XCTestCase {
    func testParcoursComplet() async throws {
        guard let adresse = ProcessInfo.processInfo.environment["MOYEO_TEST_SERVEUR"],
            let serveur = adresseServeur(adresse)
        else { throw XCTSkip("MOYEO_TEST_SERVEUR absent") }
        let api = ClientAPI(serveur: serveur)
        let base = Jour.aujourdhui()
        let fin = Jour.ajouter(base, 14)

        let sante = try await api.sante()
        XCTAssertTrue(sante.ok)
        await refuse(401) { _ = try await api.notes() }
        await refuse(401) { _ = try await api.connexion(url: "https://exemple.fr/", identifiant: "a", mdp: "faux") }
        await refuse(422) { _ = try await api.connexion(url: "http://exemple.fr/", identifiant: "a", mdp: "secret") }

        // Un premier élève crée un code…
        _ = try await api.connexion(url: "https://exemple.fr/", identifiant: "lea", mdp: "secret")
        let partage = try await api.creerPartage(jours: 7, notes: true)
        XCTAssertEqual(partage.code.count, 6)
        try await api.deconnexion()
        await refuse(401) { _ = try await api.sessionCourante() }

        // … qu'un second utilise.
        let session = try await api.connexion(url: "https://exemple.fr/", identifiant: "tom", mdp: "secret")
        let courante = try await api.sessionCourante()
        XCTAssertEqual(courante.eleve, session.eleve)
        let notes = try await api.notes()
        XCTAssertEqual(notes.notes.count, 3)
        let filtrees = try await api.notes(periode: "Trimestre 1 + été")
        XCTAssertEqual(filtrees.periode?.nom, "Trimestre 1 + été")
        let periodes = try await api.periodes()
        XCTAssertFalse(periodes.periodes.isEmpty)
        let devoirs = try await api.devoirs(base, fin)
        XCTAssertFalse(devoirs.isEmpty)
        let cours = try await api.cours(base, fin)
        XCTAssertEqual(cours.first?.jour, base)
        XCTAssertGreaterThan(minutes(try XCTUnwrap(cours.first).debut), 0)
        _ = try await api.absences()
        let csv = try await api.notesCSV()
        // L'export fait sur l'iPhone doit être identique à celui du serveur.
        let affichees = try await api.notes().notes
        XCTAssertEqual(String(decoding: csvNotes(affichees), as: UTF8.self), String(decoding: csv, as: UTF8.self))
        XCTAssertFalse(csv.isEmpty)

        var prefs = Prefs(objectif: 16.5, modeAmis: .parallele)
        prefs.liensReciproques = true
        try await api.ecrire(prefs)
        try await api.devoirFait(devoirs[0].cle, true)
        let etat = try await api.etat()
        XCTAssertEqual(etat.prefs, prefs)
        XCTAssertEqual(etat.devoirs_faits[devoirs[0].cle], true)
        try await api.reveler([signature(notes.notes[0])])
        let revelees = try await api.notesRevelees()
        XCTAssertEqual(revelees.signatures, [signature(notes.notes[0])])

        await refuse(404) { _ = try await api.ajouterAmi(code: "000000", notes: false) }
        let ami = try await api.ajouterAmi(code: partage.code, notes: true)
        try await api.modifierAmi(ami.id, notes: true)
        let amis = try await api.amis()
        XCTAssertEqual(amis.map(\.id), [ami.id])
        let emplois = try await api.emploisAmis(base, fin)
        XCTAssertEqual(emplois.count, 1)
        XCTAssertEqual(emplois[0].erreur, "")
        XCTAssertFalse(emplois[0].cours.isEmpty)
        let classement = try await api.classement(base, fin)
        XCTAssertEqual(classement.matieres.first?.rangs.count, 2)
        try await api.supprimerAmi(ami.id)

        let mien = try await api.creerPartage(jours: 1, notes: false)
        try await api.revoquerPartage(mien.id)
        let partages = try await api.partages()
        XCTAssertEqual(partages.first { $0.id == mien.id }?.revoque, true)

        await refuse(401) { try await api.adminConnexion("faux") }
        try await api.adminConnexion("admin-factice")
        let comptes = try await api.adminComptes()
        XCTAssertGreaterThanOrEqual(comptes.total, 2)
        try await api.adminDeconnexion()
        try await api.supprimerCompte()
        await refuse(401) { _ = try await api.sessionCourante() }
    }

    private func refuse(_ statut: Int, line: UInt = #line, _ action: () async throws -> Void) async {
        do {
            try await action()
            XCTFail("Erreur \(statut) attendue", line: line)
        } catch { XCTAssertEqual((error as? ErreurAPI)?.statut, statut, "\(error)", line: line) }
    }

    /// Vraie recherche dans les données ouvertes de Parcoursup.
    func testParcoursupEnLigne() async throws {
        guard ProcessInfo.processInfo.environment["MOYEO_TEST_SERVEUR"] != nil else { throw XCTSkip("hors ligne") }
        let formations = try await Parcoursup.chercher("informatique")
        XCTAssertFalse(formations.isEmpty)
        XCTAssertTrue(formations.allSatisfy { !$0.formation.isEmpty })
    }
}
