import MoyeoCore
import SwiftUI

extension Color {
    static let accent = Color("AccentColor")
    static let fond = Color(.systemGroupedBackground)
    static let surface = Color(.secondarySystemGroupedBackground)
}

/// Page défilante composée de cartes.
struct Page<Contenu: View>: View {
    @ViewBuilder var contenu: Contenu
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) { contenu }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .frame(maxWidth: 760)
                .frame(maxWidth: .infinity)
        }
        .background { Fond() }
        .scrollDismissesKeyboard(.interactively)
    }
}

struct Rubrique<Contenu: View>: View {
    let titre: String
    @ViewBuilder var contenu: Contenu
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(titre).font(.system(.title3, design: .rounded, weight: .bold)).accessibilityAddTraits(.isHeader)
            contenu
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .apparition(1)
    }
}

extension View {
    func carte() -> some View {
        padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.surface, in: .rect(cornerRadius: 26, style: .continuous))
    }
}

/// Lignes séparées par un filet, dans une seule carte.
struct Lignes<Element, Ligne: View>: View {
    let elements: [Element]
    @ViewBuilder let ligne: (Element) -> Ligne
    var body: some View {
        VStack(spacing: 0) {
            ForEach(elements.indices, id: \.self) { i in
                if i > 0 { Divider().padding(.leading, 16).opacity(0.6) }
                ligne(elements[i]).padding(.horizontal, 16).padding(.vertical, 13).defilementDoux()
            }
        }
        .background(Color.surface, in: .rect(cornerRadius: 26, style: .continuous))
    }
}

struct Pastille: View {
    enum Genre { case neutre, accent, alerte, hausse, baisse }
    let texte: String
    var genre = Genre.neutre
    private var couleur: Color {
        switch genre {
        case .neutre: .secondary
        case .accent: .accent
        case .alerte: .orange
        case .hausse: .green
        case .baisse: .red
        }
    }
    var body: some View {
        Text(texte)
            .font(.caption.weight(.semibold))
            .foregroundStyle(couleur)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(couleur.opacity(0.13), in: .capsule)
            .fixedSize()
    }
}

struct Vide: View {
    let texte: String
    let icone: String
    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: icone).font(.system(size: 30)).foregroundStyle(Color.accent.gradient)
            Text(texte).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .carte()
    }
}

struct Tuile: View {
    let titre: String
    let valeur: String
    let detail: String
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(titre).font(.caption).foregroundStyle(.secondary)
            Text(valeur).font(.system(.title2, design: .rounded, weight: .bold)).monospacedDigit().contentTransition(.numericText()).lineLimit(1).minimumScaleFactor(0.6)
            Text(detail).font(.caption2).foregroundStyle(.secondary)
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .carte()
        .accessibilityElement(children: .combine)
    }
}

struct Tuiles<Contenu: View>: View {
    @ViewBuilder var contenu: Contenu
    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 105), spacing: 10)], spacing: 10) { contenu }
    }
}

struct Avatar: View {
    let nom: String
    var body: some View {
        Text(nom.prefix(1).uppercased())
            .font(.headline)
            .foregroundStyle(Color.accent)
            .frame(width: 38, height: 38)
            .background(Color.accent.opacity(0.13), in: .circle)
            .accessibilityHidden(true)
    }
}

struct Marque: View {
    var taille: CGFloat = 64
    var body: some View {
        Image("Logo").resizable().scaledToFit()
            .frame(width: taille, height: taille)
            .clipShape(.rect(cornerRadius: taille * 0.22))
            .accessibilityHidden(true)
    }
}

/// Bouton pleine largeur qui se désactive pendant l'action.
struct BoutonAction: View {
    let titre: String
    let action: () async -> Void
    @State private var enCours = false
    var body: some View {
        Button {
            enCours = true
            Task {
                await action()
                enCours = false
            }
        } label: {
            ZStack {
                Text(titre).fontWeight(.semibold).opacity(enCours ? 0 : 1)
                if enCours { ProgressView() }
            }
            .frame(maxWidth: .infinity)
        }
        .controlSize(.large)
        .disabled(enCours)
    }
}

struct FeuillePartage: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }
    func updateUIViewController(_ vue: UIActivityViewController, context: Context) {}
}

extension URL: @retroactive Identifiable {
    public var id: String { absoluteString }
}
