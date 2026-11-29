// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "Website",
    platforms: [.macOS("27.0")],
    dependencies: [
        .package(name: "Swift-Content-Collections", path: "../.."),
        .package(name: "Swift-Content-Collections-Liquid", path: "../../Integrations/Swift-Content-Collections-Liquid"),
        .package(url: "https://github.com/ThorFuchs/Swift-Liquid.git", from: "2.0.0"),
        .package(url: "https://github.com/vapor/vapor.git", from: "4.115.0"),
    ],
    targets: [
        .executableTarget(name: "Website", dependencies: [
            .product(name: "ContentCollections", package: "Swift-Content-Collections"),
            .product(name: "ContentCollectionsMarkdown", package: "Swift-Content-Collections"),
            .product(name: "ContentCollectionsYAML", package: "Swift-Content-Collections"),
            .product(name: "ContentCollectionsTOML", package: "Swift-Content-Collections"),
            .product(name: "ContentCollectionsLiquid", package: "Swift-Content-Collections-Liquid"),
            .product(name: "Liquid", package: "Swift-Liquid"),
            .product(name: "Vapor", package: "vapor"),
        ]),
        .testTarget(name: "WebsiteTests", dependencies: [
            "Website",
            .product(name: "ContentCollections", package: "Swift-Content-Collections"),
            .product(name: "ContentCollectionsLiquid", package: "Swift-Content-Collections-Liquid"),
            .product(name: "Liquid", package: "Swift-Liquid"),
        ]),
    ]
)
