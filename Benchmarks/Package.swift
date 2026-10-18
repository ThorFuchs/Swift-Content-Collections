// swift-tools-version: 6.4
import PackageDescription
import Foundation
let root = ProcessInfo.processInfo.environment["SCC_ROOT_CHECKOUT"] ?? ".."
let package = Package(name: "ContentCollectionsBenchmarks", platforms: [.macOS("27.0"), .iOS("27.0")], products: [.executable(name: "ContentCollectionsBenchmarks", targets: ["ContentCollectionsBenchmarks"])], dependencies: [.package(name: "Swift-Content-Collections", path: root)], targets: [.executableTarget(name: "ContentCollectionsBenchmarks", dependencies: [.product(name: "ContentCollectionsCore", package: "Swift-Content-Collections"), .product(name: "ContentCollectionsStorage", package: "Swift-Content-Collections"), .product(name: "ContentCollections", package: "Swift-Content-Collections")])], swiftLanguageModes: [.v6])
