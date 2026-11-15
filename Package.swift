// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "Swift-Content-Collections",
    // Floors follow Swift-JSON 1.9, which declares macOS 27 / iOS 27.
    platforms: [.macOS("27.0"), .iOS("27.0")],
    products: [
        .library(name: "ContentCollections", targets: ["ContentCollections"]),
        .library(name: "ContentCollectionsMarkdown", targets: ["ContentCollectionsMarkdown"]),
        .library(name: "ContentCollectionsYAML", targets: ["ContentCollectionsYAML"]),
        .library(name: "ContentCollectionsTOML", targets: ["ContentCollectionsTOML"]),
        .library(name: "ContentCollectionsCSV", targets: ["ContentCollectionsCSV"]),
        .executable(name: "swift-content", targets: ["swift-content"]),
    ],
    dependencies: [
        .package(url: "https://github.com/ThorFuchs/Swift-JSON.git", exact: "1.9.0"),
        .package(url: "https://github.com/apple/swift-crypto.git", "4.0.0"..<"6.0.0"),
        // Swift-GFM has no release tag yet; pinned to main. Needs a tagged release before Content 1.0.
        .package(url: "https://github.com/ThorFuchs/Swift-GFM.git", revision: "1b60885c06be4fcfea5a447aff23eab40001448a"),
        .package(url: "https://github.com/ThorFuchs/Swift-YAML.git", .upToNextMinor(from: "0.1.0")),
        .package(url: "https://github.com/ThorFuchs/Swift-TOML.git", .upToNextMinor(from: "0.1.0")),
        .package(url: "https://github.com/ThorFuchs/Swift-CSV.git", .upToNextMinor(from: "0.1.0")),
        .package(url: "https://github.com/apple/swift-argument-parser.git", "1.6.0"..<"2.0.0"),
    ],
    targets: [
        .target(
            name: "ContentCollections",
            dependencies: [
                .product(name: "JSON", package: "Swift-JSON"),
                .product(name: "JSONSchema", package: "Swift-JSON"),
                .product(name: "Crypto", package: "swift-crypto"),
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
        // The CLI logic lives in a library target so tests can run commands in-process.
        .target(
            name: "ContentCLI",
            dependencies: [
                "ContentCollections", "ContentCollectionsMarkdown", "ContentCollectionsYAML",
                "ContentCollectionsTOML", "ContentCollectionsCSV",
                .product(name: "JSON", package: "Swift-JSON"),
                .product(name: "ArgumentParser", package: "swift-argument-parser"),
            ]
        ),
        .executableTarget(name: "swift-content", dependencies: ["ContentCLI"]),
        .testTarget(
            name: "ContentCLITests",
            dependencies: ["ContentCLI", .product(name: "JSON", package: "Swift-JSON")]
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
            name: "ContentCollectionsTests",
            dependencies: [
                "ContentCollections",
                .product(name: "JSON", package: "Swift-JSON"),
            ]
        ),
    ]
)
