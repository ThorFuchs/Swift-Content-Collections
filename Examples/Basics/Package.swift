// swift-tools-version: 6.4
import PackageDescription

let package = Package(
    name: "Basics",
    platforms: [.macOS("27.0")],
    dependencies: [.package(name: "Swift-Content-Collections", path: "../..")],
    targets: [
        .executableTarget(name: "Basics", dependencies: [
            .product(name: "ContentCollections", package: "Swift-Content-Collections"),
        ]),
    ]
)
