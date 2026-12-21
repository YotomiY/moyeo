import MoyeoCore
import SwiftUI

/// Couleur et symbole d'une matière, reconnaissables d'un écran à l'autre.
struct StyleMatiere {
    let couleur: Color
    let icone: String

    private static let connus: [([String], Color, String)] = [
        (["math"], .blue, "function"),
        (["physi", "chimie"], .purple, "atom"),
        (["svt", "vie et", "biolog"], .green, "leaf.fill"),
        (["philo"], .indigo, "brain.head.profile"),
        (["franc", "lettres", "litter"], .orange, "text.book.closed.fill"),
        (["hist", "geo", "emc", "moral"], .brown, "globe.europe.africa.fill"),
        (["angl", "espagn", "allem", "ital", "chinois", "langue"], .pink, "character.bubble.fill"),
        (["eps", "sport", "physique et sportive"], .red, "figure.run"),
        (["econom", "ses"], .teal, "chart.line.uptrend.xyaxis"),
        (["nsi", "numer", "inform", "techno", "snt", "ingenieur"], .cyan, "desktopcomputer"),
        (["musi"], .mint, "music.note"),
        (["art", "cinema", "theatre"], .mint, "paintpalette.fill"),
        (["latin", "grec"], .brown, "building.columns.fill"),
    ]
    private static let reserve: [Color] = [.blue, .purple, .green, .orange, .pink, .teal, .indigo, .red]

    init(_ matiere: String) {
        let nom = sansAccents(matiere)
        // « Éducation physique et sportive » n'est pas de la physique.
        if nom.contains("sporti") || nom == "eps" {
            (couleur, icone) = (.red, "figure.run")
        } else if let c = Self.connus.first(where: { $0.0.contains { nom.hasPrefix($0) || nom.contains(" " + $0) } }) {
            (couleur, icone) = (c.1, c.2)
        } else {
            let somme = nom.unicodeScalars.reduce(0) { $0 + Int($1.value) }
            (couleur, icone) = (Self.reserve[somme % Self.reserve.count], "book.closed.fill")
        }
    }
}

struct IconeMatiere: View {
    let matiere: String
    var taille: CGFloat = 42
    var body: some View {
        let style = StyleMatiere(matiere)
        Image(systemName: style.icone)
            .font(.system(size: taille * 0.42, weight: .semibold))
            .foregroundStyle(style.couleur)
            .frame(width: taille, height: taille)
            .background(style.couleur.opacity(0.15), in: .rect(cornerRadius: taille * 0.34, style: .continuous))
            .accessibilityHidden(true)
    }
}
