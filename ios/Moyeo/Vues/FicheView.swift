import MoyeoCore
import QuickLook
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
    @State private var examen: Examen?
    @State private var modification: Tache?
    @State private var apercu: URL?
    @State private var telechargement: Fichier?
    @State private var erreur: String?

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
        .sheet(item: $examen) { PlanifierView(examen: $0) }
        .sheet(item: $modification, onDismiss: { fermer() }) { TacheView(tache: $0) }
        .quickLookPreview($apercu)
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
            if estControle(d) { revisions(Examen(matiere: d.matiere, texte: d.texte, date: d.date)) }
            if let t = magasin.tache(d) { Button("Modifier ou supprimer", systemImage: "pencil") { modification = t } }
            let fichiers = d.fichiers.filter { $0.lien != nil || ($0.depose && magasin.pronote != nil) }
            if !fichiers.isEmpty {
                Section("Pièces jointes") {
                    ForEach(fichiers.indices, id: \.self) { i in piece(fichiers[i], d) }
                    if let erreur { Text(erreur).font(.caption).foregroundStyle(.red) }
                }
            }
        case .cours(let c):
            LabeledContent("Date", value: Jour.court(c.jour))
            LabeledContent("Horaire", value: "\(heure(c.debut)) – \(heure(c.fin))")
            if !c.salle.isEmpty { LabeledContent("Salle", value: c.salle) }
            if !c.prof.isEmpty { LabeledContent("Professeur", value: c.prof) }
            LabeledContent("Contrôle", value: c.controle ? "Oui" : "Non")
            LabeledContent("Statut", value: c.annule ? "Annulé" : "Confirmé")
            if c.controle, !c.annule {
                revisions(Examen(matiere: c.matiere, texte: "Contrôle en cours", date: c.jour))
            }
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

    @ViewBuilder private func revisions(_ e: Examen) -> some View {
        if e.date > Jour.aujourdhui() {
            Section {
                Button(magasin.plan(e.id) == nil ? "Planifier mes révisions" : "Modifier mes révisions", systemImage: "brain.head.profile") {
                    examen = e
                }
            }
        }
    }

    /// Un fichier déposé dans PRONOTE s'ouvre ici ; un lien, dans le navigateur.
    @ViewBuilder private func piece(_ f: Fichier, _ d: Devoir) -> some View {
        if f.depose, magasin.pronote != nil {
            Button { Task { await ouvrir(f, d) } } label: {
                HStack {
                    Label(f.nom, systemImage: "doc.fill")
                    Spacer()
                    if telechargement == f { ProgressView() }
                }
            }
            .disabled(telechargement != nil)
        } else if let lien = f.lien {
            Link(destination: lien) { Label(f.nom.isEmpty ? f.url : f.nom, systemImage: f.depose ? "doc.fill" : "link") }
        }
    }

    private func ouvrir(_ f: Fichier, _ d: Devoir) async {
        (telechargement, erreur) = (f, nil)
        defer { telechargement = nil }
        do { apercu = try await magasin.ouvrirFichier(f, de: d) } catch is CancellationError {} catch { erreur = erreurLisible(error) }
    }
}
