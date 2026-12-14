// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "Website",
    platforms: [.macOS(.v15)],
    dependencies: [
        .package(name: "Swift-Content-Collections", path: "../.."),
        .package(url: "https://github.com/ThorFuchs/Swift-Liquid.git", revision: "f42baf46a1bb1cef3458e7834a1b065e36799698"), // Swift-Liquid 4.0 candidate; switch to from: "4.0.0" at release
        .package(url: "https://github.com/vapor/vapor.git", from: "4.115.0"),
    ],
    targets: [
        .executableTarget(name: "Website", dependencies: [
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
            .product(name: "ContentCollections", package: "Swift-Content-Collections"),
            .product(name: "ContentCollectionsLiquid", package: "Swift-Content-Collections"),
            .product(name: "Liquid", package: "Swift-Liquid"),
        ]),
    ]
)
