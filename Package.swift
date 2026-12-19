// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "Swift-Content-Collections",
    // Same floors as the first-party dependencies (Swift-JSON, Swift-YAML/TOML/CSV).
    platforms: [.macOS(.v15), .iOS(.v18)],
    products: [
        .library(name: "ContentCollections", targets: ["ContentCollections"]),
        .library(name: "ContentCollectionsMarkdown", targets: ["ContentCollectionsMarkdown"]),
        .library(name: "ContentCollectionsYAML", targets: ["ContentCollectionsYAML"]),
        .library(name: "ContentCollectionsTOML", targets: ["ContentCollectionsTOML"]),
        .library(name: "ContentCollectionsCSV", targets: ["ContentCollectionsCSV"]),
        .library(name: "ContentCollectionsLiquid", targets: ["ContentCollectionsLiquid"]),
        .executable(name: "swift-content", targets: ["swift-content"]),
    ],
    // Optional parts. Both are on by default; a package that only needs content loading
    // depends on this one with `traits: []` and then resolves neither Swift-Liquid
    // nor swift-argument-parser (ADR 0021).
    traits: [
        .trait(name: "Liquid", description: "The ContentCollectionsLiquid adapter (depends on Swift-Liquid)."),
        .trait(name: "CLI", description: "The swift-content command-line tool (depends on swift-argument-parser)."),
        .default(enabledTraits: ["Liquid", "CLI"]),
    ],
    dependencies: [
        .package(url: "https://github.com/ThorFuchs/Swift-JSON.git", from: "1.13.0"),
        .package(url: "https://github.com/ThorFuchs/Swift-GFM.git", from: "1.3.0"),
        .package(url: "https://github.com/ThorFuchs/Swift-YAML.git", .upToNextMinor(from: "0.1.2")),
        .package(url: "https://github.com/ThorFuchs/Swift-TOML.git", .upToNextMinor(from: "0.1.2")),
        .package(url: "https://github.com/ThorFuchs/Swift-CSV.git", .upToNextMinor(from: "0.1.2")),
        .package(url: "https://github.com/ThorFuchs/Swift-Liquid.git", revision: "f42baf46a1bb1cef3458e7834a1b065e36799698"), // Swift-Liquid 4.0 candidate; switch to from: "4.0.0" at release
        .package(url: "https://github.com/apple/swift-argument-parser.git", "1.6.0"..<"2.0.0"),
    ],
    targets: [
        .target(
            name: "ContentCollections",
            dependencies: [
                .product(name: "JSON", package: "Swift-JSON"),
                .product(name: "JSONSchema", package: "Swift-JSON"),
                .product(name: "JSONTransform", package: "Swift-JSON"),
            ]
        ),
        .target(
            name: "ContentCollectionsMarkdown",
            dependencies: [
                "ContentCollections",
                .product(name: "JSON", package: "Swift-JSON"),
                .product(name: "SwiftGFM", package: "Swift-GFM"),
            ]
        ),
        .target(
            name: "ContentCollectionsYAML",
            dependencies: [
                "ContentCollections",
                .product(name: "JSON", package: "Swift-JSON"),
                .product(name: "YAML", package: "Swift-YAML"),
            ]
        ),
        .target(
            name: "ContentCollectionsTOML",
            dependencies: [
                "ContentCollections",
                .product(name: "JSON", package: "Swift-JSON"),
                .product(name: "TOML", package: "Swift-TOML"),
            ]
        ),
        .target(
            name: "ContentCollectionsCSV",
            dependencies: [
                "ContentCollections",
                .product(name: "JSON", package: "Swift-JSON"),
                .product(name: "CSV", package: "Swift-CSV"),
            ]
        ),
        // Liquid integration. The core target never imports Liquid; only this target does.
        .target(
            name: "ContentCollectionsLiquid",
            dependencies: [
                "ContentCollections",
                .product(name: "Liquid", package: "Swift-Liquid", condition: .when(traits: ["Liquid"])),
                .product(name: "JSON", package: "Swift-JSON"),
            ]
        ),
        // The CLI logic lives in a library target so tests can run commands in-process.
        .target(
            name: "ContentCLI",
            dependencies: [
                "ContentCollections", "ContentCollectionsMarkdown", "ContentCollectionsYAML",
                "ContentCollectionsTOML", "ContentCollectionsCSV",
                .product(name: "JSON", package: "Swift-JSON"),
                .product(name: "ArgumentParser", package: "swift-argument-parser", condition: .when(traits: ["CLI"])),
            ]
        ),
        .executableTarget(name: "swift-content", dependencies: ["ContentCLI"]),
        .testTarget(
            name: "ContentCLITests",
            dependencies: ["ContentCLI", "ContentCollections", .product(name: "JSON", package: "Swift-JSON")]
        ),
        .testTarget(
            name: "ContentCollectionsTOMLCSVTests",
            dependencies: [
                "ContentCollectionsTOML",
                "ContentCollectionsCSV",
                "ContentCollections",
                .product(name: "JSON", package: "Swift-JSON"),
            ]
        ),
        .testTarget(
            name: "ContentCollectionsYAMLTests",
            dependencies: [
                "ContentCollectionsYAML",
                "ContentCollectionsMarkdown",
                "ContentCollections",
                .product(name: "JSON", package: "Swift-JSON"),
            ]
        ),
        .testTarget(
            name: "ContentCollectionsMarkdownTests",
            dependencies: [
                "ContentCollectionsMarkdown",
                "ContentCollections",
                .product(name: "JSON", package: "Swift-JSON"),
            ]
        ),
        .testTarget(
            name: "ContentCollectionsLiquidTests",
            dependencies: [
                "ContentCollectionsLiquid",
                "ContentCollections",
                "ContentCollectionsMarkdown",
                "ContentCollectionsYAML",
                .product(name: "Liquid", package: "Swift-Liquid", condition: .when(traits: ["Liquid"])),
                .product(name: "JSON", package: "Swift-JSON"),
            ]
        ),
        .testTarget(
            name: "ContentCollectionsTests",
            dependencies: [
                "ContentCollections",
                .product(name: "JSON", package: "Swift-JSON"),
                .product(name: "JSONTransform", package: "Swift-JSON"),
                .product(name: "JSONSchema", package: "Swift-JSON"),
            ]
        ),
    ]
)
