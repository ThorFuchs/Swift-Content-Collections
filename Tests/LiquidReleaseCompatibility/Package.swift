// swift-tools-version: 6.4
import PackageDescription

// Public upstream witness only. It issues no Content exposure or host authority.
let package = Package(
    name: "ContentLiquidReleaseCompatibility",
    platforms: [.macOS("27.0"), .iOS("27.0")],
    dependencies: [.package(url: "https://github.com/ThorFuchs/Swift-Liquid.git", exact: "2.0.0")],
    targets: [.testTarget(name: "LiquidReleaseChecks", dependencies: [.product(name: "Liquid", package: "Swift-Liquid")])],
    swiftLanguageModes: [.v6]
)
