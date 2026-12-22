// swift-tools-version: 6.4
import PackageDescription

// Scripts/Docs/results.sh copies this package, adds Sources/BookCatalog from the documented checkout's
// Examples/CoreOnly and replaces the path below with that checkout.
let package = Package(
    name: "CatalogStates",
    platforms: [.macOS(.v15)],
    dependencies: [
        .package(name: "Swift-Content-Collections", path: "../../..", traits: []),
    ],
    targets: [
        .target(name: "BookCatalog", dependencies: [
            .product(name: "ContentCollections", package: "Swift-Content-Collections"),
        ]),
        .executableTarget(name: "CatalogStates", dependencies: ["BookCatalog"]),
    ]
)
