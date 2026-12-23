// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "Website",
    platforms: [.macOS(.v15)],
    dependencies: [
        .package(name: "Swift-Content-Collections", path: "../.."),
        .package(name: "Publication", path: "../Publication"),
        .package(name: "SQLite", path: "../SQLite"),
        .package(url: "https://github.com/ThorFuchs/Swift-Liquid.git", from: "4.0.2"),
        .package(url: "https://github.com/vapor/vapor.git", from: "4.115.0"),
    ],
    targets: [
        .executableTarget(name: "Website", dependencies: [
            .product(name: "BlogPublication", package: "Publication"),
            .product(name: "DirectoryCapture", package: "Publication"),
            .product(name: "PublicationControl", package: "Publication"),
            .product(name: "BlogImport", package: "SQLite"),
            .product(name: "SQLiteContent", package: "SQLite"),
            .product(name: "ContentCollections", package: "Swift-Content-Collections"),
            .product(name: "ContentCollectionsMarkdown", package: "Swift-Content-Collections"),
            .product(name: "ContentCollectionsYAML", package: "Swift-Content-Collections"),
            .product(name: "ContentCollectionsTOML", package: "Swift-Content-Collections"),
            .product(name: "ContentCollectionsLiquid", package: "Swift-Content-Collections"),
            .product(name: "Liquid", package: "Swift-Liquid"),
            .product(name: "Vapor", package: "vapor"),
        ]),
        .testTarget(name: "WebsiteTests", dependencies: [
            "Website",
            .product(name: "BlogPublication", package: "Publication"),
            .product(name: "DirectoryCapture", package: "Publication"),
            .product(name: "PublicationControl", package: "Publication"),
            .product(name: "EditorialFixture", package: "Publication"),
            .product(name: "BlogImport", package: "SQLite"),
            .product(name: "ContentDatabase", package: "SQLite"),
            .product(name: "ContentCollections", package: "Swift-Content-Collections"),
            .product(name: "ContentCollectionsLiquid", package: "Swift-Content-Collections"),
            .product(name: "Liquid", package: "Swift-Liquid"),
        ]),
    ]
)
