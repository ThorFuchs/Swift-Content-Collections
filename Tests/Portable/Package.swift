// swift-tools-version: 6.4
import PackageDescription
let package = Package(name: "ContentCorePortableChecks", platforms: [.macOS("27.0"), .iOS("27.0")], dependencies: [.package(url: "https://github.com/ThorFuchs/Swift-JSON.git", exact: "1.9.0"), .package(name: "Swift-Content-Collections", path: "../..")], targets: [.testTarget(name: "ContentCorePortableChecks", dependencies: [.product(name: "JSON", package: "Swift-JSON"), .product(name: "ContentCollectionsCore", package: "Swift-Content-Collections")])], swiftLanguageModes: [.v6])
