import ContentCollections
import Foundation
import Testing

@Suite("Store")
struct StoreTests {
    let configuration = ContentConfiguration(collections: [
        .records("authors", sources: [.directory("authors", matching: "*.json")],
                 schema: "author.schema.json", id: .field("/slug")),
    ])

    @Test("a failed reload keeps the previous snapshot; a later success replaces it")
    func failedReloadKeepsPrevious() async throws {
        let content = try TempContent([
            "author.schema.json": authorSchema,
            "authors/ada.json": #"{"slug":"ada","name":"Ada"}"#,
        ])
        let store = ContentStore(root: content.url, configuration: configuration)
        #expect(await store.current == nil)

        let first = try await store.reload()
        #expect(await store.current === first)

        try content.write("authors/bad.json", #"{"slug":"bad"}"#)          // missing required "name"
        await #expect(throws: ContentLoadFailure.self) { try await store.reload() }
        #expect(await store.current === first)
        #expect(try await store.current?.records("authors").count == 1)

        try content.write("authors/bad.json", #"{"slug":"grace","name":"Grace"}"#)
        let second = try await store.reload()
        #expect(await store.current === second)
        #expect(second.generation != first.generation)
        #expect(try second.records("authors").map(\.id) == ["ada", "grace"])
    }

    @Test("a reader keeps its snapshot while the store moves on")
    func readersKeepTheirSnapshot() async throws {
        let content = try TempContent([
            "author.schema.json": authorSchema,
            "authors/ada.json": #"{"slug":"ada","name":"Ada"}"#,
        ])
        let store = ContentStore(root: content.url, configuration: configuration)
        let held = try await store.reload()
        try content.remove("authors/ada.json")
        try content.write("authors/grace.json", #"{"slug":"grace","name":"Grace"}"#)
        _ = try await store.reload()
        #expect(try held.records("authors").map(\.id) == ["ada"])
        #expect(try await store.current?.records("authors").map(\.id) == ["grace"])
    }
}
