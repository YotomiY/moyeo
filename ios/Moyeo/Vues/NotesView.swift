import MoyeoCore
import SwiftUI

/// Toutes les notes de l'année, toutes périodes confondues.
struct NotesView: View {
    @Environment(Magasin.self) private var magasin
    @State private var fiche: Fiche?
    @State private var aReveler: Fiche?
    @State private var recherche = ""
    @State private var charge = false

    private var visibles: [Note] {
        let requete = sansAccents(recherche.trimmingCharacters(in: .whitespaces))
        let notes = magasin.toutesNotes ?? fusionner([magasin.notes])
        return requete.isEmpty ? notes : notes.filter { sansAccents($0.matiere + " " + $0.commentaire).contains(requete) }
    }

    var body: some View {
        let mois = Dictionary(grouping: visibles) { String($0.date.prefix(7)) }.sorted { $0.key > $1.key }
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 24) {
                HStack {
                    Text(pluriel(visibles.count, "note")).font(.subheadline).foregroundStyle(.secondary)
                    Spacer()
                    if charge { ProgressView() }
                }
                if mois.isEmpty && !charge {
                    Vide(texte: recherche.isEmpty ? "Aucune note pour le moment." : "Aucune note ne correspond.", icone: "star")
                }
                ForEach(mois, id: \.key) { cle, notes in
                    VStack(alignment: .leading, spacing: 10) {
                        Text(cle.isEmpty ? "Sans date" : majuscule(Jour.moisAnnee(cle + "-01")))
                            .font(.system(.title3, design: .rounded, weight: .bold)).accessibilityAddTraits(.isHeader)
                        Lignes(elements: notes) { LigneNote(note: $0, fiche: $fiche, aReveler: $aReveler) }
                    }
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
            .frame(maxWidth: 760)
            .frame(maxWidth: .infinity)
        }
        .background { Fond() }
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle("Mes notes")
        .searchable(text: $recherche, placement: .navigationBarDrawer(displayMode: .always), prompt: "Rechercher une matière")
        .task { await charger() }
        .refreshable { await charger(force: true) }
        .sheet(item: $fiche) { FicheView(fiche: $0) }
        .fullScreenCover(item: $aReveler) { if case .note(let note) = $0 { RouletteView(note: note) } }
    }

    private func charger(force: Bool = false) async {
        charge = true
        await magasin.chargerToutesNotes(force: force)
        charge = false
    }
}

/// Une note dans une liste. Nouvelle, elle ouvre la roulette au lieu de sa fiche.
struct LigneNote: View {
    @Environment(Magasin.self) private var magasin
    let note: Note
    @Binding var fiche: Fiche?
    @Binding var aReveler: Fiche?

    var body: some View {
        let cachee = magasin.verrouillee(note)
        Button {
            if cachee { aReveler = .note(note) } else { fiche = .note(note) }
        } label: {
            HStack(spacing: 12) {
                IconeMatiere(matiere: note.matiere)
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(note.matiere).font(.subheadline.bold())
                        if cachee { Pastille(texte: "Nouvelle", genre: .accent) }
                        if note.bonus { Pastille(texte: "bonus") }
                    }
                    Text(
                        cachee
                            ? "Touche pour lancer la roulette et découvrir ta note."
                            : [majuscule(Jour.court(note.date)), note.commentaire].filter { !$0.isEmpty }.joined(separator: " · ")
                    )
                    .font(.caption).foregroundStyle(.secondary)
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
        .buttonStyle(Pression())
    }
}

/// Journée sans aucun cours, avec le jour de la reprise s'il est connu.
struct CarteVacances: View {
    @Environment(Magasin.self) private var magasin
    let jour: String

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "sun.max.fill").font(.title2).foregroundStyle(.white)
                .frame(width: 48, height: 48)
                .background(Color.orange.gradient, in: .rect(cornerRadius: 16, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text("Vacances").font(.system(.headline, design: .rounded))
                if let retour = magasin.prochaineReprise(apres: jour) {
                    let jours = Jour.ecart(de: jour, a: retour)
                    Text("Reprise \(jours > 1 ? "dans \(jours) jours, " : "")\(Jour.long(retour))").font(.subheadline).foregroundStyle(.secondary)
                } else {
                    Text("Pas de cours. Profite du temps libre.").font(.subheadline).foregroundStyle(.secondary)
                }
            }
        }
        .carte()
        .accessibilityElement(children: .combine)
    }
}

/// Jours avant les prochaines vacances. Pendant, `CarteVacances` dit quand les cours reprennent.
struct CompteARebours: View {
    @Environment(Magasin.self) private var magasin

    var body: some View {
        let base = Jour.aujourdhui()
        if case .vacances(let nom, let jour) = magasin.compteARebours(base) {
            let jours = Jour.ecart(de: base, a: jour)
            HStack(spacing: 14) {
                VStack(spacing: -2) {
                    Text("\(jours)").font(.system(.title2, design: .rounded, weight: .bold)).monospacedDigit().minimumScaleFactor(0.7).lineLimit(1)
                    Text(jours > 1 ? "jours" : "jour").font(.caption2.weight(.semibold))
                }
                .foregroundStyle(.white)
                .frame(width: 56, height: 56)
                .background(Color.orange.gradient, in: .rect(cornerRadius: 18, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Avant les vacances").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    Text(nom ?? "Bientôt les vacances").font(.system(.headline, design: .rounded))
                    Text("À partir du \(Jour.long(jour))").font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
            .carte()
            .accessibilityElement(children: .combine)
        }
    }
}
