import MoyeoCore
import SwiftUI

struct RacineView: View {
    @Environment(Magasin.self) private var magasin
    @Environment(Navigation.self) private var navigation
    @State private var reconnexion = false
    @AppStorage(GuidesVus.cle) private var vus = GuidesVus()
    /// Visite faite dans la démo : l'étape du bac suit, sans compter pour le vrai compte.
    @State private var bacDemo = false

    /// Ce qui reste à montrer avant l'application.
    private var etape: Guide? {
        guard magasin.phase == .application else { return nil }
        if !vus.contient(.decouverte) { return .decouverte }
        if magasin.demo { return bacDemo ? .bac : nil }
        return !vus.contient(.bac) && magasin.carnet.bac.notes.isEmpty ? .bac : nil
    }

    private func avancer() {
        switch etape {
        case .decouverte:
            bacDemo = magasin.demo
            vus.marquer(.decouverte)
        case .bac:
            if magasin.demo { bacDemo = false } else { vus.marquer(.bac) }
        default: break
        }
    }

    var body: some View {
        ZStack {
            switch magasin.phase {
            case .demarrage:
                Demarrage().transition(.opacity)
            case .accueil:
                BienvenueView().transition(.opacity.combined(with: .scale(scale: 1.04)))
            case .application:
                if let etape {
                    PriseEnMain(etape: etape, suite: avancer).transition(.opacity)
                } else {
                    Onglets().transition(.opacity.combined(with: .scale(scale: 0.96)))
                }
            }
        }
        .fontDesign(.rounded)
        .animation(.spring(duration: 0.55, bounce: 0.15), value: magasin.phase)
        .animation(.spring(duration: 0.55, bounce: 0.15), value: etape)
        .task { await magasin.demarrer() }
        .overlay(alignment: .bottom) { if etape == nil { Messages(reconnexion: $reconnexion) } }
        .sheet(isPresented: $reconnexion) { NavigationStack { ConnexionView() } }
        .onOpenURL { magasin.recevoir($0) }
        .modifier(CarteRecue(active: !navigation.maCarte && etape == nil))
        .onChange(of: magasin.liaison) { _, etat in if etat == .aJour { reconnexion = false } }
    }
}

/// Demande l'accord de l'élève avant d'ajouter une carte ouverte.
struct CarteRecue: ViewModifier {
    @Environment(Magasin.self) private var magasin
    let active: Bool

    func body(content: Content) -> some View {
        content.alert(
            "Ajouter \(magasin.carteProposee?.nom ?? "cet ami") ?",
            isPresented: Binding(
                get: { active && magasin.carteProposee != nil && magasin.phase == .application },
                set: { if !$0 { magasin.carteProposee = nil } }),
            presenting: magasin.carteProposee
        ) { carte in
            Button("Ajouter") { magasin.accepter(carte) }
            Button("Annuler", role: .cancel) {}
        } message: { carte in
            Text(
                "Son emploi du temps, jusqu'au \(Jour.court(carte.fin))"
                    + (carte.moyennes.isEmpty ? "." : ", et ses moyennes par matière."))
        }
    }
}

private struct Demarrage: View {
    @State private var respire = false
    var body: some View {
        Marque(taille: 96)
            .scaleEffect(respire ? 1.06 : 0.94)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background { Fond(anime: true) }
            .onAppear { withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { respire = true } }
            .accessibilityLabel("Chargement")
    }
}

private struct Onglets: View {
    @Environment(Navigation.self) private var navigation

    var body: some View {
        @Bindable var navigation = navigation
        if #available(iOS 26, *) {
            // Barre flottante en Liquid Glass fournie par le système.
            onglets($navigation.onglet)
        } else {
            onglets($navigation.onglet)
                .contentMargins(.bottom, 84, for: .scrollContent)
                .overlay(alignment: .bottom) {
                    BarreFlottante(onglet: $navigation.onglet).ignoresSafeArea(.keyboard)
                }
        }
    }

    private func onglets(_ choix: Binding<Onglet>) -> some View {
        TabView(selection: choix) {
            ForEach(Onglet.allCases, id: \.self) { o in
                ecran(o)
                    .sansBarreSysteme()
                    .tabItem { Label(o.titre, systemImage: o.icone) }
                    .tag(o)
            }
        }
        .sensoryFeedback(.selection, trigger: choix.wrappedValue)
    }

    @ViewBuilder private func ecran(_ o: Onglet) -> some View {
        switch o {
        case .accueil: AccueilView()
        case .planning: PlanningView()
        case .devoirs: DevoirsView()
        case .objectifs: NavigationStack { ObjectifsView() }
        case .plus: PlusView()
        }
    }
}

/// Messages flottants au-dessus de la barre d'onglets.
private struct Messages: View {
    @Environment(Magasin.self) private var magasin
    @Binding var reconnexion: Bool

    var body: some View {
        VStack(spacing: 10) {
            if let texte = magasin.toast {
                Text(texte)
                    .font(.subheadline.weight(.semibold))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 13)
                    .verre(RoundedRectangle(cornerRadius: 24, style: .continuous))
                    .transition(.move(edge: .bottom).combined(with: .opacity).combined(with: .scale(scale: 0.8)))
                    .onTapGesture { magasin.toast = nil }
            }
            if magasin.phase == .application {
                switch magasin.liaison {
                case .aJour: EmptyView()
                case .horsLigne:
                    pilule("Hors ligne · réessayer", "wifi.slash") { Task { await magasin.rafraichir(manuel: true) } }
                case .sessionExpiree:
                    pilule("Session expirée · se reconnecter", "person.badge.key.fill") { reconnexion = true }
                }
            }
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 76)
        .animation(.spring(duration: 0.45, bounce: 0.3), value: magasin.toast)
        .animation(.spring(duration: 0.45, bounce: 0.3), value: magasin.liaison)
        .task(id: magasin.toast) {
            guard let texte = magasin.toast else { return }
            AccessibilityNotification.Announcement(texte).post()
            try? await Task.sleep(for: .seconds(4))
            if !Task.isCancelled { magasin.toast = nil }
        }
    }

    private func pilule(_ texte: String, _ icone: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(texte, systemImage: icone)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.orange)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .verre(Capsule(), interactif: true)
        }
        .buttonStyle(Pression())
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }
}
