import MoyeoCore
import SwiftUI

struct PartageView: View {
    @Environment(Magasin.self) private var magasin
    @State private var duree = 7
    @State private var avecNotes = false
    @State private var saisie = ""
    @State private var amiPartageNotes = false
    @State private var aRetirer: Ami?
    @FocusState private var saisieActive: Bool

    private var actifs: [Partage] { magasin.partages.filter { !$0.revoque } }

    var body: some View {
        NavigationStack {
            if magasin.demo || magasin.serveur != nil {
                contenu
            } else {
                SansServeur(texte: "Les téléphones de tes amis ont besoin d'un point commun pour échanger vos emplois du temps.")
                    .navigationTitle("Amis")
            }
        }
    }

    private var contenu: some View {
        List {
            Section {
                monCode
            } header: { Text("Ton code") } footer: {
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
                NavigationLink { ClassementView() } label: { Label("Classement par matière", systemImage: "trophy") }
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
        .fondMoyeo()
        .navigationTitle("Amis")
        .task { await magasin.chargerPartage() }
        .refreshable { await magasin.chargerPartage() }
        .confirmationDialog(
            "Retirer \(aRetirer?.libelle ?? "cet ami") ?",
            isPresented: Binding(get: { aRetirer != nil }, set: { if !$0 { aRetirer = nil } }),
            titleVisibility: .visible, presenting: aRetirer
        ) { ami in
            Button("Retirer", role: .destructive) { Task { await magasin.retirer(ami) } }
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

struct ClassementView: View {
    @Environment(Magasin.self) private var magasin

    var body: some View {
        if magasin.demo || magasin.serveur != nil {
            tableau
        } else {
            SansServeur(texte: "Le classement compare tes moyennes à celles de tes amis, par ton serveur.")
                .navigationTitle("Classement")
        }
    }

    private var tableau: some View {
        List {
            Section {} footer: {
                Text("Moyennes par matière, de toi et des amis qui partagent leurs notes. Rien n'est partagé sans ton accord.")
            }
            if let classement = magasin.classement {
                if classement.matieres.isEmpty {
                    Text("Aucune moyenne à classer pour le moment.").foregroundStyle(.secondary)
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
