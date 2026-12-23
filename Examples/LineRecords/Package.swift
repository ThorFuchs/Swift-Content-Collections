// swift-tools-version: 6.4
import PackageDescription

// Records with one JSON object per line (NDJSON, JSON Lines), as a format of the host. The library has no such format.
let package = Package(
    name: "LineRecords",
    platforms: [.macOS(.v15), .iOS(.v18)],
    products: [.library(name: "LineRecords", targets: ["LineRecords"])],
    dependencies: [
        .package(name: "Swift-Content-Collections", path: "../..", traits: []),
        .package(url: "https://github.com/ThorFuchs/Swift-JSON.git", from: "2.0.0"),
    ],
    targets: [
        .target(name: "LineRecords", dependencies: [
            .product(name: "ContentCollections", package: "Swift-Content-Collections"),
            .product(name: "JSON", package: "Swift-JSON"),
        ]),
        .executableTarget(name: "ReadLines", dependencies: [
            "LineRecords", .product(name: "ContentCollections", package: "Swift-Content-Collections"),
        ]),
        .testTarget(name: "LineRecordsTests", dependencies: [
            "LineRecords",
            .product(name: "ContentCollections", package: "Swift-Content-Collections"),
            .product(name: "JSON", package: "Swift-JSON"),
            // Only to compare with Swift-JSON's own reader, which is asynchronous.
            .product(name: "JSONStreaming", package: "Swift-JSON"),
        ]),
    ]
)
