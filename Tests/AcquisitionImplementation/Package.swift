// swift-tools-version: 6.4
import PackageDescription
let package = Package(name: "ContentAcquisitionImplementationChecks", platforms: [.macOS("27.0"), .iOS("27.0")], dependencies: [.package(name: "Swift-Content-Collections", path: "../..")], targets: [.testTarget(name: "ContentAcquisitionImplementationChecks", dependencies: [.product(name: "ContentCollectionsAcquisition", package: "Swift-Content-Collections"), .product(name: "ContentCollectionsCore", package: "Swift-Content-Collections")])], swiftLanguageModes: [.v6])
