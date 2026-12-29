// swift-tools-version: 6.4
import PackageDescription

// A reader for a text in several editions, on files. `Scripts/qualify-external-reader.sh` builds these sources outside
// the repository, against a release or a checkout.
let package = Package(
    name: "Reader",
    platforms: [.macOS(.v15), .iOS(.v18)],
    products: [
        .library(name: "EditionReader", targets: ["EditionReader"]),
        .library(name: "EditionPublication", targets: ["EditionPublication"]),
    ],
    dependencies: [
        .package(name: "Swift-Content-Collections", path: "../..", traits: []),
        .package(path: "../Publication"),
        .package(url: "https://github.com/ThorFuchs/Swift-JSON.git", from: "2.0.0"),
    ],
    targets: [
        // The client: typed passages over a snapshot. It needs nothing but the published library.
        .target(name: "EditionReader", dependencies: [
            .product(name: "ContentCollections", package: "Swift-Content-Collections"),
        ]),
        .executableTarget(name: "ReadFiles", dependencies: [
            "EditionReader", .product(name: "ContentCollections", package: "Swift-Content-Collections"),
        ]),
        // Activates only an export whose files are exactly the announced ones, and only what may be served.
        .target(name: "EditionPublication", dependencies: [
            "EditionReader",
            .product(name: "ContentCollections", package: "Swift-Content-Collections"),
            .product(name: "DirectoryCapture", package: "Publication"),
            .product(name: "PublicationControl", package: "Publication"),
            .product(name: "JSON", package: "Swift-JSON"),
        ]),
        // The producer: writes exports, the announcement and the permission. It shares no code with the client.
        .target(name: "EditionFixture"),
        .executableTarget(name: "Reader", dependencies: [
            "EditionReader", "EditionFixture",
            .product(name: "ContentCollections", package: "Swift-Content-Collections"),
        ]),
        .executableTarget(name: "PublishEditions", dependencies: [
            "EditionReader", "EditionPublication", "EditionFixture",
            .product(name: "ContentCollections", package: "Swift-Content-Collections"),
            .product(name: "PublicationControl", package: "Publication"),
        ]),
        .testTarget(name: "EditionReaderTests", dependencies: [
            "EditionReader", "EditionPublication", "EditionFixture",
            .product(name: "PublicationControl", package: "Publication"),
            .product(name: "ContentCollections", package: "Swift-Content-Collections"),
            .product(name: "DirectoryCapture", package: "Publication"),
        ]),
    ]
)
