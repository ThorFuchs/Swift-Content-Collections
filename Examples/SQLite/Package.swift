// swift-tools-version: 6.4
import PackageDescription

// Content captured from a SQLite database, as host code over the ContentCollections core (ADR 0026).
// The root package has no database dependency. Swift-SQLite is used with its default traits: its `SwiftJSON` trait
// stays off, so Content Collections alone decides the Swift-JSON version.
let package = Package(
    name: "SQLite",
    platforms: [.macOS(.v15), .iOS(.v18)],
    products: [
        .library(name: "SQLiteContent", targets: ["SQLiteContent"]),
        .library(name: "ContentDatabase", targets: ["ContentDatabase"]),
        .library(name: "BlogRecords", targets: ["BlogRecords"]),
    ],
    dependencies: [
        .package(name: "Swift-Content-Collections", path: "../..", traits: []),
        .package(path: "../Publication"),
        .package(url: "https://github.com/ThorFuchs/Swift-JSON.git", from: "2.0.0"),
        .package(url: "https://github.com/ThorFuchs/Swift-SQLite.git", from: "1.7.0"),
    ],
    targets: [
        // The capture. It reads a database somebody else owns and never writes.
        .target(name: "SQLiteContent", dependencies: [
            .product(name: "ContentCollections", package: "Swift-Content-Collections"),
            .product(name: "JSON", package: "Swift-JSON"),
            .product(name: "SQLiteSwift", package: "Swift-SQLite"),
        ]),
        // The producer side: a small content database for the examples and tests.
        .target(name: "ContentDatabase", dependencies: [
            .product(name: "SQLiteSwift", package: "Swift-SQLite"),
        ]),
        // The queries and resources of a blog that keeps its records in tables.
        .target(name: "BlogRecords", dependencies: [
            "SQLiteContent",
            .product(name: "ContentCollections", package: "Swift-Content-Collections"),
            .product(name: "SQLiteSwift", package: "Swift-SQLite"),
        ]),
        .executableTarget(name: "DatabaseBlog", dependencies: [
            "SQLiteContent", "ContentDatabase",
            .product(name: "EditorialFixture", package: "Publication"),
            .product(name: "ContentCollections", package: "Swift-Content-Collections"),
        ]),
        .executableTarget(name: "DatabaseRecords", dependencies: [
            "SQLiteContent", "ContentDatabase", "BlogRecords",
            .product(name: "BlogPublication", package: "Publication"),
            .product(name: "ContentCollections", package: "Swift-Content-Collections"),
            .product(name: "SQLiteSwift", package: "Swift-SQLite"),
        ]),
        .testTarget(name: "SQLiteContentTests", dependencies: [
            "SQLiteContent", "ContentDatabase", "BlogRecords",
            .product(name: "ContentCollectionsCSV", package: "Swift-Content-Collections"),
            .product(name: "JSON", package: "Swift-JSON"),
            .product(name: "BlogPublication", package: "Publication"),
            .product(name: "EditorialFixture", package: "Publication"),
            .product(name: "ContentCollections", package: "Swift-Content-Collections"),
            .product(name: "SQLiteSwift", package: "Swift-SQLite"),
        ]),
    ]
)
