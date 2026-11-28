// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "Blog",
    platforms: [.macOS("27.0")],
    dependencies: [
        .package(name: "Swift-Content-Collections", path: "../.."),
        .package(name: "Swift-Content-Collections-Liquid", path: "../../Integrations/Swift-Content-Collections-Liquid"),
        .package(url: "https://github.com/ThorFuchs/Swift-Liquid.git", from: "2.0.0"),
    ],
    targets: [
        .executableTarget(name: "Blog", dependencies: [
            .product(name: "ContentCollections", package: "Swift-Content-Collections"),
            .product(name: "ContentCollectionsMarkdown", package: "Swift-Content-Collections"),
            .product(name: "ContentCollectionsYAML", package: "Swift-Content-Collections"),
            .product(name: "ContentCollectionsTOML", package: "Swift-Content-Collections"),
        ]),
        .executableTarget(name: "MaterializedArticles", dependencies: [
            .product(name: "ContentCollections", package: "Swift-Content-Collections"),
            .product(name: "ContentCollectionsMarkdown", package: "Swift-Content-Collections"),
            .product(name: "ContentCollectionsYAML", package: "Swift-Content-Collections"),
            .product(name: "ContentCollectionsTOML", package: "Swift-Content-Collections"),
            .product(name: "ContentCollectionsLiquid", package: "Swift-Content-Collections-Liquid"),
            .product(name: "Liquid", package: "Swift-Liquid"),
        ]),
        .executableTarget(name: "ResidentMarkdown", dependencies: [
            .product(name: "ContentCollections", package: "Swift-Content-Collections"),
            .product(name: "ContentCollectionsMarkdown", package: "Swift-Content-Collections"),
            .product(name: "ContentCollectionsYAML", package: "Swift-Content-Collections"),
            .product(name: "ContentCollectionsTOML", package: "Swift-Content-Collections"),
            .product(name: "ContentCollectionsLiquid", package: "Swift-Content-Collections-Liquid"),
            .product(name: "Liquid", package: "Swift-Liquid"),
        ]),
    ]
)
