import MoyeoCore
import SwiftUI

/// Objectifs et simulateur réunis : une note imaginaire change aussitôt ce qu'il faut viser.
struct ObjectifsView: View {
    @Environment(Magasin.self) private var magasin
    @State private var generale = false
    @State private var coef = "1"
    @State private var controles = 1
    @State private var essai: Essai?
    @State private var saisie = Saisie()
    @FocusState private var clavier: Bool

    private var coefficient: Double? { lireNombre(coef).flatMap { $0 > 0 ? $0 : nil } }

    var body: some View {
        let avant = moyennes(magasin.notes)
        let toutes = magasin.notes + magasin.simulees
        let apres = moyennes(toutes)
        List {
            if avant.matieres.isEmpty {
                Text("Il faut au moins une note pour calculer ce qu'il te faut.").foregroundStyle(.secondary)
            } else {
                Section { bilan(avant.generale, apres.generale) }
                if !magasin.simulees.isEmpty { imaginaires }
                Section {
                    Picker("Objectif visé", selection: $generale) {
                        Text("Par matière").tag(false)
                        Text("Moyenne générale").tag(true)
                    }
                    .pickerStyle(.segmented)
                    ForEach(avant.matieres, id: \.self) { matiere in
                        Button { essai = Essai(matiere: matiere, coef: coefficient ?? 1) } label: {
                            ligne(matiere, avant.par[matiere], apres.par[matiere], besoinDe(matiere, toutes))
                        }
                        .foregroundStyle(Color.primary)
                    }
                } header: { Text(controles > 1 ? "Il te faut, à chacun" : "Il te faut") } footer: {
                    Text(generale
                        ? "Pour \(nombre(magasin.prefs.objectif, decimales: 1))/20 de moyenne générale, en ne comptant que sur une seule matière."
                        : "Touche une matière pour essayer une note ou changer son objectif.")
                }
                Section("Prochains contrôles") {
                    Stepper(value: $controles, in: 1...6) { LabeledContent("Contrôles à venir", value: "\(controles)") }
                    LabeledContent("Coefficient de chacun") {
                        TextField("1", text: $coef).focused($clavier).keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                    }
                }
            }
        }
        .animation(.spring(duration: 0.4, bounce: 0.15), value: magasin.simulees)
        .fondMoyeo()
        .navigationTitle("Objectifs")
        .avecGuide(.objectifs)
        .scrollDismissesKeyboard(.interactively)
        .sheet(item: $essai) { EssaiView(essai: $0) }
        .modifier(SaisieObjectif(titre: "Objectif général", saisie: $saisie) { v in
            Task { await magasin.changerObjectif(v) }
        })
    }

    private func besoinDe(_ matiere: String, _ notes: [Note]) -> Besoin? {
        guard let c = coefficient else { return nil }
        if generale { return besoinGeneral(notes, matiere: matiere, objectif: magasin.prefs.objectif, coef: c, nombre: controles) }
        return besoin(notes, matiere: matiere, objectif: magasin.objectif(matiere), coef: c, nombre: controles)
    }

    private func bilan(_ avant: Double?, _ apres: Double?) -> some View {
        let ecart = (apres ?? 0) - (avant ?? 0)
        let simule = !magasin.simulees.isEmpty
        return HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                Text(simule ? "Moyenne simulée" : "Moyenne générale").font(.subheadline).foregroundStyle(.secondary)
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(nombre(apres)).font(.system(size: 46, weight: .bold, design: .rounded)).monospacedDigit()
                        .contentTransition(.numericText())
                    Text("/20").foregroundStyle(.secondary)
                }
                if simule {
                    HStack {
                        Pastille(texte: "\(ecart >= 0 ? "▲" : "▼") \(nombre(abs(ecart)))", genre: ecart >= 0 ? .hausse : .baisse)
                        Text("au lieu de \(nombre(avant))").font(.subheadline).foregroundStyle(.secondary)
                    }
                }
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 0)
            Button { saisie = Saisie(magasin.prefs.objectif) } label: {
                Pastille(texte: "Objectif \(nombre(magasin.prefs.objectif, decimales: 1))", genre: .accent)
            }
            .buttonStyle(Pression())
            .accessibilityHint("Modifier l'objectif général")
        }
        .padding(.vertical, 4)
    }

    private var imaginaires: some View {
        Section {
            ForEach(Array(magasin.simulees.enumerated()), id: \.offset) { i, n in
                HStack(spacing: 12) {
                    IconeMatiere(matiere: n.matiere, taille: 34)
                    Text(n.matiere).font(.subheadline.bold())
                    Spacer(minLength: 0)
                    Text("\(nombre(n.note)) · coef \(nombre(n.coef, decimales: 1))").font(.subheadline).monospacedDigit()
                    Button("Retirer \(n.matiere)", systemImage: "xmark.circle.fill") { retirer(i) }
                        .labelStyle(.iconOnly).foregroundStyle(.secondary).buttonStyle(.borderless)
                }
            }
            Button("Tout effacer", role: .destructive) { magasin.simulees = [] }
        } header: { Text("Notes imaginaires") }
    }

    private func retirer(_ i: Int) {
        guard magasin.simulees.indices.contains(i) else { return }
        magasin.simulees.remove(at: i)
    }

    private func ligne(_ matiere: String, _ avant: Double?, _ apres: Double?, _ besoin: Besoin?) -> some View {
        let objectif = generale ? magasin.prefs.objectif : magasin.objectif(matiere)
        let moyenne = avant == apres ? nombre(avant) : "\(nombre(avant)) → \(nombre(apres))"
        return HStack(spacing: 12) {
            IconeMatiere(matiere: matiere)
            VStack(alignment: .leading, spacing: 2) {
                Text(matiere).font(.subheadline.bold())
                Text("Moyenne \(moyenne) · objectif \(nombre(objectif, decimales: 1))").font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            ValeurBesoin(besoin: besoin)
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

struct Essai: Identifiable {
    let matiere: String
    let coef: Double
    var id: String { matiere }
}

/// « Si j'ai 15 » : un curseur pour la prochaine note, puis l'objectif de la matière.
private struct EssaiView: View {
    let essai: Essai
    @Environment(Magasin.self) private var magasin
    @Environment(\.dismiss) private var fermer
    @State private var note = 10.0
    @State private var coef = 1.0
    @State private var pret = false
    @State private var saisie = Saisie()

    var body: some View {
        let base = magasin.notes + magasin.simulees
        let avant = moyennes(base)
        let apres = moyennes(base + [Note(matiere: essai.matiere, note: note, coef: coef)])
        let objectif = magasin.objectif(essai.matiere)
        NavigationStack {
            Page {
                VStack(spacing: 12) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("Si j'ai").foregroundStyle(.secondary)
                        Text(court(note)).font(.system(size: 60, weight: .bold, design: .rounded)).monospacedDigit()
                            .contentTransition(.numericText())
                        Text("/20").foregroundStyle(.secondary)
                    }
                    .animation(.snappy(duration: 0.2), value: note)
                    .accessibilityHidden(true)
                    Slider(value: $note, in: 0...20, step: 0.5) { Text("Note au prochain contrôle") }
                        .accessibilityValue("\(court(note)) sur 20")
                    Stepper(value: $coef, in: 0.5...10, step: 0.5) { LabeledContent("Coefficient", value: court(coef)) }
                }
                .carte()
                VStack(alignment: .leading, spacing: 12) {
                    effet(essai.matiere, avant.par[essai.matiere], apres.par[essai.matiere])
                    effet("Moyenne générale", avant.generale, apres.generale)
                    let atteint = (apres.par[essai.matiere] ?? 0) >= objectif - 1e-9
                    Pastille(
                        texte: atteint ? "Objectif de \(nombre(objectif, decimales: 1)) atteint" : "Sous ton objectif de \(nombre(objectif, decimales: 1))",
                        genre: atteint ? .hausse : .alerte)
                }
                .carte()
                VStack(spacing: 12) {
                    Button { garder() } label: {
                        Text("Garder cette note imaginaire").fontWeight(.semibold).frame(maxWidth: .infinity)
                    }
                    .boutonPrincipal()
                    Button { saisie = Saisie(objectif) } label: {
                        Text("Changer l'objectif").fontWeight(.semibold).frame(maxWidth: .infinity)
                    }
                    .boutonSecondaire()
                    if magasin.carnet.objectifs[essai.matiere] != nil {
                        Button("Reprendre l'objectif général") { magasin.modifierCarnet { $0.objectifs[essai.matiere] = nil } }
                            .font(.subheadline)
                    }
                }
                .controlSize(.large)
            }
            .navigationTitle(essai.matiere)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Fermer") { fermer() } }
        }
        .sensoryFeedback(.selection, trigger: note)
        .presentationDetents([.large])
        .modifier(SaisieObjectif(titre: "Objectif en \(essai.matiere)", saisie: $saisie) { v in
            magasin.modifierCarnet { $0.objectifs[essai.matiere] = min(20, max(0.5, v)) }
        })
        .onAppear { preparer(base, objectif) }
    }

    /// Le curseur part de la note qui suffit.
    private func preparer(_ notes: [Note], _ objectif: Double) {
        guard !pret else { return }
        pret = true
        coef = min(10, max(0.5, essai.coef))
        switch besoin(notes, matiere: essai.matiere, objectif: objectif, coef: coef) {
        case .note(let x): note = min(20, (x * 2 - 1e-6).rounded(.up) / 2)
        case .impossible: note = 20
        default: note = 10
        }
    }

    private func garder() {
        magasin.simulees.append(Note(matiere: essai.matiere, note: note, coef: coef))
        fermer()
    }

    private func court(_ v: Double) -> String { nombre(v, decimales: v == v.rounded() ? 0 : 1) }

    private func effet(_ nom: String, _ avant: Double?, _ apres: Double?) -> some View {
        let (a, b) = (avant ?? 0, apres ?? 0)
        let couleur: Color = abs(b - a) < 0.005 ? .primary : b > a ? .green : .red
        return HStack {
            Text(nom)
            Spacer()
            Text(nombre(avant)).foregroundStyle(.secondary)
            Image(systemName: "arrow.right").font(.caption).foregroundStyle(.tertiary)
            Text(nombre(apres)).fontWeight(.bold).foregroundStyle(couleur)
        }
        .monospacedDigit()
        .accessibilityElement(children: .combine)
    }
}

private struct Saisie {
    var ouverte = false
    var texte = ""
    init() {}
    init(_ objectif: Double) { (ouverte, texte) = (true, nombre(objectif, decimales: 1)) }
}

/// Demande une moyenne à viser.
private struct SaisieObjectif: ViewModifier {
    let titre: String
    @Binding var saisie: Saisie
    let valider: (Double) -> Void

    func body(content: Content) -> some View {
        content
            .alert(titre, isPresented: $saisie.ouverte) {
                TextField("14", text: $saisie.texte).keyboardType(.decimalPad)
                Button("Enregistrer") { if let v = lireNombre(saisie.texte) { valider(v) } }
                Button("Annuler", role: .cancel) {}
            } message: { Text("Entre 0,5 et 20.") }
    }
}

/// « 14,50 », « atteint » ou « hors de portée ».
struct ValeurBesoin: View {
    let besoin: Besoin?
    var body: some View {
        switch besoin {
        case .note(let x):
            // Arrondi au-dessus : la note affichée suffit vraiment.
            Text(nombre((x * 100 - 1e-6).rounded(.up) / 100)).font(.system(.title3, design: .rounded, weight: .bold)).monospacedDigit()
                .foregroundStyle(x > 16 ? Color.orange : .accent).contentTransition(.numericText())
        case .atteint: Pastille(texte: "atteint", genre: .hausse)
        case .impossible: Pastille(texte: "hors de portée", genre: .baisse)
        case nil: Text("–").foregroundStyle(.secondary)
        }
    }
}
