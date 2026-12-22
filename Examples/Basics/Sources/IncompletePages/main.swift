import ContentCollections
import Foundation

// A paged source, for example a web API. An incomplete download can be perfectly valid content, so the loader cannot
// notice it. The host has to, before it reloads.

struct Page: Sendable {
    let revision: String
    let total: Int
    let items: [String]
    let next: Int?
}

struct SourceError: Error { let message: String }

/// The remote side. `failsAt` simulates a page that cannot be fetched.
struct Source: Sendable {
    var revision = "r1"
    var items = (1...4).map { #"{"sku":"A-\#($0)","name":"Product \#($0)"}"# }
    var failsAt: Int?
    /// The revision from this page on, as if someone published between two requests.
    var changesAt: Int?

    func page(_ number: Int) async throws -> Page {
        if number == failsAt { throw SourceError(message: "page \(number) cannot be fetched") }
        let start = (number - 1) * 2, end = min(start + 2, items.count)
        return Page(revision: changesAt.map { number >= $0 } == true ? revision + "+1" : revision, total: items.count,
                    items: Array(items[start..<end]), next: end < items.count ? number + 1 : nil)
    }
}

let schema = #"{"$schema":"https://json-schema.org/draft/2020-12/schema","type":"object","required":["sku","name"],"properties":{"sku":{"type":"string"},"name":{"type":"string"}}}"#
func tree(_ items: [String]) throws -> ContentMemoryFileTree {
    try ContentMemoryFileTree(texts: ["products.json": "[" + items.joined(separator: ",\n") + "]", "product.schema.json": schema])
}

/// Wrong: keeps the pages it got.
func lenientCapture(_ source: Source) async throws -> ContentMemoryFileTree {
    var items: [String] = [], number: Int? = 1
    while let current = number, let page = try? await source.page(current) { items += page.items; number = page.next }
    return try tree(items)
}

/// Right: all pages, of one revision, as many items as announced, or an error. Page count and time need limits as well.
func completeCapture(_ source: Source, maxPages: Int = 100) async throws -> ContentMemoryFileTree {
    var items: [String] = [], number: Int? = 1, revision: String?, total = 0, pages = 0
    while let current = number {
        pages += 1
        guard pages <= maxPages else { throw SourceError(message: "more than \(maxPages) pages") }
        let page = try await source.page(current)
        guard revision == nil || revision == page.revision else { throw SourceError(message: "the source changed between two pages") }
        revision = page.revision; total = page.total
        items += page.items; number = page.next
    }
    guard items.count == total else { throw SourceError(message: "\(items.count) of \(total) items") }
    return try tree(items)
}

let store = ContentStore(files: try ContentMemoryFileTree([:]), configuration: ContentConfiguration(collections: [
    .records("products", sources: [.file("products.json")], format: .json(layout: .array), schema: "product.schema.json", id: .field("/sku")),
]))
func count() async throws -> Int { try await store.current?.records("products").count ?? 0 }

func refresh(_ source: Source) async throws -> String {
    do { _ = try await store.reload(files: try await completeCapture(source)); return "published" }
    catch let error as SourceError { return "refused, \(error.message)" }
}

print("complete source : \(try await refresh(Source())); \(try await count()) products")
print("failed page     : \(try await refresh(Source(failsAt: 2))); \(try await count()) products")
print("changed source  : \(try await refresh(Source(changesAt: 2))); \(try await count()) products")

// The counterexample: the same failure, and the loader accepts what is left.
let partial = try await store.reload(files: try await lenientCapture(Source(failsAt: 2)))
print("lenient capture : published without any error; \(try partial.records("products").count) products")
