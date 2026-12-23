import MoyeoCore

/// Jours de devoirs demandés d'avance : de quoi voir la rentrée pendant les
/// vacances. PRONOTE les donne en une requête ; le serveur accepte 62 jours.
let horizonDevoirs = 60

/// Où lire les données scolaires : PRONOTE en direct si l'iPhone a les
/// identifiants, sinon le serveur Moyeo.
struct Source: Sendable {
    let pronote: ClientPronote?
    let serveur: ClientAPI?

    func lire<T: Sendable>(_ action: @Sendable (any SourceScolaire) async throws -> T) async throws -> T {
        guard let pronote else {
            guard let serveur else { throw ErreurAPI("Aucune source de données.", statut: 401) }
            return try await action(serveur)
        }
        if Stockage.pronoteRefuse { throw ErreurAPI.refusee }
        do { return try await action(pronote) } catch let erreur as ErreurAPI {
            if erreur.sessionExpiree || erreur.pinRequis { Stockage.pronoteRefuse = true }
            // Si PRONOTE a changé, le serveur a peut-être déjà été mis à jour.
            guard erreur.protocole, let serveur else { throw erreur }
            do { return try await action(serveur) } catch { throw erreur }
        }
    }
}
