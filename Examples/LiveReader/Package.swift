// swift-tools-version: 6.4
import PackageDescription

// An experiment: ../Reader kept current by the commit notifications of Swift-SQLite's model store.
// `SQLiteModelStore.projection` is newer than release 1.7.0, so this package pins a revision. Nothing else in the
// repository does; the other SQLite examples stay on the release.
let package = Package(
    name: "LiveReader",
    platforms: [.macOS(.v15), .iOS(.v18)],
    products: [
        .library(name: "LiveRefresh", targets: ["LiveRefresh"]),
        .library(name: "LiveEditions", targets: ["LiveEditions"]),
    ],
    dependencies: [
        .package(name: "Swift-Content-Collections", path: "../..", traits: []),
        .package(path: "../Publication"),
        .package(path: "../Reader"),
        .package(path: "../SQLite"),
        .package(url: "https://github.com/ThorFuchs/Swift-SQLite.git", revision: "88fdcc7f1a3167ed36d3918547cec30abb379a89"),
    ],
    targets: [
        // When to refresh. It knows neither databases nor content.
        .target(name: "LiveRefresh"),
        // The writing application with a model store, and the revision that readers follow.
        .target(name: "LiveEditions", dependencies: [
            "LiveRefresh",
            .product(name: "EditionFixture", package: "Reader"),
            .product(name: "EditionPublication", package: "Reader"),
            .product(name: "PublicationControl", package: "Publication"),
            .product(name: "SQLiteContent", package: "SQLite"),
            .product(name: "SQLiteSwift", package: "Swift-SQLite"),
            .product(name: "SQLiteSwiftModels", package: "Swift-SQLite"),
        ]),
        .executableTarget(name: "FollowEditions", dependencies: [
            "LiveEditions", "LiveRefresh",
            .product(name: "EditionFixture", package: "Reader"),
            .product(name: "EditionPublication", package: "Reader"),
            .product(name: "PublicationControl", package: "Publication"),
        ]),
        .testTarget(name: "LiveReaderTests", dependencies: [
            "LiveEditions", "LiveRefresh",
            .product(name: "ContentCollections", package: "Swift-Content-Collections"),
            .product(name: "EditionFixture", package: "Reader"),
            .product(name: "EditionPublication", package: "Reader"),
            .product(name: "PublicationControl", package: "Publication"),
            .product(name: "SQLiteSwift", package: "Swift-SQLite"),
            .product(name: "SQLiteSwiftModels", package: "Swift-SQLite"),
        ]),
    ]
)
