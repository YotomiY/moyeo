import XCTest
@testable import MoyeoCore

final class ClientAPITests: XCTestCase {
    func testAdresseServeur() {
        let cas: [(String, String?)] = [
            ("moyeo.exemple.fr", "https://moyeo.exemple.fr"),
            (" https://moyeo.exemple.fr/partage.html?c=1 ", "https://moyeo.exemple.fr"),
            ("192.168.1.20:8765", "http://192.168.1.20:8765"),
            ("moyeo.local:8765", "http://moyeo.local:8765"),
            ("localhost:8765", "http://localhost:8765"),
            ("https://192.168.1.20:8765", "https://192.168.1.20:8765"),
            ("8.8.8.8", "https://8.8.8.8"),
            ("ftp://exemple.fr", nil),
            ("", nil),
        ]
        for (saisie, attendu) in cas {
            XCTAssertEqual(adresseServeur(saisie)?.absoluteString, attendu, saisie)
        }
    }

    func testEncodage() {
        XCTAssertEqual(encoder("maths + été&x"), "maths%20%2B%20%C3%A9t%C3%A9%26x")
    }

    func testDetailErreur() {
        XCTAssertEqual(ClientAPI.detail(Data(#"{"detail":"Non"}"#.utf8)), "Non")
        XCTAssertEqual(ClientAPI.detail(Data(#"{"detail":[{"msg":"Trop court"}]}"#.utf8)), "Trop court")
        XCTAssertNil(ClientAPI.detail(Data("<html>".utf8)))
    }

    func testPrefsTolerantes() throws {
        func lire(_ json: String) throws -> Prefs { try JSONDecoder().decode(Prefs.self, from: Data(json.utf8)) }
        XCTAssertEqual(try lire("{}"), Prefs())
        XCTAssertEqual(try lire(#"{"objectif":0,"modeAmis":"inconnu"}"#), Prefs())
        let p = try lire(#"{"objectif":16.5,"modeAmis":"seul","liensReciproques":false}"#)
        XCTAssertEqual(p.objectif, 16.5)
        XCTAssertEqual(p.modeAmis, .seul)
        XCTAssertEqual(p.liensReciproques, false)
    }
}
