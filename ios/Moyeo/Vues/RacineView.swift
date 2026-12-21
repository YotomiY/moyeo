import MoyeoCore
import SwiftUI

struct RacineView: View {
    @Environment(Magasin.self) private var magasin
    @Environment(Navigation.self) private var navigation
    @State private var reconnexion = false

    var body: some View {
        @Bindable var navigation = navigation
        Group {
            switch magasin.phase {
            case .demarrage:
                VStack(spacing: 20) {
                    Marque(taille: 88)
                    ProgressView()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.fond)
            case .accueil:
                BienvenueView()
            case .application:
                // Au-dessus des onglets, et non en surimpression : le bandeau
                // masquerait le bouton de retour et les menus.
                VStack(spacing: 0) {
                    bandeau
                    TabView(selection: $navigation.onglet) {
                        AccueilView().tabItem { Label("Accueil", systemImage: "house") }.tag(Onglet.accueil)
                        PlanningView().tabItem { Label("Planning", systemImage: "calendar") }.tag(Onglet.planning)
                        DevoirsView().tabItem { Label("Devoirs", systemImage: "book.closed") }.tag(Onglet.devoirs)
                        PartageView().tabItem { Label("Amis", systemImage: "person.2") }.tag(Onglet.amis)
                        PlusView().tabItem { Label("Plus", systemImage: "ellipsis") }.tag(Onglet.plus)
                    }
                }
            }
        }
        .task { await magasin.demarrer() }
        .overlay(alignment: .bottom) { ToastView() }
        .sheet(isPresented: $reconnexion) { NavigationStack { ConnexionView() } }
        .onChange(of: magasin.liaison) { _, etat in if etat == .aJour { reconnexion = false } }
    }

    @ViewBuilder private var bandeau: some View {
        switch magasin.liaison {
        case .aJour:
            if magasin.demo { ligne("Mode démo : données fictives", "sparkles", .accent) }
        case .horsLigne:
            ligne("Hors ligne : dernières données connues", "wifi.slash", .orange)
        case .sessionExpiree:
            Button { reconnexion = true } label: {
                ligne("Session expirée. Se reconnecter", "person.badge.key", .orange)
            }
        }
    }

    private func ligne(_ texte: String, _ icone: String, _ couleur: Color) -> some View {
        Label(texte, systemImage: icone)
            .font(.footnote.weight(.medium))
            .foregroundStyle(couleur)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity)
            .background(.bar)
    }
}

private struct ToastView: View {
    @Environment(Magasin.self) private var magasin

    var body: some View {
        ZStack {
            if let texte = magasin.toast {
                Text(texte)
                    .font(.subheadline.weight(.medium))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 12)
                    .background(.regularMaterial, in: .rect(cornerRadius: 18))
                    .shadow(color: .black.opacity(0.15), radius: 12, y: 4)
                    .padding(.horizontal, 24)
                    .padding(.bottom, 64)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .onTapGesture { magasin.toast = nil }
            }
        }
        .animation(.snappy, value: magasin.toast)
        .task(id: magasin.toast) {
            guard let texte = magasin.toast else { return }
            AccessibilityNotification.Announcement(texte).post()
            try? await Task.sleep(for: .seconds(4))
            if !Task.isCancelled { magasin.toast = nil }
        }
    }
}
