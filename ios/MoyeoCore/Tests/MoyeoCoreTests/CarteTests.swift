import XCTest
@testable import MoyeoCore

final class CarteTests: XCTestCase {
    private let base = "2026-12-21"
    private func cours(_ matiere: String, _ jour: Int, _ debut: String, _ fin: String, salle: String = "", annule: Bool = false, controle: Bool = false) -> Cours {
        let j = Jour.ajouter(base, jour)
        return Cours(matiere: matiere, debut: "\(j)T\(debut):00", fin: "\(j)T\(fin):00", salle: salle, annule: annule, controle: controle, prof: "M. X")
    }

    func testAllerRetour() throws {
        // Un vrai emploi du temps chargé doit tenir dans un QR code (2 953 octets).
        var tout: [Cours] = []
        for j in 0..<14 where j % 7 < 5 {
            for (i, m) in ["Mathématiques", "Anglais LV1", "Histoire-Géographie", "Physique-chimie", "EPS", "Français", "SVT", "Philosophie"].enumerated() {
                tout.append(cours(m, j, hhmm(480 + 62 * ((i + j) % 9)), hhmm(535 + 62 * ((i + j) % 9)), salle: "A1"))
            }
        }
        let carte = CarteAmi(id: "abc", nom: "Léa", debut: base, fin: Jour.ajouter(base, 13), cours: tout + [cours("X", 2, "18:00", "19:00", annule: true)], moyennes: ["Anglais LV1": 15.255])
        XCTAssertEqual(carte.cours.count, 80)
        XCTAssertTrue(carte.cours.allSatisfy { $0.prof.isEmpty && $0.salle.isEmpty })
        let lien = try XCTUnwrap(carte.lien)
        #if canImport(CommonCrypto)
        XCTAssertLessThan(lien.utf8.count, 2900)
        #endif
        XCTAssertNotNil(URL(string: lien))
        let lue = try XCTUnwrap(CarteAmi(lien: lien + "\n"))
        XCTAssertEqual(lue.cours, carte.cours)
        XCTAssertEqual([lue.id, lue.nom, lue.debut, lue.fin], [carte.id, carte.nom, carte.debut, carte.fin])
        XCTAssertEqual(lue.moyennes["Anglais LV1"]!, 15.255, accuracy: 0.006)
    }

    func testLiensRefuses() {
        func lien(_ json: String) -> String {
            CarteAmi.prefixe + Deflate.compresser(Data(json.utf8))!.base64EncodedString()
                .replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
        }
        func json(_ c: String, j: Int = 13, d: String = "2026-12-21", n: String = "Léa") -> String {
            "{\"v\":1,\"i\":\"a\",\"n\":\"\(n)\",\"d\":\"\(d)\",\"j\":\(j),\"m\":[\"Maths\"],\"c\":[\(c)]}"
        }
        XCTAssertEqual(CarteAmi(lien: lien(json("[0,480,60,0]")))?.cours.first?.fin, "2026-12-21T09:00:00")
        for mauvais in [
            json("[0,480,60,1]"), json("[14,480,60,0]"), json("[0,1400,60,0]"), json("[0,480,-5,0]"), json("[0,480]"),
            json("", j: 9000), json("", d: "2026-13-41"), json("", n: "  "), "{}", "",
        ] { XCTAssertNil(CarteAmi(lien: lien(mauvais)), mauvais) }
        for brut in ["", "moyeo://ami?c=", "moyeo://ami?c=%%%", "https://x.fr", CarteAmi.prefixe + String(repeating: "A", count: 9000)] {
            XCTAssertNil(CarteAmi(lien: brut))
        }
    }

    func testHorsPeriodeNestPasLibre() {
        let carte = CarteAmi(id: "a", nom: "Léa", debut: base, fin: Jour.ajouter(base, 6), cours: [cours("Maths", 0, "09:00", "10:00")])
        let loin = Jour.ajouter(base, 7)
        XCTAssertFalse(quiEstLibre([carte.emploi(le: loin)], jour: loin, debut: 540, fin: 600)[0].libre)
        XCTAssertTrue(quiEstLibre([carte.emploi(le: base)], jour: base, debut: 600, fin: 660)[0].libre)
        XCTAssertTrue(carte.perimee(loin))
        XCTAssertFalse(carte.perimee(carte.fin))
    }

    func testClassementLocal() {
        let notes = [Note(matiere: "Maths", note: 12), Note(matiere: "EPS", note: 18)]
        func carte(_ n: String, _ m: [String: Double]) -> CarteAmi { CarteAmi(id: n, nom: n, debut: base, fin: base, cours: [], moyennes: m) }
        let c = classementLocal(eleve: "Moi", notes: notes, cartes: [carte("Léa", ["Maths": 15, "Latin": 9]), carte("Tom", [:])])
        XCTAssertEqual(c.matieres.map(\.matiere), ["Maths"])
        XCTAssertEqual(c.matieres[0].rangs.map(\.nom), ["Léa", "Moi"])
        XCTAssertEqual(c.ignores, ["Tom"])
        let fusion = classementLocal(eleve: "Moi", notes: notes, cartes: [carte("Léa", ["Maths": 15])], serveur: c)
        XCTAssertEqual(fusion.matieres[0].rangs.count, 3)
    }

    func testChangements() {
        let avant = [cours("Maths", 0, "09:00", "10:00", salle: "A1"), cours("EPS", 0, "10:00", "11:00"), cours("SVT", 1, "08:00", "09:00", salle: "L1")]
        var apres = avant
        apres[1].annule = true
        apres[2].salle = "L2"
        apres.append(cours("Latin", 0, "15:00", "16:00"))
        apres.append(cours("Grec", 2, "15:00", "16:00"))
        let a = changements(avant: avant, apres: apres, debut: base, fin: Jour.ajouter(base, 2), base: base)
        XCTAssertEqual(a.map(\.titre), ["Cours annulé", "Cours ajouté", "Changement de salle"])
        XCTAssertEqual(a[0].corps, "EPS, aujourd'hui à 10:00")
        XCTAssertEqual(a[2].corps, "SVT, demain à 08:00 : salle L2")
        XCTAssertTrue(changements(avant: apres, apres: apres, debut: base, fin: base, base: base).isEmpty)
        XCTAssertTrue(changements(avant: [], apres: apres, debut: base, fin: base, base: base).isEmpty)
    }

    func testRappel() {
        let demain = Jour.ajouter(base, 1)
        let devoirs = [
            Devoir(matiere: "Maths", texte: "Contrôle", date: demain), Devoir(matiere: "Anglais", texte: "Lire", date: demain),
            Devoir(matiere: "SVT", texte: "Schéma", date: demain, fait: true),
        ]
        let c = [cours("Maths", 1, "08:00", "09:00", controle: true)]
        XCTAssertEqual(
            rappel(pour: demain, devoirs: devoirs, faits: [:], cours: c)?.corps,
            "Contrôle : Maths. 1 devoir à rendre : Anglais. Premier cours à 08:00.")
        XCTAssertNil(rappel(pour: base, devoirs: devoirs, faits: [:], cours: c))
        XCTAssertNil(rappel(pour: demain, devoirs: [devoirs[1]], faits: [devoirs[1].cle: true], cours: []))
    }

    func testPhraseProchainCours() {
        let c = [cours("Maths", 0, "09:00", "10:00", salle: "A1"), cours("EPS", 1, "08:00", "10:00")]
        XCTAssertEqual(phraseProchainCours(c, jour: base, maintenant: 500), "Maths à 09:00, salle A1.")
        XCTAssertEqual(phraseProchainCours(c, jour: base, maintenant: 560), "Maths jusqu'à 10:00, salle A1.")
        XCTAssertEqual(phraseProchainCours(c, jour: base, maintenant: 700), "Plus de cours aujourd'hui. Ensuite, EPS mardi 22 décembre à 08:00.")
        XCTAssertEqual(phraseProchainCours([], jour: base, maintenant: 700), "Aucun cours prévu.")
    }

    func testCalendrier() {
        let long = "Histoire, géographie; et une matière au nom vraiment très long qui dépasse la limite d'une ligne"
        let texte = String(decoding: calendrierICS([cours(long, 0, "09:00", "10:00", salle: "A1"), cours("X", 0, "11:00", "12:00", annule: true)]), as: UTF8.self)
        XCTAssertTrue(texte.contains("DTSTART:20261221T090000\r\n"))
        XCTAssertEqual(texte.components(separatedBy: "BEGIN:VEVENT").count, 2)
        XCTAssertTrue(texte.components(separatedBy: "\r\n").allSatisfy { $0.utf8.count <= 75 })
        XCTAssertTrue(texte.replacingOccurrences(of: "\r\n ", with: "").contains("SUMMARY:Histoire\\, géographie\\; et"))
    }
}
