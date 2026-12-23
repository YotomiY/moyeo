import Foundation

/// Jeu de données de démonstration, proche de celui du web (main.js).
public struct Demo: Sendable {
    public let eleve = "Démo"
    public let periode: Periode
    public let notes: [Note]
    public let revelees: Set<String>
    public let devoirs: [Devoir]
    public let cours: [Cours]
    public let vieScolaire: VieScolaire
    public let amis: [Ami]
    public let amisCours: [AmiEmploi]
    public let classement: Classement
    public let conges: [Conge]
    public let menus: [Repas]
    public let informations: [Information]
    public let texteInformation = "Les portes du lycée ouvrent samedi de 9 h à 16 h. Des volontaires sont recherchés pour guider les visiteurs."

    public init(base: String = Jour.aujourdhui()) {
        func j(_ n: Int) -> String { Jour.ajouter(base, n) }
        func c(
            _ matiere: String, _ jour: Int, _ debut: String, _ fin: String, _ salle: String, _ prof: String = "",
            annule: Bool = false, controle: Bool = false, classe: String? = nil
        ) -> Cours {
            Cours(
                matiere: matiere, debut: "\(j(jour))T\(debut)", fin: "\(j(jour))T\(fin)", salle: salle,
                annule: annule, controle: controle, prof: prof, classe: classe)
        }
        periode = Periode(nom: "Trimestre 1", debut: j(-60), fin: j(30))
        notes = [
            Note(matiere: "Maths", note: 11, date: j(-20), classe: 12),
            Note(matiere: "Anglais", note: 15, date: j(-10), classe: 13),
            Note(matiere: "Maths", note: 16, date: j(-2), classe: 12),
            Note(matiere: "Histoire", note: 13, date: j(-5), classe: 12),
            Note(matiere: "Physique", note: 16, date: j(0), classe: 11),
        ]
        // La dernière reste à découvrir avec la roulette.
        revelees = Set(notes.dropLast().map(signature))
        devoirs = [
            Devoir(matiere: "Maths", texte: "Contrôle sur les fonctions", date: j(2)),
            Devoir(matiere: "Anglais", texte: "Lire le chapitre 4", date: j(1)),
            Devoir(matiere: "Physique", texte: "Exercices 12 à 18 page 74", date: j(1)),
            Devoir(matiere: "Philosophie", texte: "Lire le texte de Kant", date: j(3)),
            Devoir(matiere: "Histoire", texte: "Contrôle sur la guerre froide", date: j(12)),
        ]
        cours = [
            c("Anglais", 0, "09:00", "10:00", "B12", "Mme Durand"),
            c("Maths", 0, "10:15", "11:15", "A04", "M. Petit", controle: true),
            c("Histoire", 0, "14:00", "15:00", "C21", annule: true),
            c("Maths", 1, "08:00", "09:00", "A04", "M. Petit"),
            c("SVT", 2, "11:30", "12:30", "Labo"),
            c("Français", 3, "09:00", "10:00", "D02"),
        ]
        conges = [Conge(nom: "Vacances de printemps", debut: j(20), fin: j(34))]
        let lundi = Jour.lundi(base)
        menus = [
            [["Carottes râpées"], ["Poulet rôti", "Omelette"], ["Riz"], ["Compote"]],
            [["Taboulé"], ["Poisson pané"], ["Épinards"], ["Yaourt"]],
            [["Soupe de légumes"], ["Lasagnes"], ["Salade"], ["Fruit"]],
            [["Betteraves"], ["Curry de lentilles"], ["Semoule"], ["Crème dessert"]],
            [["Œuf mayonnaise"], ["Hachis parmentier"], ["Salade"], ["Fruit"]],
        ].enumerated().map { Repas(date: Jour.ajouter(lundi, $0.offset), plats: $0.element) }
        informations = [
            Information(id: "demo-1", titre: "Journée portes ouvertes", auteur: "La direction", date: j(-1), lue: false),
            Information(id: "demo-2", titre: "Choix des spécialités", auteur: "Vie scolaire", date: j(-6), sondage: true),
        ]
        vieScolaire = VieScolaire(
            absences: [
                Absence(
                    debut: "\(j(-6))T08:00", fin: "\(j(-6))T12:00", justifiee: true, heures: "4", jours: 0,
                    motifs: ["Maladie"])
            ],
            retards: [Retard(date: "\(j(-3))T08:05", minutes: 5, justifie: false, motifs: ["Transport"])])
        amis = [
            Ami(id: "demo-lea", libelle: "Léa", url: "", notes: true, cree: "", maj: "", code: "482913"),
            Ami(id: "demo-tom", libelle: "Tom", url: "", notes: false, cree: "", maj: "", code: "715204"),
        ]
        amisCours = [
            AmiEmploi(
                id: "demo-lea", libelle: "Léa", eleve: "Léa", erreur: "",
                cours: [
                    c("Maths", 0, "09:00", "11:00", "A04", "M. Petit", classe: "2nde B"),
                    c("SVT", 0, "14:00", "16:00", "Labo", "Mme Roux", classe: "2nde B"),
                ]),
            AmiEmploi(
                id: "demo-tom", libelle: "Tom", eleve: "Tom", erreur: "",
                cours: [
                    c("Français", 0, "10:00", "12:00", "D02", "M. Blanc", classe: "2nde A"),
                    c("Anglais", 0, "15:00", "16:00", "B12", "Mme Durand", classe: "2nde A"),
                ]),
        ]
        classement = Classement(
            matieres: [
                ClassementMatiere(
                    matiere: "Anglais",
                    rangs: [
                        RangLigne(nom: "Léa", moyenne: 16.5, moi: false),
                        RangLigne(nom: "Démo", moyenne: 15, moi: true),
                        RangLigne(nom: "Tom", moyenne: 11, moi: false),
                    ]),
                ClassementMatiere(
                    matiere: "Maths",
                    rangs: [
                        RangLigne(nom: "Léa", moyenne: 17, moi: false),
                        RangLigne(nom: "Démo", moyenne: 13.5, moi: true),
                        RangLigne(nom: "Tom", moyenne: 9.5, moi: false),
                    ]),
            ], ignores: [])
    }
}
