// swift-tools-version: 5.9
import PackageDescription

// Logique pure reprise du package LocSimCore de LocSim (licence MIT),
// réduite au seul produit bibliothèque (les tests amont ne sont pas repris).
let package = Package(
    name: "LocSimCore",
    platforms: [.iOS("17.4"), .macOS(.v14)],
    products: [.library(name: "LocSimCore", targets: ["LocSimCore"])],
    targets: [
        .target(name: "LocSimCore"),
    ]
)
