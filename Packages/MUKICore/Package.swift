// swift-tools-version: 6.0
// MUKICore: reine Domain-Logik (Modelle, Berechnungen). Kein UI, kein HealthKit.
// Läuft auf iOS und – für die Tests – auch auf macOS/Linux (`swift test`).
import PackageDescription

let package = Package(
    name: "MUKICore",
    platforms: [
        .iOS("26.0"),
        .macOS("15.0"),
    ],
    products: [
        .library(name: "MUKICore", targets: ["MUKICore"]),
    ],
    targets: [
        .target(name: "MUKICore"),
        .testTarget(name: "MUKICoreTests", dependencies: ["MUKICore"]),
    ],
    swiftLanguageModes: [.v6]
)
