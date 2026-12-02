@testable import ContentCollections
import Foundation
import Testing

/// A deterministic gate after a real load and before the store's publication decision.
private actor PublicationGate {
    private var arrived: Set<Int> = []
    private var observers: [Int: [CheckedContinuation<Void, Never>]] = [:]
    private var releases: [Int: CheckedContinuation<Void, Never>] = [:]

    func pause(_ ticket: Int) async {
        await withCheckedContinuation { continuation in
            releases[ticket] = continuation
            arrived.insert(ticket)
            for observer in observers.removeValue(forKey: ticket) ?? [] { observer.resume() }
        }
    }

    func wait(for ticket: Int) async {
        if arrived.contains(ticket) { return }
        await withCheckedContinuation { observers[ticket, default: []].append($0) }
    }

    func release(_ ticket: Int) {
        releases.removeValue(forKey: ticket)?.resume()
    }
}

private struct CancellingFormat: ContentFormat {
    let identity = "test-cancellation"
    func decode(_ bytes: [UInt8], context: ContentFormatContext) throws -> [ContentDecodedItem] {
        throw CancellationError()
    }
}

private struct CancelThenFailFormat: ContentFormat {
    let identity = "test-cancel-and-fail"
    func decode(_ bytes: [UInt8], context: ContentFormatContext) throws -> [ContentDecodedItem] {
        withUnsafeCurrentTask { $0?.cancel() }
        throw ContentError(.decode, "fixture failure")
    }
}

@Suite("Atomic store publication")
struct AtomicPublicationTests {
    private let configuration = ContentConfiguration(collections: [
        .records("authors", sources: [.file("author.json")], schema: "schema.json", id: .field("/slug"))
    ])

    private func content() throws -> TempContent {
        try TempContent(["schema.json": authorSchema, "author.json": #"{"slug":"original","name":"Original"}"#])
    }

    private func write(_ content: TempContent, _ slug: String) throws {
        try content.write("author.json", "{\"slug\":\"\(slug)\",\"name\":\"\(slug)\"}")
    }

    private func id(_ snapshot: ContentSnapshot) throws -> String? {
        try snapshot.records("authors").first?.id
    }

    @Test("cancellation immediately before publication preserves the previous snapshot")
    func cancellationAtPublication() async throws {
        let content = try content(), gate = PublicationGate()
        let store = ContentStore(root: content.url, configuration: configuration) { ticket in
            if ticket > 1 { await gate.pause(ticket) }
        }
        let previous = try await store.reload()
        try write(content, "candidate")
        let reload = Task { try await store.reload() }
        await gate.wait(for: 2)
        reload.cancel()
        await gate.release(2)
        await #expect(throws: CancellationError.self) { try await reload.value }
        #expect(await store.current === previous)
        #expect(try id(previous) == "original")
    }

    @Test("cancellation after a completed publication does not roll it back")
    func cancellationAfterPublication() async throws {
        let content = try content()
        let store = ContentStore(root: content.url, configuration: configuration)
        let reload = Task { try await store.reload() }
        let published = try await reload.value
        reload.cancel()
        #expect(await store.current === published)
        #expect(try id(published) == "original")
    }

    @Test("older success returns its candidate but cannot replace a newer success")
    func olderSuccessAfterNewerSuccess() async throws {
        let content = try content(), gate = PublicationGate()
        let store = ContentStore(root: content.url, configuration: configuration) { ticket in
            if ticket > 1 { await gate.pause(ticket) }
        }
        let original = try await store.reload()
        try write(content, "older")
        let older = Task { try await store.reload() }
        await gate.wait(for: 2)
        try write(content, "newer")
        let newer = Task { try await store.reload() }
        await gate.wait(for: 3)
        await gate.release(3)
        let published = try await newer.value
        #expect(await store.current === published)
        await gate.release(2)
        let returned = try await older.value
        #expect(try id(returned) == "older")
        #expect(try id(published) == "newer")
        #expect(try id(original) == "original")
        #expect(await store.current === published)
    }

    @Test("a newer failed reload does not suppress an older success")
    func newerFailureThenOlderSuccess() async throws {
        let content = try content(), gate = PublicationGate()
        let store = ContentStore(root: content.url, configuration: configuration) { ticket in
            if ticket == 2 { await gate.pause(ticket) }
        }
        let original = try await store.reload()
        try write(content, "older")
        let older = Task { try await store.reload() }
        await gate.wait(for: 2)
        try content.write("author.json", #"{"slug":"broken"}"#)
        await #expect(throws: ContentLoadFailure.self) { try await store.reload() }
        #expect(await store.current === original)
        await gate.release(2)
        let published = try await older.value
        #expect(try id(published) == "older")
        #expect(await store.current === published)
        #expect(try id(original) == "original")
    }

    @Test("a newer cancelled reload does not suppress an older success")
    func newerCancellationThenOlderSuccess() async throws {
        let content = try content(), gate = PublicationGate()
        let store = ContentStore(root: content.url, configuration: configuration) { ticket in
            if ticket > 1 { await gate.pause(ticket) }
        }
        let original = try await store.reload()
        try write(content, "older")
        let older = Task { try await store.reload() }
        await gate.wait(for: 2)
        try write(content, "newer")
        let newer = Task { try await store.reload() }
        await gate.wait(for: 3)
        newer.cancel()
        await gate.release(3)
        await #expect(throws: CancellationError.self) { try await newer.value }
        #expect(await store.current === original)
        await gate.release(2)
        let published = try await older.value
        #expect(try id(published) == "older")
        #expect(await store.current === published)
    }

    @Test("two cancelled overlapping reloads retain the previous snapshot")
    func bothCancelled() async throws {
        let content = try content(), gate = PublicationGate()
        let store = ContentStore(root: content.url, configuration: configuration) { ticket in
            if ticket > 1 { await gate.pause(ticket) }
        }
        let original = try await store.reload()
        try write(content, "older")
        let older = Task { try await store.reload() }
        await gate.wait(for: 2)
        try write(content, "newer")
        let newer = Task { try await store.reload() }
        await gate.wait(for: 3)
        older.cancel(); newer.cancel()
        await gate.release(3); await gate.release(2)
        await #expect(throws: CancellationError.self) { try await newer.value }
        await #expect(throws: CancellationError.self) { try await older.value }
        #expect(await store.current === original)
        #expect(try id(original) == "original")
    }

    @Test("manifest-backed cancellation preserves the committed snapshot")
    func manifestCancellation() async throws {
        let content = try content(), gate = PublicationGate()
        try content.write("content.json", #"{"version":1,"collections":{"authors":{"mode":"records","sources":[{"file":"author.json"}],"schema":"schema.json","id":{"field":"/slug"}}}}"#)
        let store = ContentStore(root: content.url, manifest: "content.json") { ticket in
            if ticket > 1 { await gate.pause(ticket) }
        }
        let original = try await store.reload()
        try write(content, "candidate")
        let reload = Task { try await store.reload() }
        await gate.wait(for: 2)
        reload.cancel()
        await gate.release(2)
        await #expect(throws: CancellationError.self) { try await reload.value }
        #expect(await store.current === original)
    }

    @Test("a decoder cancellation is not converted into a content diagnostic")
    func decoderCancellation() async throws {
        let content = try content()
        let config = ContentConfiguration(collections: [
            .records("authors", sources: [.file("author.json")], format: CancellingFormat(), schema: "schema.json")
        ])
        let store = ContentStore(root: content.url, configuration: config)
        await #expect(throws: CancellationError.self) { try await store.reload() }
        #expect(await store.current == nil)
    }

    @Test("a manifest format factory cancellation is not converted into a diagnostic")
    func manifestFactoryCancellation() async throws {
        let content = try content()
        try content.write("content.json", #"{"version":1,"collections":{"authors":{"mode":"records","sources":[{"file":"author.json"}],"format":"cancel","schema":"schema.json"}}}"#)
        let formats = ContentFormatRegistry.standard.registering("cancel") { _ in throw CancellationError() }
        let store = ContentStore(root: content.url, manifest: "content.json", formats: formats)
        await #expect(throws: CancellationError.self) { try await store.reload() }
        #expect(await store.current == nil)
    }

    @Test("observed cancellation takes precedence over a decoder diagnostic")
    func cancellationBeforeDiagnostic() async throws {
        let content = try content()
        let config = ContentConfiguration(collections: [
            .records("authors", sources: [.file("author.json")], format: CancelThenFailFormat(), schema: "schema.json")
        ])
        let store = ContentStore(root: content.url, configuration: config)
        let reload = Task { try await store.reload() }
        await #expect(throws: CancellationError.self) { try await reload.value }
        #expect(await store.current == nil)
    }

    @Test("overlapping manifest reloads retain the most recently started successful candidate")
    func manifestOverlap() async throws {
        let content = try content(), gate = PublicationGate()
        func manifest(_ source: String) -> String {
            "{\"version\":1,\"collections\":{\"authors\":{\"mode\":\"records\",\"sources\":[{\"file\":\"\(source)\"}],\"schema\":\"schema.json\",\"id\":{\"field\":\"/slug\"}}}}"
        }
        try content.write("content.json", manifest("author.json"))
        try content.write("new.json", #"{"slug":"newer","name":"Newer"}"#)
        let store = ContentStore(root: content.url, manifest: "content.json") { ticket in
            if ticket > 1 { await gate.pause(ticket) }
        }
        let original = try await store.reload()
        try write(content, "older")
        let older = Task { try await store.reload() }
        await gate.wait(for: 2)
        try content.write("content.json", manifest("new.json"))
        let newer = Task { try await store.reload() }
        await gate.wait(for: 3)
        await gate.release(3)
        let published = try await newer.value
        await gate.release(2)
        let returned = try await older.value
        #expect(try id(returned) == "older")
        #expect(try id(published) == "newer")
        #expect(try id(original) == "original")
        #expect(await store.current === published)
    }

    @Test("ticket exhaustion fails without replacing the last successful snapshot")
    func ticketOverflow() async throws {
        let content = try content()
        let store = ContentStore(root: content.url, configuration: configuration, started: Int.max - 1) { _ in }
        let previous = try await store.reload()
        let failure = await #expect(throws: ContentLoadFailure.self) { try await store.reload() }
        #expect(failure?.errors.first?.code == .limitExceeded)
        #expect(failure?.errors.first?.message.contains("ticket") == true)
        #expect(await store.current === previous)
    }
}
