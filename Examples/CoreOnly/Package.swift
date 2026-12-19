// swift-tools-version: 6.4
import PackageDescription

// A consumer that only loads content. `traits: []` turns off the Liquid adapter and the CLI,
// so neither Swift-Liquid nor swift-argument-parser is resolved (ADR 0021).
let package = Package(
    name: "CoreOnly",
    platforms: [.macOS(.v15)],
    dependencies: [
        .package(name: "Swift-Content-Collections", path: "../..", traits: []),
    ],
    targets: [
        .executableTarget(name: "CoreOnly", dependencies: [
            .product(name: "ContentCollections", package: "Swift-Content-Collections"),
        ]),
    ]
)
