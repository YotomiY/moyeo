// swift-tools-version:5.9
import PackageDescription

// Logique de Moyeo sans interface : modèles, calculs, clients de l'API et de PRONOTE.
// Se teste aussi sous Linux : `swift test`. L'application n'a aucune dépendance ;
// sous Linux, swift-crypto remplace les bibliothèques d'Apple.
#if os(Linux)
let paquets: [Package.Dependency] = [.package(url: "https://github.com/apple/swift-crypto.git", from: "3.0.0")]
let crypto: [Target.Dependency] = [
    .product(name: "Crypto", package: "swift-crypto"), .product(name: "_CryptoExtras", package: "swift-crypto"),
]
#else
let paquets: [Package.Dependency] = []
let crypto: [Target.Dependency] = []
#endif

let package = Package(
    name: "MoyeoCore",
    platforms: [.iOS(.v17), .macOS(.v13)],
    products: [.library(name: "MoyeoCore", targets: ["MoyeoCore"])],
    dependencies: paquets,
    targets: [
        .target(name: "MoyeoCore", dependencies: crypto),
        .testTarget(name: "MoyeoCoreTests", dependencies: ["MoyeoCore"]),
    ]
)
