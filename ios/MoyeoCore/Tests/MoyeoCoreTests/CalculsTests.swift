import XCTest
@testable import MoyeoCore

// Mêmes cas que tests/*.test.mjs : les deux clients doivent calculer pareil.
final class CalculsTests: XCTestCase {
    private func note(
        _ matiere: String, _ valeur: Double?, coef: Double? = 1, date: String = "2026-11-02",
        bonus: Bool = false, classe: Double? = nil
    ) -> Note {
        Note(matiere: matiere, note: valeur, coef: coef, date: date, bonus: bonus, classe: classe)
    }

    func testValidesEcarteNotesAbsentesEtBonus() {
        XCTAssertEqual(valides([note("Maths", 12), note("Maths", nil), note("Maths", 18, bonus: true)]).count, 1)
    }

    func testMoyennes() {
        XCTAssertEqual(sur20(Note(matiere: "M", note: 8, sur: 10)), 16)
        let ponderee = moyennes([note("Maths", 10), note("Maths", 16, coef: 3)])
        XCTAssertEqual(ponderee.par["Maths"], 14.5)
        XCTAssertEqual(ponderee.generale, 14.5)
        XCTAssertEqual(moyennes([note("Maths", 10), note("Anglais", 16)]).generale, 13)
        XCTAssertNil(moyennes([]).generale)
        XCTAssertNil(moyennes([note("Maths", nil)]).generale)
        XCTAssertEqual(moyennes([note("Maths", 15, classe: 12)], valeur: classeSur20).generale, 12)
    }

    func testControle() {
        XCTAssertTrue(estControle(Devoir(matiere: "", texte: "Contrôle sur les fonctions", date: "")))
        XCTAssertTrue(estControle(Devoir(matiere: "", texte: "Interrogation écrite", date: "")))
        XCTAssertTrue(estControle(Devoir(matiere: "", texte: "DS de maths", date: "")))
        XCTAssertFalse(estControle(Devoir(matiere: "", texte: "Lire le chapitre 4", date: "")))
    }

    func testEcartType() {
        XCTAssertEqual(ecartType([10, 10, 10]), 0)
        XCTAssertEqual(ecartType([0, 20]), 10)
        XCTAssertNil(ecartType([]))
    }

    func testNoteCible() throws {
        let notes = [note("Maths", 10), note("Anglais", 10)]
        let cible = try XCTUnwrap(noteCible(notes, matiere: "Maths", coef: 1, objectif: 12))
        XCTAssertEqual(cible, 18, accuracy: 1e-9)
        XCTAssertGreaterThan(try XCTUnwrap(noteCible(notes, matiere: "Maths", coef: 1, objectif: 20)), 20)
    }

    func testProgression() {
        XCTAssertEqual(
            progression([note("Maths", 20, date: "2026-10-02"), note("Maths", 10, date: "2026-10-01")]), [10, 15])
    }

    func testPriorite() {
        XCTAssertEqual(["Mathématiques", "Physique-Chimie", "Chimie", "Philosophie", "SVT"].map(rang), [0, 1, 1, 2, 3])
        XCTAssertEqual(urgence("2026-12-08", base: "2026-12-08").texte, "aujourd'hui")
        XCTAssertEqual(urgence("2026-12-09", base: "2026-12-08").texte, "demain")
        XCTAssertEqual(urgence("2026-12-20", base: "2026-12-08").texte, "dans 12 jours")
        XCTAssertEqual(urgence("2026-12-01", base: "2026-12-08").texte, "échéance passée")
    }

    func testGrouper() {
        let devoirs = [("Histoire", "10"), ("Maths", "09"), ("SVT", "09"), ("Physique", "09")]
            .map { Devoir(matiere: $0.0, texte: "x", date: "2026-12-\($0.1)") }
        let jours = grouper(devoirs)
        XCTAssertEqual(jours.map(\.jour), ["2026-12-09", "2026-12-10"])
        XCTAssertEqual(jours[0].devoirs.map(\.matiere), ["Maths", "Physique", "SVT"])
        XCTAssertEqual(grouper(devoirs, limite: "2026-12-09").count, 1)
    }

    func testSignatureIdentiqueAuWeb() {
        // Valeurs produites par web/js/lib/roulette.js.
        XCTAssertEqual(signature(note("Maths", 14, coef: nil, date: "2026-12-14")), "Maths|2026-12-14|14|20|1")
        XCTAssertEqual(signature(note("Maths", 14.25, coef: 0.5, date: "2026-12-14")), "Maths|2026-12-14|14.25|20|0.5")
        XCTAssertEqual(signature(note("Maths", nil, date: "2026-12-14")), "Maths|2026-12-14||20|1")
    }

    func testRoulette() {
        XCTAssertEqual(valeurRoulette(Note(matiere: "M", note: 7, sur: 10)), 14)
        XCTAssertEqual(valeurRoulette(Note(matiere: "M", note: 25)), 20)
        XCTAssertEqual(valeurRoulette(Note(matiere: "M", note: 14.3)), 14.5)
        XCTAssertEqual(valeurRoulette(Note(matiere: "M", note: 12, sur: 0)), 12)
        var hasard = SystemRandomNumberGenerator()
        for valeur in [0.0, 14, 20] {
            let bande = bandeRoulette(note("Maths", valeur), hasard: &hasard)
            XCTAssertEqual(bande.valeurs.count, 26)
            XCTAssertEqual(bande.valeurs[bande.index], valeur)
            XCTAssertTrue(bande.valeurs.allSatisfy { (0...20).contains($0) && abs($0 - valeur) <= 3 })
        }
        let n = note("Maths", 14)
        XCTAssertTrue(estVerrouillee(n, revelees: []))
        XCTAssertFalse(estVerrouillee(n, revelees: [signature(n)]))
        XCTAssertFalse(estVerrouillee(note("Maths", nil), revelees: []))
    }

    func testJours() {
        XCTAssertEqual(Jour.ajouter("2026-12-31", 1), "2027-01-01")
        XCTAssertEqual(Jour.ajouter("2026-03-28", 2), "2026-03-30")
        XCTAssertEqual(Jour.lundi("2026-12-20"), "2026-12-14")
        XCTAssertEqual(Jour.lundi("2026-12-21"), "2026-12-21")
        XCTAssertEqual(Jour.long("2026-12-21"), "lundi 21 décembre")
        XCTAssertEqual(Jour.semaineCourte("2026-12-21"), "lun")
    }

    func testNombres() {
        XCTAssertEqual(nombre(13.456), "13,46")
        XCTAssertEqual(nombre(nil), "–")
        XCTAssertEqual(lireNombre(" 12,5 "), 12.5)
        XCTAssertNil(lireNombre("abc"))
        XCTAssertEqual(sansAccents("Éducation"), "education")
    }
}
