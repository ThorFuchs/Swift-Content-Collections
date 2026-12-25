// swift-tools-version: 6.4
import PackageDescription

// Full-text search over the entries of a snapshot, with Swift-SQLite's `SQLiteSwiftSearch`.
// That product is newer than release 1.8.0, so this package pins a revision, like ../LiveReader. The library itself has
// no database dependency (ADR 0026).
let package = Package(
    name: "Search",
    platforms: [.macOS(.v15), .iOS(.v18)],
    products: [.library(name: "ContentSearch", targets: ["ContentSearch"])],
    dependencies: [
        .package(name: "Swift-Content-Collections", path: "../..", traits: []),
        .package(url: "https://github.com/ThorFuchs/Swift-JSON.git", from: "2.0.0"),
        .package(url: "https://github.com/ThorFuchs/Swift-SQLite.git", revision: "e88ab152ea86d2dde22b378f1377632dbb26f276"),
    ],
    targets: [
        .target(name: "ContentSearch", dependencies: [
            .product(name: "ContentCollections", package: "Swift-Content-Collections"),
            .product(name: "JSON", package: "Swift-JSON"),
            .product(name: "SQLiteSwift", package: "Swift-SQLite"),
            .product(name: "SQLiteSwiftSearch", package: "Swift-SQLite"),
        ]),
        .executableTarget(name: "SearchBlog", dependencies: [
            "ContentSearch",
            .product(name: "ContentCollections", package: "Swift-Content-Collections"),
            .product(name: "ContentCollectionsMarkdown", package: "Swift-Content-Collections"),
            .product(name: "ContentCollectionsTOML", package: "Swift-Content-Collections"),
            .product(name: "ContentCollectionsYAML", package: "Swift-Content-Collections"),
            .product(name: "SQLiteSwiftSearch", package: "Swift-SQLite"),
        ]),
        .testTarget(name: "ContentSearchTests", dependencies: [
            "ContentSearch",
            .product(name: "ContentCollections", package: "Swift-Content-Collections"),
            .product(name: "JSON", package: "Swift-JSON"),
            .product(name: "SQLiteSwift", package: "Swift-SQLite"),
            .product(name: "SQLiteSwiftSearch", package: "Swift-SQLite"),
        ]),
    ]
)
