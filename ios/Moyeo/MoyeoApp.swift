import MoyeoCore
import SwiftUI

@main
struct MoyeoApp: App {
    @UIApplicationDelegateAdaptor(DelegueApp.self) private var delegue
    @Environment(\.scenePhase) private var phase
    @State private var magasin = Magasin()
    @AppStorage("theme") private var theme = Theme.systeme

    var body: some Scene {
        WindowGroup {
            RacineView()
                .environment(magasin)
                .environment(delegue.navigation)
                .preferredColorScheme(theme.schema)
                .tint(.accent)
                .environment(\.locale, Locale(identifier: "fr_FR"))
        }
        .onChange(of: phase) { _, nouvelle in
            switch nouvelle {
            case .active: Task { await magasin.retourAuPremierPlan() }
            case .background: if magasin.connecte { Veille.planifier() }
            default: break
            }
        }
        .backgroundTask(.appRefresh(Veille.identifiant)) {
            await Veille.executer()
        }
    }
}

enum Theme: String, CaseIterable, Identifiable {
    case systeme, clair, sombre
    var id: String { rawValue }
    var titre: String {
        switch self {
        case .systeme: "Automatique"
        case .clair: "Clair"
        case .sombre: "Sombre"
        }
    }
    var schema: ColorScheme? {
        switch self {
        case .systeme: nil
        case .clair: .light
        case .sombre: .dark
        }
    }
}

enum Onglet: Hashable, CaseIterable {
    case accueil, planning, devoirs, objectifs, plus
    var titre: String {
        switch self {
        case .accueil: "Accueil"
        case .planning: "Planning"
        case .devoirs: "Devoirs"
        case .objectifs: "Objectifs"
        case .plus: "Plus"
        }
    }
    var icone: String {
        switch self {
        case .accueil: "house"
        case .planning: "calendar"
        case .devoirs: "checkmark.circle"
        case .objectifs: "target"
        case .plus: "square.grid.2x2"
        }
    }
}

@MainActor @Observable
final class Navigation {
    var onglet = Onglet.accueil
    /// Feuille « Ma carte » ouverte : c'est elle qui montre alors la carte reçue.
    var maCarte = false
}
