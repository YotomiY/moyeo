import XCTest
@testable import MoyeoCore

final class PlanningTests: XCTestCase {
    private let jour = "2026-12-08"
    private func cours(_ m: String, _ d: String, _ f: String, annule: Bool = false) -> Cours {
        Cours(matiere: m, debut: "\(jour)T\(d):00", fin: "\(jour)T\(f):00", annule: annule)
    }

    func testJourneeComblerLesTrous() {
        let j = construireJournee(
            [cours("Anglais", "09:00", "10:00"), cours("Maths", "10:15", "11:15"),
             cours("Histoire", "14:00", "15:00", annule: true)], jour: jour)
        XCTAssertEqual(j.debut, 540)
        XCTAssertEqual(j.fin, 1080)
        XCTAssertEqual(j.minutesCours, 120)
        // La pause de 15 min n'est pas un temps libre ; le cours annulé en est un.
        XCTAssertEqual(j.blocs.filter { $0.genre == .libre }.map(\.debut), [675, 840, 900])
        XCTAssertEqual(j.blocs.first { $0.debut == 840 }?.sous, "Histoire annulé")
    }

    func testJourneeDeborde() {
        let j = construireJournee([cours("Sport", "07:30", "08:30"), cours("Latin", "18:00", "18:30")], jour: jour)
        XCTAssertEqual(j.debut, 420)
        XCTAssertEqual(j.fin, 1140)
        XCTAssertFalse(construireJournee([], jour: jour).aDesCours)
    }

    func testChevauchementEnColonnes() {
        let b = blocs(
            [cours("A", "09:00", "11:00"), cours("B", "10:00", "12:00"), cours("C", "11:00", "12:00"),
             cours("D", "13:00", "14:00")], jour: jour)
        XCTAssertEqual(b.map(\.col), [0, 1, 0, 0])
        XCTAssertEqual(b.map(\.cols), [2, 2, 2, 1])
    }

    func testQuiEstLibre() {
        func ami(_ id: String, _ c: [Cours], erreur: String = "") -> AmiEmploi {
            AmiEmploi(id: id, libelle: id, eleve: "", erreur: erreur, cours: c)
        }
        let r = quiEstLibre(
            [ami("libre", []), ami("partiel", [cours("X", "10:00", "11:00")]),
             ami("pris", [cours("X", "09:00", "13:00")]), ami("panne", [], erreur: "indisponible"),
             ami("annulé", [cours("X", "10:00", "12:00", annule: true)])],
            jour: jour, debut: 600, fin: 720)
        XCTAssertEqual(r.map(\.libre), [true, false, false, false, true])
        XCTAssertEqual(r[1].statut, "libre 11:00 – 12:00")
        XCTAssertEqual(r[2].statut, "en cours · X 09:00 – 13:00")
        XCTAssertEqual(r[3].statut, "indisponible")
    }

    /// Mêmes cas que tests/organisation.test.mjs.
    func testStatutAmi() {
        var ami = AmiEmploi(id: "lea", libelle: "Léa", eleve: "", erreur: "", cours: [
            cours("SVT", "14:00", "16:00"), cours("Maths", "09:00", "11:00"), cours("X", "16:00", "18:00", annule: true),
        ])
        XCTAssertEqual(statutAmi(ami, jour: jour), StatutAmi(texte: "09:00 – 16:00", etat: .prevu))
        XCTAssertEqual(statutAmi(ami, jour: jour, maintenant: 480).etat, .prevu)
        XCTAssertEqual(statutAmi(ami, jour: jour, maintenant: 540), StatutAmi(texte: "en cours → 11:00", etat: .cours))
        XCTAssertEqual(statutAmi(ami, jour: jour, maintenant: 660), StatutAmi(texte: "libre → 14:00", etat: .libre))
        XCTAssertEqual(statutAmi(ami, jour: jour, maintenant: 960), StatutAmi(texte: "a fini", etat: .libre))
        XCTAssertEqual(statutAmi(ami, jour: "2026-12-09"), StatutAmi(texte: "pas de cours", etat: .libre))
        ami.erreur = "code révoqué"
        XCTAssertEqual(statutAmi(ami, jour: jour), StatutAmi(texte: "indisponible", etat: .inconnu))
    }

    func testProchainCours() {
        let liste = [cours("B", "10:00", "11:00"), cours("A", "08:00", "09:00"), cours("X", "09:00", "10:00", annule: true)]
        XCTAssertEqual(prochainCours(liste, jour: jour, maintenant: 510)?.avancement, 0.5)
        let suivant = prochainCours(liste, jour: jour, maintenant: 545)
        XCTAssertEqual(suivant?.cours.matiere, "B")
        XCTAssertEqual(suivant?.reste, 55)
        XCTAssertNil(prochainCours(liste, jour: jour, maintenant: 660))
    }

    func testElanRalentit() {
        XCTAssertEqual(Elan.position(0, cible: 55), 0)
        XCTAssertEqual(Elan.position(Elan.duree, cible: 55), 55)
        let pas = (0..<13).map { Elan.position(Double($0 + 1), cible: 55) - Elan.position(Double($0), cible: 55) }
        for (avant, apres) in zip(pas, pas.dropFirst()) { XCTAssertGreaterThan(avant, apres) }
    }

    func testDemo() {
        let d = Demo(base: jour)
        XCTAssertEqual(d.notes.filter { estVerrouillee($0, revelees: d.revelees) }.map(\.matiere), ["Physique"])
        XCTAssertEqual(evaluations(devoirs: d.devoirs, cours: d.cours, debut: jour).map(\.date), [jour, "2026-12-10", "2026-12-20"])
    }
}
