import BackgroundTasks
import MoyeoCore
import UIKit
import UserNotifications

/// Actualisation en arrière-plan : iOS réveille l'application de temps en
/// temps, elle interroge PRONOTE ou le serveur et prévient l'élève s'il y a du nouveau.
enum Veille {
    /// Lu dans Info.plist : Sideloadly et AltStore changent l'identifiant de
    /// l'application en la signant, mais pas cette liste.
    static let identifiant =
        (Bundle.main.object(forInfoDictionaryKey: "BGTaskSchedulerPermittedIdentifiers") as? [String])?.first
        ?? "com.yotomiy.moyeo.rafraichir"

    static func planifier() {
        let demande = BGAppRefreshTaskRequest(identifier: identifiant)
        demande.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
        try? BGTaskScheduler.shared.submit(demande)
    }

    static func annuler() { BGTaskScheduler.shared.cancel(taskRequestWithIdentifier: identifiant) }

    static func executer() async {
        let pronote = Trousseau.lire().flatMap(ClientPronote.init)
        let source = Source(pronote: pronote, serveur: Stockage.serveur.map { ClientAPI(serveur: $0) })
        guard pronote != nil || source.serveur != nil, var cache = Stockage.lireCache() else { return }
        planifier()
        let base = Jour.aujourdhui()
        let fin = Jour.ajouter(base, 14)
        async let n = source.lire { try await $0.notes(periode: "") }
        async let d = source.lire { try await $0.devoirs(base, fin) }
        let demain = Jour.ajouter(base, 1)
        async let c = try? source.lire { try await $0.cours(base, demain) }
        guard let (reponse, devoirs) = try? await (n, d) else { return }
        let proches = await c

        let notesConnues = Set(cache.notes.map(signature))
        let devoirsConnus = Set(cache.devoirs.map(\.cle))
        // La fenêtre de 14 jours avance : un devoir au-delà de la précédente
        // n'est pas forcément nouveau, on ne l'annonce pas.
        let finConnue = cache.finDevoirs ?? base
        let nouvelles = reponse.notes.filter { $0.note != nil && !notesConnues.contains(signature($0)) }
        let ajoutes = devoirs.filter {
            $0.date <= finConnue && !devoirsConnus.contains($0.cle) && !(cache.faits[$0.cle] ?? $0.fait)
        }

        var changes: [Alerte] = []
        if let proches {
            changes = changements(avant: cache.cours, apres: proches, debut: base, fin: demain, base: base)
            cache.cours = cache.cours.filter { $0.jour < base || $0.jour > demain } + proches
        }

        cache.notes = reponse.notes
        cache.periode = reponse.periode
        cache.devoirs = devoirs
        cache.finDevoirs = Jour.ajouter(base, 14)
        // La déconnexion a pu effacer le cache pendant l'appel : ne pas le recréer.
        guard Stockage.lireCache()?.eleve == cache.eleve else { return }
        Stockage.ecrire(cache)
        await Rappels.programmer(cache)

        // La valeur reste cachée : elle se découvre avec la roulette.
        for note in nouvelles.prefix(5) {
            await notifier("Nouvelle note", "\(note.matiere) : nouvelle note", id: "note-\(signature(note))", onglet: "accueil")
        }
        for alerte in changes.prefix(4) {
            await notifier(alerte.titre, alerte.corps, id: alerte.id, onglet: "planning")
        }
        if let premier = ajoutes.first {
            let corps = ajoutes.count == 1
                ? "\(premier.matiere) : \(premier.texte)" : "\(ajoutes.count) devoirs ajoutés sur PRONOTE"
            await notifier("Nouveau devoir", corps, id: "devoirs-\(premier.cle)", onglet: "devoirs")
        }
    }

    static func notifier(_ titre: String, _ corps: String, id: String, onglet: String) async {
        let contenu = UNMutableNotificationContent()
        contenu.title = titre
        contenu.body = corps
        contenu.sound = .default
        contenu.userInfo = ["onglet": onglet]
        try? await UNUserNotificationCenter.current()
            .add(UNNotificationRequest(identifier: id, content: contenu, trigger: nil))
    }
}

final class DelegueApp: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    @MainActor let navigation = Navigation()

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions { [.banner, .sound] }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse
    ) async {
        let onglet = response.notification.request.content.userInfo["onglet"] as? String
        await MainActor.run { navigation.onglet = onglet == "devoirs" ? .devoirs : onglet == "planning" ? .planning : .accueil }
    }
}
