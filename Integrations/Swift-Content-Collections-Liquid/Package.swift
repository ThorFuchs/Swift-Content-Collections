// swift-tools-version: 6.4
import PackageDescription
import Foundation
let root = ProcessInfo.processInfo.environment["SCC_ROOT_CHECKOUT"] ?? "../.."
let package = Package(name: "Swift-Content-Collections-Liquid", platforms: [.macOS("27.0"), .iOS("27.0")], products: [.library(name: "ContentCollectionsLiquid", targets: ["ContentCollectionsLiquid"])], dependencies: [.package(url: "https://github.com/ThorFuchs/Swift-JSON.git", revision: "1a0306d076a08c8c43281f91412a11cd744ff3f6"), .package(name: "Swift-Content-Collections", path: root), .package(url: "https://github.com/ThorFuchs/Swift-Liquid.git", revision: "80fc06cfe3ab4bda764c088df489b14d3a7882a7")], targets: [.target(name: "ContentCollectionsLiquid", dependencies: [.product(name: "JSON", package: "Swift-JSON"), .product(name: "ContentCollectionsCore", package: "Swift-Content-Collections"), .product(name: "Liquid", package: "Swift-Liquid")])], swiftLanguageModes: [.v6])
