// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "Blog",
    platforms: [.macOS(.v15)],
    dependencies: [
        .package(name: "Swift-Content-Collections", path: "../.."),
        .package(url: "https://github.com/ThorFuchs/Swift-Liquid.git", from: "4.0.2"),
    ],
    targets: [
        .executableTarget(name: "Blog", dependencies: [
            .product(name: "ContentCollections", package: "Swift-Content-Collections"),
            .product(name: "ContentCollectionsMarkdown", package: "Swift-Content-Collections"),
            .product(name: "ContentCollectionsYAML", package: "Swift-Content-Collections"),
            .product(name: "ContentCollectionsTOML", package: "Swift-Content-Collections"),
        ]),
        // The typed model and the Liquid rendering of a prepared article.
        .target(name: "PreparedArticle", dependencies: [
            .product(name: "ContentCollections", package: "Swift-Content-Collections"),
            .product(name: "ContentCollectionsMarkdown", package: "Swift-Content-Collections"),
            .product(name: "ContentCollectionsYAML", package: "Swift-Content-Collections"),
            .product(name: "ContentCollectionsTOML", package: "Swift-Content-Collections"),
            .product(name: "ContentCollectionsLiquid", package: "Swift-Content-Collections"),
            .product(name: "Liquid", package: "Swift-Liquid"),
        ]),
        .executableTarget(name: "MaterializedArticles", dependencies: [
            "PreparedArticle", .product(name: "ContentCollections", package: "Swift-Content-Collections"),
        ]),
        .executableTarget(name: "PreparedArticles", dependencies: [
            "PreparedArticle", .product(name: "ContentCollections", package: "Swift-Content-Collections"),
        ]),
        .testTarget(name: "PreparedArticleTests", dependencies: [
            "PreparedArticle", .product(name: "ContentCollections", package: "Swift-Content-Collections"),
        ]),
        .executableTarget(name: "ResidentMarkdown", dependencies: [
            .product(name: "ContentCollections", package: "Swift-Content-Collections"),
            .product(name: "ContentCollectionsMarkdown", package: "Swift-Content-Collections"),
            .product(name: "ContentCollectionsYAML", package: "Swift-Content-Collections"),
            .product(name: "ContentCollectionsTOML", package: "Swift-Content-Collections"),
            .product(name: "ContentCollectionsLiquid", package: "Swift-Content-Collections"),
            .product(name: "Liquid", package: "Swift-Liquid"),
        ]),
    ]
)
