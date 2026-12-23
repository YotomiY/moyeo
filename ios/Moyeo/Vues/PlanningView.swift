import MoyeoCore
import SwiftUI

struct PlanningView: View {
    @Environment(Magasin.self) private var magasin
    @State private var jour = Jour.aujourdhui()
    @State private var semaine = false
    @State private var fiche: Fiche?
    @State private var creneau: Creneau?
    @State private var calendrier: URL?
    /// Sens du dernier déplacement : 1 vers le futur, −1 vers le passé.
    @State private var sens = 1
    @State private var glisse = Glisse()

    /// Retient le sens avant de changer de jour, pour l'animation.
    private var choix: Binding<String> {
        Binding(get: { jour }, set: { nouveau in
            sens = nouveau >= jour ? 1 : -1
            jour = nouveau
        })
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    BandeSemaine(jour: choix)
                    HStack {
                        Text(majuscule(Jour.long(jour))).font(.system(.title3, design: .rounded, weight: .bold)).contentTransition(.numericText())
                        Spacer()
                        let n = magasin.cours.filter { $0.jour == jour }.count
                        Text(n > 0 ? "\(n) cours" : magasin.connu(jour) ? "pas de cours" : "").font(.subheadline).foregroundStyle(.secondary)
                    }
                    Picker("Période affichée", selection: $semaine) {
                        Text("Jour").tag(false)
                        Text("Semaine").tag(true)
                    }
                    .pickerStyle(.segmented)
                    if semaine {
                        SemaineView(jour: $jour, fiche: $fiche).transition(.opacity)
                    } else {
                        JourView(jour: jour, fiche: sansBalayage($fiche), creneau: sansBalayage($creneau))
                            .id(jour)
                            .transition(.asymmetric(
                                insertion: .move(edge: sens > 0 ? .trailing : .leading).combined(with: .opacity),
                                removal: .opacity))
                            .contentShape(.rect)
                            .simultaneousGesture(balayage)
                    }
                }
                .padding(16)
                .frame(maxWidth: 760)
                .animation(.spring(duration: 0.4, bounce: 0.15), value: jour)
                .animation(.spring(duration: 0.4, bounce: 0.15), value: semaine)
                .frame(maxWidth: .infinity)
            }
            .background { Fond() }
            .navigationTitle("Planning")
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if jour != Jour.aujourdhui() {
                        Button("Aujourd'hui") { choix.wrappedValue = Jour.aujourdhui() }
                    }
                    Menu {
                        Picker("Affichage des amis", selection: modeAmis) {
                            Text("Moi seul").tag(ModeAmis.seul)
                            Text("Côte à côte").tag(ModeAmis.parallele)
                            Text("Au clic").tag(ModeAmis.clic)
                        }
                        Button("Ajouter au calendrier", systemImage: "calendar.badge.plus") {
                            Task { calendrier = await magasin.exporterCalendrier() }
                        }
                    } label: { Label("Options du planning", systemImage: "ellipsis") }
                }
            }
            .task(id: jour) {
                // Évite un appel par jour quand on fait défiler vite.
                try? await Task.sleep(for: .milliseconds(150))
                guard !Task.isCancelled else { return }
                await magasin.chargerPlanning(jour)
            }
            .refreshable {
                await magasin.rafraichir(manuel: true)
                await magasin.chargerPlanning(jour)
            }
            .sheet(item: $fiche) { FicheView(fiche: $0) }
            .sheet(item: $calendrier) { FeuillePartage(url: $0) }
            .sheet(item: $creneau) { QuiEstLibreView(jour: jour, creneau: $0) }
        }
    }

    /// Balayer de côté change de jour, sauf quand les colonnes d'amis défilent.
    private var balayage: some Gesture {
        DragGesture(minimumDistance: 20).onChanged { g in
            if abs(g.translation.width) > abs(g.translation.height) { glisse.date = Date() }
        }
        .onEnded { g in
            let (x, y) = (g.translation.width, g.translation.height)
            guard magasin.prefs.modeAmis != .parallele, abs(x) > 60, abs(x) > abs(y) * 2 else { return }
            choix.wrappedValue = Jour.ajouter(jour, x < 0 ? 1 : -1)
        }
    }

    /// Balayer en partant d'un cours ne doit pas aussi l'ouvrir.
    private func sansBalayage<T>(_ choix: Binding<T?>) -> Binding<T?> {
        Binding(
            get: { choix.wrappedValue },
            set: { if $0 == nil || Date().timeIntervalSince(glisse.date) > 0.35 { choix.wrappedValue = $0 } })
    }

    private var modeAmis: Binding<ModeAmis> {
        Binding(
            get: { magasin.prefs.modeAmis },
            set: { mode in Task { await magasin.changerModeAmis(mode, jour: jour) } })
    }
}

/// Référence : suivre le doigt ne doit pas redessiner le planning.
private final class Glisse { var date = Date.distantPast }

extension Creneau: @retroactive Identifiable {
    public var id: String { texte }
}

private struct BandeSemaine: View {
    @Environment(Magasin.self) private var magasin
    @Binding var jour: String
    @Namespace private var espace

    var body: some View {
        let lundi = Jour.lundi(jour)
        VStack(spacing: 12) {
            HStack {
                Button { jour = Jour.ajouter(jour, -7) } label: { Image(systemName: "chevron.left").padding(8) }
                    .accessibilityLabel("Semaine précédente")
                Spacer()
                DatePicker("Choisir une date", selection: date, displayedComponents: .date).labelsHidden()
                Spacer()
                Button { jour = Jour.ajouter(jour, 7) } label: { Image(systemName: "chevron.right").padding(8) }
                    .accessibilityLabel("Semaine suivante")
            }
            HStack(spacing: 4) {
                ForEach(0..<7, id: \.self) { i in
                    let courant = Jour.ajouter(lundi, i)
                    let choisi = courant == jour
                    Button { jour = courant } label: {
                        VStack(spacing: 4) {
                            Text(Jour.semaineCourte(courant)).font(.caption2)
                                .foregroundStyle(choisi ? Color.white : .secondary)
                            Text("\(Jour.numero(courant))").font(.headline)
                                .foregroundStyle(choisi ? Color.white : courant == Jour.aujourdhui() ? .accent : .primary)
                            Circle().frame(width: 5, height: 5)
                                .foregroundStyle(choisi ? Color.white : .accent)
                                .opacity(magasin.cours.contains { $0.jour == courant } ? 1 : 0)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background {
                            if choisi {
                                RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.accent.gradient)
                                    .matchedGeometryEffect(id: "jour", in: espace)
                            }
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(Pression())
                    .accessibilityLabel(Jour.long(courant))
                    .accessibilityAddTraits(choisi ? .isSelected : [])
                }
            }
        }
        .padding(10)
        .background(Color.surface, in: .rect(cornerRadius: 26, style: .continuous))
        .sensoryFeedback(.selection, trigger: jour)
    }

    private var date: Binding<Date> {
        Binding(get: { Jour.date(jour) ?? Date() }, set: { jour = Jour.iso($0) })
    }
}

private let pointsParMinute: CGFloat = 1.1

private struct JourView: View {
    @Environment(Magasin.self) private var magasin
    let jour: String
    @Binding var fiche: Fiche?
    @Binding var creneau: Creneau?

    var body: some View {
        let mode = magasin.prefs.modeAmis
        let journee = construireJournee(magasin.cours, jour: jour)
        let amis = mode == .parallele ? magasin.amisCours(jour) : []
        let aucun = !magasin.cours.contains { $0.jour == jour }
        if aucun && !magasin.connu(jour) {
            Vide(texte: "L'emploi du temps de ce jour n'est pas encore chargé.", icone: "calendar")
        } else if aucun && amis.isEmpty {
            CarteVacances(jour: jour)
            if mode != .seul {
                Button("Qui est libre ?") { creneau = Creneau(debut: 8 * 60, fin: 18 * 60) }
                    .font(.subheadline.weight(.semibold)).boutonSecondaire()
            }
        } else {
            if magasin.enVacances(jour) { CarteVacances(jour: jour) }
            HStack {
                Pastille(texte: duree(journee.minutesCours), genre: .accent)
                Pastille(texte: "\(duree(journee.minutesLibres)) libres")
                if journee.controles > 0 { Pastille(texte: pluriel(journee.controles, "contrôle"), genre: .alerte) }
            }
            // Un ami peut commencer avant ou finir après : l'échelle suit tout le monde.
            let autres = amis.flatMap { blocs($0.cours, jour: jour) }
            let debut = min(journee.debut, (autres.map(\.debut).min() ?? journee.debut) / 60 * 60)
            let fin = max(journee.fin, autres.map(\.fin).max() ?? journee.fin)
            HStack(alignment: .top, spacing: 8) {
                heures(debut, fin).padding(.top, amis.isEmpty ? 0 : 24)
                if amis.isEmpty {
                    colonne(journee.blocs, debut, fin, moi: true)
                } else {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(alignment: .top, spacing: 8) {
                            nommee("Moi") { colonne(journee.blocs, debut, fin, moi: true) }
                            ForEach(amis) { ami in
                                nommee(ami.nom) {
                                    if ami.erreur.isEmpty {
                                        colonne(blocs(ami.cours, jour: jour), debut, fin, moi: false)
                                    } else {
                                        Text(ami.erreur).font(.caption).foregroundStyle(.red)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    private func duree(_ m: Int) -> String { "\(m / 60) h \(String(format: "%02d", m % 60))" }

    private func nommee(_ nom: String, @ViewBuilder _ contenu: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(nom).font(.caption.bold()).lineLimit(1).frame(height: 20)
            contenu()
        }
        .frame(width: 150, alignment: .topLeading)
    }

    private func heures(_ debut: Int, _ fin: Int) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(Array(stride(from: (debut + 59) / 60 * 60, through: fin, by: 60)), id: \.self) { h in
                Text(hhmm(h)).font(.caption2).monospacedDigit().foregroundStyle(.secondary)
                    .fixedSize()
                    .offset(y: CGFloat(h - debut) * pointsParMinute - 6)
            }
        }
        .frame(width: 34, height: CGFloat(fin - debut) * pointsParMinute, alignment: .topLeading)
        .accessibilityHidden(true)
    }

    private func colonne(_ blocs: [Bloc], _ debut: Int, _ fin: Int, moi: Bool) -> some View {
        GeometryReader { geo in
            ForEach(blocs) { bloc in
                let largeur = geo.size.width / CGFloat(bloc.cols)
                BlocView(bloc: bloc, hauteur: max(20, CGFloat(bloc.duree) * pointsParMinute - 3), action: action(bloc, moi: moi))
                    .frame(width: largeur - (bloc.cols > 1 ? 3 : 0))
                    .offset(x: CGFloat(bloc.col) * largeur, y: CGFloat(bloc.debut - debut) * pointsParMinute)
            }
            if moi && jour == Jour.aujourdhui() {
                TimelineView(.everyMinute) { contexte in
                    let c = Calendar.current.dateComponents([.hour, .minute], from: contexte.date)
                    let m = (c.hour ?? 0) * 60 + (c.minute ?? 0)
                    if (debut...fin).contains(m) {
                        HStack(spacing: 0) {
                            Circle().frame(width: 8, height: 8)
                            Rectangle().frame(height: 2)
                        }
                        .foregroundStyle(.red)
                        .offset(x: -4, y: CGFloat(m - debut) * pointsParMinute - 4)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                    }
                }
            }
        }
        .frame(height: CGFloat(fin - debut) * pointsParMinute)
    }

    private func action(_ bloc: Bloc, moi: Bool) -> (() -> Void)? {
        if bloc.genre == .libre {
            guard magasin.prefs.modeAmis == .clic else { return nil }
            return { creneau = Creneau(debut: bloc.debut, fin: bloc.fin) }
        }
        guard moi, let cours = bloc.cours else { return nil }
        return { fiche = .cours(cours) }
    }
}

private struct BlocView: View {
    let bloc: Bloc
    let hauteur: CGFloat
    let action: (() -> Void)?

    var body: some View {
        if let action {
            Button(action: action) { contenu }.buttonStyle(Pression())
                .accessibilityHint(bloc.genre == .libre ? "Voir quels amis sont libres" : "")
        } else {
            contenu
        }
    }

    private var contenu: some View {
        let libre = bloc.genre == .libre
        let couleur: Color = libre ? .secondary : bloc.controle ? .orange : bloc.cours.map { StyleMatiere($0.matiere).couleur } ?? .accent
        let marques = [bloc.annule ? "annulé" : "", bloc.absent ? "absent" : "", bloc.controle ? "contrôle" : ""]
            .filter { !$0.isEmpty }
        return VStack(alignment: .leading, spacing: 1) {
            if hauteur > 40 {
                Text("\(hhmm(bloc.debut)) – \(hhmm(bloc.fin))").font(.caption2).monospacedDigit().foregroundStyle(.secondary)
            }
            Text(([bloc.titre] + marques).joined(separator: " · "))
                .font(.subheadline.weight(libre ? .regular : .semibold))
                .strikethrough(bloc.annule)
                .foregroundStyle(libre ? .secondary : .primary)
                .lineLimit(1)
            if !bloc.sous.isEmpty && hauteur > 55 {
                Text(bloc.sous).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
        }
        .padding(.leading, 16)
        .padding(.trailing, 6)
        .frame(maxWidth: .infinity, minHeight: hauteur, maxHeight: hauteur, alignment: .leading)
        .background(couleur.opacity(libre ? 0.07 : 0.17))
        .overlay(alignment: .leading) { if !libre { Capsule().fill(couleur).frame(width: 4).padding(.vertical, 6).padding(.leading, 5) } }
        .clipShape(.rect(cornerRadius: min(18, hauteur / 2.5), style: .continuous))
        .opacity(bloc.annule ? 0.5 : 1)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

private struct SemaineView: View {
    @Environment(Magasin.self) private var magasin
    @Binding var jour: String
    @Binding var fiche: Fiche?

    var body: some View {
        let lundi = Jour.lundi(jour)
        VStack(alignment: .leading, spacing: 18) {
            ForEach(0..<7, id: \.self) { i in
                let courant = Jour.ajouter(lundi, i)
                let liste = magasin.cours.filter { $0.jour == courant }.sorted { $0.debut < $1.debut }
                VStack(alignment: .leading, spacing: 8) {
                    Text(majuscule(Jour.court(courant))).font(.headline)
                        .foregroundStyle(courant == Jour.aujourdhui() ? Color.accent : .primary)
                    if liste.isEmpty {
                        Text(magasin.connu(courant) ? "Vacances" : "Pas encore chargé").font(.subheadline).foregroundStyle(.tertiary)
                    } else {
                        Lignes(elements: liste) { c in
                            Button { fiche = .cours(c) } label: {
                                HStack {
                                    Text(heure(c.debut)).font(.subheadline).monospacedDigit().foregroundStyle(.secondary)
                                    Text(c.matiere).font(.subheadline.weight(.semibold)).strikethrough(c.annule)
                                    Spacer()
                                    if c.annule { Pastille(texte: "annulé") }
                                    if c.controle { Pastille(texte: "contrôle", genre: .alerte) }
                                    Text(c.salle).font(.caption).foregroundStyle(.secondary)
                                }
                                .contentShape(.rect)
                            }
                            .buttonStyle(Pression())
                        }
                    }
                }
            }
        }
    }
}

private struct QuiEstLibreView: View {
    @Environment(Magasin.self) private var magasin
    @Environment(\.dismiss) private var fermer
    let jour: String
    let creneau: Creneau

    var body: some View {
        let gens = quiEstLibre(magasin.amisCours(jour), jour: jour, debut: creneau.debut, fin: creneau.fin)
        let disponibles = gens.filter { !$0.creneaux.isEmpty }.count
        NavigationStack {
            List {
                if gens.isEmpty {
                    Text("Aucun ami enregistré. Échangez vos cartes dans l'onglet Amis.")
                } else {
                    Section("\(pluriel(disponibles, "personne")) \(disponibles > 1 ? "disponibles" : "disponible") sur \(gens.count)") {
                        ForEach(gens) { g in
                            HStack {
                                Avatar(nom: g.nom)
                                VStack(alignment: .leading) {
                                    Text(g.nom).font(.headline)
                                    Text(g.statut).font(.subheadline).foregroundStyle(g.libre ? Color.accent : .secondary)
                                }
                            }
                            .listRowBackground(Color.surface)
                        }
                    }
                }
            }
            .fondMoyeo()
            .navigationTitle("Libre · \(creneau.texte)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Fermer") { fermer() } }
        }
        .presentationDetents([.medium, .large])
    }
}
