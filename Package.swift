// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "Swift-Content-Collections",
    // Floors follow Swift-JSON 1.9, which declares macOS 27 / iOS 27.
    platforms: [.macOS("27.0"), .iOS("27.0")],
    products: [
        .library(name: "ContentCollections", targets: ["ContentCollections"]),
    ],
    dependencies: [
        .package(url: "https://github.com/ThorFuchs/Swift-JSON.git", exact: "1.9.0"),
        .package(url: "https://github.com/apple/swift-crypto.git", "4.0.0"..<"6.0.0"),
    ],
    targets: [
        .target(
            name: "ContentCollections",
            dependencies: [
                .product(name: "JSON", package: "Swift-JSON"),
                .product(name: "JSONSchema", package: "Swift-JSON"),
                .product(name: "Crypto", package: "swift-crypto"),
            ]
        ),
        .testTarget(
            name: "ContentCollectionsTests",
            dependencies: [
                "ContentCollections",
                .product(name: "JSON", package: "Swift-JSON"),
            ]
        ),
    ]
)
