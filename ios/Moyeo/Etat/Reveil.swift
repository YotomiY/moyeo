import Foundation
import MoyeoCore
import SwiftUI
import UserNotifications
#if canImport(AlarmKit)
import ActivityKit
import AlarmKit

@available(iOS 26, *)
struct InfosReveil: AlarmMetadata {}
#endif

/// Réveil calé sur le premier cours. Depuis iOS 26, c'est une vraie alarme, qui
/// sonne même en silencieux ; avant, des notifications.
enum Reveil {
    /// Alarme déjà confiée à iOS pour un jour.
    private struct Posee: Codable {
        var id: UUID
        var quand: Date
        var titre: String
    }

    private static var posees: [String: Posee] {
        get { UserDefaults.standard.data(forKey: "alarmes").flatMap { try? JSONDecoder().decode([String: Posee].self, from: $0) } ?? [:] }
        set { UserDefaults.standard.set(try? JSONEncoder().encode(newValue), forKey: "alarmes") }
    }

    static var vraieAlarme: Bool {
        #if canImport(AlarmKit)
        if #available(iOS 26, *) { return AlarmManager.shared.authorizationState == .authorized }
        #endif
        return false
    }

    /// Demande le droit de sonner. Vrai si au moins les notifications sont permises.
    static func autoriser() async -> Bool {
        let notifications = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
        #if canImport(AlarmKit)
        if #available(iOS 26, *), AlarmManager.shared.authorizationState == .notDetermined {
            _ = try? await AlarmManager.shared.requestAuthorization()
        }
        #endif
        return notifications || vraieAlarme
    }

    static func date(_ jour: String, _ minutes: Int) -> Date? {
        guard let midi = Jour.date(jour) else { return nil }
        return Calendar.current.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: midi)
    }

    /// Remplace les réveils et départs déjà programmés.
    static func programmer(_ cours: [Cours], _ reglages: ReglagesReveil) async {
        await Rappels.retirer(["reveil-", "depart-"])
        let base = Jour.aujourdhui()
        let prevues = reglages.actif ? matinees(cours, du: base, reglages: reglages).filter { !reglages.sautes.contains($0.jour) } : []
        var voulues: [String: (quand: Date, titre: String)] = [:]
        for m in prevues {
            let titre = "\(m.cours.matiere) à \(heure(m.cours.debut))"
            if let quand = date(m.jour, m.reveil), quand > Date() { voulues[m.jour] = (quand, titre) }
            if reglages.depart, reglages.trajet > 0 {
                await Rappels.poser(
                    "depart-\(m.jour)", "C'est l'heure de partir", titre + (m.cours.salle.isEmpty ? "." : ", salle \(m.cours.salle)."),
                    jour: m.jour, minutes: m.depart, onglet: "planning")
            }
        }
        if vraieAlarme {
            #if canImport(AlarmKit)
            if #available(iOS 26, *) { await poserAlarmes(voulues) }
            #endif
        } else {
            for m in prevues where voulues[m.jour] != nil {
                // Une notification ne sonne qu'une fois : on insiste.
                for (i, retard) in [0, 2, 5].enumerated() {
                    await Rappels.poser(
                        "reveil-\(m.jour)-\(i)", "Debout !", "\(voulues[m.jour]!.titre). Départ à \(hhmm(m.depart)).", jour: m.jour,
                        minutes: m.reveil + retard, onglet: "planning")
                }
            }
        }
    }

    /// À la déconnexion.
    static func annuler() {
        #if canImport(AlarmKit)
        if #available(iOS 26, *) { for p in posees.values { try? AlarmManager.shared.cancel(id: p.id) } }
        #endif
        posees = [:]
    }

    #if canImport(AlarmKit)
    /// Ne touche qu'à ce qui a changé, et jamais à une alarme en train de sonner.
    @available(iOS 26, *)
    private static func poserAlarmes(_ voulues: [String: (quand: Date, titre: String)]) async {
        let manager = AlarmManager.shared
        guard let actives = try? manager.alarms else { return }
        let connues = Set(actives.map(\.id))
        var suivies = posees.filter { connues.contains($0.value.id) }
        for (jour, posee) in suivies where posee.quand > Date() {
            if let v = voulues[jour], v.quand == posee.quand, v.titre == posee.titre { continue }
            try? manager.cancel(id: posee.id)
            suivies[jour] = nil
        }
        // Une alarme inconnue de cette liste, par exemple après un arrêt brutal.
        let gardees = Set(suivies.values.map(\.id))
        for a in actives where !gardees.contains(a.id) && a.state == .scheduled { try? manager.cancel(id: a.id) }
        for (jour, v) in voulues where suivies[jour] == nil {
            let alerte = AlarmPresentation.Alert(
                title: "\(v.titre)",
                stopButton: AlarmButton(text: "Arrêter", textColor: .white, systemImageName: "stop.circle"))
            let configuration = AlarmManager.AlarmConfiguration(
                countdownDuration: nil, schedule: .fixed(v.quand),
                attributes: AlarmAttributes(presentation: AlarmPresentation(alert: alerte), metadata: InfosReveil(), tintColor: .blue),
                sound: .default)
            let id = UUID()
            if (try? await manager.schedule(id: id, configuration: configuration)) != nil {
                suivies[jour] = Posee(id: id, quand: v.quand, titre: v.titre)
            }
        }
        posees = suivies
    }
    #endif
}
