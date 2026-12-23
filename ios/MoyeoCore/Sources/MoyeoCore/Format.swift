import Foundation

// Les jours circulent sous forme « AAAA-MM-JJ », comme dans l'API : ils se
// comparent et se trient directement comme des chaînes.

public enum Jour {
    static let calendrier: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.locale = Locale(identifier: "fr_FR")
        c.timeZone = .current
        return c
    }()

    public static func iso(_ date: Date) -> String {
        let c = calendrier.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }

    public static func aujourdhui() -> String { iso(Date()) }

    /// Midi, pour rester dans le bon jour lors des changements d'heure.
    public static func date(_ iso: String) -> Date? {
        let p = iso.prefix(10).split(separator: "-").compactMap { Int($0) }
        guard p.count == 3 else { return nil }
        return calendrier.date(from: DateComponents(year: p[0], month: p[1], day: p[2], hour: 12))
    }

    public static func ajouter(_ iso: String, _ delta: Int) -> String {
        guard let d = date(iso), let r = calendrier.date(byAdding: .day, value: delta, to: d) else { return iso }
        return self.iso(r)
    }

    public static func ecart(de base: String, a jour: String) -> Int {
        guard let a = date(base), let b = date(jour) else { return 0 }
        return Int((b.timeIntervalSince(a) / 86400).rounded())
    }

    public static func lundi(_ iso: String) -> String {
        guard let d = date(iso) else { return iso }
        return ajouter(iso, -((calendrier.component(.weekday, from: d) + 5) % 7))
    }

    public static func numero(_ iso: String) -> Int { Int(iso.dropFirst(8).prefix(2)) ?? 0 }

    private static func formater(_ iso: String, _ format: String) -> String {
        guard let d = date(iso) else { return iso }
        let f = DateFormatter()
        f.calendar = calendrier
        f.timeZone = calendrier.timeZone
        f.locale = Locale(identifier: "fr_FR")
        f.dateFormat = format
        return f.string(from: d)
    }

    /// « mardi 22 décembre »
    public static func long(_ iso: String) -> String { formater(iso, "EEEE d MMMM") }
    /// « mardi 22 déc. »
    public static func court(_ iso: String) -> String { formater(iso, "EEEE d MMM") }
    /// « mardi »
    public static func semaine(_ iso: String) -> String { formater(iso, "EEEE") }
    /// « mar »
    public static func semaineCourte(_ iso: String) -> String {
        formater(iso, "EEE").replacingOccurrences(of: ".", with: "")
    }
    /// « déc »
    public static func mois(_ iso: String) -> String {
        formater(iso, "MMM").replacingOccurrences(of: ".", with: "")
    }

    /// « décembre 2026 »
    public static func moisAnnee(_ iso: String) -> String { formater(iso, "MMMM yyyy") }

    public static func relatif(_ iso: String, base: String) -> String {
        switch ecart(de: base, a: iso) {
        case 0: return "Aujourd'hui"
        case 1: return "Demain"
        default: return majuscule(court(iso))
        }
    }
}

public func majuscule(_ texte: String) -> String { texte.prefix(1).uppercased() + texte.dropFirst() }

/// Deux décimales à la française, ou un tiret si la valeur manque.
public func nombre(_ valeur: Double?, decimales: Int = 2) -> String {
    guard let valeur, valeur.isFinite else { return "–" }
    return String(format: "%.\(decimales)f", valeur).replacingOccurrences(of: ".", with: ",")
}

public func pluriel(_ n: Int, _ mot: String) -> String { "\(n) \(mot)\(n > 1 ? "s" : "")" }

/// Lit une saisie « 12,5 » ou « 12.5 ».
public func lireNombre(_ texte: String) -> Double? {
    let propre = texte.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
    guard let v = Double(propre), v.isFinite else { return nil }
    return v
}

public func sansAccents(_ texte: String) -> String {
    texte.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "fr_FR"))
}

public func hhmm(_ minutes: Int) -> String { String(format: "%02d:%02d", minutes / 60, minutes % 60) }

/// « 2026-12-08T09:30 » → « 09:30 »
public func heure(_ iso: String) -> String { String(iso.dropFirst(11).prefix(5)) }
