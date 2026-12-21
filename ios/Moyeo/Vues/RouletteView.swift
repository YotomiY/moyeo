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
    @State private var depart: Date?
    @State private var affichee = 0.0
    private let ecartFinal: Double

    private static let largeur: CGFloat = 92
    private static let pas: CGFloat = 104
    /// Quelques cartes à gauche du repère avant le départ.
    private static let premiere = 3.0

    init(note: Note) {
        self.note = note
        var hasard = SystemRandomNumberGenerator()
        _bande = State(initialValue: bandeRoulette(note, taille: 64, hasard: &hasard))
        ecartFinal = .random(in: -0.12...0.12)
    }

    var body: some View {
        VStack(spacing: 24) {
            Spacer()
            VStack(spacing: 10) {
                IconeMatiere(matiere: note.matiere, taille: 64)
                Text(note.matiere).font(.system(.largeTitle, design: .rounded, weight: .bold)).multilineTextAlignment(.center)
                Text(sousTitre).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    .lineLimit(2, reservesSpace: true)
                    .contentTransition(.opacity)
            }
            .padding(.horizontal, 24)
            fenetre
            ZStack {
                // Réserve la place : rien ne bouge quand la note apparaît.
                resultat(0).hidden()
                if etape == .arrivee {
                    // La valeur exacte, sans l'arrondi des cartes.
                    resultat(affichee).transition(.scale(scale: 0.4).combined(with: .opacity))
                }
            }
            Spacer()
            VStack(spacing: 12) {
                if etape == .arrivee {
                    Button { fermer() } label: { Text("Fermer").fontWeight(.semibold).frame(maxWidth: .infinity) }
                        .boutonPrincipal()
                    // Garde la hauteur des deux boutons.
                    Button {} label: { Text(" ") }.boutonSecondaire().hidden()
                } else {
                    Button(action: lancer) { Text("Lancer la roulette").fontWeight(.semibold).frame(maxWidth: .infinity) }
                        .boutonPrincipal()
                    Button { fermer() } label: { Text("Plus tard").fontWeight(.semibold).frame(maxWidth: .infinity) }
                        .boutonSecondaire()
                }
            }
            .controlSize(.large)
            .disabled(etape == .tourne)
            .opacity(etape == .tourne ? 0 : 1)
            .padding(24)
            .frame(maxWidth: 480)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { Fond(anime: true) }
        .overlay { if etape == .arrivee && !reduit { Confettis() } }
        .animation(.spring(duration: 0.5, bounce: 0.3), value: etape)
        .sensoryFeedback(.success, trigger: etape) { _, e in e == .arrivee }
    }

    private var sousTitre: String {
        switch etape {
        case .attente: "Une note vient d'arriver. Lance la roulette pour la découvrir."
        case .tourne: "La roulette tourne…"
        case .arrivee: "Note révélée"
        }
    }

    private func resultat(_ valeur: Double) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            NombreAnime(valeur: valeur).font(.system(size: 72, weight: .bold, design: .rounded))
            Text("/20").font(.title2).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(nombre(sur20(note))) sur 20")
    }

    private var fenetre: some View {
        TimelineView(.animation(paused: etape != .tourne)) { contexte in
            let position = position(contexte.date)
            GeometryReader { geo in
                let centre = geo.size.width / 2
                ForEach(bande.valeurs.indices, id: \.self) { i in
                    let ecart = Double(i) - position
                    if abs(ecart) < 6 {
                        carte(i, ecart).position(x: centre + ecart * Self.pas, y: geo.size.height / 2)
                    }
                }
            }
            .sensoryFeedback(.selection, trigger: Int(position.rounded()))
        }
        .frame(height: 132)
        .mask {
            LinearGradient(
                stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.18),
                        .init(color: .black, location: 0.82), .init(color: .clear, location: 1)],
                startPoint: .leading, endPoint: .trailing)
        }
        .overlay {
            VStack {
                Image(systemName: "arrowtriangle.down.fill")
                Spacer()
                Image(systemName: "arrowtriangle.up.fill")
            }
            .font(.footnote).foregroundStyle(Color.accent)
            .frame(height: 158)
        }
        // La valeur ne doit être ni lue par VoiceOver ni annoncée avant l'arrêt.
        .accessibilityHidden(true)
    }

    private func carte(_ i: Int, _ ecart: Double) -> some View {
        let gagnante = etape == .arrivee && i == bande.index
        let valeur = bande.valeurs[i]
        let proche = max(0, 1 - abs(ecart))
        return Text(nombre(valeur, decimales: valeur == valeur.rounded() ? 0 : 1))
            .font(.system(.title, design: .rounded, weight: .bold)).monospacedDigit()
            .frame(width: Self.largeur, height: 104)
            .foregroundStyle(gagnante ? Color.white : .primary)
            .background(gagnante ? Color.accent : .surface, in: .rect(cornerRadius: 28, style: .continuous))
            .shadow(color: .black.opacity(0.08), radius: 8, y: 3)
            .scaleEffect(0.86 + 0.2 * proche)
    }

    private func position(_ date: Date) -> Double {
        let arrivee = Double(bande.index) + ecartFinal
        if etape == .arrivee { return arrivee }
        guard let depart else { return Self.premiere }
        return Self.premiere + Elan.position(date.timeIntervalSince(depart), cible: arrivee - Self.premiere)
    }

    private func lancer() {
        guard etape == .attente else { return }
        Task {
            if !reduit {
                depart = Date()
                etape = .tourne
                try? await Task.sleep(for: .seconds(Elan.duree + 0.35))
            }
            etape = .arrivee
            withAnimation(.spring(duration: 0.9)) { affichee = sur20(note) ?? 0 }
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
    @State private var bouts = (0..<70).map(Bout.init(id:))
    @State private var tombe = false

    var body: some View {
        GeometryReader { geo in
            ForEach(bouts) { b in
                RoundedRectangle(cornerRadius: 3).fill(b.couleur)
                    .frame(width: 8, height: 13)
                    .rotationEffect(.degrees(tombe ? b.tour : 0))
                    .position(
                        x: geo.size.width * b.x + (tombe ? b.derive : 0), y: tombe ? geo.size.height + 40 : -30)
                    .animation(.easeIn(duration: 2.4).delay(b.delai), value: tombe)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear { tombe = true }
    }
}
