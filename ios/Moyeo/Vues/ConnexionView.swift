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
    @Environment(\.dismiss) private var fermer
    @State private var serveur = Stockage.serveur?.absoluteString ?? ""
    @State private var url = Stockage.urlPronote
    @State private var identifiant = Stockage.identifiant
    @State private var mdp = ""
    @State private var pin = ""
    @State private var pinRequis = false
    @State private var erreur: String?
    @State private var enCours = false

    private var complet: Bool { ![url, identifiant, mdp].contains(where: \.isEmpty) && (!pinRequis || !pin.isEmpty) }
    private var sansServeur: Bool { serveur.trimmingCharacters(in: .whitespaces).isEmpty }

    var body: some View {
        Form {
            Section {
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
                if pinRequis {
                    SecureField("Code PIN PRONOTE", text: $pin).keyboardType(.numberPad)
                }
            } header: { Text("Compte PRONOTE") } footer: {
                Text("Ton iPhone se connecte directement à PRONOTE. Ton mot de passe est gardé dans son trousseau sécurisé.")
            }
            Section {
                TextField("Laisser vide pour s'en passer", text: $serveur)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .accessibilityLabel("Adresse du serveur Moyeo")
            } header: { Text("Serveur Moyeo, facultatif") } footer: {
                Text(
                    "Seulement pour les amis, le classement et la version web."
                        + (sansServeur ? "" : " Ton mot de passe lui sera aussi envoyé ; il le conserve chiffré."))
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
                .accessibilityIdentifier("valider-connexion")
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            } footer: {
                if let erreur { Text(erreur).foregroundStyle(.red) }
            }
        }
        .animation(.spring, value: pinRequis)
        .fondMoyeo()
        .navigationTitle("Se connecter")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func connecter() {
        guard complet, !enCours else { return }
        var adresse: URL?
        if !sansServeur {
            guard let a = adresseServeur(serveur) else { return erreur = "L'adresse du serveur n'est pas valide." }
            guard a.scheme == "https" || estLocal(a.host() ?? "") else {
                return erreur = "Hors du réseau local, l'adresse du serveur doit commencer par https://."
            }
            adresse = a
        }
        enCours = true
        erreur = nil
        let saisis = IdentifiantsPronote(
            url: url, identifiant: identifiant.trimmingCharacters(in: .whitespaces), mdp: mdp)
        Task {
            defer { enCours = false }
            do {
                try await magasin.connecter(serveur: adresse, identifiants: saisis, pin: pinRequis ? pin : nil)
                mdp = ""
                pin = ""
                fermer()
            } catch {
                if (error as? ErreurAPI)?.pinRequis == true { pinRequis = true }
                erreur = erreurLisible(error)
            }
        }
    }
}

/// À la place d'un écran qui a besoin du serveur Moyeo.
struct SansServeur: View {
    let texte: String
    @State private var ajout = false
    var body: some View {
        ContentUnavailableView {
            Label("Serveur Moyeo requis", systemImage: "server.rack")
        } description: { Text(texte) } actions: {
            Button("Ajouter mon serveur") { ajout = true }.boutonPrincipal()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { Fond() }
        .sheet(isPresented: $ajout) { NavigationStack { ConnexionView() } }
    }
}
