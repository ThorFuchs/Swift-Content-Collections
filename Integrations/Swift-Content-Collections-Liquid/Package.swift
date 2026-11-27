// swift-tools-version: 6.4
import PackageDescription

// Separate package: the core never depends on Liquid.
let package = Package(
    name: "Swift-Content-Collections-Liquid",
    platforms: [.macOS("27.0"), .iOS("27.0")],
    products: [
        .library(name: "ContentCollectionsLiquid", targets: ["ContentCollectionsLiquid"]),
    ],
    dependencies: [
        // The unreleased root package is referenced by path until it is published.
        .package(name: "Swift-Content-Collections", path: "../.."),
        .package(url: "https://github.com/ThorFuchs/Swift-Liquid.git", from: "2.0.0"),
        .package(url: "https://github.com/ThorFuchs/Swift-JSON.git", from: "1.10.0"),
    ],
    targets: [
        .target(name: "ContentCollectionsLiquid", dependencies: [
            .product(name: "ContentCollections", package: "Swift-Content-Collections"),
            .product(name: "Liquid", package: "Swift-Liquid"),
            .product(name: "JSON", package: "Swift-JSON"),
        ]),
        .testTarget(name: "ContentCollectionsLiquidTests", dependencies: [
            "ContentCollectionsLiquid",
            .product(name: "ContentCollections", package: "Swift-Content-Collections"),
            .product(name: "ContentCollectionsMarkdown", package: "Swift-Content-Collections"),
            .product(name: "ContentCollectionsYAML", package: "Swift-Content-Collections"),
            .product(name: "Liquid", package: "Swift-Liquid"),
            .product(name: "JSON", package: "Swift-JSON"),
        ]),
    ]
)
