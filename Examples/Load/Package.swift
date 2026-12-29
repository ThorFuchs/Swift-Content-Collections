// swift-tools-version: 6.4
import PackageDescription

// Measures the way from a directory to a snapshot, with generated records. The tests check the content; they do not check
// times. `Scripts/measure-load.sh` runs the measurement.
let package = Package(
    name: "Load",
    platforms: [.macOS(.v15), .iOS(.v18)],
    dependencies: [
        .package(name: "Swift-Content-Collections", path: "../..", traits: []),
        .package(path: "../Publication"),
        .package(url: "https://github.com/ThorFuchs/Swift-JSON.git", from: "2.0.0"),
    ],
    targets: [
        .target(name: "LoadCases", dependencies: [
            .product(name: "ContentCollections", package: "Swift-Content-Collections"),
            .product(name: "DirectoryCapture", package: "Publication"),
        ]),
        .executableTarget(name: "MeasureLoad", dependencies: [
            "LoadCases",
            .product(name: "ContentCollections", package: "Swift-Content-Collections"),
            .product(name: "JSON", package: "Swift-JSON"),
        ]),
        .testTarget(name: "LoadCasesTests", dependencies: [
            "LoadCases",
            .product(name: "ContentCollections", package: "Swift-Content-Collections"),
        ]),
    ]
)
