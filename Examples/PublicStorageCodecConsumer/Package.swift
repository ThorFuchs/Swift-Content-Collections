// swift-tools-version: 6.4
import PackageDescription
import Foundation
let root = ProcessInfo.processInfo.environment["SCC_ROOT_CHECKOUT"] ?? "../.."
let package = Package(name: "PublicStorageCodecConsumer", platforms: [.macOS("27.0"), .iOS("27.0")], products: [.executable(name: "PublicStorageCodecConsumer", targets: ["PublicStorageCodecConsumer"])], dependencies: [.package(url: "https://github.com/ThorFuchs/Swift-JSON.git", revision: "1a0306d076a08c8c43281f91412a11cd744ff3f6"), .package(name: "Swift-Content-Collections", path: root)], targets: [.executableTarget(name: "PublicStorageCodecConsumer", dependencies: [.product(name: "JSON", package: "Swift-JSON"), .product(name: "ContentCollectionsCore", package: "Swift-Content-Collections"), .product(name: "ContentCollectionsStorage", package: "Swift-Content-Collections")])], swiftLanguageModes: [.v6])
