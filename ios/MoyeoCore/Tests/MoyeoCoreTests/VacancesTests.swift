import XCTest
@testable import MoyeoCore

final class VacancesTests: XCTestCase {
    private let base = "2026-12-23"
    private func c(_ jour: String, annule: Bool = false) -> Cours {
        Cours(matiere: "Maths", debut: "\(jour)T09:00:00", fin: "\(jour)T10:00:00", annule: annule)
    }

    func testReprise() {
        let cours = [c("2026-12-18"), c("2027-01-04", annule: true), c("2027-01-05")]
        XCTAssertTrue(sansCours(cours, jour: "2027-01-04"))
        XCTAssertFalse(sansCours(cours, jour: "2027-01-05"))
        XCTAssertEqual(reprise(cours, apres: base) { _ in true }, "2027-01-05")
        // Un jour jamais lu : on ne sait pas quand les cours reprennent.
        XCTAssertNil(reprise(cours, apres: base) { $0 < "2027-01-01" })
        XCTAssertNil(reprise([], apres: base) { _ in true })
    }

    func testPauseProche() {
        // Semaines ordinaires, du lundi au vendredi.
        let lundi = "2026-12-07"
        let normales = (0..<14).filter { $0 % 7 < 5 }.map { c(Jour.ajouter(lundi, $0)) }
        XCTAssertFalse(pauseProche(normales, base: lundi))
        XCTAssertTrue(pauseProche(normales, base: "2026-12-14"))
        XCTAssertTrue(pauseProche([], base: base))
    }

    func testFusionner() {
        let a = Note(matiere: "Maths", note: 12, date: "2026-10-01")
        let b = Note(matiere: "Anglais", note: 15, date: "2026-12-01")
        // Deux 12 le même jour au trimestre, repris dans l'année.
        let r = fusionner([[a, a], [b], [b, a, a]])
        XCTAssertEqual(r.map(\.matiere), ["Anglais", "Maths", "Maths"])
        XCTAssertEqual(fusionner([]), [])
    }

    /// Un contrôle de la rentrée reste visible, même au-delà d'une semaine.
    func testControleApresLesVacances() {
        let d = Demo(base: base)
        XCTAssertTrue(evaluations(devoirs: d.devoirs, cours: d.cours, debut: base).contains { $0.date == "2027-01-04" })
        XCTAssertEqual(Jour.moisAnnee(base), "décembre 2026")
    }
}
