// swift-tools-version: 6.4
import PackageDescription

// Independent public upstream qualification; not a Content product or S04 implementation.
let package = Package(
    name: "ContentJSONTransformCandidateChecks",
    platforms: [.macOS("27.0"), .iOS("27.0")],
    dependencies: [.package(url: "https://github.com/ThorFuchs/Swift-JSON.git", exact: "1.9.0")],
    targets: [.testTarget(name: "JSONTransformCandidateChecks", dependencies: [
        .product(name: "JSON", package: "Swift-JSON"),
        .product(name: "JSONTransform", package: "Swift-JSON")
    ])],
    swiftLanguageModes: [.v6]
)
