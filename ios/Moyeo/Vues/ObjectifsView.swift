import MoyeoCore
import SwiftUI

/// Note à viser au prochain contrôle, matière par matière.
struct ObjectifsView: View {
    @Environment(Magasin.self) private var magasin
    @State private var generale = false
    @State private var coef = "1"
    @State private var controles = 1
    @State private var choisie: String?
    @State private var saisie = ""
    @FocusState private var clavier: Bool

    var body: some View {
        let notes = magasin.notes
        let m = moyennes(notes)
        let c = lireNombre(coef).flatMap { $0 > 0 ? $0 : nil }
        List {
            if m.matieres.isEmpty {
                Text("Il faut au moins une note pour calculer ce qu'il te faut.").foregroundStyle(.secondary)
            } else {
                Section {
                    Picker("Objectif visé", selection: $generale) {
                        Text("Par matière").tag(false)
                        Text("Moyenne générale").tag(true)
                    }
                    .pickerStyle(.segmented)
                    Stepper(value: $controles, in: 1...6) { LabeledContent("Contrôles à venir", value: "\(controles)") }
                    LabeledContent("Coefficient de chacun") {
                        TextField("1", text: $coef).focused($clavier).keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                    }
                } footer: {
                    Text(generale
                        ? "Pour \(nombre(magasin.prefs.objectif, decimales: 1))/20 de moyenne générale, en ne comptant que sur une seule matière."
                        : "Touche une matière pour changer son objectif.")
                }
                Section(controles > 1 ? "Il te faut, à chacun" : "Il te faut") {
                    ForEach(m.matieres, id: \.self) { matiere in
                        let objectif = generale ? magasin.prefs.objectif : magasin.objectif(matiere)
                        Button {
                            guard !generale else { return }
                            saisie = nombre(objectif, decimales: 1)
                            choisie = matiere
                        } label: {
                            ligne(
                                matiere, m.par[matiere], objectif,
                                c.flatMap {
                                    generale
                                        ? besoinGeneral(notes, matiere: matiere, objectif: objectif, coef: $0, nombre: controles)
                                        : besoin(notes, matiere: matiere, objectif: objectif, coef: $0, nombre: controles)
                                })
                        }
                        .foregroundStyle(Color.primary)
                    }
                }
            }
        }
        .fondMoyeo()
        .navigationTitle("Objectifs")
        .scrollDismissesKeyboard(.interactively)
        .alert(
            "Objectif en \(choisie ?? "")", isPresented: Binding(get: { choisie != nil }, set: { if !$0 { choisie = nil } }), presenting: choisie
        ) { matiere in
            TextField("14", text: $saisie).keyboardType(.decimalPad)
            Button("Enregistrer") {
                if let v = lireNombre(saisie) { magasin.modifierCarnet { $0.objectifs[matiere] = min(20, max(0.5, v)) } }
            }
            if magasin.carnet.objectifs[matiere] != nil {
                Button("Reprendre l'objectif général") { magasin.modifierCarnet { $0.objectifs[matiere] = nil } }
            }
            Button("Annuler", role: .cancel) {}
        } message: { _ in Text("Entre 0,5 et 20.") }
    }

    private func ligne(_ matiere: String, _ moyenne: Double?, _ objectif: Double, _ besoin: Besoin?) -> some View {
        HStack(spacing: 12) {
            IconeMatiere(matiere: matiere)
            VStack(alignment: .leading, spacing: 2) {
                Text(matiere).font(.subheadline.bold())
                Text("Moyenne \(nombre(moyenne)) · objectif \(nombre(objectif, decimales: 1))").font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            ValeurBesoin(besoin: besoin)
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

/// « 14,50 », « atteint » ou « hors de portée ».
struct ValeurBesoin: View {
    let besoin: Besoin?
    var body: some View {
        switch besoin {
        case .note(let x):
            // Arrondi au-dessus : la note affichée suffit vraiment.
            Text(nombre((x * 100 - 1e-6).rounded(.up) / 100)).font(.system(.title3, design: .rounded, weight: .bold)).monospacedDigit()
                .foregroundStyle(x > 16 ? Color.orange : .accent).contentTransition(.numericText())
        case .atteint: Pastille(texte: "atteint", genre: .hausse)
        case .impossible: Pastille(texte: "hors de portée", genre: .baisse)
        case nil: Text("–").foregroundStyle(.secondary)
        }
    }
}
