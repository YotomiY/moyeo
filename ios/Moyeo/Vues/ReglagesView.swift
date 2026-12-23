import MoyeoCore
import SwiftUI
import UserNotifications

struct ReglagesView: View {
    @Environment(Magasin.self) private var magasin
    @Environment(\.scenePhase) private var phase
    @AppStorage("theme") private var theme = Theme.systeme
    @State private var autorisation = UNAuthorizationStatus.notDetermined
    @State private var actualisation = UIBackgroundRefreshStatus.available
    @AppStorage("rappel-soir") private var rappel = true
    @AppStorage("rappel-heure") private var rappelHeure = 18
    @AppStorage("cantine") private var cantine = false
    @AppStorage(GuidesVus.cle) private var guides = GuidesVus()
    @State private var confirmation = false
    @State private var connexion = false

    var body: some View {
        List {
            Section("Apparence") {
                Picker("Thème", selection: $theme) { ForEach(Theme.allCases) { Text($0.titre).tag($0) } }
                Toggle("Afficher la cantine", isOn: $cantine)
                Button("Revoir le guide") { guides = GuidesVus() }
            }
            Section {
                switch autorisation {
                case .authorized, .provisional, .ephemeral:
                    LabeledContent("Notifications", value: "Activées")
                    Button("Envoyer une notification de test") {
                        Task { await Veille.notifier("Moyeo", "Les notifications fonctionnent.", id: "test", onglet: "accueil") }
                    }
                case .denied:
                    Button("Autoriser dans les réglages de l'iPhone") { ouvrirReglages(UIApplication.openNotificationSettingsURLString) }
                default:
                    Button("Activer les notifications") {
                        Task {
                            _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])
                            await relire()
                            magasin.reprogrammerRappels()
                        }
                    }
                }
                Toggle("Rappel la veille", isOn: $rappel)
                if rappel {
                    Picker("Heure du rappel", selection: $rappelHeure) {
                        ForEach(Rappels.heures, id: \.self) { Text("\($0) h").tag($0) }
                    }
                }
                if actualisation != .available {
                    Button("Autoriser l'actualisation en arrière-plan") { ouvrirReglages(UIApplication.openSettingsURLString) }
                }
            } header: { Text("Notifications") } footer: {
                Text("Le rappel des devoirs et contrôles du lendemain arrive toujours à l'heure. Pour les notes, cours annulés et changements de salle, l'iPhone choisit quand vérifier : l'alerte peut avoir du retard, et s'arrête si tu fermes l'application de force.")
            }
            Section {
                if magasin.demo {
                    LabeledContent("Mode", value: "Démo")
                } else {
                    LabeledContent("Élève", value: magasin.eleve)
                    LabeledContent("PRONOTE", value: magasin.pronote == nil ? "Par le serveur" : "En direct")
                    LabeledContent("Serveur Moyeo", value: magasin.serveur?.host() ?? "Aucun")
                    Button(magasin.pronote == nil ? "Passer en connexion directe" : "Modifier la connexion") { connexion = true }
                    if magasin.serveur != nil { NavigationLink("Administration") { AdminView() } }
                }
            } header: { Text("Connexion") } footer: {
                if !magasin.demo && magasin.serveur == nil {
                    Text("Tout fonctionne sans serveur. Il ajoute la version web et les amis mis à jour tout seuls.")
                }
            }
            Section {
                Button(magasin.demo ? "Quitter la démo" : "Se déconnecter") { Task { await magasin.quitter() } }
                if !magasin.demo {
                    Button("Supprimer mes données", role: .destructive) { confirmation = true }
                }
            } footer: {
                if !magasin.demo { Text(
                        magasin.serveur == nil
                            ? "Tout est sur cet iPhone. Te déconnecter garde tes tâches, révisions et objectifs ; supprimer les efface aussi."
                            : "La suppression efface du serveur ton compte, tes partages, tes amis et tes abonnements, et de l'iPhone tes tâches, révisions et objectifs.") }
            }
        }
        .fondMoyeo()
        .navigationTitle("Réglages")
        .task(id: phase) { await relire() }
        .onChange(of: [rappel ? 1 : 0, rappelHeure]) { magasin.reprogrammerRappels() }
        .sheet(isPresented: $connexion) { NavigationStack { ConnexionView() } }
        .alert("Supprimer toutes tes données Moyeo ?", isPresented: $confirmation) {
            Button("Supprimer", role: .destructive) { Task { await magasin.supprimerCompte() } }
            Button("Annuler", role: .cancel) {}
        } message: { Text("Cette action est définitive.") }
    }

    private func relire() async {
        autorisation = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        actualisation = UIApplication.shared.backgroundRefreshStatus
    }

    private func ouvrirReglages(_ adresse: String) {
        if let url = URL(string: adresse) { UIApplication.shared.open(url) }
    }
}

/// Réservé au propriétaire du serveur.
struct AdminView: View {
    @Environment(Magasin.self) private var magasin
    @State private var donnees: AdminReponse?
    @State private var connecte: Bool?
    @State private var mdp = ""
    @State private var erreur: String?
    @State private var aSupprimer: AdminCompte?

    var body: some View {
        List {
            if let erreur { Text(erreur).foregroundStyle(.red) }
            if let d = donnees {
                Section {
                    LabeledContent("Comptes", value: "\(d.total)")
                    LabeledContent("Codes actifs", value: "\(d.partages)")
                    LabeledContent("Liens d'amitié", value: "\(d.amis)")
                    LabeledContent("Appareils abonnés (web)", value: "\(d.abonnes)")
                }
                Section("Comptes") {
                    ForEach(d.comptes) { c in
                        VStack(alignment: .leading, spacing: 3) {
                            Text(c.eleve.isEmpty ? "Sans nom" : c.eleve).font(.headline)
                            Text("\(c.identifiant) · \(c.hote)").font(.caption).foregroundStyle(.secondary)
                            Text("\(pluriel(c.partages, "code")) · \(pluriel(c.amis, "ami")) · vu \(Jour.court(c.maj))")
                                .font(.caption).foregroundStyle(.secondary)
                            if !c.erreur.isEmpty { Text(c.erreur).font(.caption).foregroundStyle(.orange) }
                        }
                        .swipeActions { Button("Supprimer") { aSupprimer = c }.tint(.red) }
                    }
                }
                Button("Quitter l'administration") {
                    Task {
                        try? await magasin.api?.adminDeconnexion()
                        donnees = nil
                        connecte = false
                    }
                }
            } else if connecte == false {
                Section {
                    SecureField("Mot de passe administrateur", text: $mdp).onSubmit(entrer)
                    Button("Entrer", action: entrer).disabled(mdp.isEmpty)
                } footer: { Text("Il se trouve dans data/admin.key sur le serveur.") }
            } else if erreur == nil {
                ProgressView().frame(maxWidth: .infinity)
            }
        }
        .fondMoyeo()
        .navigationTitle("Administration")
        .task { await charger() }
        .refreshable { await charger() }
        .alert(
            "Supprimer \(aSupprimer?.eleve ?? "ce compte") ?",
            isPresented: Binding(get: { aSupprimer != nil }, set: { if !$0 { aSupprimer = nil } }),
            presenting: aSupprimer
        ) { compte in
            Button("Supprimer", role: .destructive) {
                tenter {
                    try await $0.adminSupprimer(compte.id)
                    donnees = try await $0.adminComptes()
                }
            }
            Button("Annuler", role: .cancel) {}
        } message: { _ in Text("Le compte et toutes ses données seront effacés définitivement.") }
    }

    private func charger() async {
        guard let api = magasin.api else { return }
        do {
            erreur = nil
            let ouverte = try await api.adminSession().connecte
            donnees = ouverte ? try await api.adminComptes() : nil
            connecte = ouverte
        } catch is CancellationError {} catch { erreur = erreurLisible(error) }
    }

    private func entrer() {
        tenter {
            try await $0.adminConnexion(mdp)
            mdp = ""
            donnees = try await $0.adminComptes()
            connecte = true
        }
    }

    private func tenter(_ action: @escaping (ClientAPI) async throws -> Void) {
        guard let api = magasin.api else { return }
        Task {
            do {
                erreur = nil
                try await action(api)
            } catch { erreur = erreurLisible(error) }
        }
    }
}
