import MoyeoCore
import SwiftUI

struct DevoirsView: View {
    @Environment(Magasin.self) private var magasin
    @State private var fiche: Fiche?
    @State private var ajout: Tache?

    var body: some View {
        let base = Jour.aujourdhui()
        let controles = evaluations(devoirs: magasin.devoirs, cours: magasin.cours, debut: base)
        let jours = grouper(magasin.devoirs)
        let total = jours.reduce(0) { $0 + $1.devoirs.count }
        let restants = jours.reduce(0) { $0 + $1.devoirs.filter { !magasin.fait($0) }.count }

        NavigationStack {
            Page {
                Rubrique(titre: "Contrôles repérés") {
                    if controles.isEmpty {
                        Vide(texte: "Aucun contrôle repéré pour le moment.", icone: "doc.text.magnifyingglass")
                    } else {
                        Lignes(elements: controles) { LigneEvaluation(evaluation: $0, fiche: $fiche) }
                    }
                }
                Rubrique(titre: "À faire, jour par jour") {
                    if jours.isEmpty {
                        Vide(texte: "Rien à faire pour le moment.", icone: "checkmark.circle")
                    } else {
                        HStack {
                            Pastille(texte: "\(restants) à faire", genre: .accent)
                            Pastille(texte: pluriel(total - restants, "fait"))
                            Pastille(texte: pluriel(jours.count, "jour"))
                        }
                        ForEach(jours) { JourneeDevoirs(journee: $0, fiche: $fiche) }
                    }
                }
            }
            .navigationTitle("Devoirs")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Ajouter un devoir ou un contrôle", systemImage: "plus") { ajout = .nouvelle() }
                }
            }
            .sheet(item: $ajout) { TacheView(tache: $0) }
            .refreshable { await magasin.rafraichir(manuel: true) }
            .sheet(item: $fiche) { FicheView(fiche: $0) }
        }
    }
}

struct JourneeDevoirs: View {
    let journee: Journee
    var maximum = Int.max
    @Binding var fiche: Fiche?

    var body: some View {
        let base = Jour.aujourdhui()
        let urgents = journee.devoirs.filter { urgence($0.date, base: base).urgent }.count
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(Jour.relatif(journee.jour, base: base)).font(.headline)
                Text(pluriel(journee.devoirs.count, "devoir")).font(.subheadline).foregroundStyle(.secondary)
                Spacer()
                if urgents > 0 { Pastille(texte: pluriel(urgents, "urgent"), genre: .alerte) }
            }
            Lignes(elements: Array(journee.devoirs.prefix(maximum))) { LigneDevoir(devoir: $0, fiche: $fiche) }
        }
    }
}

struct LigneDevoir: View {
    @Environment(Magasin.self) private var magasin
    let devoir: Devoir
    @Binding var fiche: Fiche?

    var body: some View {
        let fait = magasin.fait(devoir)
        HStack(alignment: .top, spacing: 12) {
            Button {
                Task { await magasin.cocher(devoir, !fait) }
            } label: {
                Image(systemName: fait ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundStyle(fait ? Color.accent : .secondary)
                    .contentTransition(.symbolEffect(.replace))
                    .symbolEffect(.bounce, value: fait)
            }
            .buttonStyle(Pression())
            .sensoryFeedback(.success, trigger: fait) { _, nouveau in nouveau }
            .accessibilityLabel("Marquer « \(devoir.texte) » comme fait")
            .accessibilityValue(fait ? "fait" : "à faire")

            Button { fiche = .devoir(devoir) } label: {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Image(systemName: StyleMatiere(devoir.matiere).icone).font(.caption)
                            .foregroundStyle(StyleMatiere(devoir.matiere).couleur).accessibilityHidden(true)
                        Text(devoir.matiere).font(.subheadline.bold()).lineLimit(1)
                        if devoir.tache != nil { Pastille(texte: "perso") }
                        if rang(devoir.matiere) < 3 {
                            Pastille(texte: etiquette(devoir.matiere), genre: .accent)
                        }
                    }
                    Text(devoir.texte)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .strikethrough(fait)
                        .lineLimit(3)
                        .multilineTextAlignment(.leading)
                    if !devoir.fichiers.isEmpty {
                        Label(pluriel(devoir.fichiers.count, "fichier"), systemImage: "paperclip")
                            .font(.caption).foregroundStyle(Color.accent)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .opacity(fait ? 0.5 : 1)
                .animation(.easeOut(duration: 0.25), value: fait)
                .contentShape(.rect)
            }
            .buttonStyle(Pression())
        }
    }
}

struct LigneEvaluation: View {
    @Environment(Magasin.self) private var magasin
    let evaluation: Evaluation
    @Binding var fiche: Fiche?

    var body: some View {
        let u = urgence(evaluation.date, base: Jour.aujourdhui())
        Button {
            switch evaluation.source {
            case .devoir(let d): fiche = .devoir(d)
            case .cours(let c): fiche = .cours(c)
            }
        } label: {
            HStack(spacing: 12) {
                VStack(spacing: 0) {
                    Text("\(Jour.numero(evaluation.date))").font(.headline)
                    Text(Jour.mois(evaluation.date)).font(.caption2).foregroundStyle(.secondary)
                }
                .frame(width: 46, height: 46)
                .background(StyleMatiere(evaluation.matiere).couleur.opacity(0.15), in: .rect(cornerRadius: 16, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(evaluation.matiere).font(.subheadline.bold())
                    Text("\(evaluation.texte) · \(u.texte)").font(.caption).foregroundStyle(.secondary).lineLimit(2)
                }
                Spacer(minLength: 0)
                if magasin.plan(evaluation.cle) != nil {
                    Image(systemName: "brain.head.profile").font(.caption).foregroundStyle(Color.accent).accessibilityLabel("Révisions planifiées")
                }
                Pastille(texte: "J-\(max(0, u.reste))", genre: u.urgent ? .alerte : .neutre)
            }
            .multilineTextAlignment(.leading)
            .contentShape(.rect)
        }
        .buttonStyle(Pression())
    }
}
