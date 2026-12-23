import XCTest
@testable import MoyeoCore

/// Révisions, tâches, réveil, décompte, objectifs et bac.
final class OrganisationTests: XCTestCase {
    private let base = "2026-12-07"  // un lundi
    private func j(_ n: Int) -> String { Jour.ajouter(base, n) }
    private func c(_ jour: String, _ debut: String = "09:00", _ matiere: String = "Maths", annule: Bool = false) -> Cours {
        Cours(matiere: matiere, debut: "\(jour)T\(debut):00", fin: "\(jour)T18:00:00", annule: annule)
    }

    func testJoursDeRevision() {
        XCTAssertEqual(joursDeRevision(du: base, examen: j(12), nombre: 4), [j(2), j(6), j(9), j(11)])
        XCTAssertEqual(joursDeRevision(du: base, examen: j(4), nombre: 3), [j(0), j(1), j(3)])
        XCTAssertEqual(joursDeRevision(du: base, examen: j(1), nombre: 5), [base])
        XCTAssertEqual(joursDeRevision(du: base, examen: base, nombre: 2), [])
        for dispo in 1...40 {
            for n in 1...10 {
                let jours = joursDeRevision(du: base, examen: j(dispo), nombre: n)
                XCTAssertEqual(jours.count, min(n, dispo))
                XCTAssertEqual(jours, Set(jours).sorted(), "\(dispo) \(n)")
                XCTAssertTrue(jours.allSatisfy { $0 >= base && $0 < j(dispo) }, "\(dispo) \(n)")
                XCTAssertLessThanOrEqual(jours.count, 10)
            }
            XCTAssertGreaterThan(seancesConseillees(du: base, examen: j(dispo)), 0)
        }
        XCTAssertEqual(seancesConseillees(du: base, examen: base), 0)
    }

    func testReplanifier() {
        let plan = PlanRevision(
            matiere: "Maths", texte: "", date: j(5),
            seances: [SeanceRevision(jour: j(-3), faite: true), SeanceRevision(jour: j(-1)), SeanceRevision(jour: j(0), faite: true), SeanceRevision(jour: j(3))])
        XCTAssertEqual(plan.manquees(base), 1)
        let neuf = plan.replanifie(base)
        XCTAssertEqual(neuf.seances.count, 4)
        XCTAssertEqual(neuf.faites, 2)
        XCTAssertEqual(neuf.manquees(base), 0)
        XCTAssertEqual(neuf.seances.filter { !$0.faite }.map(\.jour), [j(2), j(4)])
        // Le jour du contrôle, plus rien à déplacer.
        XCTAssertEqual(plan.replanifie(j(5)), plan)
    }

    func testTaches() throws {
        let t = Tache(id: "a", matiere: "SVT", texte: "Chapitre 3", date: j(2), controle: true)
        XCTAssertTrue(estControle(t.devoir))
        XCTAssertEqual(evaluations(devoirs: [t.devoir], cours: [], debut: base).count, 1)
        // La clé ne dépend pas du texte : modifier la tâche ne perd rien.
        XCTAssertEqual(t.devoir.cle, "tache-a")
        // « Contrôle » dans le texte ne fait pas d'une tâche un contrôle.
        XCTAssertFalse(estControle(Tache(matiere: "SVT", texte: "Relire le contrôle", date: base).devoir))
        XCTAssertTrue(Tache(matiere: "", texte: "", date: j(-3)).actuelle(base))
        XCTAssertFalse(Tache(matiere: "", texte: "", date: j(-3), fait: true).actuelle(base))
        XCTAssertFalse(Tache(matiere: "", texte: "", date: j(-8)).actuelle(base))
        // Un devoir du serveur n'a pas ces champs.
        let d = try JSONDecoder().decode(Devoir.self, from: Data(#"{"matiere":"A","texte":"b","date":"2026-12-08","fait":false,"fichiers":[]}"#.utf8))
        XCTAssertEqual(d.cle, "A2026-12-08b")
    }

    func testLiens() {
        XCTAssertEqual(Fichier(nom: "", url: "www.exemple.fr/a").lien?.absoluteString, "https://www.exemple.fr/a")
        XCTAssertNotNil(Fichier(nom: "", url: "http://exemple.fr").lien)
        XCTAssertNil(Fichier(nom: "", url: "http://x.fr/pronote/FichiersExternes/ab/a.pdf?Session=1").lien)
        XCTAssertNil(Fichier(nom: "", url: "javascript:alert(1)").lien)
        XCTAssertNil(Fichier(nom: "", url: "Manuel page 12").lien)
    }

    func testMatinees() {
        var r = ReglagesReveil()
        r.preparation = 40
        r.trajet = 25
        let cours = [
            c(j(0), "08:00", annule: true), c(j(0), "10:00", "SVT"), c(j(1), "08:00"), c(j(1), "09:00"), c(j(7), "08:00"),
            c(j(2), "00:30"), c(j(3), annule: true),
        ]
        let m = matinees(cours, du: base, reglages: r)
        XCTAssertEqual(m.map(\.jour), [j(0), j(1), j(2)])
        // Le premier cours est annulé : on dort plus longtemps.
        XCTAssertEqual(m[0].cours.matiere, "SVT")
        XCTAssertEqual([m[0].reveil, m[0].depart], [8 * 60 + 55, 9 * 60 + 35])
        XCTAssertEqual(hhmm(m[1].reveil), "06:55")
        XCTAssertEqual(m[2].reveil, 0)
    }

    func testDecompteAvecCalendrier() {
        // Vacances du lundi 21 décembre au dimanche 3 janvier ; férié isolé avant.
        let conges = [Conge(nom: "Noël", debut: "2026-12-21", fin: "2027-01-03"), Conge(nom: "Férié", debut: j(2), fin: j(2))]
        let semaines = (0..<12).filter { $0 % 7 < 5 }.map { c(j($0)) }
        XCTAssertEqual(decompte(conges: conges, cours: semaines, base: base) { $0 <= "2026-12-20" }, .vacances(nom: "Noël", jour: "2026-12-19"))
        // Un samedi travaillé n'est pas encore les vacances.
        XCTAssertEqual(
            decompte(conges: conges, cours: semaines + [c("2026-12-19")], base: base) { _ in false }, .vacances(nom: "Noël", jour: "2026-12-20"))
        for jour in ["2026-12-19", "2026-12-23", "2027-01-03"] {
            XCTAssertEqual(decompte(conges: conges, cours: semaines, base: jour) { _ in false }, .reprise("2027-01-04"), jour)
        }
        // L'emploi du temps précise la reprise, même si PRONOTE donne le jour de rentrée comme fin.
        XCTAssertEqual(decompte(conges: conges, cours: [c("2027-01-05")], base: "2026-12-23") { _ in true }, .reprise("2027-01-05"))
        XCTAssertEqual(
            decompte(conges: [Conge(nom: "", debut: "2026-12-19", fin: "2027-01-04")], cours: [c("2027-01-04")], base: "2026-12-23") { _ in true },
            .reprise("2027-01-04"))
        XCTAssertNil(decompte(conges: conges, cours: [c("2027-01-05")], base: "2027-01-05") { _ in false })
    }

    func testDecompteSansCalendrier() {
        let avant = (0..<12).filter { $0 % 7 < 5 }.map { c(j($0)) }
        let cours = avant + [c("2027-01-04")]
        XCTAssertEqual(decompte(conges: [], cours: cours, base: base) { _ in true }, .vacances(nom: nil, jour: "2026-12-19"))
        XCTAssertEqual(decompte(conges: [], cours: cours, base: "2026-12-30") { _ in true }, .reprise("2027-01-04"))
        // Un week-end ordinaire annonce les vacances, pas la « reprise » de lundi.
        XCTAssertEqual(decompte(conges: [], cours: cours, base: j(5)) { _ in true }, .vacances(nom: nil, jour: "2026-12-19"))
        XCTAssertNil(decompte(conges: [], cours: avant, base: base) { $0 < j(12) })
    }

    func testBesoin() {
        let notes = [Note(matiere: "Maths", note: 10), Note(matiere: "Maths", note: 6, sur: 10, coef: 2), Note(matiere: "EPS", note: 18)]
        // (10 + 2×12 + x) / 4 = 13
        XCTAssertEqual(besoin(notes, matiere: "Maths", objectif: 13), .note(18))
        XCTAssertEqual(besoin(notes, matiere: "Maths", objectif: 13, nombre: 2), .note(15.5))
        XCTAssertEqual(besoin(notes, matiere: "Maths", objectif: 15), .impossible)
        XCTAssertEqual(besoin(notes, matiere: "Maths", objectif: 8), .atteint)
        XCTAssertNil(besoin(notes, matiere: "Maths", objectif: 8, coef: 0))
        // Générale : (x' + 18) / 2 = 15, donc 12 en maths.
        guard case .note(let x)? = besoinGeneral(notes, matiere: "Maths", objectif: 15) else { return XCTFail() }
        XCTAssertEqual(x, 14, accuracy: 1e-9)
    }

    func testNotesDePremiere() {
        XCTAssertEqual(notesDePremiere.map(\.id), ["francais-ecrit", "francais-oral", "maths", "abandonnee"])
        XCTAssertEqual(notesDePremiere.map(\.coef), [5, 5, 2, 8])
        var r = ReglagesBac()
        r.notes = ["francais-ecrit": 12, "francais-oral": 14, "maths": 10, "abandonnee": 15]
        let b = resultatBac(r, moyennes: [:])
        XCTAssertEqual(b.remplis, 20)
        XCTAssertEqual(b.moyenne!, 13.5, accuracy: 1e-9)
    }

    func testBac() {
        var r = ReglagesBac()
        for voie in VoieBac.allCases {
            r.voie = voie
            let e = epreuvesBac(r)
            XCTAssertEqual(e.reduce(0) { $0 + $1.coef }, 100)
            XCTAssertEqual(e.filter(\.continu).reduce(0) { $0 + $1.coef }, 40)
            XCTAssertEqual(Set(e.map(\.id)).count, e.count)
        }
        r.voie = .generale
        r.options = 2
        r.notes = ["francais-ecrit": 12]
        r.matieres = ["spe-1": "Mathématiques", "lvb-t": ""]
        let m = [
            "Mathématiques": 16.0, "Philosophie": 10, "Histoire-géographie": 14, "Hist. géo. géopol. sc. po.": 5, "Anglais LV1": 15,
            "Espagnol LV2": 13, "Éducation physique et sportive": 18, "Ens. moral et civique": 17, "Enseignement scientifique": 11,
        ]
        let b = resultatBac(r, moyennes: m)
        func v(_ id: String) -> Double? { b.lignes.first { $0.id == id }?.valeur }
        XCTAssertEqual(b.total, 104)
        XCTAssertEqual(["francais-ecrit", "spe-1", "philo", "histoire-t", "lva-t", "eps", "emc-t", "scientifique-t"].map(v), [12, 16, 10, 14, 15, 18, 17, 11])
        // Rien pour l'autre année, ni pour une langue que l'élève a écartée.
        XCTAssertEqual(["histoire-1", "lvb-t", "spe-2", "maths"].map(v), [nil, nil, nil, nil])
        XCTAssertEqual(b.remplis, 45)
        let ponderees: [[Double]] = [[12, 5], [16, 16], [10, 8], [14, 3], [15, 3], [18, 6], [17, 1], [11, 3]]
        let points = ponderees.reduce(0.0) { $0 + $1[0] * $1[1] }
        XCTAssertEqual(b.moyenne!, points / 45, accuracy: 1e-9)
        let reste = b.necessaire(14)!
        XCTAssertEqual((points + reste * 59) / 104, 14, accuracy: 1e-9)
        XCTAssertNil(resultatBac(ReglagesBac(), moyennes: [:]).moyenne)
        XCTAssertEqual([18, 16, 14, 12, 10, 8, 7.99].map(mentionBac).count, 7)
        XCTAssertEqual(mentionBac(11.99), "Admis, sans mention")
    }
}
