import Charts
import MoyeoCore
import SwiftUI

struct AccueilView: View {
    @Environment(Magasin.self) private var magasin
    @Environment(Navigation.self) private var navigation
    @State private var fiche: Fiche?
    @State private var aReveler: Fiche?
    @State private var csv: URL?
    @State private var filtre = ""

    private var base: String { Jour.aujourdhui() }

    var body: some View {
        NavigationStack {
            Page {
                MoyenneView()
                aVenir
                devoirs
                dernieresNotes
                matieres
                statistiques
                bilan
            }
            .navigationTitle(magasin.eleve.isEmpty ? "Moyeo" : magasin.eleve)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        if magasin.periodes.count > 1 {
                            Picker("Période", selection: periode) {
                                ForEach(magasin.periodes, id: \.nom) { Text($0.nom).tag($0.nom) }
                            }
                            .pickerStyle(.inline)
                        }
                        Button("Exporter en CSV", systemImage: "square.and.arrow.up") {
                            Task { csv = await magasin.exporterCSV() }
                        }
                    } label: { Label("Options des notes", systemImage: "ellipsis.circle") }
                }
            }
            .refreshable { await magasin.rafraichir(manuel: true) }
            .sheet(item: $fiche) { FicheView(fiche: $0) }
            .sheet(item: $csv) { FeuillePartage(url: $0) }
            .fullScreenCover(item: $aReveler) { if case .note(let note) = $0 { RouletteView(note: note) } }
        }
    }

    private var periode: Binding<String> {
        Binding(
            get: { magasin.periode?.nom ?? "" },
            set: { nom in Task { await magasin.choisirPeriode(nom) } })
    }

    private var aVenir: some View {
        let liste = evaluations(
            devoirs: magasin.devoirs, cours: magasin.cours, debut: base, fin: Jour.ajouter(base, 7))
        return Rubrique(titre: "Évaluations à venir") {
            if liste.isEmpty {
                Vide(texte: "Aucune évaluation prévue dans les 7 prochains jours.", icone: "doc.text")
            } else {
                Lignes(elements: Array(liste.prefix(6))) { LigneEvaluation(evaluation: $0, fiche: $fiche) }
            }
        }
    }

    private var devoirs: some View {
        let jours = grouper(magasin.devoirs, limite: Jour.ajouter(base, 7)).prefix(3)
        return Rubrique(titre: "Devoirs à venir") {
            if jours.isEmpty {
                Vide(texte: "Rien à rendre cette semaine.", icone: "checkmark.circle")
            } else {
                ForEach(jours) { JourneeDevoirs(journee: $0, maximum: 3, fiche: $fiche) }
                Button("Voir tous les devoirs") { navigation.onglet = .devoirs }.font(.subheadline.weight(.medium))
            }
        }
    }

    private var dernieresNotes: some View {
        let recentes = valides(magasin.notes)
            .filter { $0.date >= Jour.ajouter(base, -3) }
            .sorted { $0.date > $1.date }
        return Rubrique(titre: "Dernières notes") {
            if recentes.isEmpty {
                Vide(texte: "Aucune nouvelle note ces 3 derniers jours.", icone: "star")
            } else {
                Lignes(elements: recentes) { note in
                    let cachee = magasin.verrouillee(note)
                    Button {
                        if cachee { aReveler = .note(note) } else { fiche = .note(note) }
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text(note.matiere).font(.subheadline.bold())
                                    if cachee {
                                        Pastille(texte: "Nouvelle", genre: .accent)
                                    } else {
                                        Text(Jour.court(note.date)).font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                                Text(
                                    cachee
                                        ? "Touche pour lancer la roulette et découvrir ta note."
                                        : note.commentaire.isEmpty ? "Note publiée sur PRONOTE." : note.commentaire
                                )
                                .font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text(cachee ? "?" : nombre(sur20(note)))
                                .font(.title3.bold()).monospacedDigit()
                                .foregroundStyle(cachee ? Color.accent : .primary)
                            Text("/20").font(.caption).foregroundStyle(.secondary)
                        }
                        .multilineTextAlignment(.leading)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var matieres: some View {
        let m = moyennes(magasin.notes)
        let ordonnees = triees(magasin.notes)
        let requete = sansAccents(filtre.trimmingCharacters(in: .whitespaces))
        let visibles = m.matieres.filter { requete.isEmpty || sansAccents($0).contains(requete) }
        return Rubrique(titre: "Progression par matière") {
            if m.matieres.isEmpty {
                Vide(texte: "Rien pour le moment.", icone: "chart.bar")
            } else {
                if m.matieres.count > 5 {
                    HStack {
                        Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                        TextField("Rechercher une matière", text: $filtre).autocorrectionDisabled()
                        Text("\(visibles.count)").foregroundStyle(.secondary)
                    }
                    .carte()
                }
                if visibles.isEmpty {
                    Text("Aucune matière ne correspond.").foregroundStyle(.secondary)
                } else {
                    Lignes(elements: visibles) { matiere in
                        LigneMatiere(
                            matiere: matiere, moyenne: m.par[matiere] ?? 0,
                            notes: ordonnees.filter { $0.matiere == matiere })
                    }
                }
            }
        }
    }

    private var statistiques: some View {
        let valeurs = triees(magasin.notes).compactMap(sur20)
        return Rubrique(titre: "Statistiques") {
            if valeurs.isEmpty {
                Vide(texte: "Rien pour le moment.", icone: "chart.xyaxis.line")
            } else {
                Tuiles {
                    Tuile(titre: "Meilleure note", valeur: nombre(valeurs.max()), detail: "sur 20")
                    Tuile(titre: "Régularité", valeur: nombre(ecartType(valeurs)), detail: "écart-type, plus bas = plus régulier")
                    Tuile(
                        titre: "Meilleur jour", valeur: majuscule(meilleurJour(magasin.notes)?.jour ?? "–"),
                        detail: "selon la date des notes")
                }
            }
        }
    }

    private var bilan: some View {
        let semaine = valides(magasin.notes).filter { $0.date >= Jour.ajouter(base, -6) }
        return Rubrique(titre: "Bilan de la semaine") {
            Tuiles {
                Tuile(titre: "Notes", valeur: "\(semaine.count)", detail: "cette semaine")
                Tuile(titre: "Moyenne", valeur: nombre(moyennes(semaine).generale), detail: "de la semaine")
                Tuile(
                    titre: "Devoirs", valeur: "\(magasin.devoirs.filter { !magasin.fait($0) }.count)",
                    detail: "à faire")
            }
        }
    }
}

private struct LigneMatiere: View {
    let matiere: String
    let moyenne: Double
    let notes: [Note]

    var body: some View {
        let valeurs = notes.compactMap(sur20)
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(matiere).font(.subheadline.bold())
                Spacer()
                Text(nombre(moyenne)).font(.headline).monospacedDigit()
            }
            ProgressView(value: min(20, max(0, moyenne)), total: 20)
            if valeurs.count > 1, let premier = valeurs.first, let dernier = valeurs.last {
                let delta = dernier - premier
                HStack {
                    Pastille(texte: "\(delta >= 0 ? "▲" : "▼") \(nombre(abs(delta)))", genre: delta >= 0 ? .hausse : .baisse)
                    Text("depuis la 1re note").font(.caption).foregroundStyle(.secondary)
                }
            } else {
                Pastille(texte: pluriel(valeurs.count, "note"))
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Moyenne générale, objectif et courbe de progression.
private struct MoyenneView: View {
    @Environment(Magasin.self) private var magasin
    @State private var reglage = false
    @State private var objectif = ""

    var body: some View {
        let generale = moyennes(magasin.notes).generale
        let classe = moyennes(magasin.notes, valeur: classeSur20).generale
        let points = progression(magasin.notes)
        let part = max(0, min(1, (generale ?? 0) / magasin.prefs.objectif))

        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Moyenne générale" + (magasin.periode.map { " · \($0.nom)" } ?? ""))
                        .font(.caption.weight(.medium)).foregroundStyle(.secondary)
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(nombre(generale)).font(.system(size: 50, weight: .bold)).monospacedDigit()
                            .lineLimit(1).minimumScaleFactor(0.5)
                        Text("/20").foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .combine)
                    if let generale, let classe {
                        let ecart = generale - classe
                        HStack {
                            Pastille(texte: "\(ecart >= 0 ? "▲" : "▼") \(nombre(abs(ecart)))", genre: ecart >= 0 ? .hausse : .baisse)
                            Text("classe : \(nombre(classe))").font(.caption).foregroundStyle(.secondary)
                        }
                    } else {
                        Text("Pas de moyenne de classe disponible.").font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Button {
                    objectif = nombre(magasin.prefs.objectif, decimales: 1)
                    reglage = true
                } label: {
                    VStack(spacing: 6) {
                        ZStack {
                            Circle().stroke(Color(.tertiarySystemFill), lineWidth: 8)
                            Circle().trim(from: 0, to: part)
                                .stroke(Color.accent, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                                .rotationEffect(.degrees(-90))
                            Text("\(Int((part * 100).rounded())) %").font(.subheadline.bold()).foregroundStyle(Color.primary)
                        }
                        .frame(width: 76, height: 76)
                        Text("Objectif \(nombre(magasin.prefs.objectif, decimales: 1))").font(.caption.weight(.medium))
                    }
                }
                .accessibilityLabel("Objectif \(nombre(magasin.prefs.objectif, decimales: 1)) sur 20, atteint à \(Int((part * 100).rounded())) pour cent")
                .accessibilityHint("Modifier l'objectif")
            }
            if points.count > 1 {
                Chart(points.indices, id: \.self) { i in
                    AreaMark(x: .value("Note", i), y: .value("Moyenne", points[i]))
                        .foregroundStyle(.linearGradient(colors: [.accent.opacity(0.18), .clear], startPoint: .top, endPoint: .bottom))
                    LineMark(x: .value("Note", i), y: .value("Moyenne", points[i]))
                        .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                    if i == points.count - 1 {
                        PointMark(x: .value("Note", i), y: .value("Moyenne", points[i]))
                    }
                }
                .foregroundStyle(Color.accent)
                .chartYScale(domain: 0...20)
                .chartXAxis(.hidden)
                .chartYAxis { AxisMarks(values: [0, 10, 20]) }
                .frame(height: 110)
                .accessibilityLabel("Évolution de la moyenne générale")
            }
        }
        .carte()
        .alert("Objectif de moyenne", isPresented: $reglage) {
            TextField("14", text: $objectif).keyboardType(.decimalPad)
            Button("Enregistrer") {
                if let v = lireNombre(objectif) { Task { await magasin.changerObjectif(v) } }
            }
            Button("Annuler", role: .cancel) {}
        } message: { Text("Entre 0,5 et 20.") }
    }
}
