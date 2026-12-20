import ContentCollections
import ContentCollectionsCSV
import Foundation
import JSON

// Tab-separated values are the CSV format with `delimiter: .tab`. The same collection is configured twice:
// in Swift and in `catalog/content.json`. Both must yield the same IDs, values and locations.
// Usage: swift run TabSeparated [catalog-root]
let root = CommandLine.arguments.count > 1
    ? URL(fileURLWithPath: CommandLine.arguments[1])
    : URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../catalog").standardizedFileURL

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data((message + "\n").utf8))
    exit(1)
}

let swiftConfiguration = ContentConfiguration(collections: [
    .records("products", sources: [.file("data/products.tsv")],
             format: .csv(delimiter: .tab, typing: .schema),
             schema: "schemas/product.schema.json", id: .field("/sku")),
])
let manifestConfiguration = try ContentConfiguration.manifest(
    root: root, formats: ContentFormatRegistry.standard.registeringCSV())

do {
    let fromSwift = try await ContentLoader(root: root, configuration: swiftConfiguration).load().records("products")
    let store = ContentStore(root: root, configuration: manifestConfiguration)
    let snapshot = try await store.reload()
    let fromManifest = try snapshot.records("products")
    guard fromSwift.map(\.id) == fromManifest.map(\.id), fromSwift.map(\.data) == fromManifest.map(\.data),
          fromSwift.map(\.location) == fromManifest.map(\.location) else {
        fail("the Swift configuration and the manifest disagree")
    }
    print("\(fromManifest.count) products from data/products.tsv (Swift and manifest agree)")
    for product in fromManifest {
        print("- \(product.id ?? "?") [line \(product.location.line ?? 0)]: \(try JSONWriter(options: JSONWritingOptions(numberStyle: .preserved)).writeString(product.data))")
    }

    // A reload that fails keeps the published snapshot. Use a disposable copy so the example data stays intact.
    let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("tsv-example-\(UUID().uuidString)")
    defer { try? FileManager.default.removeItem(at: scratch) }
    try FileManager.default.copyItem(at: root, to: scratch)
    let scratchStore = ContentStore(root: scratch, configuration: manifestConfiguration)
    let good = try await scratchStore.reload()
    let file = scratch.appendingPathComponent("data/products.tsv")
    try (try Data(contentsOf: file) + Data("D-0004\tLocale price\t1,50\t\t\r\n".utf8)).write(to: file)
    do {
        _ = try await scratchStore.reload()
        fail("a reload with an invalid number unexpectedly succeeded")
    } catch let failure as ContentLoadFailure {
        guard await scratchStore.current === good else { fail("the failed reload replaced the snapshot") }
        print("failed reload kept generation \(good.generation.hex.prefix(12)):")
        for error in failure.errors { print("  \(error)") }
    }
} catch let failure as ContentLoadFailure {
    fail(failure.description)
}
