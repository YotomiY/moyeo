import Foundation

// Miroir de moyeo/models.py. Les clés JSON sont celles de l'API.

public struct Periode: Codable, Equatable, Sendable {
    public var nom: String
    public var debut: String
    public var fin: String
}

public struct PeriodeItem: Codable, Equatable, Sendable {
    public var nom: String
    public var debut: String
    public var fin: String
    public var courante: Bool
}

public struct PeriodesReponse: Codable, Sendable {
    public var periodes: [PeriodeItem]
}

public struct Note: Codable, Hashable, Sendable {
    public var id: String?
    public var matiere: String
    public var note: Double?
    public var sur: Double?
    public var coef: Double?
    public var date: String
    public var bonus: Bool
    public var classe: Double?
    public var commentaire: String

    public init(
        id: String? = nil, matiere: String, note: Double?, sur: Double? = 20, coef: Double? = 1,
        date: String = "", bonus: Bool = false, classe: Double? = nil, commentaire: String = ""
    ) {
        self.id = id
        self.matiere = matiere
        self.note = note
        self.sur = sur
        self.coef = coef
        self.date = date
        self.bonus = bonus
        self.classe = classe
        self.commentaire = commentaire
    }
}

public struct NotesReponse: Codable, Sendable {
    public var periode: Periode?
    public var notes: [Note]
}

public struct Fichier: Codable, Hashable, Sendable {
    public var nom: String
    public var url: String

    /// Fichier déposé dans PRONOTE, à télécharger, et non lien vers un site.
    public var depose: Bool { url.contains("/FichiersExternes/") }

    /// Adresse à ouvrir dans le navigateur. Un fichier déposé n'est jamais demandé
    /// en clair ; un lien de professeur sans « https:// » reste utilisable.
    public var lien: URL? {
        let u = url.trimmingCharacters(in: .whitespacesAndNewlines)
        let bas = u.lowercased()
        if bas.hasPrefix("https:") || (bas.hasPrefix("http:") && !depose) { return URL(string: u) }
        return bas.hasPrefix("www.") ? URL(string: "https://" + u) : nil
    }

    public init(nom: String, url: String) {
        self.nom = nom
        self.url = url
    }
}

public struct Devoir: Codable, Hashable, Sendable {
    public var matiere: String
    public var texte: String
    public var date: String
    public var fait: Bool
    public var fichiers: [Fichier]
    /// Seulement pour une tâche ajoutée sur l'iPhone.
    public var controle: Bool?
    public var tache: String?

    public init(matiere: String, texte: String, date: String, fait: Bool = false, fichiers: [Fichier] = []) {
        self.matiere = matiere
        self.texte = texte
        self.date = date
        self.fait = fait
        self.fichiers = fichiers
    }

    /// Clé partagée avec le web dans `/etat/devoirs` : ne pas en changer le format.
    public var cle: String { tache.map { "tache-" + $0 } ?? "\(matiere)\(date)\(texte)" }
}

/// Un cours, le sien ou celui d'un ami. `classe` et `absent` n'existent que
/// dans les emplois du temps partagés.
public struct Cours: Codable, Hashable, Sendable {
    public var matiere: String
    public var debut: String
    public var fin: String
    public var salle: String
    public var annule: Bool
    public var controle: Bool
    public var prof: String
    public var classe: String?
    public var absent: Bool?

    public init(
        matiere: String, debut: String, fin: String, salle: String = "", annule: Bool = false,
        controle: Bool = false, prof: String = "", classe: String? = nil, absent: Bool? = nil
    ) {
        self.matiere = matiere
        self.debut = debut
        self.fin = fin
        self.salle = salle
        self.annule = annule
        self.controle = controle
        self.prof = prof
        self.classe = classe
        self.absent = absent
    }

    public var jour: String { String(debut.prefix(10)) }
}

public struct Absence: Codable, Hashable, Sendable {
    public var debut: String
    public var fin: String
    public var justifiee: Bool
    public var heures: String
    public var jours: Int
    public var motifs: [String]
}

public struct Retard: Codable, Hashable, Sendable {
    public var date: String
    public var minutes: Int
    public var justifie: Bool
    public var motifs: [String]
}

public struct Punition: Codable, Hashable, Sendable {
    public var date: String
    public var motifs: [String]
    public var fait: Bool
}

public struct VieScolaire: Codable, Sendable {
    public var absences: [Absence]
    public var retards: [Retard]
    public var punitions: [Punition]

    public init(absences: [Absence] = [], retards: [Retard] = [], punitions: [Punition] = []) {
        self.absences = absences
        self.retards = retards
        self.punitions = punitions
    }
}

/// Un repas de la cantine. Seulement en connexion directe à PRONOTE.
public struct Repas: Codable, Hashable, Identifiable, Sendable {
    public var date: String
    public var soir: Bool
    /// Entrées, plats, accompagnements… dans l'ordre du repas.
    public var plats: [[String]]
    public var id: String { "\(date)-\(soir)" }

    public init(date: String, soir: Bool = false, plats: [[String]]) {
        self.date = date
        self.soir = soir
        self.plats = plats
    }
}

/// Une information de l'établissement. Seulement en connexion directe à PRONOTE.
public struct Information: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var titre: String
    public var auteur: String
    public var date: String
    public var lue: Bool
    public var sondage: Bool

    public init(
        id: String, titre: String, auteur: String, date: String, lue: Bool = true, sondage: Bool = false
    ) {
        self.id = id
        self.titre = titre
        self.auteur = auteur
        self.date = date
        self.lue = lue
        self.sondage = sondage
    }
}

public struct SessionReponse: Codable, Sendable {
    public var eleve: String
    public var expire_dans: Int
}

public enum ModeAmis: String, Codable, CaseIterable, Sendable {
    case seul, parallele, clic
}

public struct Prefs: Codable, Equatable, Sendable {
    public var objectif: Double
    public var modeAmis: ModeAmis
    /// Lu par le serveur ; conservé tel quel pour ne pas l'effacer en écrivant.
    public var liensReciproques: Bool?

    public init(objectif: Double = 14, modeAmis: ModeAmis = .clic) {
        self.objectif = objectif
        self.modeAmis = modeAmis
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let brut = (try? c.decodeIfPresent(Double.self, forKey: .objectif)) ?? nil
        objectif = brut.map { $0 > 0 ? $0 : 14 } ?? 14
        modeAmis = ((try? c.decodeIfPresent(ModeAmis.self, forKey: .modeAmis)) ?? nil) ?? .clic
        liensReciproques = (try? c.decodeIfPresent(Bool.self, forKey: .liensReciproques)) ?? nil
    }
}

public struct EtatReponse: Codable, Sendable {
    public var prefs: Prefs
    public var devoirs_faits: [String: Bool]
    public var abonnes: Int
    public var veille: Bool
}

public struct NotesRevelees: Codable, Sendable {
    public var signatures: [String]
    public init(signatures: [String]) { self.signatures = signatures }
}

public struct Formation: Codable, Hashable, Sendable {
    public var formation: String
    public var etablissement: String
    public var ville: String
    public var taux_acces: Double?
    public var mention_bien: Double?
    public var mention_tres_bien: Double?
    public var session: String
}

/// `POST /partages` renvoie aussi un jeton, inutile ici : le code suffit.
public struct Partage: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var libelle: String
    public var expire: String
    public var cree: String
    public var revoque: Bool
    public var notes: Bool
    public var code: String
}

public struct Ami: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var libelle: String
    public var url: String
    public var notes: Bool
    public var cree: String
    public var maj: String
    public var code: String
}

public struct AmiEmploi: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var libelle: String
    public var eleve: String
    public var erreur: String
    public var cours: [Cours]

    public var nom: String {
        if !libelle.isEmpty { return libelle }
        return eleve.isEmpty ? "Ami" : eleve
    }
}

public struct AmisEmplois: Codable, Sendable {
    public var amis: [AmiEmploi]
}

public struct RangLigne: Codable, Hashable, Sendable {
    public var nom: String
    public var moyenne: Double?
    public var moi: Bool
}

public struct ClassementMatiere: Codable, Hashable, Sendable {
    public var matiere: String
    public var rangs: [RangLigne]
}

public struct Classement: Codable, Sendable {
    public var matieres: [ClassementMatiere]
    public var ignores: [String]
}

public struct AdminSession: Codable, Sendable {
    public var connecte: Bool
}

public struct AdminCompte: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var eleve: String
    public var identifiant: String
    public var hote: String
    public var cree: String
    public var maj: String
    public var veille: Bool
    public var partages: Int
    public var amis: Int
    public var abonnes: Int
    public var erreur: String
    public var erreur_le: String
}

public struct AdminReponse: Codable, Sendable {
    public var total: Int
    public var partages: Int
    public var amis: Int
    public var abonnes: Int
    public var comptes: [AdminCompte]
}

public struct Sante: Codable, Sendable {
    public var ok: Bool
    public var version: String
}
