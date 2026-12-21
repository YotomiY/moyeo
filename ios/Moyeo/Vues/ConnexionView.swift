import MoyeoCore
import SwiftUI

struct BienvenueView: View {
    @Environment(Magasin.self) private var magasin

    private let atouts = [
        ("chart.line.uptrend.xyaxis", "Notes et moyennes", "Chaque note, chaque matière, ta progression en un coup d'œil."),
        ("checklist", "Devoirs et contrôles", "Ce qui est à rendre, ce qui arrive, ce qui est fait."),
        ("person.2", "Emploi du temps partagé", "Un code à 6 chiffres suffit pour retrouver tes amis."),
        ("bell", "Notifications", "Une alerte quand une nouvelle note est repérée."),
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    VStack(alignment: .leading, spacing: 12) {
                        Marque(taille: 84)
                        Text("Moyeo").font(.system(size: 44, weight: .bold, design: .rounded))
                        Text("Tes notes, ton emploi du temps et tes devoirs réunis dans une application rapide, lisible et sans publicité.")
                            .foregroundStyle(.secondary)
                    }
                    .apparition()
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(Array(atouts.enumerated()), id: \.offset) { rang, atout in
                            let (icone, titre, texte) = atout
                            HStack(alignment: .top, spacing: 14) {
                                Image(systemName: icone).font(.title3.weight(.semibold)).foregroundStyle(Color.accent)
                                    .frame(width: 46, height: 46)
                                    .background(Color.accent.opacity(0.14), in: .rect(cornerRadius: 16, style: .continuous))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(titre).font(.headline)
                                    Text(texte).font(.subheadline).foregroundStyle(.secondary)
                                }
                            }
                            .carte()
                            .apparition(rang + 1)
                        }
                    }
                }
                .padding(24)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
            .background { Fond(anime: true) }
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 10) {
                    NavigationLink { ConnexionView() } label: {
                        Text("Se connecter").fontWeight(.semibold).frame(maxWidth: .infinity)
                    }
                    .boutonPrincipal()
                    Button { magasin.demarrerDemo() } label: {
                        Text("Essayer la démo").fontWeight(.semibold).frame(maxWidth: .infinity)
                    }
                    .boutonSecondaire()
                }
                .controlSize(.large)
                .padding(.horizontal, 24)
                .padding(.vertical, 12)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
        }
    }
}

struct ConnexionView: View {
    @Environment(Magasin.self) private var magasin
    @State private var serveur = Stockage.serveur?.absoluteString ?? ""
    @State private var url = Stockage.urlPronote
    @State private var identifiant = Stockage.identifiant
    @State private var mdp = ""
    @State private var erreur: String?
    @State private var enCours = false

    private var complet: Bool { ![serveur, url, identifiant, mdp].contains(where: \.isEmpty) }

    var body: some View {
        Form {
            Section {
                TextField("moyeo.mondomaine.fr", text: $serveur)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .accessibilityLabel("Adresse du serveur Moyeo")
            } header: {
                Text("Serveur Moyeo")
            } footer: {
                Text("L'adresse que tu ouvres d'habitude dans Safari, par exemple 192.168.1.20:8765 sur le Wi-Fi de la maison.")
            }
            Section("Compte PRONOTE") {
                TextField("https://…/pronote/eleve.html", text: $url)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .accessibilityLabel("Adresse PRONOTE")
                TextField("Identifiant", text: $identifiant)
                    .textContentType(.username)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                SecureField("Mot de passe", text: $mdp)
                    .textContentType(.password)
                    .onSubmit(connecter)
            }
            Section {
                Button(action: connecter) {
                    HStack(spacing: 8) {
                        if enCours { ProgressView() }
                        Text(enCours ? "Connexion…" : "Se connecter").fontWeight(.semibold)
                    }
                    .frame(maxWidth: .infinity)
                }
                .boutonPrincipal()
                .controlSize(.large)
                .disabled(!complet || enCours)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            } footer: {
                if let erreur { Text(erreur).foregroundStyle(.red) } else {
                    Text("Tes identifiants sont envoyés à ton serveur Moyeo, qui les conserve chiffrés. L'iPhone ne garde pas ton mot de passe.")
                }
            }
        }
        .fondMoyeo()
        .navigationTitle("Se connecter")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func connecter() {
        guard complet, !enCours else { return }
        guard let adresse = adresseServeur(serveur) else {
            erreur = "L'adresse du serveur n'est pas valide."
            return
        }
        guard adresse.scheme == "https" || estLocal(adresse.host() ?? "") else {
            erreur = "Hors du réseau local, l'adresse du serveur doit commencer par https://."
            return
        }
        enCours = true
        erreur = nil
        Task {
            defer { enCours = false }
            do {
                try await magasin.connecter(
                    serveur: adresse, url: url.trimmingCharacters(in: .whitespaces),
                    identifiant: identifiant.trimmingCharacters(in: .whitespaces), mdp: mdp)
                mdp = ""
            } catch {
                erreur = (error as? ErreurAPI)?.sessionExpiree == true
                    ? "Identifiants refusés par PRONOTE."
                    : "Connexion impossible : \(erreurLisible(error))"
            }
        }
    }
}
