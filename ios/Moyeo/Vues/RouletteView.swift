import MoyeoCore
import SwiftUI

/// Dévoile une nouvelle note au terme d'une roulette.
struct RouletteView: View {
    @Environment(Magasin.self) private var magasin
    @Environment(\.dismiss) private var fermer
    @Environment(\.accessibilityReduceMotion) private var reduit
    let note: Note

    private enum Etape { case attente, tourne, arrivee }
    @State private var etape = Etape.attente
    @State private var bande: Bande
    @State private var arrivee = false
    private let ecartFinal: CGFloat

    private static let largeur: CGFloat = 84
    private static let pas: CGFloat = 92

    init(note: Note) {
        self.note = note
        var hasard = SystemRandomNumberGenerator()
        _bande = State(initialValue: bandeRoulette(note, hasard: &hasard))
        ecartFinal = .random(in: -6...6)
    }

    var body: some View {
        VStack(spacing: 24) {
            Spacer()
            VStack(spacing: 6) {
                Text("Nouvelle note").font(.subheadline.weight(.medium)).foregroundStyle(Color.accent)
                Text(note.matiere).font(.largeTitle.bold()).multilineTextAlignment(.center)
                Text(sousTitre).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
            .padding(.horizontal, 24)
            fenetre
            Group {
                if etape == .arrivee {
                    // La valeur exacte, sans l'arrondi des cartes.
                    Text("\(nombre(sur20(note)))").font(.system(size: 64, weight: .bold)).monospacedDigit()
                        + Text(" /20").font(.title2).foregroundStyle(.secondary)
                } else {
                    Text(" ").font(.system(size: 64))
                }
            }
            .transition(.scale.combined(with: .opacity))
            Spacer()
            VStack(spacing: 10) {
                if etape == .arrivee {
                    Button { fermer() } label: { Text("Fermer").fontWeight(.semibold).frame(maxWidth: .infinity) }
                        .buttonStyle(.borderedProminent)
                } else {
                    Button(action: lancer) { Text("Lancer la roulette").fontWeight(.semibold).frame(maxWidth: .infinity) }
                        .buttonStyle(.borderedProminent)
                    Button { fermer() } label: { Text("Plus tard").fontWeight(.semibold).frame(maxWidth: .infinity) }
                        .buttonStyle(.bordered)
                }
            }
            .controlSize(.large)
            .disabled(etape == .tourne)
            .padding(24)
            .frame(maxWidth: 480)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.fond)
        .overlay { if etape == .arrivee && !reduit { Confettis() } }
        .sensoryFeedback(.success, trigger: etape) { _, e in e == .arrivee }
    }

    private var sousTitre: String {
        switch etape {
        case .attente: "Une note vient d'arriver. Lance la roulette pour la découvrir."
        case .tourne: "La roulette tourne…"
        case .arrivee: "Note révélée"
        }
    }

    private var fenetre: some View {
        GeometryReader { geo in
            let cible = geo.size.width / 2 - (CGFloat(bande.index) * Self.pas + Self.largeur / 2) + ecartFinal
            HStack(spacing: Self.pas - Self.largeur) {
                ForEach(bande.valeurs.indices, id: \.self) { i in
                    let gagnante = etape == .arrivee && i == bande.index
                    Text(nombre(bande.valeurs[i], decimales: bande.valeurs[i] == bande.valeurs[i].rounded() ? 0 : 1))
                        .font(.title.bold()).monospacedDigit()
                        .frame(width: Self.largeur, height: 96)
                        .foregroundStyle(gagnante ? Color.white : .primary)
                        .background(gagnante ? Color.accent : .surface, in: .rect(cornerRadius: 14))
                }
            }
            .offset(x: arrivee ? cible : 0)
            .frame(width: geo.size.width, alignment: .leading)
        }
        .frame(height: 96)
        .padding(.vertical, 10)
        .clipped()
        .overlay { Rectangle().fill(Color.accent).frame(width: 2) }
        // La valeur ne doit être ni lue par VoiceOver ni annoncée avant l'arrêt.
        .accessibilityHidden(true)
    }

    private func lancer() {
        guard etape == .attente else { return }
        let duree = reduit ? 0.3 : 7.2
        etape = .tourne
        withAnimation(.timingCurve(0.16, 0.02, 0.06, 1, duration: duree)) { arrivee = true }
        Task {
            try? await Task.sleep(for: .seconds(duree))
            withAnimation(.spring) { etape = .arrivee }
            magasin.reveler(note)
        }
    }
}

private struct Confettis: View {
    private struct Bout: Identifiable {
        let id: Int
        let x = Double.random(in: 0...1)
        let derive = Double.random(in: -80...80)
        let tour = Double.random(in: 180...900)
        let delai = Double.random(in: 0...0.45)
        let couleur = [Color.accent, .orange, .green, .pink, .yellow].randomElement()!
    }
    @State private var bouts = (0..<40).map(Bout.init(id:))
    @State private var tombe = false

    var body: some View {
        GeometryReader { geo in
            ForEach(bouts) { b in
                RoundedRectangle(cornerRadius: 2).fill(b.couleur)
                    .frame(width: 8, height: 13)
                    .rotationEffect(.degrees(tombe ? b.tour : 0))
                    .position(
                        x: geo.size.width * b.x + (tombe ? b.derive : 0), y: tombe ? geo.size.height + 40 : -30)
                    .animation(.easeIn(duration: 1.8).delay(b.delai), value: tombe)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear { tombe = true }
    }
}
