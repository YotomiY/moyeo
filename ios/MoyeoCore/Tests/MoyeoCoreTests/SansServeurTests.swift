import XCTest
@testable import MoyeoCore

final class SansServeurTests: XCTestCase {
    func testCSV() {
        let n = Note(matiere: "Maths", note: 7.5, sur: 10, coef: 2, date: "2026-12-01", classe: 6, commentaire: "Bien ; \"continue\"")
        let lignes = String(decoding: csvNotes([n]), as: UTF8.self).components(separatedBy: "\r\n")
        XCTAssertEqual(lignes[1], "Maths;7,5;10;15,00;2;2026-12-01;6;\"Bien ; \"\"continue\"\"\"")
        XCTAssertEqual(csvNotes([]).prefix(3), Data([0xEF, 0xBB, 0xBF]))
    }

    func testParcoursup() throws {
        XCTAssertNil(Parcoursup.adresse(" a "))
        let url = try XCTUnwrap(Parcoursup.adresse("génie \"civil\" C++"))
        XCTAssertTrue(url.absoluteString.contains("C%2B%2B"))
        XCTAssertFalse(url.absoluteString.contains("civil%22%20C"))
        let json = #"{"results":[{"lib_for_voe_ins":"BUT","g_ea_lib_vx":null,"taux_acces_ens":42,"pct_b":"12.5","session":"2025"}]}"#
        let f = try Parcoursup.lire(Data(json.utf8))
        XCTAssertEqual(f.first?.taux_acces, 42)
        XCTAssertEqual(f.first?.mention_bien, 12.5)
        XCTAssertEqual(f.first?.etablissement, "")
        XCTAssertThrowsError(try Parcoursup.lire(Data("{}".utf8)))
    }
}
