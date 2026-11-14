// swift-tools-version: 6.4
import Foundation
import PackageDescription

guard let root = ProcessInfo.processInfo.environment["SCC_ROOT_CHECKOUT"], !root.isEmpty else {
    fatalError("SCC_ROOT_CHECKOUT must name the clean staged Content checkout")
}

let package = Package(
    name: "SourceHeaderPublicConsumer",
    platforms: [.macOS("27.0")],
    products: [.executable(name:"SourceHeaderPublicConsumer",targets:["SourceHeaderPublicConsumer"])],
    dependencies: [.package(name:"Swift-Content-Collections",path:root)],
    targets: [.executableTarget(name:"SourceHeaderPublicConsumer",dependencies:[
        .product(name:"ContentCollectionsAcquisition",package:"Swift-Content-Collections"),
        .product(name:"ContentCollectionsFormats",package:"Swift-Content-Collections"),
    ])],
    swiftLanguageModes: [.v6]
)
