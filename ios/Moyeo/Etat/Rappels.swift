import MoyeoCore
import UserNotifications

/// Rappels programmés d'avance sur l'iPhone : ils arrivent à l'heure, même si
/// iOS ne réveille pas l'application.
enum Rappels {
    static let heures = [17, 18, 19, 20, 21]

    @MainActor private static var enCours: Task<Void, Never>?

    /// L'un après l'autre : deux programmations mêlées laisseraient des doublons.
    @MainActor static func programmer(_ cache: Cache) async {
        let precedente = enCours
        let tache = Task {
            await precedente?.value
            await tout(cache)
        }
        enCours = tache
        await tache.value
    }

    private static func tout(_ cache: Cache) async {
        let carnet = Stockage.lireCarnet(cache.eleve)
        await veilles(cache, carnet)
        await revisions(carnet.plans)
        await Reveil.programmer(cache.cours, carnet.reveil)
    }

    /// Le soir, pour le lendemain de chacun des 7 prochains jours.
    private static func veilles(_ cache: Cache, _ carnet: Carnet) async {
        let base = Jour.aujourdhui()
        await retirer(["rappel-"])
        guard Stockage.rappelActif else { return }
        let devoirs = cache.devoirs + carnet.taches.map(\.devoir)
        for jour in (1...7).map({ Jour.ajouter(base, $0) }) {
            guard let alerte = rappel(pour: jour, devoirs: devoirs, faits: cache.faits, cours: cache.cours) else { continue }
            await poser(
                alerte.id, alerte.titre, alerte.corps, jour: Jour.ajouter(jour, -1), minutes: Stockage.rappelHeure * 60, onglet: "devoirs")
        }
    }

    private static func revisions(_ plans: [PlanRevision]) async {
        let base = Jour.aujourdhui()
        await retirer(["revision-"])
        let seances = plans.flatMap { p in p.seances.filter { !$0.faite && $0.jour >= base }.map { (p, $0.jour) } }.sorted { $0.1 < $1.1 }
        // iOS garde au plus 64 notifications en attente.
        for (p, jour) in seances.prefix(25) {
            let quand = urgence(p.date, base: jour).texte
            await poser(
                "revision-\(jour)-\(p.id)", "Révision : \(p.matiere)", "\(p.minutes) min pour ton contrôle \(quand).", jour: jour, minutes: p.heure,
                onglet: "devoirs")
        }
    }

    /// Ne fait rien si l'heure est passée.
    static func poser(_ id: String, _ titre: String, _ corps: String, jour: String, minutes: Int, onglet: String) async {
        guard let quand = Reveil.date(jour, minutes), quand > Date() else { return }
        let contenu = UNMutableNotificationContent()
        contenu.title = titre
        contenu.body = corps
        contenu.sound = .default
        contenu.userInfo = ["onglet": onglet]
        let date = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: quand)
        try? await UNUserNotificationCenter.current().add(
            UNNotificationRequest(identifier: id, content: contenu, trigger: UNCalendarNotificationTrigger(dateMatching: date, repeats: false)))
    }

    static func retirer(_ prefixes: [String]) async {
        let centre = UNUserNotificationCenter.current()
        let ids = await centre.pendingNotificationRequests().map(\.identifier).filter { id in prefixes.contains { id.hasPrefix($0) } }
        centre.removePendingNotificationRequests(withIdentifiers: ids)
    }

    static func annuler() {
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
        Reveil.annuler()
    }
}
