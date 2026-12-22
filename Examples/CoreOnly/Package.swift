// swift-tools-version: 6.4
import PackageDescription

// A consumer that only loads content. `traits: []` turns off the Liquid adapter and the CLI,
// so neither Swift-Liquid nor swift-argument-parser is resolved (ADR 0021).
let package = Package(
    name: "CoreOnly",
    platforms: [.macOS(.v15), .iOS(.v18)],
    // Used by Examples/SQLite, which runs the same client on a database.
    products: [.library(name: "BookCatalog", targets: ["BookCatalog"])],
    dependencies: [
        .package(name: "Swift-Content-Collections", path: "../..", traits: []),
    ],
    targets: [
        .executableTarget(name: "CoreOnly", dependencies: [
            .product(name: "ContentCollections", package: "Swift-Content-Collections"),
        ]),
        // A native catalog client: typed models over one immutable snapshot, no template engine.
        .target(name: "BookCatalog", dependencies: [
            .product(name: "ContentCollections", package: "Swift-Content-Collections"),
        ]),
        .executableTarget(name: "Catalog", dependencies: ["BookCatalog"]),
        .testTarget(name: "BookCatalogTests", dependencies: [
            "BookCatalog",
            .product(name: "ContentCollections", package: "Swift-Content-Collections"),
        ]),
    ]
)
