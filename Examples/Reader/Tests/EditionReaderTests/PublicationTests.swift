import ContentCollections
import EditionFixture
import EditionPublication
import EditionReader
import Foundation
import PublicationControl
import SQLiteContent
import Synchronization
import Testing

/// Holds each named point until the test releases it; no sleeps.
private actor Gate {
    private var arrived: Set<String> = [], released: Set<String> = []
    private var arrivals: [String: CheckedContinuation<Void, Never>] = [:], waiting: [String: CheckedContinuation<Void, Never>] = [:]
    func pause(_ name: String) async {
        arrived.insert(name)
        arrivals.removeValue(forKey: name)?.resume()
        if !released.contains(name) { await withCheckedContinuation { waiting[name] = $0 } }
    }
    func arrival(of name: String) async {
        if !arrived.contains(name) { await withCheckedContinuation { arrivals[name] = $0 } }
    }
    func release(_ name: String) { released.insert(name); waiting.removeValue(forKey: name)?.resume() }
}

/// Publications A and B with the same passage IDs, other texts and another title.
private final class Press: Sendable {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("publication-\(UUID().uuidString)")
    let publisher: Publisher
    let producer: EditionDatabase
    let source: PublicationSource
    let descriptors: [String: PublicationDescriptor]

    init() async throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let path = root.appendingPathComponent("editions.sqlite").path
        publisher = Publisher(root: root)
        producer = try await EditionDatabase.open(path: path)
        // No test here is about time: a busy machine must not turn a capture into a timeout.
        source = .directory(root, database: path, limits: CaptureLimits(timeout: .seconds(300)))
        var descriptors: [String: PublicationDescriptor] = [:]
        for name in ["A", "B"] {
            let files = try Publisher.files(of: project, title: "Title \(name)")
            try publisher.export("files-\(name)", files)
            descriptors[name] = try PublicationDescriptor(publication: name, export: "files-\(name)", databaseRevision: "rows-\(name)", contents: files)
        }
        self.descriptors = descriptors
        try publisher.permit(["en", "de"])
        try await producer.commit(release: "none", try EditionDatabase.rows(of: project))
    }

    deinit { try? FileManager.default.removeItem(at: root) }

    /// Commits the rows of a publication together with their revision.
    func rows(_ name: String) async throws {
        try await producer.commit(release: "rows-\(name)", [.init("UPDATE passage SET body = edition_code || ' \(name) ' || passage_id")])
    }
    func announce(_ name: String) throws { try publisher.announce(try #require(descriptors[name])) }
    func publish(_ name: String) async throws { try await rows(name); try announce(name) }
}

private struct State: Equatable {
    var publication: String?, title: String?, text: String?
    init(_ publication: String?, _ title: String?, _ text: String?) { self.publication = publication; self.title = title; self.text = text }
    init(_ store: PublicationStore<PublishedEditions>) async throws {
        let output = await store.current
        self.init(output?.descriptor.publication, output?.internalReader.title, try output?.passage("lamp", in: "en")?.text)
    }
    static func complete(_ name: String) -> State { State(name, "Title \(name)", "en \(name) lamp") }
    static let nothing = State(nil, nil, nil)
}

@Suite struct PublicationTests {
    /// The announced files and the rows, in all four combinations. The IDs are always valid.
    @Test("only files and rows of one publication are activated", arguments: ["A", "B"], ["A", "B"])
    func combinations(files: String, rows: String) async throws {
        let press = try await Press(), store = PublicationStore<PublishedEditions>(press.source)
        try await press.rows(rows)
        try press.announce(files)
        await store.refresh()
        if files == rows {
            #expect(try await State(store) == .complete(files))
            #expect(await store.failure == nil)
        } else {
            #expect(try await State(store) == .nothing)
            #expect(await store.failure == "\(BindingError.databaseRevision(expected: "rows-\(files)", found: "rows-\(rows)"))")
        }
        await press.producer.close()
    }

    @Test("without the descriptor, a mixed pair would load without any error")
    func mixedPairIsValidContent() async throws {
        let press = try await Press()
        try await press.rows("B")
        let files = try ContentMemoryFileTree(try await press.source.export("files-A"))
        let snapshot = try await ContentStore(files: try await press.source.database(files).files).reload()
        let reader = try EditionReader(snapshot)
        #expect(try reader.title == "Title A" && reader.passage("lamp", in: "en")?.text == "en B lamp")
        await press.producer.close()
    }

    @Test("a missing descriptor, an unreadable one and changed export files are refused, and the last publication stays")
    func badInputs() async throws {
        let press = try await Press(), store = PublicationStore<PublishedEditions>(press.source)
        await store.refresh()
        #expect(await store.failure == "\(BindingError.missingDescriptor)")
        try await press.publish("A")
        await store.refresh()
        let first = try #require(await store.current)

        func refused(_ error: BindingError) async throws {
            await store.refresh()
            #expect(await store.failure == "\(error)")
            #expect(await store.current?.internalReader.snapshot === first.internalReader.snapshot)
        }
        let announcement = press.root.appendingPathComponent("publication.json")
        try FileManager.default.removeItem(at: announcement)
        try await refused(.missingDescriptor)
        try Data("{".utf8).write(to: announcement)
        try await refused(.unreadableDescriptor)
        let a = try #require(press.descriptors["A"])
        try press.publisher.announce(PublicationDescriptor(publication: "A", export: "../files-A", databaseRevision: "rows-A", files: a.files))
        try await refused(.unreadableDescriptor)

        // The announcement of B names an export that still has the files of A.
        let b = try #require(press.descriptors["B"])
        try press.publisher.announce(PublicationDescriptor(publication: "B", export: "files-A", databaseRevision: "rows-A", files: b.files))
        try await refused(.staleFile(path: "work.json", export: "files-A"))
        // A file that nobody listed, and a listed file that is missing.
        try press.announce("A")
        let extra = press.root.appendingPathComponent("exports/files-A/extra.json")
        try Data("{}".utf8).write(to: extra)
        try await refused(.staleFile(path: "extra.json", export: "files-A"))
        try FileManager.default.removeItem(at: extra)
        try FileManager.default.removeItem(at: press.root.appendingPathComponent("exports/files-A/content.json"))
        try await refused(.staleFile(path: "content.json", export: "files-A"))
        await press.producer.close()
    }

    @Test("a publication that is replaced during its capture is not activated, and the next one is")
    func changeDuringCapture() async throws {
        let press = try await Press(), gate = Gate(), reads = Mutex(0)
        var source = press.source
        source.descriptor = { [press] in
            // Read 3 starts the second capture; read 4 ends it, after the rows were read.
            let read = reads.withLock { $0 += 1; return $0 }
            if read == 4 { await gate.pause("rows read") }
            return try await press.source.descriptor()
        }
        let store = PublicationStore<PublishedEditions>(source)
        try await press.publish("A")
        await store.refresh()
        let refresh = Task { await store.refresh() }
        await gate.arrival(of: "rows read")
        try await press.publish("B")
        await gate.release("rows read")
        await refresh.value
        #expect(await store.failure == "\(BindingError.publicationChanged(from: "A", to: "B"))")
        #expect(try await State(store) == .complete("A"))
        await store.refresh()
        #expect(try await State(store) == .complete("B"))
        #expect(await store.failure == nil)
        await press.producer.close()
    }

    @Test("a slow capture of A does not replace B")
    func lateCapture() async throws {
        let press = try await Press(), gate = Gate(), permissions = Mutex(0)
        var source = press.source
        source.permission = {
            // Permission is read after the content is complete.
            if permissions.withLock({ $0 += 1; return $0 }) == 1 { await gate.pause("A captured") }
            return try await press.source.permission()
        }
        let store = PublicationStore<PublishedEditions>(source)
        try await press.publish("A")
        let older = Task { await store.refresh() }
        await gate.arrival(of: "A captured")
        try await press.publish("B")
        await store.refresh()
        let newer = try #require(await store.current)
        await gate.release("A captured")
        await older.value
        #expect(try await State(store) == .complete("B"))
        #expect(await store.current?.internalReader.snapshot === newer.internalReader.snapshot)
        #expect(await store.lastPrepared?.descriptor.publication == "B")
        await press.producer.close()
    }

    /// What the store serves after a refresh whose content is refused.
    @Test("a failed refresh keeps the output only while its editions are permitted")
    func permission() async throws {
        let press = try await Press(), store = PublicationStore<PublishedEditions>(press.source), cache = PageCache()
        try await press.publish("A")
        await store.refresh()
        #expect(try await cache.page("lamp", in: "de", from: store) == "de A lamp\n\(base)/de/#lamp\n")
        try await press.rows("B")

        // Unchanged permission.
        await store.refresh()
        #expect(try await State(store) == .complete("A"))
        // Withdrawal of one served edition.
        try press.publisher.permit(["en"])
        await store.refresh()
        #expect(try await State(store) == .nothing)
        // The internal snapshot is still readable, and the page still has bytes, but no request finds them.
        #expect(try await store.lastPrepared?.internalReader.passage("lamp", in: "de")?.text == "de A lamp")
        #expect(await cache.count == 1)
        #expect(try await cache.page("lamp", in: "de", from: store) == nil)
        await cache.purge(keeping: await store.current?.generation)
        #expect(await cache.count == 0)

        // Recovery with the next coherent publication, without the withdrawn edition.
        try press.announce("B")
        await store.refresh()
        #expect(try await State(store) == .complete("B"))
        #expect(try await store.current?.passage("lamp", in: "de") == nil)

        // Nobody can say what is allowed.
        try await press.rows("A")
        try Data("?".utf8).write(to: press.root.appendingPathComponent("permission.json"))
        await store.refresh()
        #expect(try await State(store) == .nothing)
        await press.producer.close()
    }

    @Test("an edition withdrawn while its publication is being captured is not served")
    func withdrawalDuringCapture() async throws {
        let press = try await Press()
        var source = press.source
        source.database = { [press] in
            let captured = try await press.source.database($0)
            try press.publisher.permit(["en"])
            return captured
        }
        let store = PublicationStore<PublishedEditions>(source)
        try await press.publish("A")
        await store.refresh()
        #expect(try await State(store) == .complete("A"))
        #expect(try await store.current?.passage("lamp", in: "de") == nil)
        await press.producer.close()
    }

    @Test("returning to earlier content returns to its generation and its cached page")
    func cacheByGeneration() async throws {
        let press = try await Press(), store = PublicationStore<PublishedEditions>(press.source), cache = PageCache()
        var generations: [ContentGeneration] = []
        for name in ["A", "B", "A"] {
            try await press.publish(name)
            await store.refresh()
            #expect(try await cache.page("lamp", in: "en", from: store)?.hasPrefix("en \(name) lamp") == true)
            generations.append(try #require(await store.current?.generation))
        }
        #expect(generations[0] == generations[2] && generations[0] != generations[1])
        #expect(await cache.rendered == 2)
        await press.producer.close()
    }

    @Test("a refresh cancelled before activation changes nothing")
    func cancellation() async throws {
        let press = try await Press(), gate = Gate(), permissions = Mutex(0)
        var source = press.source
        source.permission = {
            if permissions.withLock({ $0 += 1; return $0 }) == 2 { await gate.pause("B captured") }
            return try await press.source.permission()
        }
        let store = PublicationStore<PublishedEditions>(source)
        try await press.publish("A")
        await store.refresh()
        try await press.publish("B")
        let refresh = Task { await store.refresh() }
        await gate.arrival(of: "B captured")
        refresh.cancel()
        await gate.release("B captured")
        await refresh.value
        #expect(try await State(store) == .complete("A"))
        await store.refresh()
        #expect(try await State(store) == .complete("B"))
        await press.producer.close()
    }
}
