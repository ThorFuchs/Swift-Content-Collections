import ContentCollections
import EditionPublication
import Foundation
import LiveEditions
import LiveRefresh
import PublicationControl
import SQLiteSwift
import SQLiteSwiftModels
import Synchronization
import Testing

private let project = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    .deletingLastPathComponent().appendingPathComponent("Reader/project")

/// Values that tests wait for. No sleeps: `wait` returns when a matching value has been recorded.
private actor Log<Value: Sendable> {
    private(set) var values: [Value] = []
    private var waiters: [(matches: @Sendable ([Value]) -> Bool, continuation: CheckedContinuation<Void, Never>)] = []
    func record(_ value: Value) {
        values.append(value)
        let ready = waiters.filter { $0.matches(values) }
        waiters.removeAll { $0.matches(values) }
        for waiter in ready { waiter.continuation.resume() }
    }
    func wait(_ matches: @escaping @Sendable ([Value]) -> Bool) async {
        if !matches(values) { await withCheckedContinuation { waiters.append((matches, $0)) } }
    }
    func count(_ count: Int) async { await wait { $0.count >= count } }
}

/// Holds whoever passes while it is closed.
private actor Gate {
    private var isClosed = false, held: [CheckedContinuation<Void, Never>] = [], arrivals: [CheckedContinuation<Void, Never>] = []
    func close() { isClosed = true }
    func open() { isClosed = false; held.forEach { $0.resume() }; held = [] }
    func pass() async {
        guard isClosed else { return }
        arrivals.forEach { $0.resume() }; arrivals = []
        await withCheckedContinuation { held.append($0) }
    }
    func arrival() async { if held.isEmpty { await withCheckedContinuation { arrivals.append($0) } } }
}

/// Passes elements on and records each one when the consumer comes back for the next, so when it has acted on it.
private struct Acknowledged<Base: AsyncSequence & Sendable>: AsyncSequence, Sendable where Base.Element: Sendable {
    let base: Base, log: Log<Base.Element>
    struct Iterator: AsyncIteratorProtocol {
        var base: Base.AsyncIterator, last: Base.Element?
        let log: Log<Base.Element>
        mutating func next() async throws -> Base.Element? {
            if let last { await log.record(last) }
            last = try await base.next()
            return last
        }
    }
    func makeAsyncIterator() -> Iterator { Iterator(base: base.makeAsyncIterator(), last: nil, log: log) }
}

/// A sleep that ends when the test says so, or when it is cancelled.
private final class Clock: Sendable {
    let requests = Log<Duration>()
    private let sleeping = Mutex<[Int: AsyncStream<Void>.Continuation]>([:]), next = Mutex(0)
    func sleep(_ duration: Duration) async throws {
        let id = next.withLock { $0 += 1; return $0 }
        let (stream, continuation) = AsyncStream.makeStream(of: Void.self)
        sleeping.withLock { $0[id] = continuation }
        await requests.record(duration)
        for await _ in stream { break }
        sleeping.withLock { $0[id] = nil }
        try Task.checkCancellation()
    }
    func fire() { sleeping.withLock { $0.values.forEach { $0.yield() } } }
    var count: Int { sleeping.withLock { $0.count } }
}

/// A press, a store and a running refresh, with counters for each stage.
private final class Live: Sendable {
    typealias Revisions = Acknowledged<SQLiteLiveProjection<String?>>
    let press: LivePress
    let store: PublicationStore<PublishedEditions>
    let refresh: LiveRefresh<Revisions>
    let reports = Log<RefreshReport>(), revisions = Log<SQLiteProjectionSnapshot<String?>>()
    let clock = Clock(), captures = Gate()
    let task: Task<Void, Never>

    /// Publishes A and waits until it is active.
    init(policy: RefreshPolicy = .init(maximumAge: nil)) async throws {
        press = try await LivePress(project: project, root: FileManager.default.temporaryDirectory.appendingPathComponent("live-\(UUID().uuidString)"), timeout: patient)
        try await press.publish("A")
        let counters = Counters()
        var source = press.source
        source.database = { [press, captures] in
            counters.database.withLock { $0 += 1 }
            let captured = try await press.source.database($0)
            await captures.pass()
            return captured
        }
        let store = PublicationStore<PublishedEditions>(source)
        self.store = store
        self.counters = counters
        refresh = LiveRefresh(
            store, following: Acknowledged(base: press.database.releases(onRead: { counters.revision.withLock { $0 += 1 } }), log: revisions),
            policy: policy, sleep: { [clock] in try await clock.sleep($0) },
            report: { [reports] in
                if let generation = await store.current?.generation {
                    counters.generations.withLock { if $0.last != generation { $0.append(generation) } }
                }
                await reports.record($0)
            })
        task = Task { [refresh] in await refresh.run() }
        await reports.count(1)
    }

    final class Counters: Sendable {
        let revision = Mutex(0), database = Mutex(0), generations = Mutex<[ContentGeneration]>([])
        /// Reads of the observed value, reads of the content, accepted generations.
        var all: [Int] { [revision.withLock { $0 }, database.withLock { $0 }, generations.withLock { $0.count }] }
    }
    let counters: Counters

    func title() async -> String? { try? await store.current?.passage("lamp", in: "en")?.text }
    /// Waits until the observer has acted on this label.
    func observed(_ label: String) async { await revisions.wait { $0.contains { $0.value == label } } }

    func finish() async {
        task.cancel()
        await task.value
        #expect(clock.count == 0)
        await press.database.close()
        try? FileManager.default.removeItem(at: press.root)
    }
}

/// No test here is about time: a busy machine must not turn a read into a timeout.
private let patient = Duration.seconds(300)

@Suite(.timeLimit(.minutes(1))) struct LiveReaderTests {
    @Test("the first revision loads, and one commit leads to one read, one refresh and one generation")
    func commit() async throws {
        let live = try await Live()
        #expect(await live.title() == "en A lamp")
        #expect(live.counters.all == [1, 1, 1])
        try await live.press.publish("B")
        await live.reports.count(2)
        #expect(await live.title() == "en B lamp")
        #expect(await live.reports.values == [RefreshReport(number: 1, reasons: [.revision], succeeded: true), RefreshReport(number: 2, reasons: [.revision], succeeded: true)])
        #expect(live.counters.all == [2, 2, 2])
        await live.finish()
    }

    @Test("commits during a refresh become one refresh of the newest state")
    func burst() async throws {
        let live = try await Live()
        await live.captures.close()
        try await live.press.publish("B")
        await live.captures.arrival()
        // B has been read and is held. Three more publications follow.
        for name in ["C", "D", "E"] { try await live.press.publish(name) }
        await live.observed("rows-E")
        await live.captures.open()
        await live.reports.count(3)
        // B was replaced while it was read, so it was refused. C and D were never captured.
        #expect(await live.reports.values.map(\.succeeded) == [true, false, true])
        #expect(await live.title() == "en E lamp")
        #expect(live.counters.all[1...] == [3, 2])
        #expect(live.counters.all[0] <= 5)
        await live.finish()
    }

    @Test("another table causes no read, an equal label one read and no refresh, and a rollback nothing")
    func irrelevantChanges() async throws {
        let live = try await Live(), database = live.press.database
        try await database.store.writeRecords([.insert(VisitRecord(id: "one"))])
        // A rolled-back batch: the second write finds a row, so the first is undone as well.
        let outcome = try await database.commit(release: "rows-X", [.insert(VisitRecord(id: "two")), .insert(VisitRecord(id: "one"))])
        guard case .rolledBack = outcome else { Issue.record("expected a rollback"); return }
        try await database.commit(release: "rows-A", [])
        // The next publication shows that everything before it has been handled.
        try await live.press.publish("B")
        await live.reports.count(2)
        // Reads: the first, the equal label (unless it was merged with B) and B.
        #expect(live.counters.all[1...] == [2, 2])
        #expect([2, 3].contains(live.counters.all[0]))
        await live.observed("rows-B")
        #expect(await live.revisions.values.map(\.value) == ["rows-A", "rows-B"])
        await live.finish()
    }

    @Test("the observed value is read once for an equal label and not at all for another table or a rollback")
    func projectionReads() async throws {
        let live = try await Live(), database = live.press.database, values = Log<String?>()
        let (reads, read) = AsyncStream.makeStream(of: Void.self)
        let observer = Task {
            for try await snapshot in database.releases(onRead: { read.yield() }) { await values.record(snapshot.value) }
        }
        var iterator = reads.makeAsyncIterator()
        await iterator.next()
        try await database.store.writeRecords([.insert(VisitRecord(id: "one"))])
        _ = try await database.commit(release: "rows-X", [.insert(VisitRecord(id: "one"))])
        try await database.commit(release: "rows-A", [])
        await iterator.next()
        try await database.commit(release: "rows-B", [])
        await values.count(2)
        read.finish()
        var further = 0
        while await iterator.next() != nil { further += 1 }
        #expect(further == 1)
        #expect(await values.values == ["rows-A", "rows-B"])
        observer.cancel()
        try await observer.value
        await live.finish()
    }

    @Test("rows that arrive before their files are refused until the host signals the files")
    func fileSideChange() async throws {
        let live = try await Live()
        try await live.press.commitRows("B")
        await live.reports.count(2)
        #expect(await live.store.failure == "\(BindingError.databaseRevision(expected: "rows-A", found: "rows-B"))")
        #expect(await live.title() == "en A lamp")
        // The files complete the pair. The database has nothing to report about them.
        try live.press.announce("B")
        live.refresh.check()
        await live.reports.count(3)
        #expect(await live.reports.values.last == RefreshReport(number: 3, reasons: [.request], succeeded: true))
        #expect(await live.title() == "en B lamp")
        await live.finish()
    }

    @Test("without any signal, the retry finds the complete pair, and its delay grows up to the limit")
    func retry() async throws {
        let live = try await Live(policy: .init(maximumAge: .seconds(60), firstRetry: .seconds(1), longestRetry: .seconds(3)))
        await live.clock.requests.count(1)
        try await live.press.commitRows("B")
        for count in 2...4 {
            await live.clock.requests.count(count)
            live.clock.fire()
            await live.reports.count(count + 1)
        }
        await live.clock.requests.count(5)
        try live.press.announce("B")
        live.clock.fire()
        await live.clock.requests.count(6)
        #expect(await live.clock.requests.values == [60, 1, 2, 3, 3, 60].map { .seconds($0) })
        #expect(await live.reports.values.last == RefreshReport(number: 6, reasons: [.timer], succeeded: true))
        #expect(await live.title() == "en B lamp")
        await live.finish()
    }

    @Test("invalid rows keep the last publication, and the next valid one replaces it")
    func recovery() async throws {
        let live = try await Live()
        try await live.press.publish("B", broken: true)
        await live.reports.count(2)
        #expect(await live.store.failure?.contains("danglingReference") == true)
        #expect(await live.title() == "en A lamp")
        try await live.press.publish("C")
        await live.reports.count(3)
        #expect(await live.title() == "en C lamp")
        #expect(live.counters.all == [3, 3, 2])
        await live.finish()
    }

    @Test("a withdrawal is noticed by a check, and by the timer if nobody checks; a failure then serves nothing",
          arguments: [RefreshReason.request, .timer])
    fileprivate func withdrawal(noticedBy reason: RefreshReason) async throws {
        let live = try await Live(policy: .init(maximumAge: .seconds(60)))
        await live.clock.requests.count(1)
        func notice(_ report: Int) async {
            if reason == .request { live.refresh.check() } else { live.clock.fire() }
            await live.reports.count(report)
            await live.clock.requests.count(report)
        }
        try live.press.publisher.permit(["en"])
        await notice(2)
        #expect(await live.reports.values.last?.reasons == [reason])
        #expect(try await live.store.current?.passage("lamp", in: "de") == nil)
        #expect(await live.title() == "en A lamp")
        // The other edition is withdrawn as well, and the content that comes with it is invalid.
        try live.press.publisher.permit([])
        try await live.press.publish("B", broken: true)
        await live.reports.count(3)
        #expect(await live.store.current == nil)
        try live.press.publisher.permit(["en"])
        try await live.press.publish("C")
        await live.reports.wait { $0.last?.succeeded == true && $0.count > 3 }
        #expect(await live.title() == "en C lamp")
        await live.finish()
    }

    @Test("raw SQL and another database instance are noticed only after requestResync", arguments: [true, false])
    func externalWriter(sameInstance: Bool) async throws {
        let live = try await Live(), database = live.press.database.store.database
        let writer = sameInstance ? database
            : try await SQLiteDatabase.open(SQLiteConfiguration(path: live.press.root.appendingPathComponent("editions.sqlite").path), migrations: LiveDatabase.migrations)
        try live.press.announce("B")
        try await writer.write { (tx) throws(SQLiteError) in
            try tx.execute("UPDATE passage SET body = 'raw'")
            try tx.execute("UPDATE release SET label = 'rows-B'")
        }
        // A batch for another table is delivered to the observer and does not make it read.
        try await live.press.database.store.writeRecords([.insert(VisitRecord(id: "one"))])
        #expect(live.counters.all == [1, 1, 1])
        #expect(await live.title() == "en A lamp")
        live.press.database.store.requestResync()
        await live.reports.count(2)
        #expect(await live.title() == "raw")
        #expect(live.counters.all == [2, 2, 2])

        // A writer that forgets the label cannot be found by a resync: the observed value is the same.
        try await writer.write { (tx) throws(SQLiteError) in try tx.execute("UPDATE passage SET body = 'unlabelled'") }
        live.press.database.store.requestResync()
        try await live.press.publish("C")
        await live.reports.count(3)
        #expect(await live.reports.values.count == 3)
        #expect(await live.title() == "en C lamp")
        if !sameInstance { await writer.close() }
        await live.finish()
    }

    @Test("a full change buffer leads to one read of the newest label")
    func overflow() async throws {
        let live = try await Live(), reads = Mutex(0)
        var iterator = live.press.database.releases(bufferSize: 1, onRead: { reads.withLock { $0 += 1 } }).makeAsyncIterator()
        #expect(try await iterator.next()?.value == "rows-A")
        for name in ["B", "C", "D"] { try await live.press.publish(name) }
        #expect(try await iterator.next()?.value == "rows-D")
        #expect(reads.withLock { $0 } == 2)
        await live.finish()
    }

    @Test("an older refresh that ends late does not replace what the live reader activated")
    func lateCompletion() async throws {
        let live = try await Live(), late = Gate()
        await late.close()
        // Another part of the host has begun to refresh the same store; its permission arrives late.
        var source = live.press.source
        let isFirst = Mutex(true), base = live.press.source
        source.permission = {
            if isFirst.withLock({ defer { $0 = false }; return $0 }) { await late.pass() }
            return try await base.permission()
        }
        let store = PublicationStore<PublishedEditions>(source)
        let older = Task { await store.refresh() }
        await late.arrival()
        let reports = Log<Bool>(), database = live.press.database
        try await live.press.publish("B")
        let refresh = LiveRefresh(store, following: database.releases(), policy: .init(maximumAge: nil), report: { await reports.record($0.succeeded) })
        let task = Task { await refresh.run() }
        await reports.count(1)
        await late.open()
        await older.value
        #expect(try await store.current?.passage("lamp", in: "en")?.text == "en B lamp")
        task.cancel()
        await task.value
        await live.finish()
    }

    @Test("a cancelled reader ends during a refresh, keeps its publication and does not refresh again")
    func cancellation() async throws {
        let live = try await Live(policy: .init(maximumAge: .seconds(60)))
        await live.clock.requests.count(1)
        await live.captures.close()
        try await live.press.publish("B")
        await live.captures.arrival()
        live.task.cancel()
        await live.captures.open()
        await live.task.value
        #expect(live.clock.count == 0)
        #expect(await live.title() == "en A lamp")
        try await live.press.publish("C")
        live.refresh.check()
        #expect(live.counters.all == [2, 2, 1])
        // A new run starts with the current revision.
        let again = Task { await live.refresh.run() }
        await live.reports.wait { $0.count > 1 }
        #expect(await live.title() == "en C lamp")
        again.cancel()
        await again.value
        await live.finish()
    }

    @Test("closing the database ends the reader")
    func closing() async throws {
        let live = try await Live()
        await live.press.database.close()
        await live.task.value
        #expect(await live.title() == "en A lamp")
        await live.finish()
    }
}

/// The control alone, with revisions from a stream. This is all that Swift-SQLite 1.7.0 needs: the host reports its commits.
@Suite(.timeLimit(.minutes(1))) struct RefreshControlTests {
    private struct Lost: Error {}
    /// Fails once and then follows the stream.
    private struct Unreliable: AsyncSequence, Sendable {
        let attempts: Attempts, stream: AsyncStream<Int>
        final class Attempts: Sendable { let value = Mutex(0) }
        struct Iterator: AsyncIteratorProtocol {
            let fails: Bool
            var base: AsyncStream<Int>.Iterator
            mutating func next() async throws -> Int? { if fails { throw Lost() }; return await base.next() }
        }
        func makeAsyncIterator() -> Iterator {
            Iterator(fails: attempts.value.withLock { $0 += 1; return $0 == 1 }, base: stream.makeAsyncIterator())
        }
    }

    @Test("a commit reported by the host has the same effect without a projection")
    func reportedCommits() async throws {
        let press = try await LivePress(project: project, root: FileManager.default.temporaryDirectory.appendingPathComponent("reported-\(UUID().uuidString)"), timeout: patient)
        let store = PublicationStore<PublishedEditions>(press.source), reports = Log<Bool>()
        let (commits, commit) = AsyncStream.makeStream(of: Void.self, bufferingPolicy: .bufferingNewest(1))
        let refresh = LiveRefresh(store, following: commits, policy: .init(maximumAge: nil), report: { await reports.record($0.succeeded) })
        let task = Task { await refresh.run() }
        for (index, name) in ["A", "B"].enumerated() {
            try await press.publish(name)
            commit.yield()
            await reports.count(index + 1)
            #expect(try await store.current?.passage("lamp", in: "en")?.text == "en \(name) lamp")
        }
        commit.finish()
        await task.value
        await press.database.close()
        try FileManager.default.removeItem(at: press.root)
    }

    @Test("an observation that fails leads to a refresh and is started again")
    func observationFailure() async throws {
        let (stream, revision) = AsyncStream.makeStream(of: Int.self), clock = Clock()
        let reports = Log<Set<RefreshReason>>()
        let refresh = LiveRefresh(following: Unreliable(attempts: .init(), stream: stream), policy: .init(maximumAge: nil, firstRetry: .seconds(1)),
                                  sleep: { try await clock.sleep($0) }, refresh: { true }, report: { await reports.record($0.reasons) })
        let task = Task { await refresh.run() }
        await reports.count(1)
        await clock.requests.count(1)
        clock.fire()
        revision.yield(1)
        await reports.count(2)
        #expect(await reports.values == [[.observationFailed], [.revision]])
        task.cancel()
        await task.value
    }

    @Test("signals during a refresh are merged into the next one with all their reasons")
    func mergedReasons() async throws {
        let (stream, revision) = AsyncStream.makeStream(of: Int.self), reports = Log<Set<RefreshReason>>()
        let gate = Gate(), seen = Log<Int>()
        await gate.close()
        let refresh = LiveRefresh(following: Acknowledged(base: stream, log: seen), policy: .init(maximumAge: nil),
                                  refresh: { await gate.pass(); return true }, report: { await reports.record($0.reasons) })
        let task = Task { await refresh.run() }
        revision.yield(1)
        await gate.arrival()
        for value in 2...100 { revision.yield(value); refresh.check() }
        await seen.wait { $0.last == 100 }
        await gate.open()
        await reports.count(2)
        #expect(await reports.values == [[.revision], [.revision, .request]])
        task.cancel()
        await task.value
    }

    @Test("the delays double up to the limit", arguments: [(0, 60), (1, 1), (2, 2), (3, 4), (4, 5), (1_000_000, 5)])
    func delays(failures: Int, seconds: Int) {
        let policy = RefreshPolicy(maximumAge: .seconds(60), firstRetry: .seconds(1), longestRetry: .seconds(5))
        #expect(policy.delay(afterFailures: failures) == .seconds(seconds))
    }
}
