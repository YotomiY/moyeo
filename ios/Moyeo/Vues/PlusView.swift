import MoyeoCore
import SwiftUI

struct PlusView: View {
    @Namespace private var espace
    @AppStorage("cantine") private var cantine = false

    private let colonnes = [GridItem(.adaptive(minimum: 150), spacing: 14)]

    var body: some View {
        NavigationStack {
            Page {
                LazyVGrid(columns: colonnes, spacing: 14) {
                    tuile("Mes notes", "Toute l'année", "list.star", .indigo, 0) { NotesView() }
                    tuile("Bac", "Note et mention estimées", "rosette", .brown, 1) { BacView() }
                    tuile("Révisions", "Avant chaque contrôle", "brain.head.profile", .mint, 2) { RevisionsView() }
                    tuile("Réveil", "Selon ton premier cours", "alarm.fill", .cyan, 2) { ReveilView() }
                    tuile("Classement", "Entre amis", "trophy.fill", .orange, 1) { ClassementView() }
                    tuile("Absences", "Retards et punitions", "clock.badge.exclamationmark.fill", .pink, 2) { AbsencesView() }
                    if cantine { tuile("Cantine", "Menus de la semaine", "fork.knife", .green, 3) { CantineView() } }
                    tuile("Informations", "De ton établissement", "megaphone.fill", .teal, 4) { InformationsView() }
                    tuile("Orientation", "Formations Parcoursup", "graduationcap.fill", .purple, 5) { OrientationView() }
                    tuile("Réglages", "Thème, alertes, compte", "gearshape.fill", .gray, 6) { ReglagesView() }
                }
            }
            .navigationTitle("Plus")
        }
    }

    private func tuile(
        _ titre: String, _ detail: String, _ icone: String, _ couleur: Color, _ rang: Int,
        @ViewBuilder vers: @escaping () -> some View
    ) -> some View {
        NavigationLink { vers().arriveeZoom(titre, espace) } label: {
            VStack(alignment: .leading, spacing: 4) {
                Image(systemName: icone).font(.title2.weight(.semibold)).foregroundStyle(.white)
                    .frame(width: 52, height: 52)
                    .background(couleur.gradient, in: .rect(cornerRadius: 18, style: .continuous))
                    .padding(.bottom, 14)
                Text(titre).font(.system(.headline, design: .rounded)).foregroundStyle(Color.primary)
                Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
            }
            .carte()
            .departZoom(titre, espace)
        }
        .buttonStyle(Pression())
        .accessibilityLabel(titre)
        .apparition(rang)
    }
}

struct AbsencesView: View {
    @Environment(Magasin.self) private var magasin

    var body: some View {
        List {
            if let v = magasin.vieScolaire {
                Section("Absences · \(v.absences.count)") {
                    if v.absences.isEmpty { vide("Aucune absence sur la période.") }
                    ForEach(v.absences, id: \.self) { a in
                        ligne(
                            Jour.court(a.debut),
                            detail: a.jours > 0 ? pluriel(a.jours, "jour") : a.heures.isEmpty ? "" : "\(a.heures) h",
                            etat: a.justifiee ? "justifiée" : "à justifier", ok: a.justifiee, a.motifs)
                    }
                }
                Section("Retards · \(v.retards.count)") {
                    if v.retards.isEmpty { vide("Aucun retard sur la période.") }
                    ForEach(v.retards, id: \.self) { r in
                        ligne(
                            Jour.court(r.date), detail: "\(r.minutes) min",
                            etat: r.justifie ? "justifié" : "à justifier", ok: r.justifie, r.motifs)
                    }
                }
                Section("Punitions · \(v.punitions.count)") {
                    if v.punitions.isEmpty { vide("Aucune punition sur la période.") }
                    ForEach(v.punitions, id: \.self) { p in
                        ligne(
                            p.date.isEmpty ? "Punition" : Jour.court(p.date), detail: "",
                            etat: p.fait ? "purgée" : "à faire", ok: p.fait, p.motifs)
                    }
                }
            } else {
                ProgressView().frame(maxWidth: .infinity)
            }
        }
        .fondMoyeo()
        .navigationTitle("Absences")
        .task { await magasin.chargerVieScolaire() }
        .refreshable { await magasin.chargerVieScolaire(force: true) }
    }

    private func vide(_ texte: String) -> some View { Text(texte).foregroundStyle(.secondary) }

    private func ligne(_ titre: String, detail: String, etat: String, ok: Bool, _ motifs: [String]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(majuscule(titre)).font(.headline)
                Spacer()
                if !detail.isEmpty { Pastille(texte: detail) }
                Pastille(texte: etat, genre: ok ? .neutre : .alerte)
            }
            Text(motifs.isEmpty ? "Aucun motif indiqué." : motifs.joined(separator: " · "))
                .font(.subheadline).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}

struct OrientationView: View {
    @State private var requete = ""
    @State private var resultats: [Formation]?
    @State private var erreur: String?
    @State private var enCours = false

    var body: some View {
        List {
            if enCours {
                ProgressView().frame(maxWidth: .infinity)
            } else if let erreur {
                ContentUnavailableView("Recherche impossible", systemImage: "exclamationmark.triangle", description: Text(erreur))
            } else if let resultats {
                if resultats.isEmpty { ContentUnavailableView.search(text: requete) }
                ForEach(Array(resultats.enumerated()), id: \.offset) { _, f in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(f.formation.isEmpty ? "Formation" : f.formation).font(.headline)
                        Text([f.etablissement.isEmpty ? "Établissement inconnu" : f.etablissement, f.ville].filter { !$0.isEmpty }.joined(separator: ", "))
                            .font(.subheadline).foregroundStyle(.secondary)
                        Text("Mention bien \(pourcent(f.mention_bien)) · très bien \(pourcent(f.mention_tres_bien))" + (f.session.isEmpty ? "" : " · session \(f.session)"))
                            .font(.caption).foregroundStyle(.secondary)
                        Pastille(texte: "Taux d'accès \(pourcent(f.taux_acces))", genre: .accent)
                    }
                    .padding(.vertical, 4)
                }
            } else {
                ContentUnavailableView(
                    "Formations Parcoursup", systemImage: "graduationcap",
                    description: Text("Cherche une formation, un métier ou une ville."))
            }
        }
        .fondMoyeo()
        .navigationTitle("Orientation")
        .searchable(text: $requete, placement: .navigationBarDrawer(displayMode: .always), prompt: "Formation, métier, ville")
        .onSubmit(of: .search) { Task { await chercher() } }
    }

    private func pourcent(_ v: Double?) -> String { v.map { "\(Int($0.rounded())) %" } ?? "–" }

    private func chercher() async {
        let q = String(requete.trimmingCharacters(in: .whitespaces).prefix(80))
        erreur = nil
        guard q.count >= 2 else { return erreur = "Indique au moins deux caractères." }
        enCours = true
        defer { enCours = false }
        do { resultats = try await Parcoursup.chercher(q) } catch is CancellationError {} catch { erreur = erreurLisible(error) }
    }
}
