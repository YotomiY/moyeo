import MoyeoCore
import SwiftUI

/// Chargement d'une rubrique que seul PRONOTE en direct peut fournir.
private struct Direct<Donnee, Contenu: View>: View {
    @Environment(Magasin.self) private var magasin
    let charger: () async throws -> Donnee
    @ViewBuilder let contenu: (Donnee) -> Contenu
    @State private var donnee: Donnee?
    @State private var erreur: String?
    @State private var connexion = false

    var body: some View {
        Group {
            if !magasin.demo && magasin.pronote == nil {
                ContentUnavailableView {
                    Label("Connexion directe requise", systemImage: "bolt.horizontal")
                } description: { Text("Cette rubrique vient directement de PRONOTE, sans passer par le serveur Moyeo.") } actions: {
                    Button("Passer en connexion directe") { connexion = true }.boutonPrincipal()
                }
            } else if let donnee {
                contenu(donnee)
            } else if let erreur {
                ContentUnavailableView {
                    Label("Indisponible", systemImage: "tray")
                } description: { Text(erreur) } actions: {
                    Button("Réessayer") { Task { await lire() } }.boutonSecondaire()
                }
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { Fond() }
        .task(id: magasin.pronote == nil) { await lire() }
        .refreshable { await lire() }
        .sheet(isPresented: $connexion) { NavigationStack { ConnexionView() } }
    }

    private func lire() async {
        guard magasin.demo || magasin.pronote != nil else { return }
        do {
            let lue = try await charger()
            withAnimation(.spring) { donnee = lue }
            erreur = nil
        } catch is CancellationError {} catch { erreur = erreurLisible(error) }
    }
}

struct CantineView: View {
    @Environment(Magasin.self) private var magasin
    @State private var semaine = Jour.lundi(Jour.aujourdhui())

    var body: some View {
        Direct { try await magasin.menus(semaine) } contenu: { menus in
            Page {
                if menus.isEmpty { Vide(texte: "Aucun menu publié cette semaine.", icone: "fork.knife") }
                ForEach(menus) { repas in carte(repas) }
            }
        }
        .id(semaine)
        .transition(.opacity)
        .safeAreaInset(edge: .top) {
            HStack {
                Button { semaine = Jour.ajouter(semaine, -7) } label: { Image(systemName: "chevron.left").padding(8) }
                    .accessibilityLabel("Semaine précédente")
                Spacer()
                Text("Semaine du \(Jour.court(semaine))").font(.headline).contentTransition(.numericText())
                Spacer()
                Button { semaine = Jour.ajouter(semaine, 7) } label: { Image(systemName: "chevron.right").padding(8) }
                    .accessibilityLabel("Semaine suivante")
            }
            .padding(8)
            .verre(Capsule())
            .frame(maxWidth: 760)
            .padding(.horizontal, 16)
        }
        .animation(.spring(duration: 0.4), value: semaine)
        .sensoryFeedback(.selection, trigger: semaine)
        .navigationTitle("Cantine")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func carte(_ repas: Repas) -> some View {
        let aujourdhui = repas.date == Jour.aujourdhui()
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(majuscule(Jour.long(repas.date))).font(.system(.headline, design: .rounded))
                Spacer()
                if aujourdhui { Pastille(texte: "aujourd'hui", genre: .accent) }
                if repas.soir { Pastille(texte: "dîner") }
            }
            ForEach(repas.plats, id: \.self) { plat in
                Text(plat.joined(separator: " ou ")).font(.subheadline).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .carte()
        .overlay { if aujourdhui { RoundedRectangle(cornerRadius: 26, style: .continuous).stroke(Color.accent.opacity(0.5), lineWidth: 2) } }
        .accessibilityElement(children: .combine)
        .defilementDoux()
    }
}

struct InformationsView: View {
    @Environment(Magasin.self) private var magasin
    @State private var ouverte: Information?

    var body: some View {
        Direct { try await magasin.informations() } contenu: { infos in
            Page {
                if infos.isEmpty {
                    Vide(texte: "Aucune information publiée par ton établissement.", icone: "megaphone")
                } else {
                    Lignes(elements: infos) { info in
                        Button { ouverte = info } label: { ligne(info) }.buttonStyle(Pression())
                    }
                }
            }
        }
        .navigationTitle("Informations")
        .sheet(item: $ouverte) { DetailInformation(information: $0) }
    }

    private func ligne(_ i: Information) -> some View {
        HStack(spacing: 12) {
            Circle().fill(i.lue ? Color.clear : .accent).frame(width: 9, height: 9)
                .accessibilityLabel(i.lue ? "" : "Non lue")
            VStack(alignment: .leading, spacing: 4) {
                Text(i.titre.isEmpty ? "Information" : i.titre).font(.subheadline.weight(i.lue ? .regular : .bold))
                Text([i.auteur, Jour.court(i.date)].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if i.sondage { Pastille(texte: "sondage", genre: .accent) }
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
        }
        .multilineTextAlignment(.leading)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

private struct DetailInformation: View {
    @Environment(Magasin.self) private var magasin
    @Environment(\.dismiss) private var fermer
    let information: Information

    var body: some View {
        NavigationStack {
            Direct { try await magasin.texteInformation(information) } contenu: { texte in
                Page {
                    Text(information.titre).font(.system(.title2, design: .rounded, weight: .bold))
                    Text(texte.isEmpty ? "Aucun texte." : texte).textSelection(.enabled).carte()
                    if information.sondage {
                        Text("Réponds à ce sondage dans PRONOTE.").font(.footnote).foregroundStyle(.secondary)
                    }
                }
            }
            .toolbar { Button("Fermer") { fermer() } }
            .navigationBarTitleDisplayMode(.inline)
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}
