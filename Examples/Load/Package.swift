// swift-tools-version: 6.4
import PackageDescription

// Measures the complete way from a source to a snapshot, with generated records. The tests check that all sources give
// the same content; they do not check times. `Scripts/measure-load.sh` runs the measurement.
let package = Package(
    name: "Load",
    platforms: [.macOS(.v15), .iOS(.v18)],
    dependencies: [
        .package(name: "Swift-Content-Collections", path: "../..", traits: []),
        .package(path: "../Publication"),
        .package(path: "../SQLite"),
        .package(url: "https://github.com/ThorFuchs/Swift-JSON.git", from: "2.0.0"),
        .package(url: "https://github.com/ThorFuchs/Swift-SQLite.git", from: "1.7.0"),
    ],
    targets: [
        .target(name: "LoadCases", dependencies: [
            .product(name: "ContentCollections", package: "Swift-Content-Collections"),
            .product(name: "DirectoryCapture", package: "Publication"),
            .product(name: "SQLiteContent", package: "SQLite"),
            .product(name: "SQLiteSwift", package: "Swift-SQLite"),
        ]),
        .executableTarget(name: "MeasureLoad", dependencies: [
            "LoadCases",
            .product(name: "ContentCollections", package: "Swift-Content-Collections"),
            .product(name: "JSON", package: "Swift-JSON"),
            .product(name: "SQLiteSwift", package: "Swift-SQLite"),
        ]),
        .testTarget(name: "LoadCasesTests", dependencies: [
            "LoadCases",
            .product(name: "ContentCollections", package: "Swift-Content-Collections"),
            .product(name: "SQLiteContent", package: "SQLite"),
        ]),
    ]
)
