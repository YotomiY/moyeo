import MoyeoCore
import SwiftUI

struct ReveilView: View {
    @Environment(Magasin.self) private var magasin
    @State private var refuse = false
    @State private var alarme = Reveil.vraieAlarme

    private func reglage<T>(_ champ: WritableKeyPath<ReglagesReveil, T>) -> Binding<T> {
        Binding(
            get: { magasin.carnet.reveil[keyPath: champ] },
            set: { v in magasin.modifierCarnet { $0.reveil[keyPath: champ] = v } })
    }

    var body: some View {
        let r = magasin.carnet.reveil
        let matins = matinees(magasin.cours, du: Jour.aujourdhui(), jours: 14, reglages: r)
            .filter { (Reveil.date($0.jour, $0.depart) ?? .distantPast) > Date() }.prefix(7)
        List {
            Section {
                Toggle("Me réveiller selon mes cours", isOn: Binding(get: { r.actif }, set: activer))
                if refuse {
                    Button("Autoriser dans les réglages de l'iPhone") {
                        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                    }
                }
            } footer: { Text(explication) }
            Section {
                Stepper(value: reglage(\.trajet), in: 0...180, step: 5) { LabeledContent("Trajet", value: "\(r.trajet) min") }
                Stepper(value: reglage(\.preparation), in: 0...180, step: 5) { LabeledContent("Me préparer", value: "\(r.preparation) min") }
                Toggle("Me prévenir quand il faut partir", isOn: reglage(\.depart))
            } header: { Text("Mon matin") } footer: { Text("Compte le trajet de porte à porte, avec un peu de marge.") }
            Section("Prochains matins") {
                if matins.isEmpty { Text("Pas de cours prévu. Dors bien !").foregroundStyle(.secondary) }
                ForEach(matins) { m in
                    let saute = r.sautes.contains(m.jour)
                    Toggle(isOn: Binding(
                        get: { !saute },
                        set: { magasin.reveiller(m.jour, $0) })
                    ) {
                        VStack(alignment: .leading, spacing: 3) {
                            HStack {
                                Text(hhmm(m.reveil)).font(.system(.title2, design: .rounded, weight: .bold)).monospacedDigit()
                                Text(Jour.relatif(m.jour, base: Jour.aujourdhui())).font(.subheadline)
                            }
                            Text("Départ \(hhmm(m.depart)) · \(m.cours.matiere) à \(heure(m.cours.debut))").font(.caption).foregroundStyle(.secondary)
                        }
                        .opacity(saute || !r.actif ? 0.45 : 1)
                    }
                    .disabled(!r.actif)
                }
            }
        }
        .fondMoyeo()
        .navigationTitle("Réveil")
        .task { await magasin.chargerPlanning(Jour.aujourdhui()) }
    }

    private var explication: String {
        if magasin.demo { return "Dans la démo, rien ne sonne." }
        let fin = " Si un cours est annulé au dernier moment, l'heure ne change que si l'iPhone a pu vérifier PRONOTE avant : ouvre Moyeo le soir pour être sûr."
        return (alarme
            ? "Une vraie alarme sonne, même en mode silencieux."
            : "Ce sont des notifications : elles ne sonnent pas en mode silencieux ni avec un mode de concentration. Garde ton réveil habituel.") + fin
    }

    private func activer(_ oui: Bool) {
        magasin.modifierCarnet { $0.reveil.actif = oui }
        refuse = false
        guard oui, !magasin.demo else { return }
        Task {
            let permis = await Reveil.autoriser()
            alarme = Reveil.vraieAlarme
            refuse = !permis
            magasin.reprogrammerRappels()
        }
    }
}

/// Le prochain matin, sur l'accueil, quand le réveil est activé.
struct CarteMatin: View {
    @Environment(Magasin.self) private var magasin

    var body: some View {
        let r = magasin.carnet.reveil
        let base = Jour.aujourdhui()
        if r.actif, let m = matinees(magasin.cours, du: base, reglages: r).first(where: { (Reveil.date($0.jour, $0.depart) ?? .distantPast) > Date() }) {
            let saute = r.sautes.contains(m.jour)
            NavigationLink { ReveilView() } label: {
                HStack(spacing: 14) {
                    Image(systemName: saute ? "bell.slash.fill" : "alarm.fill").font(.title2).foregroundStyle(.white)
                        .frame(width: 48, height: 48)
                        .background(Color.indigo.gradient, in: .rect(cornerRadius: 16, style: .continuous))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(Jour.relatif(m.jour, base: base)).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        Text(saute ? "Pas de réveil" : "Réveil à \(hhmm(m.reveil))").font(.system(.headline, design: .rounded))
                        Text("Départ \(hhmm(m.depart)) · \(m.cours.matiere) à \(heure(m.cours.debut))").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                }
                .foregroundStyle(Color.primary)
                .carte()
            }
            .buttonStyle(Pression())
        }
    }
}
