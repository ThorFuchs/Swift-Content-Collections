// swift-tools-version: 6.4
import Foundation
import PackageDescription

guard let contentRoot = ProcessInfo.processInfo.environment["SCC_ROOT_CHECKOUT"], !contentRoot.isEmpty else {
    fatalError("SCC_ROOT_CHECKOUT must name the independently staged Content checkout")
}

let package = Package(
    name: "JSONVaporGraphCompatibility",
    platforms: [.macOS("27.0")],
    products: [.executable(name: "JSONVaporGraphCompatibility", targets: ["JSONVaporGraphCompatibility"])],
    dependencies: [
        .package(name: "Swift-Content-Collections", path: contentRoot),
        .package(url: "https://github.com/ThorFuchs/Swift-JSON.git", exact: "1.9.0"),
        .package(url: "https://github.com/ThorFuchs/Swift-JSON-Vapor.git", revision: "bb56fa8a8fddd0ad7bea8dd665f1145bc4c39c7b"),
    ],
    targets: [.executableTarget(name: "JSONVaporGraphCompatibility", dependencies: [
        .product(name: "ContentCollectionsCore", package: "Swift-Content-Collections"),
        .product(name: "ContentCollectionsAcquisition", package: "Swift-Content-Collections"),
        .product(name: "ContentCollectionsFormats", package: "Swift-Content-Collections"),
        .product(name: "JSON", package: "Swift-JSON"),
        .product(name: "JSONVapor", package: "Swift-JSON-Vapor"),
    ])],
    swiftLanguageModes: [.v6]
)
