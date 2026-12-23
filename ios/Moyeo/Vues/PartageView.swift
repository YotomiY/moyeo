import MoyeoCore
import SwiftUI

struct PartageView: View {
    @Environment(Magasin.self) private var magasin
    @State private var duree = 7
    @State private var avecNotes = false
    @State private var saisie = ""
    @State private var amiPartageNotes = false
    @State private var aRetirer: Ami?
    @Environment(Navigation.self) private var navigation
    @State private var connexion = false
    @FocusState private var saisieActive: Bool

    private var actifs: [Partage] { magasin.partages.filter { !$0.revoque } }

    var body: some View {
        NavigationStack {
            contenu
        }
    }

    private var contenu: some View {
        @Bindable var navigation = navigation
        return List {
            Section {
                Button { navigation.maCarte = true } label: {
                    HStack(spacing: 14) {
                        Image(systemName: "qrcode").font(.title.weight(.semibold)).foregroundStyle(.white)
                            .frame(width: 58, height: 58)
                            .background(Color.accent.gradient, in: .rect(cornerRadius: 20, style: .continuous))
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Ma carte").font(.headline).foregroundStyle(Color.primary)
                            Text("Ton ami la scanne avec son appareil photo.").font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(Pression())
                .accessibilityLabel("Ma carte")
                ForEach(magasin.cartes) { c in
                    LigneCarte(carte: c)
                        .swipeActions { Button("Retirer", role: .destructive) { magasin.retirer(c) }.tint(.red) }
                        .contextMenu {
                            Button("Retirer", systemImage: "person.badge.minus", role: .destructive) { magasin.retirer(c) }
                        }
                }
                if !avecServeur { lienClassement }
            } header: { Text("Entre iPhone, sans serveur") } footer: {
                Text("Une carte contient l'emploi du temps des deux semaines à venir. Échangez-la de nouveau ensuite.")
            }
            if avecServeur { parServeur } else {
                Section {
                    Button("Ajouter un serveur Moyeo") { connexion = true }
                } footer: { Text("Facultatif : il tient à jour tout seul les emplois du temps de tes amis.") }
            }
        }
        .fondMoyeo()
        .navigationTitle("Amis")
        .task { await magasin.chargerPartage() }
        .refreshable { await magasin.chargerPartage() }
        .sheet(isPresented: $navigation.maCarte) { MaCarteView() }
        .sheet(isPresented: $connexion) { NavigationStack { ConnexionView() } }
        .confirmationDialog(
            "Retirer \(aRetirer?.libelle ?? "cet ami") ?",
            isPresented: Binding(get: { aRetirer != nil }, set: { if !$0 { aRetirer = nil } }),
            titleVisibility: .visible, presenting: aRetirer
        ) { ami in
            Button("Retirer", role: .destructive) { Task { await magasin.retirer(ami) } }
        }
    }

    private var avecServeur: Bool { magasin.demo || magasin.serveur != nil }
    private var lienClassement: some View {
        NavigationLink { ClassementView() } label: { Label("Classement par matière", systemImage: "trophy") }
    }

    @ViewBuilder private var parServeur: some View {
        Section {
            monCode
        } header: { Text("Ton code, par le serveur") } footer: {
            Text("Un seul code suffit : tu donnes le tien, ton ami le saisit, et vous vous ajoutez tous les deux.")
        }
        Section("Ajouter un ami") {
            HStack {
                TextField("123456", text: $saisie)
                    .font(.title2.monospacedDigit())
                    .keyboardType(.numberPad)
                    .focused($saisieActive)
                    .accessibilityLabel("Code à 6 chiffres")
                    .onChange(of: saisie) { _, v in
                        saisie = String(v.filter { $0.isASCII && $0.isNumber }.prefix(6))
                    }
                Button("Ajouter") {
                    saisieActive = false
                    Task { if await magasin.ajouterAmi(code: saisie, notes: amiPartageNotes) { saisie = "" } }
                }
                .boutonPrincipal()
                .disabled(saisie.count != 6)
            }
            Toggle("Cette personne partage ses moyennes", isOn: $amiPartageNotes)
        }
        Section {
            if magasin.amis.isEmpty { Text("Aucun ami pour le moment.").foregroundStyle(.secondary) }
            ForEach(magasin.amis) { ami in
                LigneAmi(ami: ami)
                    .swipeActions { Button("Retirer", role: .destructive) { aRetirer = ami }.tint(.red) }
                    .contextMenu {
                        Button(ami.notes ? "Ne plus comparer les moyennes" : "Comparer les moyennes", systemImage: "chart.bar") {
                            Task { await magasin.basculerNotes(ami) }
                        }
                        Button("Retirer", systemImage: "person.badge.minus", role: .destructive) { aRetirer = ami }
                    }
            }
            lienClassement
        } header: { Text("Tes amis") } footer: {
            if !magasin.amis.isEmpty { Text("Balaie vers la gauche pour retirer un ami, appuie longuement pour comparer vos moyennes.") }
        }
        if !magasin.partages.isEmpty {
            Section("Tes codes · \(pluriel(actifs.count, "actif"))") {
                ForEach(magasin.partages) { p in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(p.code.isEmpty ? "—" : p.code).font(.headline.monospacedDigit())
                            Text("expire le \(Jour.court(p.expire))" + (p.notes ? " · moyennes partagées" : ""))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if p.revoque { Pastille(texte: "révoqué", genre: .alerte) } else {
                            Button("Révoquer", role: .destructive) { Task { await magasin.revoquer(p) } }
                                .buttonStyle(.borderless)
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder private var monCode: some View {
        let code = actifs.first?.code ?? ""
        VStack(spacing: 14) {
            Text(code.isEmpty ? "••• •••" : "\(code.prefix(3)) \(code.dropFirst(3))")
                .font(.system(size: 46, weight: .bold, design: .rounded)).monospacedDigit()
                .contentTransition(.numericText())
                .animation(.spring, value: code)
                .foregroundStyle(code.isEmpty ? .tertiary : .primary)
                .textSelection(.enabled)
            if !code.isEmpty {
                HStack {
                    Button {
                        UIPasteboard.general.string = code
                        magasin.toast = "Code copié"
                    } label: { Label("Copier", systemImage: "doc.on.doc").frame(maxWidth: .infinity) }
                    ShareLink(item: "Mon code Moyeo : \(code)") {
                        Label("Envoyer", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity)
                    }
                }
                .boutonSecondaire()
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        Picker("Durée d'un nouveau code", selection: $duree) {
            ForEach([1, 7, 30, 60], id: \.self) { Text(pluriel($0, "jour")).tag($0) }
        }
        Toggle("Partager aussi mes moyennes", isOn: $avecNotes)
        BoutonAction(titre: code.isEmpty ? "Créer un code" : "Nouveau code") {
            await magasin.creerCode(jours: duree, notes: avecNotes)
        }
        .buttonStyle(.borderless)
    }
}

private struct LigneAmi: View {
    let ami: Ami
    var body: some View {
        HStack(spacing: 12) {
            Avatar(nom: ami.libelle)
            VStack(alignment: .leading, spacing: 2) {
                Text(ami.libelle.isEmpty ? "Code \(ami.code)" : ami.libelle).font(.headline)
                Text(ami.code.isEmpty ? ami.url : "code \(ami.code)").font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if ami.notes { Pastille(texte: "Moyennes", genre: .accent) }
        }
    }
}

private struct LigneCarte: View {
    let carte: CarteAmi
    var body: some View {
        HStack(spacing: 12) {
            Avatar(nom: carte.nom)
            VStack(alignment: .leading, spacing: 2) {
                Text(carte.nom).font(.headline)
                Text(carte.perimee() ? "Carte périmée : redemande-la" : "Jusqu'au \(Jour.court(carte.fin))")
                    .font(.caption).foregroundStyle(carte.perimee() ? Color.orange : .secondary)
            }
            Spacer()
            if !carte.moyennes.isEmpty { Pastille(texte: "Moyennes", genre: .accent) }
        }
        .accessibilityElement(children: .combine)
    }
}

/// QR code et fichier à donner à un ami.
struct MaCarteView: View {
    @Environment(Magasin.self) private var magasin
    @Environment(\.dismiss) private var fermer
    @State private var avecMoyennes = false
    @State private var lien: String?
    @State private var fichier: URL?
    @State private var erreur: String?

    var body: some View {
        NavigationStack {
            Page {
                VStack(spacing: 18) {
                    if let lien { CodeQR(texte: lien) } else if let erreur {
                        Vide(texte: erreur, icone: "exclamationmark.triangle")
                    } else {
                        ProgressView().frame(height: 300)
                    }
                    Text("Ton ami ouvre l'appareil photo de son iPhone et vise ce code. Moyeo doit être installé.")
                        .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    if let fichier {
                        ShareLink(item: fichier) {
                            Label("Envoyer à distance", systemImage: "square.and.arrow.up").fontWeight(.semibold).frame(maxWidth: .infinity)
                        }
                        .boutonSecondaire()
                        .controlSize(.large)
                    }
                }
                .frame(maxWidth: .infinity)
                VStack(alignment: .leading, spacing: 8) {
                    Toggle("Ajouter mes moyennes", isOn: $avecMoyennes)
                    Text(
                        "La carte contient ton prénom, tes matières et tes horaires. "
                            + (avecMoyennes ? "Tes moyennes par matière aussi." : "Ni salle, ni professeur, ni note.")
                            + " Elle peut être retransmise : donne-la à des gens de confiance.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                .carte()
            }
            .navigationTitle("Ma carte")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Fermer") { fermer() } }
            .task(id: avecMoyennes) { await preparer() }
            .modifier(CarteRecue(active: true))
        }
    }

    private func preparer() async {
        do {
            let carte = try await magasin.maCarte(avecMoyennes: avecMoyennes)
            guard let nouveau = carte.lien, nouveau.utf8.count < 2900 else {
                erreur = "Emploi du temps trop chargé pour tenir dans un QR code."
                return
            }
            let url = URL.temporaryDirectory.appending(path: "Ma carte.moyeo")
            try Data(nouveau.utf8).write(to: url, options: [.atomic, .completeFileProtection])
            (lien, fichier, erreur) = (nouveau, url, nil)
        } catch is CancellationError {} catch { erreur = erreurLisible(error) }
    }
}

struct ClassementView: View {
    @Environment(Magasin.self) private var magasin

    var body: some View {
        List {
            Section {} footer: {
                Text("Moyennes par matière, de toi et des amis qui partagent leurs notes. Rien n'est partagé sans ton accord.")
            }
            if let classement = magasin.classement {
                if classement.matieres.isEmpty {
                    Text("Aucune moyenne à comparer. Échange ta carte avec un ami, moyennes comprises.").foregroundStyle(.secondary)
                }
                ForEach(classement.matieres, id: \.matiere) { m in
                    Section(m.matiere) {
                        ForEach(Array(m.rangs.enumerated()), id: \.offset) { i, r in
                            HStack {
                                Group {
                                    if i < 3 {
                                        Image(systemName: "medal.fill").foregroundStyle([Color.yellow, .gray, .brown][i])
                                            .accessibilityLabel("\(i + 1)")
                                    } else {
                                        Text("\(i + 1)").foregroundStyle(.secondary).monospacedDigit()
                                    }
                                }
                                .frame(width: 28)
                                Text(r.nom + (r.moi ? " (toi)" : "")).fontWeight(r.moi ? .bold : .regular)
                                Spacer()
                                Text(nombre(r.moyenne)).fontWeight(.semibold).monospacedDigit()
                            }
                            .listRowBackground(Color.surface.overlay(Color.accent.opacity(r.moi ? 0.12 : 0)))
                            .accessibilityElement(children: .combine)
                        }
                    }
                }
                if !classement.ignores.isEmpty {
                    Section {} footer: { Text("Sans partage de notes : \(classement.ignores.joined(separator: ", ")).") }
                }
            } else {
                ProgressView().frame(maxWidth: .infinity)
            }
        }
        .fondMoyeo()
        .navigationTitle("Classement")
        .task { await magasin.chargerClassement() }
        .refreshable { await magasin.chargerClassement(force: true) }
    }
}
