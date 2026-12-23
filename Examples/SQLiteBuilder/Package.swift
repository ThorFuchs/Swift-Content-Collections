// swift-tools-version: 6.4
import PackageDescription

// The record queries of ../SQLite, written with the Swift-SQL builder instead of SQL text (ADR 0027).
// This is a separate graph, so ../SQLite and the root package never resolve Swift-SQL. Swift-SQL has no release yet
// and is pinned to a revision.
let package = Package(
    name: "SQLiteBuilder",
    platforms: [.macOS(.v15), .iOS(.v18)],
    products: [.library(name: "BuiltBlogRecords", targets: ["BuiltBlogRecords"])],
    dependencies: [
        .package(name: "Swift-Content-Collections", path: "../..", traits: []),
        .package(path: "../SQLite"),
        .package(url: "https://github.com/ThorFuchs/Swift-SQLite.git", from: "1.7.0"),
        .package(url: "https://github.com/ThorFuchs/Swift-SQL.git",
                 revision: "d09b2e072ed847e30fa23afa13f1a18ad591d1f3", traits: ["SQLiteAdapter"]),
    ],
    targets: [
        .target(name: "BuiltBlogRecords", dependencies: [
            .product(name: "BlogRecords", package: "SQLite"),
            .product(name: "SQLiteContent", package: "SQLite"),
            .product(name: "SQL", package: "Swift-SQL"),
            .product(name: "SQLSQLiteAdapter", package: "Swift-SQL"),
        ]),
        .executableTarget(name: "BuiltRecords", dependencies: [
            "BuiltBlogRecords",
            .product(name: "BlogRecords", package: "SQLite"),
            .product(name: "ContentDatabase", package: "SQLite"),
            .product(name: "SQLiteContent", package: "SQLite"),
            .product(name: "ContentCollections", package: "Swift-Content-Collections"),
        ]),
        .testTarget(name: "BuiltBlogRecordsTests", dependencies: [
            "BuiltBlogRecords",
            .product(name: "BlogRecords", package: "SQLite"),
            .product(name: "ContentDatabase", package: "SQLite"),
            .product(name: "SQLiteContent", package: "SQLite"),
            .product(name: "ContentCollections", package: "Swift-Content-Collections"),
            .product(name: "SQLiteSwift", package: "Swift-SQLite"),
            .product(name: "SQLSQLiteAdapter", package: "Swift-SQL"),
        ]),
    ]
)
