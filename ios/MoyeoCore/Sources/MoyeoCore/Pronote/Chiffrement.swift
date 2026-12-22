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
    func dechiffrer(_ d: Data) -> Data? {
        // CommonCrypto accepte sans erreur des données tronquées.
        guard !d.isEmpty, d.count % kCCBlockSizeAES128 == 0 else { return nil }
        return aes(d, CCOperation(kCCDecrypt))
    }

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
    // Sous Linux, pour les tests seulement : blocs « stockés », sans gain de place.
    static func compresser(_ d: Data) -> Data? {
        var sortie = Data()
        let blocs = stride(from: 0, to: max(1, d.count), by: 65535).map { Data(d.dropFirst($0).prefix(65535)) }
        for (i, bloc) in blocs.enumerated() {
            let n = UInt16(bloc.count)
            sortie.append(contentsOf: [i == blocs.count - 1 ? 1 : 0, UInt8(n & 255), UInt8(n >> 8), UInt8(~n & 255), UInt8(~n >> 8)])
            sortie.append(bloc)
        }
        return sortie
    }

    static func decompresser(_ d: Data) -> Data? {
        let e = [UInt8](d)
        var (position, sortie) = (0, [UInt8]())
        func bits(_ n: Int) -> Int? {
            var v = 0
            for i in 0..<n {
                guard position >> 3 < e.count else { return nil }
                v |= Int(e[position >> 3] >> UInt8(position & 7) & 1) << i
                position += 1
            }
            return v
        }
        // Table : (longueur, code) → symbole.
        func table(_ longueurs: [Int]) -> [Int: Int] {
            var (code, t) = (0, [Int: Int]())
            for l in 1...15 {
                for (s, x) in longueurs.enumerated() where x == l {
                    t[l << 16 | code] = s
                    code += 1
                }
                code <<= 1
            }
            return t
        }
        func symbole(_ t: [Int: Int]) -> Int? {
            var code = 0
            for l in 1...15 {
                guard let b = bits(1) else { return nil }
                code = code << 1 | b
                if let s = t[l << 16 | code] { return s }
            }
            return nil
        }
        let bases = [3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31, 35, 43, 51, 59, 67, 83, 99, 115, 131, 163, 195, 227, 258]
        let distances = [
            1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193, 257, 385, 513, 769, 1025, 1537, 2049, 3073, 4097, 6145,
            8193, 12289, 16385, 24577,
        ]
        while true {
            guard let dernier = bits(1), let type = bits(2) else { return nil }
            var litteraux = [Int: Int](), recul = [Int: Int]()
            switch type {
            case 0:
                position = (position + 7) & ~7
                guard let n = bits(16), bits(16) != nil, position >> 3 + n <= e.count else { return nil }
                sortie += e[(position >> 3)..<(position >> 3 + n)]
                position += n * 8
            case 1:
                litteraux = table((0..<288).map { $0 < 144 ? 8 : $0 < 256 ? 9 : $0 < 280 ? 7 : 8 })
                recul = table([Int](repeating: 5, count: 30))
            case 2:
                guard let hl = bits(5), let hd = bits(5), let hc = bits(4) else { return nil }
                var c = [Int](repeating: 0, count: 19)
                for i in [16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15].prefix(hc + 4) { c[i] = bits(3) ?? 0 }
                let t = table(c)
                var l = [Int]()
                while l.count < hl + hd + 258 {
                    guard let s = symbole(t) else { return nil }
                    switch s {
                    case 16: l += [Int](repeating: l.last ?? 0, count: 3 + (bits(2) ?? 0))
                    case 17: l += [Int](repeating: 0, count: 3 + (bits(3) ?? 0))
                    case 18: l += [Int](repeating: 0, count: 11 + (bits(7) ?? 0))
                    default: l.append(s)
                    }
                }
                litteraux = table(Array(l.prefix(hl + 257)))
                recul = table(Array(l.dropFirst(hl + 257)))
            default: return nil
            }
            while type != 0 {
                guard let s = symbole(litteraux) else { return nil }
                if s < 256 { sortie.append(UInt8(s)); continue }
                if s == 256 { break }
                let i = s - 257
                guard i < 29, let a = bits(i < 8 || i == 28 ? 0 : i / 4 - 1), let r = symbole(recul), r < 30,
                    let b = bits(r < 4 ? 0 : r / 2 - 1), distances[r] + b <= sortie.count
                else { return nil }
                for _ in 0..<(bases[i] + a) { sortie.append(sortie[sortie.count - distances[r] - b]) }
            }
            if dernier == 1 { return Data(sortie) }
        }
    }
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
