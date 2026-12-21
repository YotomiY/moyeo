import MoyeoCore
import SwiftUI

/// Détail affiché dans une feuille.
enum Fiche: Identifiable, Hashable {
    case devoir(Devoir)
    case cours(Cours)
    case note(Note)
    var id: Self { self }
}

struct FicheView: View {
    @Environment(Magasin.self) private var magasin
    @Environment(\.dismiss) private var fermer
    let fiche: Fiche

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(spacing: 10) {
                        IconeMatiere(matiere: titre, taille: 64)
                        Text(titre).font(.system(.title2, design: .rounded, weight: .bold)).multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                }
                .listRowBackground(Color.clear)
                contenu
            }
                .scrollContentBackground(.hidden)
                .navigationTitle("")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { Button("Fermer") { fermer() } }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private var titre: String {
        switch fiche {
        case .devoir(let d): d.matiere
        case .cours(let c): c.matiere
        case .note(let n): n.matiere
        }
    }

    @ViewBuilder private var contenu: some View {
        switch fiche {
        case .devoir(let d):
            Section {
                Text(d.texte.isEmpty ? "Aucun détail fourni par PRONOTE." : d.texte).textSelection(.enabled)
            }
            Section {
                LabeledContent("Échéance", value: Jour.court(d.date))
                LabeledContent("Délai", value: urgence(d.date, base: Jour.aujourdhui()).texte)
                LabeledContent("Priorité", value: etiquette(d.matiere))
                Toggle(
                    "Fait",
                    isOn: Binding(
                        get: { magasin.fait(d) },
                        set: { valeur in Task { await magasin.cocher(d, valeur) } }))
            }
            let fichiers = d.fichiers.filter { $0.lien != nil }
            if !fichiers.isEmpty {
                Section("Fichiers") {
                    ForEach(fichiers, id: \.self) { f in
                        if let lien = f.lien { Link(destination: lien) { Label(f.nom, systemImage: "paperclip") } }
                    }
                }
            }
        case .cours(let c):
            LabeledContent("Date", value: Jour.court(c.jour))
            LabeledContent("Horaire", value: "\(heure(c.debut)) – \(heure(c.fin))")
            if !c.salle.isEmpty { LabeledContent("Salle", value: c.salle) }
            if !c.prof.isEmpty { LabeledContent("Professeur", value: c.prof) }
            LabeledContent("Contrôle", value: c.controle ? "Oui" : "Non")
            LabeledContent("Statut", value: c.annule ? "Annulé" : "Confirmé")
        case .note(let n):
            Section {
                (Text(nombre(sur20(n))).font(.system(size: 54, weight: .bold, design: .rounded)) + Text(" /20").foregroundStyle(.secondary))
                    .frame(maxWidth: .infinity)
            }
            Section {
                LabeledContent("Note brute", value: "\(nombre(n.note)) / \(nombre(n.sur))")
                LabeledContent("Coefficient", value: nombre(n.coef ?? 1))
                if n.classe != nil {
                    LabeledContent("Moyenne de classe", value: "\(nombre(n.classe)) / \(nombre(n.sur))")
                }
                LabeledContent("Date", value: Jour.court(n.date))
            }
            if !n.commentaire.isEmpty { Section("Commentaire") { Text(n.commentaire) } }
        }
    }
}
