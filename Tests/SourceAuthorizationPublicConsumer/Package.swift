// swift-tools-version: 6.4
import Foundation
import PackageDescription

guard let root = ProcessInfo.processInfo.environment["SCC_ROOT_CHECKOUT"], !root.isEmpty else {
    fatalError("SCC_ROOT_CHECKOUT must identify the clean staged Content checkout")
}
let package = Package(name:"SourceAuthorizationPublicConsumer",platforms:[.macOS("27.0")],
    products:[.executable(name:"SourceAuthorizationPublicConsumer",targets:["SourceAuthorizationPublicConsumer"])],
    dependencies:[.package(name:"Swift-Content-Collections",path:root)],
    targets:[.executableTarget(name:"SourceAuthorizationPublicConsumer",dependencies:[
        .product(name:"ContentCollectionsCore",package:"Swift-Content-Collections"),
        .product(name:"ContentCollectionsAcquisition",package:"Swift-Content-Collections"),
        .product(name:"ContentCollectionsFormats",package:"Swift-Content-Collections")])],swiftLanguageModes:[.v6])
