// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "Basics",
    platforms: [.macOS(.v15)],
    dependencies: [
        .package(name: "Swift-Content-Collections", path: "../.."),
        .package(url: "https://github.com/ThorFuchs/Swift-JSON.git", from: "1.13.0"),
        .package(url: "https://github.com/ThorFuchs/Swift-Liquid.git", revision: "f42baf46a1bb1cef3458e7834a1b065e36799698"), // Swift-Liquid 4.0 candidate; switch to from: "4.0.0" at release
    ],
    targets: [
        .executableTarget(name: "Basics", dependencies: [
            .product(name: "ContentCollections", package: "Swift-Content-Collections"),
        ]),
        .executableTarget(name: "IDLookup", dependencies: [
            .product(name: "ContentCollections", package: "Swift-Content-Collections"),
        ]),
        .executableTarget(name: "SourceRevisions", dependencies: [
            .product(name: "ContentCollections", package: "Swift-Content-Collections"),
        ]),
        .executableTarget(name: "TabSeparated", dependencies: [
            .product(name: "ContentCollections", package: "Swift-Content-Collections"),
            .product(name: "ContentCollectionsCSV", package: "Swift-Content-Collections"),
            .product(name: "JSON", package: "Swift-JSON"),
        ]),
        .executableTarget(name: "ResidentLiquid", dependencies: [
            .product(name: "ContentCollections", package: "Swift-Content-Collections"),
            .product(name: "ContentCollectionsLiquid", package: "Swift-Content-Collections"),
            .product(name: "Liquid", package: "Swift-Liquid"),
        ]),
    ]
)
