import MoyeoCore
import SwiftUI

/// Contrôle pour lequel on ouvre la feuille de planification.
struct Examen: Identifiable, Hashable {
    let matiere: String
    let texte: String
    let date: String
    var id: String { cleExamen(matiere, date) }
}

extension Examen {
    init(_ e: Evaluation) { self.init(matiere: e.matiere, texte: e.texte, date: e.date) }
    init(_ p: PlanRevision) { self.init(matiere: p.matiere, texte: p.texte, date: p.date) }
}

/// Tous les plans, et les contrôles qui n'en ont pas encore.
struct RevisionsView: View {
    @Environment(Magasin.self) private var magasin
    @State private var examen: Examen?
    @State private var ajout: Tache?

    var body: some View {
        let base = Jour.aujourdhui()
        let plans = magasin.carnet.plans.filter { $0.date >= base }
        let sansPlan = evaluations(devoirs: magasin.devoirs, cours: magasin.cours, debut: Jour.ajouter(base, 1))
            .filter { magasin.plan($0.cle) == nil }
        Page {
            if !plans.isEmpty {
                Rubrique(titre: "Mes plans") {
                    ForEach(plans) { p in CartePlan(plan: p) { examen = Examen(p) } }
                }
            }
            Rubrique(titre: "Contrôles à préparer") {
                if sansPlan.isEmpty {
                    Vide(texte: plans.isEmpty ? "Aucun contrôle annoncé. Ajoute les tiens !" : "Tous tes contrôles ont un plan.", icone: "brain.head.profile")
                } else {
                    Lignes(elements: sansPlan) { e in
                        Button { examen = Examen(e) } label: {
                            HStack(spacing: 12) {
                                IconeMatiere(matiere: e.matiere)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(e.matiere).font(.subheadline.bold())
                                    Text("\(e.texte) · \(urgence(e.date, base: base).texte)").font(.caption).foregroundStyle(.secondary).lineLimit(2)
                                }
                                Spacer(minLength: 0)
                                Pastille(texte: "Planifier", genre: .accent)
                            }
                            .multilineTextAlignment(.leading)
                            .contentShape(.rect)
                        }
                        .buttonStyle(Pression())
                    }
                }
                Button("Ajouter un contrôle") { ajout = .nouvelle(controle: true) }
                    .font(.subheadline.weight(.semibold)).boutonSecondaire()
            }
        }
        .navigationTitle("Révisions")
        .sheet(item: $examen) { PlanifierView(examen: $0) }
        .sheet(item: $ajout) { TacheView(tache: $0) }
    }
}

private struct CartePlan: View {
    @Environment(Magasin.self) private var magasin
    let plan: PlanRevision
    let modifier: () -> Void

    var body: some View {
        let base = Jour.aujourdhui()
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                IconeMatiere(matiere: plan.matiere)
                VStack(alignment: .leading, spacing: 2) {
                    Text(plan.matiere).font(.system(.headline, design: .rounded))
                    Text("Contrôle \(urgence(plan.date, base: base).texte) · \(plan.faites)/\(plan.seances.count) séances").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Menu {
                    Button("Modifier", systemImage: "slider.horizontal.3", action: modifier)
                    Button("Supprimer le plan", systemImage: "trash", role: .destructive) { withAnimation { magasin.supprimer(plan) } }
                } label: { Image(systemName: "ellipsis").padding(10).contentShape(.rect) }
                .accessibilityLabel("Options du plan de \(plan.matiere)")
            }
            Jauge(part: Double(plan.faites) / Double(max(1, plan.seances.count)), couleur: StyleMatiere(plan.matiere).couleur)
            ForEach(plan.seances, id: \.jour) { LigneSeance(plan: plan, seance: $0) }
            if plan.manquees(base) > 0, plan.replanifie(base) != plan {
                Button("Rattraper \(pluriel(plan.manquees(base), "séance"))") {
                    withAnimation(.spring) { magasin.enregistrer(plan.replanifie(base)) }
                }
                .font(.subheadline.weight(.semibold)).boutonSecondaire()
            }
        }
        .carte()
    }
}

private struct LigneSeance: View {
    @Environment(Magasin.self) private var magasin
    let plan: PlanRevision
    let seance: SeanceRevision
    var avecMatiere = false

    var body: some View {
        let base = Jour.aujourdhui()
        let manquee = !seance.faite && seance.jour < base
        Button { withAnimation(.spring) { magasin.cocher(plan, jour: seance.jour) } } label: {
            HStack(spacing: 12) {
                Image(systemName: seance.faite ? "checkmark.circle.fill" : "circle")
                    .font(.title2).foregroundStyle(seance.faite ? Color.accent : .secondary)
                    .contentTransition(.symbolEffect(.replace))
                    .symbolEffect(.bounce, value: seance.faite)
                VStack(alignment: .leading, spacing: 2) {
                    Text(avecMatiere ? plan.matiere : Jour.relatif(seance.jour, base: base)).font(.subheadline.bold())
                    Text(
                        avecMatiere
                            ? "\(plan.minutes) min à \(hhmm(plan.heure)) · contrôle \(urgence(plan.date, base: base).texte)"
                            : "\(plan.minutes) min à \(hhmm(plan.heure))"
                    ).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if manquee { Pastille(texte: "manquée", genre: .alerte) }
            }
            .contentShape(.rect)
        }
        .buttonStyle(Pression())
        .sensoryFeedback(.success, trigger: seance.faite) { _, nouveau in nouveau }
        .accessibilityLabel("Séance de \(plan.matiere), \(Jour.relatif(seance.jour, base: base))")
        .accessibilityValue(seance.faite ? "faite" : manquee ? "manquée" : "à faire")
    }
}

/// Séances du jour, sur l'accueil. Rien s'il n'y en a pas.
struct RevisionsDuJour: View {
    @Environment(Magasin.self) private var magasin

    var body: some View {
        let base = Jour.aujourdhui()
        let plans = magasin.carnet.plans.filter { p in p.date > base && p.seances.contains { $0.jour == base } }
        if !plans.isEmpty {
            Rubrique(titre: "À réviser aujourd'hui") {
                Lignes(elements: plans) { p in
                    if let s = p.seances.first(where: { $0.jour == base }) { LigneSeance(plan: p, seance: s, avecMatiere: true) }
                }
            }
        }
    }
}

/// Répartit des séances avant un contrôle.
struct PlanifierView: View {
    @Environment(Magasin.self) private var magasin
    @Environment(\.dismiss) private var fermer
    let examen: Examen
    @State private var nombre = 3
    @State private var minutes = 30
    @State private var heure = Date()

    var body: some View {
        let base = Jour.aujourdhui()
        let ancien = magasin.plan(examen.id)
        let faites = ancien?.seances.filter(\.faite) ?? []
        let debut = faites.contains { $0.jour == base } ? Jour.ajouter(base, 1) : base
        let maximum = min(10, max(1, Jour.ecart(de: debut, a: examen.date)))
        let jours = joursDeRevision(du: debut, examen: examen.date, nombre: nombre)
        NavigationStack {
            Form {
                Section {
                    LabeledContent("Matière", value: examen.matiere)
                    LabeledContent("Contrôle", value: "\(Jour.court(examen.date)), \(urgence(examen.date, base: base).texte)")
                }
                Section {
                    Stepper(value: $nombre, in: 1...maximum) { LabeledContent("Séances", value: "\(nombre)") }
                    Picker("Durée", selection: $minutes) { ForEach([15, 20, 30, 45, 60, 90], id: \.self) { Text("\($0) min").tag($0) } }
                    DatePicker("Rappel à", selection: $heure, displayedComponents: .hourAndMinute)
                } footer: {
                    Text("Les séances s'espacent puis se rapprochent du contrôle : tu retiens mieux que si tu fais tout la veille.")
                }
                Section(faites.isEmpty ? "Tes séances" : "Prochaines séances") {
                    ForEach(jours, id: \.self) { j in
                        LabeledContent(Jour.relatif(j, base: base), value: "J-\(Jour.ecart(de: j, a: examen.date))")
                    }
                }
            }
            .fondMoyeo()
            .navigationTitle("Planifier")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { fermer() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Enregistrer") {
                        let c = Calendar.current.dateComponents([.hour, .minute], from: heure)
                        let plan = PlanRevision(
                            matiere: examen.matiere, texte: examen.texte, date: examen.date, minutes: minutes,
                            heure: (c.hour ?? 18) * 60 + (c.minute ?? 0),
                            seances: (faites + jours.map { SeanceRevision(jour: $0) }).sorted { $0.jour < $1.jour })
                        magasin.enregistrer(plan)
                        magasin.toast = "\(pluriel(jours.count, "séance")) de \(examen.matiere) au programme"
                        Task { await magasin.demanderNotifications() }
                        fermer()
                    }
                }
            }
        }
        .onAppear {
            let restantes = ancien.map { $0.seances.count - $0.faites } ?? seancesConseillees(du: base, examen: examen.date)
            nombre = min(maximum, max(1, restantes))
            minutes = ancien?.minutes ?? 30
            heure = Reveil.date(base, ancien?.heure ?? 18 * 60) ?? Date()
        }
    }
}
