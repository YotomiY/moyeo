import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

public struct ErreurAPI: LocalizedError, Equatable, Sendable {
    public var message: String
    /// Code HTTP, ou 0 si le serveur n'a pas répondu.
    public var statut: Int
    public var errorDescription: String? { message }
    public var sessionExpiree: Bool { statut == 401 }

    public init(_ message: String, statut: Int) {
        self.message = message
        self.statut = statut
    }
}

/// Transforme la saisie de l'élève en adresse de serveur. Sans protocole, une
/// machine du réseau local est jointe en HTTP, tout le reste en HTTPS.
public func adresseServeur(_ saisie: String) -> URL? {
    let brut = saisie.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !brut.isEmpty else { return nil }
    let avecProtocole = brut.contains("://") ? brut : "https://" + brut
    guard var c = URLComponents(string: avecProtocole), let hote = c.host, !hote.isEmpty else { return nil }
    if !brut.contains("://"), estLocal(hote) { c.scheme = "http" }
    c.scheme = c.scheme?.lowercased()
    guard c.scheme == "http" || c.scheme == "https" else { return nil }
    c.path = ""
    c.query = nil
    c.fragment = nil
    c.user = nil
    c.password = nil
    return c.url
}

public func estLocal(_ hote: String) -> Bool {
    let h = hote.lowercased()
    if h.hasSuffix(".local") || !h.contains(".") { return true }
    let o = h.split(separator: ".", omittingEmptySubsequences: false).map { Int($0) }
    guard o.count == 4, let a = o[0], let b = o[1], o[2] != nil, o[3] != nil else { return false }
    return a == 10 || a == 127 || (a == 192 && b == 168) || (a == 172 && (16...31).contains(b))
        || (a == 169 && b == 254)
}

/// Client de `/api/v1`. La session est un cookie HttpOnly posé par le serveur,
/// conservé par `HTTPCookieStorage` entre deux lancements.
public struct ClientAPI: Sendable {
    public let serveur: URL
    private let session: URLSession

    public init(serveur: URL, session: URLSession = .shared) {
        self.serveur = serveur
        self.session = session
    }

    // MARK: Session

    public func sante() async throws -> Sante { try await lire("sante") }
    public func sessionCourante() async throws -> SessionReponse { try await lire("session") }
    public func connexion(url: String, identifiant: String, mdp: String) async throws -> SessionReponse {
        try await envoyer("POST", "session", ["url": url, "identifiant": identifiant, "mdp": mdp])
    }
    public func deconnexion() async throws { try await executer("DELETE", "session") }
    public func supprimerCompte() async throws { try await executer("DELETE", "compte") }

    // MARK: Scolarité

    public func notes(periode: String = "") async throws -> NotesReponse {
        try await lire("notes", periode.isEmpty ? [:] : ["periode": periode])
    }
    public func notesCSV() async throws -> Data { try await requete("GET", "notes.csv") }
    public func periodes() async throws -> PeriodesReponse { try await lire("periodes") }
    public func absences() async throws -> VieScolaire { try await lire("absences") }
    public func devoirs(_ debut: String, _ fin: String) async throws -> [Devoir] {
        try await lire("devoirs", ["debut": debut, "fin": fin])
    }
    public func cours(_ debut: String, _ fin: String) async throws -> [Cours] {
        try await lire("cours", ["debut": debut, "fin": fin])
    }

    // MARK: État de l'élève

    public func etat() async throws -> EtatReponse { try await lire("etat") }
    public func ecrire(_ prefs: Prefs) async throws { try await executer("PUT", "etat/prefs", prefs) }
    public func devoirFait(_ cle: String, _ fait: Bool) async throws {
        struct Corps: Encodable { let cle: String; let fait: Bool }
        try await executer("PUT", "etat/devoirs", Corps(cle: cle, fait: fait))
    }
    public func notesRevelees() async throws -> NotesRevelees { try await lire("notes/revelees") }
    public func reveler(_ signatures: [String]) async throws {
        try await executer("PUT", "notes/revelees", NotesRevelees(signatures: signatures))
    }

    // MARK: Partage et amis

    public func partages() async throws -> [Partage] { try await lire("partages") }
    public func creerPartage(jours: Int, notes: Bool) async throws -> Partage {
        struct Corps: Encodable { let libelle = ""; let jours: Int; let notes: Bool }
        return try await envoyer("POST", "partages", Corps(jours: jours, notes: notes))
    }
    public func revoquerPartage(_ id: String) async throws { try await executer("DELETE", "partages/\(encoder(id))") }
    public func amis() async throws -> [Ami] { try await lire("amis") }
    public func ajouterAmi(code: String, notes: Bool) async throws -> Ami {
        struct Corps: Encodable { let code: String; let notes: Bool }
        return try await envoyer("POST", "amis", Corps(code: code, notes: notes))
    }
    public func modifierAmi(_ id: String, notes: Bool) async throws {
        try await executer("PUT", "amis/\(encoder(id))", ["notes": notes])
    }
    public func supprimerAmi(_ id: String) async throws { try await executer("DELETE", "amis/\(encoder(id))") }
    public func emploisAmis(_ debut: String, _ fin: String) async throws -> [AmiEmploi] {
        let r: AmisEmplois = try await lire("amis/emplois", ["debut": debut, "fin": fin])
        return r.amis
    }
    public func classement(_ debut: String, _ fin: String) async throws -> Classement {
        try await lire("amis/classement", ["debut": debut, "fin": fin])
    }

    public func orientation(_ q: String) async throws -> [Formation] {
        let r: OrientationReponse = try await lire("orientation", ["q": q])
        return r.resultats
    }

    // MARK: Administration

    public func adminSession() async throws -> AdminSession { try await lire("admin/session") }
    public func adminConnexion(_ motdepasse: String) async throws {
        try await executer("POST", "admin/session", ["motdepasse": motdepasse])
    }
    public func adminDeconnexion() async throws { try await executer("DELETE", "admin/session") }
    public func adminComptes() async throws -> AdminReponse { try await lire("admin/comptes") }
    public func adminSupprimer(_ id: String) async throws {
        try await executer("DELETE", "admin/comptes/\(encoder(id))")
    }

    // MARK: Transport

    private func lire<R: Decodable>(_ chemin: String, _ params: [String: String] = [:]) async throws -> R {
        try decoder(await requete("GET", chemin, params))
    }

    private func envoyer<R: Decodable, C: Encodable>(_ methode: String, _ chemin: String, _ corps: C) async throws -> R {
        try decoder(await requete(methode, chemin, corps: JSONEncoder().encode(corps)))
    }

    private func executer(_ methode: String, _ chemin: String) async throws {
        _ = try await requete(methode, chemin)
    }

    private func executer<C: Encodable>(_ methode: String, _ chemin: String, _ corps: C) async throws {
        _ = try await requete(methode, chemin, corps: JSONEncoder().encode(corps))
    }

    private func decoder<R: Decodable>(_ donnees: Data) throws -> R {
        do { return try JSONDecoder().decode(R.self, from: donnees) } catch {
            throw ErreurAPI("Réponse inattendue : cette adresse n'est pas un serveur Moyeo à jour.", statut: -1)
        }
    }

    private func requete(
        _ methode: String, _ chemin: String, _ params: [String: String] = [:], corps: Data? = nil
    ) async throws -> Data {
        var adresse = serveur.absoluteString
        while adresse.hasSuffix("/") { adresse.removeLast() }
        adresse += "/api/v1/" + chemin
        if !params.isEmpty {
            adresse += "?" + params.sorted { $0.key < $1.key }
                .map { "\($0.key)=\(encoder($0.value))" }.joined(separator: "&")
        }
        guard let url = URL(string: adresse) else { throw ErreurAPI("Adresse du serveur invalide", statut: 0) }
        // PRONOTE est parfois lent à la connexion : on laisse du temps au serveur.
        var r = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 45)
        r.httpMethod = methode
        if let corps {
            r.httpBody = corps
            r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        let donnees: Data
        let reponse: URLResponse
        do { (donnees, reponse) = try await session.data(for: r) } catch let e as URLError where e.code == .cancelled {
            throw CancellationError()
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw ErreurAPI("Serveur injoignable", statut: 0)
        }
        let statut = (reponse as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(statut) else {
            throw ErreurAPI(Self.detail(donnees) ?? "Erreur \(statut)", statut: statut)
        }
        return donnees
    }

    /// FastAPI renvoie `detail` sous forme de texte, ou de liste pour une erreur 422.
    static func detail(_ donnees: Data) -> String? {
        guard let objet = try? JSONSerialization.jsonObject(with: donnees) as? [String: Any] else { return nil }
        if let texte = objet["detail"] as? String { return texte }
        return (objet["detail"] as? [[String: Any]])?.first?["msg"] as? String
    }
}

/// `URLComponents` laisse passer « + », que le serveur lirait comme une espace.
func encoder(_ texte: String) -> String {
    let permis = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
    return texte.addingPercentEncoding(withAllowedCharacters: permis) ?? ""
}
