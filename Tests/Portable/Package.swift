// swift-tools-version: 6.4
import PackageDescription
let package = Package(name: "ContentCorePortableChecks", platforms: [.macOS("27.0"), .iOS("27.0")], dependencies: [.package(name: "Swift-Content-Collections", path: "../..")], targets: [.testTarget(name: "ContentCorePortableChecks", dependencies: [.product(name: "ContentCollectionsCore", package: "Swift-Content-Collections")])], swiftLanguageModes: [.v6])
