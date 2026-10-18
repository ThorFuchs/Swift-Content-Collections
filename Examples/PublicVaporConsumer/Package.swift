// swift-tools-version: 6.4
import PackageDescription
import Foundation
let root = ProcessInfo.processInfo.environment["SCC_ROOT_CHECKOUT"] ?? "../.."
let adapter = ProcessInfo.processInfo.environment["SCC_ADAPTER_CHECKOUT"] ?? "../../Integrations/Swift-Content-Collections-Liquid"
let package = Package(name: "PublicVaporConsumer", platforms: [.macOS("27.0")], dependencies: [.package(url: "https://github.com/ThorFuchs/Swift-JSON.git", revision: "1a0306d076a08c8c43281f91412a11cd744ff3f6"), .package(name: "Swift-Content-Collections", path: root), .package(name: "Swift-Content-Collections-Liquid", path: adapter), .package(url: "https://github.com/ThorFuchs/Swift-Liquid-Vapor.git", revision: "2bdfb66df1884d36050aedf62b06209983d43436")], targets: [.executableTarget(name: "PublicVaporConsumer", dependencies: [.product(name: "JSON", package: "Swift-JSON"), .product(name: "ContentCollectionsCore", package: "Swift-Content-Collections"), .product(name: "ContentCollectionsLiquid", package: "Swift-Content-Collections-Liquid"), .product(name: "LiquidVapor", package: "Swift-Liquid-Vapor")])], swiftLanguageModes: [.v6])
