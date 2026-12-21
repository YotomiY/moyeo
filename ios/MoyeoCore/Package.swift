// swift-tools-version:5.9
import PackageDescription

// Logique de Moyeo sans interface : modèles, calculs et client de l'API.
// Se teste aussi sous Linux : `swift test`.
let package = Package(
    name: "MoyeoCore",
    platforms: [.iOS(.v17), .macOS(.v13)],
    products: [.library(name: "MoyeoCore", targets: ["MoyeoCore"])],
    targets: [
        .target(name: "MoyeoCore"),
        .testTarget(name: "MoyeoCoreTests", dependencies: ["MoyeoCore"]),
    ]
)
