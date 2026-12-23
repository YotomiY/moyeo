import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

extension ErreurAPI {
    public static let inattendue = ErreurAPI("Réponse inattendue de PRONOTE. Une mise à jour a pu changer son fonctionnement.", statut: 502)
    public static let refusee = ErreurAPI("Identifiants refusés par PRONOTE.", statut: 401)
}

/// Une session PRONOTE ouverte. N'est utilisée que par `ClientPronote`, une
/// requête à la fois : c'est ce qui rend `@unchecked Sendable` correct.
final class Connexion: @unchecked Sendable {
    struct PeriodePronote {
        let id: String
        let nom: String
        let debut: Moment
        let fin: Moment
    }

    let racine: String
    let numeroSession: String
    private let espace: Int
    private let chiffre: Bool
    private let compresse: Bool
    private let reseau: URLSession
    private(set) var chiffrement = Chiffrement()
    private var numero = 1
    private var onglets: Set<Int> = []

    private(set) var navigateur: String?
    private(set) var eleve = ""
    private(set) var ressource: [String: Any] = [:]
    private(set) var periodes: [PeriodePronote] = []
    private(set) var periodeCourante: PeriodePronote?
    private(set) var heuresDebut: [[String: Any]] = []
    private(set) var heuresFin: [[String: Any]] = []
    private(set) var conges: [Conge] = []
    private var premierLundi = ""

    private init(racine: String, attributs: [String: String], reseau: URLSession) throws {
        guard let h = attributs["h"], Int(h) != nil, let a = attributs["a"].flatMap(Int.init) else { throw ErreurAPI.inattendue }
        self.racine = racine
        self.reseau = reseau
        numeroSession = h
        espace = a
        chiffre = attributs["CrA"] == "true"
        compresse = attributs["CoA"] == "true"
    }

    deinit { reseau.finishTasksAndInvalidate() }

    func semaine(_ jour: String) -> Int { max(1, 1 + Jour.ecart(de: premierLundi, a: jour) / 7) }

    // MARK: Ouverture

    static func ouvrir(page: URL, identifiants: IdentifiantsPronote, pin: String?) async throws -> Connexion {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 20
        // Même en-tête que pronotepy, dont on sait que PRONOTE l'accepte.
        configuration.httpAdditionalHeaders = [
            "User-Agent": "Mozilla/5.0 (X11; Ubuntu; Linux x86_64; rv:73.0) Gecko/20100101 Firefox/73.0"
        ]
        let reseau = URLSession(configuration: configuration)
        let attributs = try await chargerPage(page, reseau)
        let texte = page.absoluteString.split(separator: "?", omittingEmptySubsequences: false)[0]
        let racine = String(texte[..<texte.lastIndex(of: "/")!])
        let c = try Connexion(racine: racine, attributs: attributs, reseau: reseau)
        try await c.initialiser(http: attributs["http"] == "true", navigateur: identifiants.navigateur)
        try await c.identifier(identifiants, pin: pin)
        return c
    }

    private static func chargerPage(_ page: URL, _ reseau: URLSession) async throws -> [String: String] {
        var html = try await telecharger(page, reseau)
        if let a = attributs(html) { return a }
        // Contourne la redirection vers l'ENT quand l'établissement l'autorise.
        if var c = URLComponents(url: page, resolvingAgainstBaseURL: false) {
            c.query = "login=true"
            if let directe = c.url, directe != page {
                html = try await telecharger(directe, reseau)
                if let a = attributs(html) { return a }
            }
        }
        if html.range(of: "adresse IP", options: .caseInsensitive) != nil {
            throw ErreurAPI("PRONOTE a suspendu ton adresse IP pour un moment. Réessaie plus tard.", statut: 503)
        }
        throw ErreurAPI(
            "Cette adresse n'ouvre pas la page de connexion de PRONOTE. Si ton établissement passe par un ENT, la connexion directe n'est pas possible.",
            statut: 404)
    }

    private static func telecharger(_ url: URL, _ reseau: URLSession) async throws -> String {
        let (donnees, reponse) = try await joindre(URLRequest(url: url), reseau)
        guard reponse.statusCode < 500 else { throw ErreurAPI("PRONOTE est indisponible (\(reponse.statusCode)).", statut: 503) }
        return String(decoding: donnees, as: UTF8.self)
    }

    /// Paramètres passés à `Start({…})` dans la page.
    static func attributs(_ html: String) -> [String: String]? {
        guard let debut = html.range(of: #"Start ?\(\{"#, options: .regularExpression),
            let fin = html.range(of: "})", range: debut.upperBound..<html.endIndex)
        else { return nil }
        var sortie: [String: String] = [:]
        let bords = CharacterSet(charactersIn: " '\"\n\r\t")
        for paire in html[debut.upperBound..<fin.lowerBound].split(separator: ",") {
            let p = paire.split(separator: ":", maxSplits: 1)
            if p.count == 2 { sortie[p[0].trimmingCharacters(in: bords)] = p[1].trimmingCharacters(in: bords) }
        }
        return sortie["h"] == nil ? nil : sortie
    }

    private func initialiser(http: Bool, navigateur: String?) async throws {
        let ivTemporaire = Chiffrement.aleatoire(16)
        guard let envoye = http ? Chiffrement.rsa(ivTemporaire) : ivTemporaire else { throw ErreurAPI.inattendue }
        // La réponse est déjà chiffrée avec le nouveau vecteur.
        let r = try await poster(
            "FonctionParametres",
            ["data": ["Uuid": envoye.base64EncodedString(), "identifiantNav": navigateur ?? NSNull()] as [String: Any]],
            nouvelIV: Chiffrement.md5(ivTemporaire))
        guard let general = r["General"] as? [String: Any],
            let lundi = Moment(texte(chemin(general, "PremierLundi", "V")))
        else { throw ErreurAPI.inattendue }
        premierLundi = lundi.jour
        self.navigateur = navigateur ?? texte(r["identifiantNav"])
        heuresDebut = liste(general["ListeHeures"])
        heuresFin = liste(general["ListeHeuresFin"])
        conges = liste(general["listeJoursFeries"]).compactMap { d in
            guard let debut = Moment(texte(chemin(d, "dateDebut", "V")))?.jour else { return nil }
            return Conge(
                nom: (texte(d["L"]) ?? "").trimmingCharacters(in: .whitespacesAndNewlines), debut: debut,
                fin: max(debut, Moment(texte(chemin(d, "dateFin", "V")))?.jour ?? debut))
        }
        periodes = liste(general["ListePeriodes"]).compactMap { p in
            guard let id = texte(p["N"]), let nom = texte(p["L"]), let debut = Moment(texte(chemin(p, "dateDebut", "V"))),
                let fin = Moment(texte(chemin(p, "dateFin", "V")))
            else { return nil }
            return PeriodePronote(id: id, nom: nom, debut: debut, fin: fin)
        }
    }

    private func identifier(_ i: IdentifiantsPronote, pin: String?) async throws {
        let r = try await appeler(
            "Identification",
            [
                "genreConnexion": 0, "genreEspace": espace, "identifiant": i.identifiant, "pourENT": false,
                "enConnexionAuto": false, "demandeConnexionAuto": false, "demandeConnexionAppliMobile": false,
                "demandeConnexionAppliMobileJeton": false, "enConnexionAppliMobile": false, "uuidAppliMobile": "",
                "loginTokenSAV": "",
            ])
        guard let defi = texte(r["challenge"]) else { throw ErreurAPI.inattendue }
        let identifiant = vrai(r["modeCompLog"]) ? i.identifiant.lowercased() : i.identifiant
        let mdp = vrai(r["modeCompMdp"]) ? i.mdp.lowercased() : i.mdp
        let condense = Chiffrement.sha256Hexa((texte(r["alea"]) ?? "") + mdp)
        var preuve = chiffrement
        preuve.cle = Chiffrement.md5(Data((identifiant + condense).utf8))

        let a = try await appeler(
            "Authentification",
            ["connexion": 0, "challenge": preuve.chiffrer(Data(defi.utf8)).hexa, "espace": espace])
        guard let cle = texte(a["cle"]) else { throw ErreurAPI.refusee }
        guard let brut = Data(hexa: cle).flatMap(preuve.dechiffrer) else { throw ErreurAPI.inattendue }
        chiffrement.cle = Chiffrement.md5(Data(String(decoding: brut, as: UTF8.self).split(separator: ",").compactMap { UInt8($0) }))

        if let v = texte(chemin(a, "actionsDoubleAuth", "V")),
            let actions = try? JSONSerialization.jsonObject(with: Data(v.utf8)) as? [Int], !actions.isEmpty {
            try await doubleAuthentification(actions, pin: pin)
        }

        let u = try await appeler("ParametresUtilisateur")
        guard let ressource = u["ressource"] as? [String: Any] else { throw ErreurAPI.inattendue }
        self.ressource = ressource
        let nom = prenom(texte(ressource["L"]) ?? "")
        eleve = nom.isEmpty ? i.identifiant : nom
        onglets = Self.numeros(u["listeOnglets"])
        let parOnglet = liste(ressource["listeOngletsPourPeriodes"])
        let choisi = parOnglet.first { entier($0["G"]) == 198 } ?? parOnglet.first
        let courante = texte(chemin(choisi ?? [:], "periodeParDefaut", "V", "N"))
        let maintenant = Jour.aujourdhui()
        periodeCourante = periodes.first { $0.id == courante }
            ?? periodes.first { ($0.debut.jour...max($0.debut.jour, $0.fin.jour)).contains(maintenant) }
    }

    private func doubleAuthentification(_ actions: [Int], pin: String?) async throws {
        var chiffree: String?
        if actions.contains(3) {
            guard let pin, !pin.isEmpty else {
                throw ErreurAPI("PRONOTE demande le code PIN de ton compte.", statut: 428)
            }
            let code = chiffrement.chiffrer(Data(pin.utf8)).hexa
            let r = try await appeler("SecurisationCompteDoubleAuth", ["action": 0, "codePin": code])
            guard vrai(r["result"]) else { throw ErreurAPI("Code PIN refusé par PRONOTE.", statut: 428) }
            chiffree = code
        }
        if actions.contains(3) || actions.contains(5) {
            var data: [String: Any] = ["action": 3, "avecIdentification": true, "strIdentification": "Moyeo (iPhone)"]
            data["codePin"] = chiffree
            _ = try await appeler("SecurisationCompteDoubleAuth", data)
        }
    }

    private static func numeros(_ brut: Any?) -> Set<Int> {
        if let l = brut as? [Any] { return l.reduce(into: []) { $0.formUnion(numeros($1)) } }
        if let d = brut as? [String: Any] { return numeros(Array(d.values)) }
        return entier(brut).map { [$0] } ?? []
    }

    // MARK: Échanges

    func appeler(_ fonction: String, onglet: Int? = nil, _ data: [String: Any] = [:]) async throws -> [String: Any] {
        var requete: [String: Any] = [:]
        if let onglet {
            guard onglets.contains(onglet) else {
                throw ErreurAPI("Ton établissement n'a pas ouvert cette rubrique dans PRONOTE.", statut: 403)
            }
            requete["Signature"] = ["onglet": onglet]
        }
        if !data.isEmpty { requete["data"] = data }
        return try await poster(fonction, requete)
    }

    /// Fichier déposé par un professeur.
    func fichier(_ adresse: String) async throws -> Data {
        let absent = ErreurAPI("Ce fichier n'est plus disponible dans PRONOTE.", statut: 404)
        guard adresse.hasPrefix(racine + "/FichiersExternes/"), let url = URL(string: adresse) else { throw absent }
        let (donnees, reponse) = try await Self.joindre(URLRequest(url: url, timeoutInterval: 60), reseau)
        // Une session expirée renvoie une page HTML à la place du fichier.
        let page = (reponse.value(forHTTPHeaderField: "Content-Type") ?? "").lowercased().hasPrefix("text/html")
        guard reponse.statusCode == 200, !page || url.pathExtension.lowercased().hasPrefix("htm") else { throw absent }
        return donnees
    }

    private func poster(_ fonction: String, _ requete: [String: Any], nouvelIV: Data? = nil) async throws -> [String: Any] {
        let ordre = chiffrement.chiffrer(Data(String(numero).utf8)).hexa
        let corps: [String: Any] = [
            "session": Int(numeroSession)!, "no": ordre, "id": fonction, "dataSec": try fermer(requete),
        ]
        guard let url = URL(string: "\(racine)/appelfonction/\(espace)/\(numeroSession)/\(ordre)") else { throw ErreurAPI.inattendue }
        var r = URLRequest(url: url)
        r.httpMethod = "POST"
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        r.httpBody = try JSONSerialization.data(withJSONObject: corps, options: .withoutEscapingSlashes)
        let (donnees, reponse) = try await Self.joindre(r, reseau)
        numero += 2
        guard (200..<400).contains(reponse.statusCode),
            let racineJSON = try? JSONSerialization.jsonObject(with: donnees) as? [String: Any]
        else { throw ErreurAPI.inattendue }
        if let erreur = racineJSON["Erreur"] as? [String: Any] {
            switch entier(erreur["G"]) {
            case 10, 22: throw ErreurAPI("PRONOTE a fermé la session.", statut: 502)
            case 25: throw ErreurAPI("Trop de connexions à PRONOTE. Réessaie dans quelques minutes.", statut: 503)
            default: throw ErreurAPI("PRONOTE : \(texte(erreur["Titre"]) ?? "erreur inconnue")", statut: 502)
            }
        }
        if let nouvelIV { chiffrement.iv = nouvelIV }
        guard let contenu = ouvrir(racineJSON["dataSec"]) else { throw ErreurAPI.inattendue }
        return contenu["data"] as? [String: Any] ?? [:]
    }

    private func fermer(_ requete: [String: Any]) throws -> Any {
        guard chiffre || compresse else { return requete }
        var brut = try JSONSerialization.data(withJSONObject: requete, options: .withoutEscapingSlashes)
        if compresse {
            // PRONOTE compresse l'écriture hexadécimale, pas le JSON lui-même.
            guard let c = Deflate.compresser(Data(brut.hexa.utf8)) else { throw ErreurAPI.inattendue }
            brut = c
        }
        if chiffre { brut = chiffrement.chiffrer(brut) }
        return brut.hexa.uppercased()
    }

    private func ouvrir(_ recu: Any?) -> [String: Any]? {
        if let clair = recu as? [String: Any] { return clair }
        guard var brut = (recu as? String).flatMap(Data.init(hexa:)) else { return nil }
        if chiffre {
            guard let clair = chiffrement.dechiffrer(brut) else { return nil }
            brut = clair
        }
        if compresse {
            guard let clair = Deflate.decompresser(brut) else { return nil }
            brut = clair
        }
        return (try? JSONSerialization.jsonObject(with: brut)) as? [String: Any]
    }

    private static func joindre(_ requete: URLRequest, _ reseau: URLSession) async throws -> (Data, HTTPURLResponse) {
        do {
            let (d, r) = try await reseau.data(for: requete)
            guard let http = r as? HTTPURLResponse else { throw ErreurAPI.inattendue }
            return (d, http)
        } catch let erreur as URLError {
            if erreur.code == .cancelled { throw CancellationError() }
            throw ErreurAPI("PRONOTE est injoignable. Vérifie ta connexion.", statut: 0)
        }
    }
}
