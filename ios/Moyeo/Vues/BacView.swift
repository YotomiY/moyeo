import MoyeoCore
import SwiftUI

struct BacView: View {
    @Environment(Magasin.self) private var magasin
    @State private var choisie: EpreuveBac?
    @State private var ajout = false

    private func reglage<T>(_ champ: WritableKeyPath<ReglagesBac, T>) -> Binding<T> {
        Binding(get: { magasin.carnet.bac[keyPath: champ] }, set: { v in magasin.modifierCarnet { $0.bac[keyPath: champ] = v } })
    }

    var body: some View {
        let r = resultatBac(magasin.carnet.bac, moyennes: magasin.moyennesAnnee)
        List {
            Section { resume(r) }
            if magasin.carnet.bac.classe == .terminale, notesDePremiere.allSatisfy({ magasin.carnet.bac.notes[$0.id] == nil }) {
                Section {
                    Button("Ajouter mes notes de première", systemImage: "plus.circle.fill") { ajout = true }
                } footer: { Text("Français, maths et spécialité arrêtée.") }
            }
            Section {
                Picker("Voie", selection: reglage(\.voie)) {
                    Text("Générale").tag(VoieBac.generale)
                    Text("Technologique").tag(VoieBac.technologique)
                }
                Picker("Ma classe", selection: reglage(\.classe)) {
                    Text("Première").tag(ClasseBac.premiere)
                    Text("Terminale").tag(ClasseBac.terminale)
                }
                Stepper(value: reglage(\.options), in: 0...4) { LabeledContent("Options", value: "\(magasin.carnet.bac.options)") }
            }
            if r.total > r.remplis, r.remplis > 0 {
                Section {
                    ForEach([10.0, 12, 14, 16], id: \.self) { seuil in
                        LabeledContent(seuil == 10 ? "Avoir le bac" : mentionBac(seuil)) {
                            let x = r.necessaire(seuil) ?? 0
                            ValeurBesoin(besoin: x <= 0 ? .atteint : x > 20 ? .impossible : .note(x))
                        }
                    }
                } header: { Text("Moyenne qu'il te faut sur le reste") } footer: {
                    Text("Sur les \(entier(r.total - r.remplis)) coefficients encore vides.")
                }
            }
            epreuves("Épreuves finales", r.lignes.filter { !$0.epreuve.continu })
            epreuves("Contrôle continu", r.lignes.filter { $0.epreuve.continu })
            Section {} footer: {
                Text("Coefficients de la session 2027. C'est une estimation : tes moyennes actuelles remplacent les notes que tu n'as pas encore. Le jury et la commission d'harmonisation peuvent changer le résultat.")
            }
        }
        .fondMoyeo()
        .navigationTitle("Bac")
        .task { await magasin.chargerToutesNotes() }
        .sheet(isPresented: $ajout) {
            NavigationStack {
                NotesDePremiereView(classe: .terminale) { ajout = false }
                    .navigationTitle("Notes de première")
                    .toolbar { Button("Fermer") { ajout = false } }
            }
        }
        .sheet(item: $choisie) { NoteBacView(epreuve: $0) }
    }

    @ViewBuilder private func resume(_ r: ResultatBac) -> some View {
        VStack(spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(nombre(r.moyenne)).font(.system(size: 54, weight: .bold, design: .rounded)).monospacedDigit().contentTransition(.numericText())
                Text("/20").foregroundStyle(.secondary)
            }
            if let m = r.moyenne { Pastille(texte: mentionBac(m), genre: m >= 12 ? .hausse : m >= 10 ? .accent : .alerte) }
            Jauge(part: r.remplis / max(1, r.total)).padding(.top, 6)
            Text(r.moyenne == nil ? "Touche une épreuve pour mettre une note." : "Estimé sur \(entier(r.remplis)) coefficients sur \(entier(r.total))")
                .font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
    }

    private func epreuves(_ titre: String, _ lignes: [LigneBac]) -> some View {
        Section("\(titre) · coef. \(entier(lignes.reduce(0) { $0 + $1.epreuve.coef }))") {
            ForEach(lignes) { l in
                Button { choisie = l.epreuve } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(l.epreuve.nom).font(.subheadline.weight(.semibold))
                            Text("Coef. \(entier(l.epreuve.coef))" + (l.matiere.map { " · moyenne de \($0)" } ?? (l.valeur == nil ? "" : " · ta note")))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(nombre(l.valeur)).font(.system(.title3, design: .rounded, weight: .bold)).monospacedDigit()
                            .foregroundStyle(l.valeur == nil ? Color.secondary : l.matiere == nil ? .accent : .primary)
                    }
                    .contentShape(.rect)
                }
                .foregroundStyle(Color.primary)
            }
        }
    }

    private func entier(_ v: Double) -> String { nombre(v, decimales: 0) }
}

/// Note saisie, ou matière dont la moyenne sert d'estimation.
private struct NoteBacView: View {
    @Environment(Magasin.self) private var magasin
    @Environment(\.dismiss) private var fermer
    let epreuve: EpreuveBac
    @State private var note = ""

    var body: some View {
        let moyennes = magasin.moyennesAnnee
        let bac = magasin.carnet.bac
        let actuelle = resultatBac(bac, moyennes: moyennes).lignes.first { $0.id == epreuve.id }
        NavigationStack {
            Form {
                Section("Ma note") {
                    TextField("Note sur 20", text: $note).keyboardType(.decimalPad)
                    Button("Enregistrer la note") {
                        guard let v = valeur else { return }
                        magasin.modifierCarnet { $0.bac.notes[epreuve.id] = v }
                        fermer()
                    }
                    .disabled(valeur == nil)
                }
                Section("Ou d'après une moyenne") {
                    choix("Aucune", "", coche: bac.notes[epreuve.id] == nil && actuelle?.matiere == nil, detail: "")
                    ForEach(moyennes.keys.sorted(), id: \.self) { m in
                        choix(m, m, coche: bac.notes[epreuve.id] == nil && actuelle?.matiere == m, detail: nombre(moyennes[m]))
                    }
                }
            }
            .fondMoyeo()
            .navigationTitle(epreuve.nom)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Fermer") { fermer() } }
        }
        .presentationDetents([.medium, .large])
        .onAppear { note = bac.notes[epreuve.id].map { nombre($0) } ?? "" }
    }

    private var valeur: Double? { lireNombre(note).flatMap { (0...20).contains($0) ? $0 : nil } }

    private func choix(_ titre: String, _ matiere: String, coche: Bool, detail: String) -> some View {
        Button {
            magasin.modifierCarnet {
                $0.bac.notes[epreuve.id] = nil
                $0.bac.matieres[epreuve.id] = matiere
            }
            fermer()
        } label: {
            HStack {
                Text(titre)
                Spacer()
                Text(detail).foregroundStyle(.secondary).monospacedDigit()
                if coche { Image(systemName: "checkmark").foregroundStyle(Color.accent) }
            }
            .contentShape(.rect)
        }
        .foregroundStyle(Color.primary)
        .accessibilityAddTraits(coche ? .isSelected : [])
    }
}
