import MoyeoCore
import SwiftUI

/// Une visite à la première ouverture, puis un guide propre aux amis et aux objectifs.
enum Guide: String, Identifiable {
    case decouverte, bac, amis, objectifs
    var id: String { rawValue }
}

/// Guides déjà montrés, gardés sur l'iPhone.
struct GuidesVus: Equatable, RawRepresentable {
    static let cle = "guides-vus"
    private var noms: Set<String> = []
    init() {}
    init(rawValue: String) { noms = Set(rawValue.split(separator: ".").map(String.init)) }
    var rawValue: String { noms.sorted().joined(separator: ".") }

    func contient(_ g: Guide) -> Bool { noms.contains(g.rawValue) }
    mutating func marquer(_ g: Guide) { noms.insert(g.rawValue) }
}

/// Première ouverture : la visite, puis les notes du bac déjà obtenues.
struct PriseEnMain: View {
    @Environment(Magasin.self) private var magasin
    let etape: Guide
    let suite: () -> Void

    var body: some View {
        ZStack {
            Fond()
            if etape == .bac {
                NavigationStack {
                    NotesDePremiereView(classe: nil, terminer: suite)
                        .navigationTitle("Tes notes du bac")
                        .toolbar { Button("Plus tard", action: suite) }
                }
                .transition(.move(edge: .trailing).combined(with: .opacity))
            } else {
                GuideView(guide: .decouverte, terminer: suite)
                    .transition(.move(edge: .leading).combined(with: .opacity))
            }
        }
        .animation(.spring(duration: 0.5, bounce: 0.12), value: etape)
    }
}

private struct PageGuide {
    let titre: String
    let texte: String
    let image: Illustration
}

struct GuideView: View {
    @Environment(Magasin.self) private var magasin
    let guide: Guide
    let terminer: () -> Void
    @State private var page = 0

    var body: some View {
        let pages = pages
        VStack(spacing: 0) {
            HStack {
                Text(sousTitre).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                Spacer()
                Button("Passer", action: terminer).font(.subheadline.weight(.semibold))
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 16)
            TabView(selection: $page) {
                ForEach(pages.indices, id: \.self) { i in contenu(pages[i]).tag(i) }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            HStack(spacing: 7) {
                ForEach(pages.indices, id: \.self) { i in
                    Capsule().fill(i == page ? Color.accent : Color.secondary.opacity(0.35)).frame(width: i == page ? 22 : 7, height: 7)
                }
            }
            .padding(.vertical, 18)
            .accessibilityElement()
            .accessibilityLabel("Étape \(page + 1) sur \(pages.count)")
            Button {
                if page + 1 < pages.count { page += 1 } else { terminer() }
            } label: {
                Text(page + 1 < pages.count ? "Suivant" : "C'est compris").fontWeight(.semibold).frame(maxWidth: .infinity)
            }
            .boutonPrincipal()
            .controlSize(.large)
            .padding(.horizontal, 24)
            .padding(.bottom, 16)
        }
        .frame(maxWidth: 560)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .animation(.spring(duration: 0.45, bounce: 0.15), value: page)
        .sensoryFeedback(.selection, trigger: page)
        .background { Fond() }
    }

    private func contenu(_ p: PageGuide) -> some View {
        ScrollView {
            VStack(spacing: 24) {
                p.image
                    .frame(maxWidth: .infinity, minHeight: 280)
                    .padding(16)
                    .background(Color.accent.opacity(0.1), in: .rect(cornerRadius: 34, style: .continuous))
                    .accessibilityHidden(true)
                VStack(spacing: 10) {
                    Text(p.titre).font(.system(.title, design: .rounded, weight: .bold)).accessibilityAddTraits(.isHeader)
                    Text(p.texte).foregroundStyle(.secondary)
                }
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 24)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    private var sousTitre: String {
        switch guide {
        case .amis: "Ajouter un ami"
        case .objectifs: "Comprendre les objectifs"
        default: "Découvrir Moyeo"
        }
    }

    private var pages: [PageGuide] {
        let comparer = PageGuide(
            titre: "Comparez vos horaires",
            texte: "Ton ami apparaît en haut du planning : touche-le pour voir ses cours, encore une fois pour les cacher. Tes moyennes restent privées, sauf si tu choisis de les partager.",
            image: .comparer)
        switch guide {
        case .amis:
            let carte = PageGuide(
                titre: "Échangez vos cartes",
                texte: "Côte à côte, touche « Ma carte » : ton ami la vise avec son appareil photo, puis tu fais pareil avec la sienne. À distance, envoie-la en fichier.",
                image: .carte)
            guard magasin.demo || magasin.serveur != nil else {
                return [
                    carte,
                    PageGuide(
                        titre: "Pense à la renouveler",
                        texte: "Une carte contient les deux semaines à venir. Ensuite, échangez-la de nouveau.",
                        image: .duree),
                    comparer,
                ]
            }
            return [
                carte,
                PageGuide(
                    titre: "Ou donne ton code",
                    texte: "Touche « Créer un code » et envoie les 6 chiffres. Un seul code suffit pour vous deux, et tout reste à jour.",
                    image: .code),
                comparer,
            ]
        case .objectifs:
            return [
                PageGuide(
                    titre: "Choisis ton objectif",
                    texte: "C'est la moyenne que tu vises. Touche « Objectif » pour la régler, ou une matière pour lui donner la sienne.",
                    image: .objectif),
                PageGuide(
                    titre: "Vois la note qu'il te faut",
                    texte: "Le nombre à droite est la note à avoir au prochain contrôle pour atteindre ton objectif.",
                    image: .besoin),
                PageGuide(
                    titre: "Essaie une note",
                    texte: "Touche une matière et bouge le curseur : tes moyennes changent en direct. Ces notes sont imaginaires, tes vraies notes ne bougent pas.",
                    image: .essai),
            ]
        default:
            return [
                PageGuide(
                    titre: "Ta journée en un coup d'œil",
                    texte: "L'accueil réunit ton prochain cours, tes devoirs et tes contrôles à venir.",
                    image: .journee),
                PageGuide(
                    titre: "Découvre tes notes",
                    texte: "Une nouvelle note reste cachée. Touche-la : la roulette tourne, puis la révèle.",
                    image: .roulette),
                PageGuide(
                    titre: "Ton planning, et celui de tes amis",
                    texte: "En haut du planning, touche un ami pour voir ses cours à côté des tiens. Le bouton + sert à en ajouter.",
                    image: .comparer),
                PageGuide(
                    titre: "Et pour aller plus loin",
                    texte: "Objectifs a son onglet, le reste est dans Plus. Tu peux revoir ce guide depuis Réglages.",
                    image: .plus),
            ]
        }
    }
}

/// Petits aperçus de l'application, avec des données inventées.
private enum Illustration: View {
    case journee, roulette, comparer, plus, carte, duree, code, objectif, besoin, essai

    var body: some View {
        switch self {
        case .journee:
            lignes([
                ("calendar", .blue, "Maths à 9 h", "Prochain cours, salle A04"),
                ("checkmark.circle.fill", .green, "Français", "À rendre demain"),
                ("exclamationmark.triangle.fill", .orange, "Anglais", "Contrôle dans 3 jours"),
            ])
        case .plus:
            lignes([
                ("target", .red, "Objectifs", "La note qu'il te faut"),
                ("brain.head.profile", .teal, "Révisions", "Avant chaque contrôle"),
                ("rosette", .brown, "Bac", "Moyenne et mention estimées"),
            ])
        case .roulette:
            matiere("Maths", "Touche pour lancer la roulette") {
                Text("?").font(.system(.title, design: .rounded, weight: .bold)).foregroundStyle(Color.accent)
            }
            .carte()
        case .comparer:
            HStack(alignment: .top, spacing: 10) {
                colonne("Moi", [("9 h – 10 h", "Anglais", .pink), ("10 h – 11 h", "Maths", .blue)])
                colonne("Léa", [("9 h – 11 h", "SVT", .green)])
            }
            .frame(height: 190)
        case .carte: symbole("qrcode.viewfinder")
        case .duree: symbole("calendar.badge.clock")
        case .code:
            Text("482 913").font(.system(size: 50, weight: .bold, design: .rounded)).monospacedDigit().minimumScaleFactor(0.5).lineLimit(1)
        case .objectif:
            matiere("Maths", "Moyenne 13,50") { Pastille(texte: "Objectif 14,0", genre: .accent) }.carte()
        case .besoin:
            VStack(spacing: 14) {
                matiere("Maths", "Moyenne 13,50") { ValeurBesoin(besoin: .note(15)) }
                Divider()
                matiere("Anglais", "Moyenne 15,00") { ValeurBesoin(besoin: .atteint) }
            }
            .carte()
        case .essai:
            VStack(spacing: 16) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("Si j'ai").foregroundStyle(.secondary)
                    Text("15").font(.system(size: 50, weight: .bold, design: .rounded))
                    Text("/20").foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                Jauge(part: 0.75)
                HStack {
                    Text("Maths")
                    Spacer()
                    Text("13,50 →").foregroundStyle(.secondary)
                    Text("14,00").bold().foregroundStyle(.green)
                }
            }
            .carte()
        }
    }

    private func symbole(_ nom: String) -> some View {
        Image(systemName: nom).font(.system(size: 110, weight: .medium)).foregroundStyle(Color.accent.gradient)
    }

    private func lignes(_ liste: [(String, Color, String, String)]) -> some View {
        VStack(spacing: 14) {
            ForEach(liste, id: \.2) { icone, couleur, titre, detail in
                HStack(spacing: 14) {
                    Image(systemName: icone).font(.headline).foregroundStyle(couleur)
                        .frame(width: 42, height: 42)
                        .background(couleur.opacity(0.15), in: .rect(cornerRadius: 14, style: .continuous))
                    textes(titre, detail)
                    Spacer(minLength: 0)
                }
            }
        }
        .carte()
    }

    private func matiere(_ nom: String, _ detail: String, @ViewBuilder _ fin: () -> some View) -> some View {
        HStack(spacing: 12) {
            IconeMatiere(matiere: nom)
            textes(nom, detail)
            Spacer(minLength: 0)
            fin()
        }
    }

    private func textes(_ titre: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(titre).font(.subheadline.bold())
            Text(detail).font(.caption).foregroundStyle(.secondary)
        }
    }

    private func colonne(_ nom: String, _ cours: [(String, String, Color)]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(nom).font(.caption.bold())
            ForEach(cours, id: \.1) { heures, matiere, couleur in
                VStack(alignment: .leading, spacing: 2) {
                    Text(heures).font(.caption).foregroundStyle(.secondary)
                    Text(matiere).font(.subheadline.bold())
                }
                .padding(12)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .background(couleur.opacity(0.2), in: .rect(cornerRadius: 16, style: .continuous))
            }
        }
    }
}

/// Épreuves anticipées et spécialité arrêtée : ce qu'un élève de terminale a déjà.
struct NotesDePremiereView: View {
    @Environment(Magasin.self) private var magasin
    let terminer: () -> Void
    /// À la première ouverture, on demande d'abord la classe.
    private let demanderClasse: Bool
    @State private var classe: Classe?
    @State private var voie = VoieBac.generale
    @State private var saisies: [String: String] = [:]
    @State private var erreur: String?
    @FocusState private var champ: String?

    enum Classe: String, CaseIterable {
        case avant = "Avant la 1re", premiere = "Première", terminale = "Terminale"
    }

    init(classe: Classe?, terminer: @escaping () -> Void) {
        self.terminer = terminer
        demanderClasse = classe == nil
        _classe = State(initialValue: classe)
    }

    var body: some View {
        Form {
            if demanderClasse {
                Section {
                    Picker("Ma classe", selection: $classe) {
                        ForEach(Classe.allCases, id: \.self) { Text($0.rawValue).tag(Optional($0)) }
                    }
                    .pickerStyle(.segmented)
                } header: { Text("Ma classe") } footer: {
                    switch classe {
                    case nil: Text("As-tu déjà passé des épreuves ? Moyeo s'en sert pour estimer ta moyenne et ta mention.")
                    case .avant: Text("Rien à remplir pour l'instant. Le bac t'attendra dans Plus.")
                    case .premiere: Text("Tu passes le français et les maths en fin d'année. Tu pourras ajouter tes notes dans Plus, puis Bac, dès que tu les auras.")
                    case .terminale: EmptyView()
                    }
                }
            }
            if classe == .terminale {
                Section {
                    Picker("Voie", selection: $voie) {
                        Text("Générale").tag(VoieBac.generale)
                        Text("Technologique").tag(VoieBac.technologique)
                    }
                    ForEach(notesDePremiere) { e in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(e.nom).font(.subheadline.weight(.semibold))
                                Text("Coef. \(nombre(e.coef, decimales: 0))").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            TextField("–", text: Binding(get: { saisies[e.id] ?? "" }, set: { saisies[e.id] = $0 }))
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                                .font(.system(.title3, design: .rounded, weight: .bold))
                                .frame(width: 80)
                                .focused($champ, equals: e.id)
                                .accessibilityLabel(e.nom)
                            Text("/20").foregroundStyle(.secondary)
                        }
                        .contentShape(.rect)
                        .onTapGesture { champ = e.id }
                    }
                } header: { Text("Mes notes") } footer: {
                    if let erreur { Text(erreur).foregroundStyle(.red) } else {
                        Text("Laisse vide ce que tu n'as pas. Pour la spécialité arrêtée, mets ta moyenne de l'année de première.")
                    }
                }
            }
            Section {
                Button(action: enregistrer) {
                    Text(classe == .terminale ? "Enregistrer" : "Terminer").fontWeight(.semibold).frame(maxWidth: .infinity)
                }
                .boutonPrincipal()
                .controlSize(.large)
                .disabled(classe == nil)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            }
        }
        .animation(.spring(duration: 0.4, bounce: 0.15), value: classe)
        .fondMoyeo()
        .scrollDismissesKeyboard(.interactively)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                if let suivant {
                    Button("Suivant") { champ = suivant }
                }
                Spacer()
                Button("OK") { champ = nil }
            }
        }
        .onChange(of: saisies) { erreur = nil }
        .onAppear {
            let bac = magasin.carnet.bac
            voie = bac.voie
            for e in notesDePremiere { saisies[e.id] = saisies[e.id] ?? bac.notes[e.id].map { nombre($0) } }
        }
    }

    /// Case d'après : la liste défile pour qu'elle reste au-dessus du clavier.
    private var suivant: String? {
        guard let i = notesDePremiere.firstIndex(where: { $0.id == champ }), i + 1 < notesDePremiere.count else { return nil }
        return notesDePremiere[i + 1].id
    }

    private func enregistrer() {
        guard let classe else { return }
        var notes: [String: Double] = [:]
        if classe == .terminale {
            for e in notesDePremiere {
                let texte = (saisies[e.id] ?? "").trimmingCharacters(in: .whitespaces)
                if texte.isEmpty { continue }
                guard let v = lireNombre(texte), (0...20).contains(v) else {
                    return erreur = "\(e.nom) : indique une note entre 0 et 20."
                }
                notes[e.id] = v
            }
        }
        if classe != .avant {
            magasin.modifierCarnet {
                $0.bac.classe = classe == .terminale ? .terminale : .premiere
                guard classe == .terminale else { return }
                $0.bac.voie = voie
                for e in notesDePremiere { $0.bac.notes[e.id] = notes[e.id] }
            }
        }
        champ = nil
        if !notes.isEmpty { magasin.toast = "Notes ajoutées à la page Bac" }
        terminer()
    }
}

/// Guide d'une page : seul la première fois, puis avec le bouton « ? ».
private struct AvecGuide: ViewModifier {
    let guide: Guide
    @AppStorage(GuidesVus.cle) private var vus = GuidesVus()
    @State private var ouvert = false

    func body(content: Content) -> some View {
        content
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Comment ça marche ?", systemImage: "questionmark.circle") { ouvert = true }
                }
            }
            .task {
                guard !vus.contient(guide) else { return }
                // Laisse la page arriver avant de la couvrir.
                try? await Task.sleep(for: .milliseconds(500))
                guard !Task.isCancelled else { return }
                ouvert = true
                vus.marquer(guide)
            }
            .sheet(isPresented: $ouvert) { GuideView(guide: guide) { ouvert = false } }
    }
}

extension View {
    func avecGuide(_ guide: Guide) -> some View { modifier(AvecGuide(guide: guide)) }
}
