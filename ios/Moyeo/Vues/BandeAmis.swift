import MoyeoCore
import SwiftUI

/// Mes amis, au-dessus du planning : toucher un ami glisse son emploi du temps à côté du mien.
struct BandeAmis: View {
    @Environment(Magasin.self) private var magasin
    let jour: String
    @Binding var affiches: AmisAffiches
    let espace: Namespace.ID
    let gerer: () -> Void

    var body: some View {
        let amis = magasin.amisCours(jour)
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                TimelineView(.everyMinute) { contexte in
                    HStack(spacing: 10) {
                        ForEach(amis) { ami in bouton(ami, minute(contexte.date)) }
                    }
                }
                Button(action: gerer) {
                    HStack(spacing: 8) {
                        Image(systemName: "plus").font(.headline).foregroundStyle(Color.accent)
                            .frame(width: 38, height: 38)
                            .background(Color.accent.opacity(0.13), in: .circle)
                        if amis.isEmpty {
                            Text("Ajouter un ami").font(.subheadline.weight(.semibold)).foregroundStyle(Color.primary).padding(.trailing, 8)
                        }
                    }
                    .padding(6)
                    .background(Color.surface.opacity(0.6), in: .capsule)
                    .departZoom("amis", espace)
                    .contentShape(.capsule)
                }
                .buttonStyle(Pression())
                .accessibilityLabel("Gérer mes amis")
            }
        }
        // La marge réservée à la barre flottante ne concerne pas cette bande.
        .contentMargins(.vertical, 0, for: .scrollContent)
        .contentMargins(.horizontal, 16, for: .scrollContent)
        .padding(.horizontal, -16)
        .sensoryFeedback(.selection, trigger: affiches)
    }

    private func minute(_ date: Date) -> Int? {
        guard jour == Jour.aujourdhui() else { return nil }
        let c = Calendar.current.dateComponents([.hour, .minute], from: date)
        return (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }

    private func bouton(_ ami: AmiEmploi, _ maintenant: Int?) -> some View {
        let statut = statutAmi(ami, jour: jour, maintenant: maintenant)
        let choisi = affiches.contient(ami.id)
        return Button { affiches.basculer(ami.id) } label: {
            HStack(spacing: 10) {
                Avatar(nom: ami.nom).overlay(alignment: .bottomTrailing) {
                    Circle().fill(couleur(statut.etat)).frame(width: 11, height: 11)
                        .overlay { Circle().stroke(Color.surface, lineWidth: 2) }
                }
                VStack(alignment: .leading, spacing: 1) {
                    Text(ami.nom).font(.subheadline.weight(.semibold)).foregroundStyle(Color.primary)
                    Text(statut.texte).font(.caption2).monospacedDigit().foregroundStyle(.secondary)
                }
                .lineLimit(1)
                .fixedSize()
            }
            .padding(6)
            .padding(.trailing, 10)
            .background(Color.surface, in: .capsule)
            .background(Color.accent.opacity(choisi ? 0.2 : 0), in: .capsule)
            .overlay { Capsule().strokeBorder(Color.accent, lineWidth: 2).opacity(choisi ? 1 : 0) }
            .contentShape(.capsule)
        }
        .buttonStyle(Pression())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(ami.nom), \(statut.texte)")
        .accessibilityHint(choisi ? "Retirer du planning" : "Afficher dans le planning")
        .accessibilityAddTraits(choisi ? [.isButton, .isSelected] : .isButton)
    }

    private func couleur(_ etat: StatutAmi.Etat) -> Color {
        switch etat {
        case .libre: .green
        case .cours: .orange
        case .prevu, .inconnu: .gray
        }
    }
}

/// Amis montrés à côté de mon emploi du temps, gardés sur l'iPhone.
struct AmisAffiches: Equatable, RawRepresentable {
    private(set) var ids: [String] = []
    init() {}
    init(rawValue: String) { ids = rawValue.split(separator: "\n").map(String.init) }
    var rawValue: String { ids.joined(separator: "\n") }

    func contient(_ id: String) -> Bool { ids.contains(id) }
    mutating func basculer(_ id: String) {
        if let i = ids.firstIndex(of: id) { ids.remove(at: i) } else { ids.append(id) }
    }
}
