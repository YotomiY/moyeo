import AppIntents
import MoyeoCore

// « Dis Siri » et l'application Raccourcis. Lit les dernières données gardées
// sur l'iPhone : aucune connexion, donc une réponse immédiate.

private func cacheLu() throws -> Cache {
    guard let cache = Stockage.lireCache() else { throw ErreurRaccourci() }
    return cache
}

private struct ErreurRaccourci: Error, CustomLocalizedStringResourceConvertible {
    var localizedStringResource: LocalizedStringResource { "Ouvre Moyeo et connecte-toi d'abord." }
}

struct ProchainCoursIntent: AppIntent {
    static let title: LocalizedStringResource = "Prochain cours"
    static let description = IntentDescription("Indique ton prochain cours et sa salle.")
    static let authenticationPolicy = IntentAuthenticationPolicy.requiresAuthentication

    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let cache = try cacheLu()
        let c = Calendar.current.dateComponents([.hour, .minute], from: Date())
        let texte = phraseProchainCours(
            cache.cours, jour: Jour.aujourdhui(), maintenant: (c.hour ?? 0) * 60 + (c.minute ?? 0))
        return .result(value: texte, dialog: "\(texte)")
    }
}

struct DevoirsDemainIntent: AppIntent {
    static let title: LocalizedStringResource = "Devoirs pour demain"
    static let description = IntentDescription("Résume les devoirs et contrôles de demain.")
    static let authenticationPolicy = IntentAuthenticationPolicy.requiresAuthentication

    func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog {
        let cache = try cacheLu()
        let demain = Jour.ajouter(Jour.aujourdhui(), 1)
        let texte = rappel(pour: demain, devoirs: cache.devoirs + Stockage.lireCarnet(cache.eleve).taches.map(\.devoir), faits: cache.faits, cours: cache.cours)?.corps
            ?? "Rien à rendre pour demain."
        return .result(value: texte, dialog: "\(texte)")
    }
}

struct RaccourcisMoyeo: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: ProchainCoursIntent(),
            phrases: ["Prochain cours avec \(.applicationName)", "Mon prochain cours dans \(.applicationName)"],
            shortTitle: "Prochain cours", systemImageName: "calendar")
        AppShortcut(
            intent: DevoirsDemainIntent(),
            phrases: ["Devoirs pour demain avec \(.applicationName)", "Mes devoirs dans \(.applicationName)"],
            shortTitle: "Devoirs pour demain", systemImageName: "checkmark.circle")
    }
}
