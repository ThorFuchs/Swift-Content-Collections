// swift-tools-version: 6.4
// SPDX-License-Identifier: Apache-2.0
import PackageDescription

let package = Package(
    name: "Swift-Liquid-Vapor",
    platforms: [.macOS("26.2")],
    products: [
        .library(name: "LiquidVapor", targets: ["LiquidVapor"])
    ],
    dependencies: [
        // Reviewed, exact upstream commits. See Documentation/References/UPSTREAM_LOCK.json.
        .package(url: "https://github.com/ThorFuchs/Swift-Liquid.git",
                 revision: "fb81cf4ff01f1bf098ceb5fff65638b1271294e0"),
        .package(url: "https://github.com/vapor/vapor.git",
                 revision: "88754c79b3bb298e2ff2765b092691aae8c757b1")
    ],
    targets: [
        .target(name: "LiquidVapor", dependencies: [
            .product(name: "Liquid", package: "Swift-Liquid"),
            .product(name: "Vapor", package: "vapor")
        ]),
        .testTarget(name: "LiquidVaporTests", dependencies: [
            "LiquidVapor",
            .product(name: "Liquid", package: "Swift-Liquid"),
            .product(name: "Vapor", package: "vapor"),
            .product(name: "VaporTesting", package: "vapor")
        ], resources: [.copy("Fixtures")])
    ],
    swiftLanguageModes: [.v6]
)
