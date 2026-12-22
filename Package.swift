// swift-tools-version: 6.1
import PackageDescription

let package = Package(
    name: "GalaxDeck",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "GalaxDeck", targets: ["GalaxDeck"])
    ],
    targets: [
        .executableTarget(
            name: "GalaxDeck",
            path: "Sources/GalaxDeck",
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        )
    ]
)
