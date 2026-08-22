// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Gust",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "gustd", targets: ["gustd"]),
        .executable(name: "GustApp", targets: ["GustApp"]),
    ],
    targets: [
        .target(
            name: "CSMC",
            linkerSettings: [.linkedFramework("IOKit")]
        ),
        .target(
            name: "GustGlyph",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .executableTarget(
            name: "gusticon",
            dependencies: ["GustGlyph"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .target(
            name: "GustKit",
            dependencies: ["CSMC"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .executableTarget(
            name: "gustd",
            dependencies: ["GustKit"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .executableTarget(
            name: "GustApp",
            dependencies: ["GustKit", "GustGlyph"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
    ]
)
