import MoyeoCore
import SwiftUI

/// Enfonce légèrement ce que l'on touche.
struct Pression: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .opacity(configuration.isPressed ? 0.75 : 1)
            .animation(.spring(duration: 0.3, bounce: 0.45), value: configuration.isPressed)
    }
}

/// Entrée en cascade à la première apparition.
private struct Apparition: ViewModifier {
    let rang: Int
    @Environment(\.accessibilityReduceMotion) private var reduit
    @State private var visible = false

    func body(content: Content) -> some View {
        content
            .opacity(visible ? 1 : 0)
            .offset(y: visible || reduit ? 0 : 26)
            .scaleEffect(visible || reduit ? 1 : 0.97)
            .onAppear {
                withAnimation(.spring(duration: 0.55, bounce: 0.22).delay(Double(rang) * 0.06)) { visible = true }
            }
    }
}

extension View {
    func apparition(_ rang: Int = 0) -> some View { modifier(Apparition(rang: rang)) }

    /// Les cartes s'estompent en quittant l'écran.
    func defilementDoux() -> some View {
        scrollTransition(.interactive, axis: .vertical) { vue, phase in
            vue.scaleEffect(phase.isIdentity ? 1 : 0.96).opacity(phase.isIdentity ? 1 : 0.55)
        }
    }
}

/// Nombre qui défile jusqu'à sa valeur.
struct NombreAnime: View, Animatable {
    var valeur: Double
    var decimales = 2
    nonisolated var animatableData: Double {
        get { valeur }
        set { valeur = newValue }
    }
    var body: some View { Text(nombre(valeur, decimales: decimales)).monospacedDigit() }
}

/// Barre de progression arrondie qui se remplit à l'apparition.
struct Jauge: View {
    let part: Double
    var couleur = Color.accent
    @State private var affichee = 0.0

    var body: some View {
        GeometryReader { geo in
            Capsule().fill(couleur.opacity(0.16))
            Capsule().fill(couleur.gradient).frame(width: max(8, geo.size.width * affichee))
        }
        .frame(height: 8)
        .onAppear { withAnimation(.spring(duration: 0.9, bounce: 0.15).delay(0.1)) { affichee = borne(part) } }
        .onChange(of: part) { _, p in withAnimation(.spring(duration: 0.6)) { affichee = borne(p) } }
        .accessibilityHidden(true)
    }

    private func borne(_ v: Double) -> Double { v.isFinite ? min(1, max(0, v)) : 0 }
}

/// Fond doux et coloré, commun à tous les écrans.
struct Fond: View {
    var anime = false
    @Environment(\.colorScheme) private var schema
    @Environment(\.accessibilityReduceMotion) private var reduit
    @State private var derive = false

    var body: some View {
        let force = schema == .dark ? 0.30 : 0.20
        GeometryReader { geo in
            let l = geo.size.width
            ZStack {
                Color.fond
                tache(.accent, force, l).offset(x: derive ? -l * 0.15 : -l * 0.4, y: derive ? -l * 0.35 : -l * 0.6)
                tache(.purple, force * 0.8, l).offset(x: derive ? l * 0.25 : l * 0.5, y: derive ? -l * 0.7 : -l * 0.45)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .ignoresSafeArea()
        .onAppear {
            guard anime, !reduit else { return }
            withAnimation(.easeInOut(duration: 5)) { derive = true }
        }
        .accessibilityHidden(true)
    }

    private func tache(_ couleur: Color, _ force: Double, _ taille: CGFloat) -> some View {
        Circle()
            .fill(.radialGradient(colors: [couleur.opacity(force), .clear], center: .center, startRadius: 0, endRadius: taille * 0.6))
            .frame(width: taille * 1.2, height: taille * 1.2)
    }
}

extension View {
    /// Pour les listes : même fond que les autres écrans.
    func fondMoyeo() -> some View { scrollContentBackground(.hidden).background { Fond() } }
}

extension View {
    /// La tuile s'agrandit pour devenir l'écran (iOS 18 et suivants).
    @ViewBuilder func departZoom(_ id: String, _ espace: Namespace.ID) -> some View {
        if #available(iOS 18, *) { matchedTransitionSource(id: id, in: espace) } else { self }
    }
    @ViewBuilder func arriveeZoom(_ id: String, _ espace: Namespace.ID) -> some View {
        if #available(iOS 18, *) { navigationTransition(.zoom(sourceID: id, in: espace)) } else { self }
    }
}
