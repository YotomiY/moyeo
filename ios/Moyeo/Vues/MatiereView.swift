import Charts
import MoyeoCore
import SwiftUI

/// Toutes les notes d'une matière, avec leur évolution face à la classe.
struct MatiereView: View {
    @Environment(Magasin.self) private var magasin
    let matiere: String
    @State private var fiche: Fiche?
    @State private var aReveler: Fiche?
    @State private var choisie: Int?

    private var toutes: [Note] {
        magasin.notes.filter { $0.matiere == matiere }.sorted { $0.date > $1.date }
    }

    var body: some View {
        let ordonnees = triees(magasin.notes).filter { $0.matiere == matiere && !magasin.verrouillee($0) }
        Page {
            entete.apparition()
            cible
            if ordonnees.count > 1 { courbe(ordonnees).apparition(1) }
            Rubrique(titre: "Notes · \(toutes.count)") {
                Lignes(elements: toutes) { note in
                    let cachee = magasin.verrouillee(note)
                    Button {
                        if cachee { aReveler = .note(note) } else { fiche = .note(note) }
                    } label: { ligne(note, cachee: cachee) }
                    .buttonStyle(Pression())
                }
            }
        }
        .navigationTitle(matiere)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $fiche) { FicheView(fiche: $0) }
        .fullScreenCover(item: $aReveler) { if case .note(let note) = $0 { RouletteView(note: note) } }
    }

    private var entete: some View {
        let moi = moyennes(magasin.notes).par[matiere]
        let classe = moyennes(magasin.notes, valeur: classeSur20).par[matiere]
        return VStack(spacing: 12) {
            IconeMatiere(matiere: matiere, taille: 68)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(nombre(moi)).font(.system(size: 54, weight: .bold, design: .rounded)).monospacedDigit()
                Text("/20").foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
            if let moi, let classe {
                HStack {
                    Pastille(texte: "\(moi >= classe ? "▲" : "▼") \(nombre(abs(moi - classe)))", genre: moi >= classe ? .hausse : .baisse)
                    Text("classe : \(nombre(classe))").font(.subheadline).foregroundStyle(.secondary)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .carte()
    }

    @ViewBuilder private var cible: some View {
        let objectif = magasin.objectif(matiere)
        if let b = besoin(magasin.notes, matiere: matiere, objectif: objectif) {
            NavigationLink { ObjectifsView() } label: {
                HStack {
                    Label("Pour avoir \(nombre(objectif, decimales: 1)), au prochain contrôle", systemImage: "target").font(.subheadline)
                    Spacer()
                    ValeurBesoin(besoin: b)
                }
                .multilineTextAlignment(.leading)
                .foregroundStyle(Color.primary)
                .carte()
            }
            .buttonStyle(Pression())
        }
    }

    private func courbe(_ notes: [Note]) -> some View {
        let couleur = StyleMatiere(matiere).couleur
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                if let i = choisie, notes.indices.contains(i) {
                    Text("\(nombre(sur20(notes[i])))/20").bold()
                    Text(Jour.court(notes[i].date)).foregroundStyle(.secondary)
                    if let c = classeSur20(notes[i]) { Text("classe \(nombre(c))").foregroundStyle(.secondary) }
                } else {
                    Label("Toi", systemImage: "circle.fill").foregroundStyle(couleur)
                    Label("Classe", systemImage: "circle.fill").foregroundStyle(.gray)
                }
            }
            .font(.caption).imageScale(.small)
            .frame(height: 18)
            Chart {
                ForEach(notes.indices, id: \.self) { i in
                    if let c = classeSur20(notes[i]) {
                        LineMark(x: .value("Note", i), y: .value("Sur 20", c), series: .value("Qui", "Classe"))
                            .foregroundStyle(.gray.opacity(0.6))
                            .lineStyle(StrokeStyle(lineWidth: 2, dash: [5, 5]))
                    }
                    LineMark(x: .value("Note", i), y: .value("Sur 20", sur20(notes[i]) ?? 0), series: .value("Qui", "Toi"))
                        .foregroundStyle(couleur)
                        .lineStyle(StrokeStyle(lineWidth: 3.5, lineCap: .round, lineJoin: .round))
                    PointMark(x: .value("Note", i), y: .value("Sur 20", sur20(notes[i]) ?? 0))
                        .foregroundStyle(couleur)
                        .symbolSize(i == choisie ? 160 : 50)
                }
            }
            .chartYScale(domain: 0...20)
            .chartXAxis(.hidden)
            .chartYAxis { AxisMarks(values: [0, 10, 20]) }
            .chartXSelection(value: $choisie)
            .frame(height: 180)
            .sensoryFeedback(.selection, trigger: choisie)
            .accessibilityLabel("Évolution de tes notes en \(matiere)")
        }
        .carte()
    }

    private func ligne(_ note: Note, cachee: Bool) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(majuscule(Jour.court(note.date))).font(.subheadline.bold())
                    if cachee { Pastille(texte: "Nouvelle", genre: .accent) }
                    if note.bonus { Pastille(texte: "bonus") }
                }
                Text(
                    cachee ? "Touche pour lancer la roulette."
                        : note.commentaire.isEmpty ? "Coefficient \(nombre(note.coef ?? 1))" : note.commentaire
                )
                .font(.caption).foregroundStyle(.secondary).lineLimit(2)
            }
            Spacer()
            Text(cachee ? "?" : note.note == nil ? "–" : nombre(sur20(note)))
                .font(.system(.title3, design: .rounded, weight: .bold)).monospacedDigit()
                .foregroundStyle(cachee ? Color.accent : .primary)
            Text("/20").font(.caption).foregroundStyle(.secondary)
        }
        .multilineTextAlignment(.leading)
        .contentShape(.rect)
    }
}
