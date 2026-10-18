// swift-tools-version: 6.4
import PackageDescription
let package = Package(name: "ContentCorePortableChecks", platforms: [.macOS("27.0"), .iOS("27.0")], dependencies: [.package(url: "https://github.com/ThorFuchs/Swift-JSON.git", revision: "1a0306d076a08c8c43281f91412a11cd744ff3f6"), .package(name: "Swift-Content-Collections", path: "../..")], targets: [.testTarget(name: "ContentCorePortableChecks", dependencies: [.product(name: "JSON", package: "Swift-JSON"), .product(name: "ContentCollectionsCore", package: "Swift-Content-Collections")])], swiftLanguageModes: [.v6])
