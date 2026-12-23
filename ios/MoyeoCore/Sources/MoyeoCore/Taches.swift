import Foundation

/// Devoir ou contrôle ajouté par l'élève. Il reste sur l'iPhone : rien n'est
/// envoyé à PRONOTE ni au serveur.
public struct Tache: Codable, Hashable, Identifiable, Sendable {
    public var id: String
    public var matiere: String
    public var texte: String
    public var date: String
    public var controle: Bool
    public var fait: Bool

    public init(
        id: String = UUID().uuidString, matiere: String, texte: String, date: String, controle: Bool = false, fait: Bool = false
    ) {
        self.id = id
        self.matiere = matiere
        self.texte = texte
        self.date = date
        self.controle = controle
        self.fait = fait
    }

    /// Affichée, triée et rappelée comme un devoir de PRONOTE.
    public var devoir: Devoir {
        var d = Devoir(matiere: matiere, texte: texte, date: date, fait: fait)
        d.controle = controle
        d.tache = id
        return d
    }

    /// À venir, ou en retard de moins d'une semaine et pas encore faite.
    public func actuelle(_ base: String) -> Bool { date >= base || (!fait && date >= Jour.ajouter(base, -7)) }
}
