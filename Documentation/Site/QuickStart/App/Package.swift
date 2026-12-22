// swift-tools-version: 6.4
import PackageDescription

// The quick start of the documentation site for a target that only loads content.
// `traits: []` resolves neither Swift-Liquid nor swift-argument-parser (ADR 0021).
// The site build replaces the path with the documented checkout and runs the program.
let package = Package(
    name: "QuickStart",
    platforms: [.macOS(.v15)],
    dependencies: [
        .package(name: "Swift-Content-Collections", path: "../../../..", traits: []),
    ],
    targets: [
        .executableTarget(name: "QuickStart", dependencies: [
            .product(name: "ContentCollections", package: "Swift-Content-Collections"),
        ]),
    ]
)
