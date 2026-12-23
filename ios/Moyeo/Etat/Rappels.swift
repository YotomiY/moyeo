import MoyeoCore
import UserNotifications

/// Rappel du soir, programmé d'avance sur l'iPhone : il arrive à l'heure, même
/// si iOS ne réveille pas l'application.
enum Rappels {
    static let heures = [17, 18, 19, 20, 21]

    static func programmer(_ cache: Cache) async {
        let centre = UNUserNotificationCenter.current()
        let base = Jour.aujourdhui()
        // Le lendemain de chacun des 7 prochains soirs.
        let jours = (1...7).map { Jour.ajouter(base, $0) }
        centre.removePendingNotificationRequests(withIdentifiers: (0...14).map { "rappel-" + Jour.ajouter(base, $0) })
        guard Stockage.rappelActif else { return }
        for jour in jours {
            guard let alerte = rappel(pour: jour, devoirs: cache.devoirs, faits: cache.faits, cours: cache.cours),
                let veille = Jour.date(Jour.ajouter(jour, -1))
            else { continue }
            var date = Calendar.current.dateComponents([.year, .month, .day], from: veille)
            date.hour = Stockage.rappelHeure
            guard let quand = Calendar.current.date(from: date), quand > Date() else { continue }
            let contenu = UNMutableNotificationContent()
            contenu.title = alerte.titre
            contenu.body = alerte.corps
            contenu.sound = .default
            contenu.userInfo = ["onglet": "devoirs"]
            try? await centre.add(
                UNNotificationRequest(
                    identifier: alerte.id, content: contenu,
                    trigger: UNCalendarNotificationTrigger(dateMatching: date, repeats: false)))
        }
    }

    static func annuler() { UNUserNotificationCenter.current().removeAllPendingNotificationRequests() }
}
