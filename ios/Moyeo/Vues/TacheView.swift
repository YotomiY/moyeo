import MoyeoCore
import SwiftUI

extension Tache {
    static func nouvelle(controle: Bool = false) -> Tache {
        Tache(matiere: "", texte: "", date: Jour.ajouter(Jour.aujourdhui(), 1), controle: controle)
    }
}

/// Ajoute ou modifie un devoir ou un contrôle personnel.
struct TacheView: View {
    @Environment(Magasin.self) private var magasin
    @Environment(\.dismiss) private var fermer
    @State var tache: Tache
    @FocusState private var saisie: Bool

    var body: some View {
        let existe = magasin.carnet.taches.contains { $0.id == tache.id }
        let matieres = magasin.matieresConnues
        NavigationStack {
            Form {
                Section {
                    Picker("Type", selection: $tache.controle) {
                        Text("Devoir").tag(false)
                        Text("Contrôle").tag(true)
                    }
                    .pickerStyle(.segmented)
                    HStack {
                        TextField("Matière", text: $tache.matiere).focused($saisie)
                        if !matieres.isEmpty {
                            Menu {
                                ForEach(matieres, id: \.self) { m in Button(m) { tache.matiere = m } }
                            } label: { Image(systemName: "chevron.up.chevron.down").padding(6) }
                            .accessibilityLabel("Choisir une matière")
                        }
                    }
                    TextField(tache.controle ? "Sur quoi ? (facultatif)" : "À faire", text: $tache.texte, axis: .vertical).lineLimit(1...5).focused($saisie)
                    DatePicker("Pour le", selection: date, displayedComponents: .date)
                } footer: {
                    Text("Reste sur ton iPhone : rien n'est ajouté dans PRONOTE. Les rappels et les révisions en tiennent compte.")
                }
                if existe {
                    Button("Supprimer", role: .destructive) {
                        magasin.supprimer(tache)
                        fermer()
                    }
                }
            }
            .fondMoyeo()
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(existe ? "Modifier" : tache.controle ? "Nouveau contrôle" : "Nouveau devoir")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { fermer() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Enregistrer") {
                        enregistrer()
                        fermer()
                    }
                    .disabled(incomplete)
                }
            }
        }
    }

    private var date: Binding<Date> {
        Binding(get: { Jour.date(tache.date) ?? Date() }, set: { tache.date = Jour.iso($0) })
    }

    private var incomplete: Bool {
        func vide(_ s: String) -> Bool { s.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        return vide(tache.matiere) || (!tache.controle && vide(tache.texte))
    }

    private func enregistrer() {
        var t = tache
        t.matiere = t.matiere.trimmingCharacters(in: .whitespacesAndNewlines)
        t.texte = t.texte.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.texte.isEmpty { t.texte = "Contrôle" }
        magasin.enregistrer(t)
    }
}
