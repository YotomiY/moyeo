import Foundation

#if canImport(CommonCrypto)
import CommonCrypto
import CryptoKit
import Security
#else
import _CryptoExtras
import Crypto
#endif

/// Chiffrement des échanges avec PRONOTE.
struct Chiffrement {
    var cle = Chiffrement.md5(Data())
    var iv = Data(count: 16)

    static func md5(_ d: Data) -> Data { Data(Insecure.MD5.hash(data: d)) }
    static func sha256Hexa(_ texte: String) -> String { Data(SHA256.hash(data: Data(texte.utf8))).hexa.uppercased() }
    static func aleatoire(_ n: Int) -> Data { Data((0..<n).map { _ in UInt8.random(in: 0...255) }) }

    #if canImport(CommonCrypto)
    func chiffrer(_ d: Data) -> Data { aes(d, CCOperation(kCCEncrypt)) ?? Data() }
    func dechiffrer(_ d: Data) -> Data? { aes(d, CCOperation(kCCDecrypt)) }

    private func aes(_ d: Data, _ sens: CCOperation) -> Data? {
        let (entree, k, v) = ([UInt8](d), [UInt8](cle), [UInt8](iv))
        var sortie = [UInt8](repeating: 0, count: entree.count + kCCBlockSizeAES128)
        var taille = 0
        let etat = CCCrypt(
            sens, CCAlgorithm(kCCAlgorithmAES), CCOptions(kCCOptionPKCS7Padding), k, k.count, v,
            entree, entree.count, &sortie, sortie.count, &taille)
        return etat == kCCSuccess ? Data(sortie.prefix(taille)) : nil
    }

    /// Clé publique inscrite dans la page de PRONOTE, utile seulement aux
    /// serveurs qui se croient en HTTP.
    static func rsa(_ d: Data) -> Data? {
        // SEQUENCE { INTEGER module, INTEGER 65537 }
        let der = Data([0x30, 0x81, 0x89, 0x02, 0x81, 0x81, 0x00]) + Data(hexa: module)! + Data([0x02, 0x03, 0x01, 0x00, 0x01])
        let attributs: [CFString: Any] = [kSecAttrKeyType: kSecAttrKeyTypeRSA, kSecAttrKeyClass: kSecAttrKeyClassPublic]
        guard let cle = SecKeyCreateWithData(der as CFData, attributs as CFDictionary, nil) else { return nil }
        return SecKeyCreateEncryptedData(cle, .rsaEncryptionPKCS1, d as CFData, nil) as Data?
    }
    #else
    // Sous Linux, pour les tests seulement.
    func chiffrer(_ d: Data) -> Data {
        (try? AES._CBC.encrypt(d, using: SymmetricKey(data: cle), iv: AES._CBC.IV(ivBytes: iv))) ?? Data()
    }
    func dechiffrer(_ d: Data) -> Data? {
        try? AES._CBC.decrypt(d, using: SymmetricKey(data: cle), iv: AES._CBC.IV(ivBytes: iv))
    }
    static func rsa(_ d: Data) -> Data? { nil }
    #endif

    static let module = "b99b77a3d72d3a29b4271fc7b7300e2f791eb8948174be7b8024667e915446d4eea0c2424b8d1ebf7e2ddff9"
        + "4691c6e994e839225c627d140a8f1146d1b0b5f18a09bbd3d8f421ca1e3e4796b301eebccf80d81a32a15801"
        + "21b8294433c38377083c5517d5921e8a078cdc019b15775292efda2c30251b1ccabe812386c893e5"
}

/// Compression « deflate » sans en-tête.
enum Deflate {
    #if canImport(CommonCrypto)
    static func compresser(_ d: Data) -> Data? { try? (d as NSData).compressed(using: .zlib) as Data }
    static func decompresser(_ d: Data) -> Data? { try? (d as NSData).decompressed(using: .zlib) as Data }
    #else
    static func compresser(_ d: Data) -> Data? { nil }
    static func decompresser(_ d: Data) -> Data? { nil }
    #endif
}

extension Data {
    var hexa: String { map { String(format: "%02x", $0) }.joined() }

    init?(hexa: String) {
        let c = Array(hexa.utf8)
        guard c.count % 2 == 0 else { return nil }
        func valeur(_ o: UInt8) -> UInt8? {
            switch o {
            case 48...57: o - 48
            case 65...70: o - 55
            case 97...102: o - 87
            default: nil
            }
        }
        self.init(capacity: c.count / 2)
        for i in stride(from: 0, to: c.count, by: 2) {
            guard let h = valeur(c[i]), let b = valeur(c[i + 1]) else { return nil }
            append(h << 4 | b)
        }
    }
}
