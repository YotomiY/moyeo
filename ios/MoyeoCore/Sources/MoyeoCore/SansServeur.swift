import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

// Ce que l'iPhone fait seul, sans passer par le serveur Moyeo.

/// Export des notes affichées, au même format que `/notes.csv`.
public func csvNotes(_ notes: [Note]) -> Data {
    func champ(_ texte: String) -> String {
        guard texte.contains(where: { ";\"\n\r".contains($0) || $0 == "\r\n" }) else { return texte }
        return "\"" + texte.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
    func court(_ v: Double?) -> String {
        v.map { String(format: "%g", $0).replacingOccurrences(of: ".", with: ",") } ?? ""
    }
    var lignes = [["Matiere", "Note", "Sur", "Sur 20", "Coefficient", "Date", "Moyenne classe", "Commentaire"]]
    for n in notes {
        let ramenee = sur20(n).map { String(format: "%.2f", $0).replacingOccurrences(of: ".", with: ",") } ?? ""
        let sur = (n.sur ?? 0) == 0 ? 20 : n.sur
        lignes.append([n.matiere, court(n.note), court(sur), ramenee, court(n.coef), n.date, court(n.classe), n.commentaire])
    }
    let texte = lignes.map { $0.map(champ).joined(separator: ";") + "\r\n" }.joined()
    return Data(("\u{FEFF}" + texte).utf8)
}

/// Recherche dans les données ouvertes de Parcoursup, comme moyeo/orientation.py.
public enum Parcoursup {
    static let base =
        "https://data.enseignementsup-recherche.gouv.fr/api/explore/v2.1/catalog/datasets/fr-esr-parcoursup/records"

    static func adresse(_ requete: String) -> URL? {
        let terme = requete.replacingOccurrences(of: "\\", with: " ").replacingOccurrences(of: "\"", with: " ")
            .trimmingCharacters(in: .whitespaces)
        guard terme.count >= 2, var c = URLComponents(string: base) else { return nil }
        c.queryItems = [
            URLQueryItem(name: "limit", value: "15"),
            URLQueryItem(name: "where", value: "search(*,\"\(terme)\")"),
            URLQueryItem(
                name: "select",
                value: "lib_for_voe_ins,g_ea_lib_vx,ville_etab,taux_acces_ens,pct_b,pct_tb,session"),
        ]
        // « + » se lirait comme une espace.
        c.percentEncodedQuery = c.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        return c.url
    }

    static func lire(_ donnees: Data) throws -> [Formation] {
        guard let racine = try JSONSerialization.jsonObject(with: donnees) as? [String: Any],
            let resultats = racine["results"] as? [[String: Any]]
        else { throw ErreurParcoursup() }
        return resultats.map { r in
            func texte(_ cle: String) -> String {
                if let s = r[cle] as? String { return s }
                return (r[cle] as? NSNumber)?.stringValue ?? ""
            }
            func valeur(_ cle: String) -> Double? {
                (r[cle] as? NSNumber)?.doubleValue ?? (r[cle] as? String).flatMap(Double.init)
            }
            return Formation(
                formation: texte("lib_for_voe_ins"), etablissement: texte("g_ea_lib_vx"), ville: texte("ville_etab"),
                taux_acces: valeur("taux_acces_ens"), mention_bien: valeur("pct_b"),
                mention_tres_bien: valeur("pct_tb"), session: texte("session"))
        }
    }

    public static func chercher(_ requete: String) async throws -> [Formation] {
        guard let url = adresse(requete) else { return [] }
        // Aucun cookie : cette recherche ne doit rien révéler du compte.
        let session = URLSession(configuration: .ephemeral)
        defer { session.finishTasksAndInvalidate() }
        do {
            let (donnees, reponse) = try await session.data(for: URLRequest(url: url, timeoutInterval: 15))
            guard (reponse as? HTTPURLResponse)?.statusCode == 200 else { throw ErreurParcoursup() }
            return try lire(donnees)
        } catch let erreur as URLError where erreur.code == .cancelled {
            throw CancellationError()
        } catch { throw ErreurParcoursup() }
    }
}

public struct ErreurParcoursup: LocalizedError {
    public var errorDescription: String? { "Le service Parcoursup ne répond pas." }
}
