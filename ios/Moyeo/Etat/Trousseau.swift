import Foundation
import MoyeoCore
import Security

/// Identifiants PRONOTE, chiffrés par iOS. Ils ne quittent jamais cet iPhone :
/// ni sauvegarde iCloud, ni transfert vers un autre appareil.
enum Trousseau {
    private static let requete: [CFString: Any] = [
        kSecClass: kSecClassGenericPassword, kSecAttrService: "moyeo-pronote", kSecAttrAccount: "eleve",
    ]

    static func lire() -> IdentifiantsPronote? {
        var resultat: CFTypeRef?
        let r = requete.merging([kSecReturnData: true, kSecMatchLimit: kSecMatchLimitOne]) { $1 }
        guard SecItemCopyMatching(r as CFDictionary, &resultat) == errSecSuccess, let d = resultat as? Data else { return nil }
        return try? JSONDecoder().decode(IdentifiantsPronote.self, from: d)
    }

    @discardableResult
    static func ecrire(_ identifiants: IdentifiantsPronote) -> Bool {
        guard let d = try? JSONEncoder().encode(identifiants) else { return false }
        effacer()
        // Lisible par la veille quand l'iPhone est verrouillé.
        let ajout = requete.merging([
            kSecValueData: d, kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]) { $1 }
        return SecItemAdd(ajout as CFDictionary, nil) == errSecSuccess
    }

    static func effacer() { SecItemDelete(requete as CFDictionary) }
}
