import SwiftUI

// Liquid Glass sur iOS 26, matériau translucide équivalent avant.
// Le verre est réservé à ce qui flotte : barres, boutons, messages.

extension View {
    @ViewBuilder func verre(_ forme: some Shape, teinte: Color? = nil, interactif: Bool = false) -> some View {
        if #available(iOS 26, *) {
            glassEffect(.regular.tint(teinte).interactive(interactif), in: forme)
        } else {
            background { forme.fill(teinte ?? .clear).background(.ultraThinMaterial, in: forme) }
                .overlay { forme.stroke(.white.opacity(0.25), lineWidth: 0.5) }
                .shadow(color: .black.opacity(0.12), radius: 14, y: 5)
        }
    }

    @ViewBuilder func boutonPrincipal() -> some View {
        if #available(iOS 26, *) {
            buttonStyle(.glassProminent).buttonBorderShape(.capsule)
        } else {
            buttonStyle(.borderedProminent).buttonBorderShape(.capsule)
        }
    }

    @ViewBuilder func boutonSecondaire() -> some View {
        if #available(iOS 26, *) {
            buttonStyle(.glass).buttonBorderShape(.capsule)
        } else {
            buttonStyle(.bordered).buttonBorderShape(.capsule)
        }
    }

    /// Avant iOS 26, la barre d'onglets du système laisse place à la nôtre.
    @ViewBuilder func sansBarreSysteme() -> some View {
        if #available(iOS 26, *) { self } else { toolbar(.hidden, for: .tabBar) }
    }

    @ViewBuilder func barreQuiSeReplie() -> some View {
        if #available(iOS 26, *) { tabBarMinimizeBehavior(.onScrollDown) } else { self }
    }
}

/// Barre d'onglets flottante pour iOS 17 et 18.
struct BarreFlottante: View {
    @Binding var onglet: Onglet
    @Namespace private var espace

    var body: some View {
        HStack(spacing: 2) {
            ForEach(Onglet.allCases, id: \.self) { o in
                let actif = o == onglet
                Button {
                    withAnimation(.spring(duration: 0.4, bounce: 0.3)) { onglet = o }
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: o.icone).font(.system(size: 19, weight: .semibold))
                            .symbolVariant(actif ? .fill : .none)
                            .symbolEffect(.bounce, value: actif)
                        Text(o.titre).font(.system(size: 10, weight: .semibold))
                    }
                    .foregroundStyle(actif ? Color.accent : .secondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 9)
                    .background {
                        if actif {
                            Capsule().fill(Color.accent.opacity(0.14)).matchedGeometryEffect(id: "actif", in: espace)
                        }
                    }
                    .contentShape(.capsule)
                }
                .buttonStyle(Pression())
                .accessibilityIdentifier("onglet-\(o.titre)")
                .accessibilityAddTraits(actif ? .isSelected : [])
            }
        }
        .padding(5)
        .verre(Capsule())
        .frame(maxWidth: 480)
        .padding(.horizontal, 20)
        .sensoryFeedback(.selection, trigger: onglet)
    }
}
