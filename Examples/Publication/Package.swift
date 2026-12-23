// swift-tools-version: 6.4
import PackageDescription

// One public read model for a blog, as host code over the ContentCollections core.
// The library targets need no template engine: `traits: []` leaves Swift-Liquid out of this graph.
let package = Package(
    name: "Publication",
    platforms: [.macOS(.v15), .iOS(.v18)],
    products: [
        .library(name: "DirectoryCapture", targets: ["DirectoryCapture"]),
        .library(name: "PublicationControl", targets: ["PublicationControl"]),
        .library(name: "BlogPublication", targets: ["BlogPublication"]),
        .library(name: "EditorialFixture", targets: ["EditorialFixture"]),
    ],
    dependencies: [
        .package(name: "Swift-Content-Collections", path: "../..", traits: []),
        .package(url: "https://github.com/ThorFuchs/Swift-JSON.git", from: "2.0.0"),
    ],
    targets: [
        // Copies a directory into memory before a load. It knows nothing about the blog.
        .target(name: "DirectoryCapture", dependencies: [
            .product(name: "ContentCollections", package: "Swift-Content-Collections"),
        ]),
        // What a refresh may replace, keep or drop. It knows neither files nor records.
        .target(name: "PublicationControl"),
        .target(name: "BlogPublication", dependencies: [
            "PublicationControl",
            .product(name: "ContentCollections", package: "Swift-Content-Collections"),
            .product(name: "JSON", package: "Swift-JSON"),
        ]),
        // Synthetic editorial content with a draft, a withdrawal and private fields; used by the example and by tests.
        .target(name: "EditorialFixture", dependencies: [
            "BlogPublication", "DirectoryCapture",
            .product(name: "ContentCollections", package: "Swift-Content-Collections"),
            .product(name: "ContentCollectionsMarkdown", package: "Swift-Content-Collections"),
            .product(name: "ContentCollectionsTOML", package: "Swift-Content-Collections"),
            .product(name: "ContentCollectionsYAML", package: "Swift-Content-Collections"),
        ]),
        .executableTarget(name: "PublicBlog", dependencies: ["BlogPublication", "EditorialFixture", "PublicationControl"]),
        .testTarget(name: "BlogPublicationTests", dependencies: [
            "BlogPublication", "EditorialFixture", "PublicationControl",
            .product(name: "ContentCollections", package: "Swift-Content-Collections"),
            .product(name: "JSON", package: "Swift-JSON"),
        ]),
    ]
)
