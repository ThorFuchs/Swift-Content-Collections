// swift-tools-version: 6.4
import PackageDescription

// A reader for a text in several editions, on files or on SQLite. Its tables have nothing in common with ../SQLite;
// the bounded capture is the same code. `Scripts/qualify-external-reader.sh` builds these sources outside the
// repository, against a release or a checkout.
let package = Package(
    name: "Reader",
    platforms: [.macOS(.v15), .iOS(.v18)],
    products: [
        .library(name: "EditionReader", targets: ["EditionReader"]),
        .library(name: "EditionRecords", targets: ["EditionRecords"]),
        .library(name: "EditionPublication", targets: ["EditionPublication"]),
        .library(name: "EditionFixture", targets: ["EditionFixture"]),
    ],
    dependencies: [
        .package(name: "Swift-Content-Collections", path: "../..", traits: []),
        .package(path: "../Publication"),
        .package(path: "../SQLite"),
        .package(url: "https://github.com/ThorFuchs/Swift-JSON.git", from: "2.0.0"),
        .package(url: "https://github.com/ThorFuchs/Swift-SQLite.git", from: "1.7.0"),
    ],
    targets: [
        // The client: typed passages over a snapshot. It needs nothing but the published library.
        .target(name: "EditionReader", dependencies: [
            .product(name: "ContentCollections", package: "Swift-Content-Collections"),
        ]),
        .executableTarget(name: "ReadFiles", dependencies: [
            "EditionReader", .product(name: "ContentCollections", package: "Swift-Content-Collections"),
        ]),
        // The queries that read the same records from tables, with the capture of ../SQLite.
        .target(name: "EditionRecords", dependencies: [
            .product(name: "ContentCollections", package: "Swift-Content-Collections"),
            .product(name: "SQLiteContent", package: "SQLite"),
        ]),
        // Binds a file export and a database release to one publication before anything is activated.
        .target(name: "EditionPublication", dependencies: [
            "EditionReader", "EditionRecords",
            .product(name: "ContentCollections", package: "Swift-Content-Collections"),
            .product(name: "DirectoryCapture", package: "Publication"),
            .product(name: "PublicationControl", package: "Publication"),
            .product(name: "SQLiteContent", package: "SQLite"),
            .product(name: "JSON", package: "Swift-JSON"),
        ]),
        // The producer: writes the tables. It shares no code with the client.
        .target(name: "EditionFixture", dependencies: [
            .product(name: "SQLiteSwift", package: "Swift-SQLite"),
        ]),
        .executableTarget(name: "Reader", dependencies: [
            "EditionReader", "EditionRecords", "EditionFixture",
            .product(name: "ContentCollections", package: "Swift-Content-Collections"),
            .product(name: "DirectoryCapture", package: "Publication"),
        ]),
        .executableTarget(name: "PublishEditions", dependencies: [
            "EditionReader", "EditionPublication", "EditionFixture",
            .product(name: "ContentCollections", package: "Swift-Content-Collections"),
            .product(name: "PublicationControl", package: "Publication"),
        ]),
        .testTarget(name: "EditionReaderTests", dependencies: [
            "EditionReader", "EditionRecords", "EditionPublication", "EditionFixture",
            .product(name: "PublicationControl", package: "Publication"),
            .product(name: "ContentCollections", package: "Swift-Content-Collections"),
            .product(name: "DirectoryCapture", package: "Publication"),
            .product(name: "SQLiteContent", package: "SQLite"),
        ]),
    ]
)
