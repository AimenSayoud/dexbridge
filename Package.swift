// swift-tools-version: 6.1
import PackageDescription

let package = Package(
    name: "DexBridge",
    platforms: [
        .macOS(.v15)
    ],
    products: [
        .executable(name: "DexBridge", targets: ["DexBridge"])
    ],
    targets: [
        .executableTarget(
            name: "DexBridge",
            path: "Sources/DexBridge",
            swiftSettings: [
                .swiftLanguageMode(.v6)
            ]
        )
    ]
)
