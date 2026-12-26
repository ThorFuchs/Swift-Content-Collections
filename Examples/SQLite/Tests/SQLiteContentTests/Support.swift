import ContentCollections
import ContentDatabase
import EditorialFixture
import Foundation
@testable import SQLiteContent
import SQLiteSwift
import Testing

/// A directory that is removed when the test ends.
final class Scratch: Sendable {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("sqlite-content-\(UUID().uuidString)")
    init() throws { try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true) }
    deinit { try? FileManager.default.removeItem(at: url) }
    func path(_ name: String) -> String { url.appendingPathComponent(name).path }
}

/// Holds a synchronous read transaction open until a test has acted.
/// `wait` blocks its thread, so call it only on SQLite's own thread: in a task it would take a thread from every other test.
final class Signal: @unchecked Sendable {
    private let condition = NSCondition()
    private var raised = false
    func raise() { condition.lock(); raised = true; condition.broadcast(); condition.unlock() }
    func wait(seconds: Double = 20) -> Bool {
        condition.lock(); defer { condition.unlock() }
        let deadline = Date(timeIntervalSinceNow: seconds)
        while !raised { if !condition.wait(until: deadline) { return raised } }
        return true
    }
}

func blogBytes() throws -> [String: [UInt8]] { try EditorialFixture.blogFiles().mapValues { Array($0.utf8) } }

/// Every file of a tree, by path.
func allFiles(_ tree: some ContentFileTree) throws -> [String: [UInt8]] {
    var files: [String: [UInt8]] = [:]
    var pending: [[String]] = [[]]
    while let path = pending.popLast() {
        for entry in try tree.entries(inDirectory: path, maximumEntries: .max) {
            let child = path + [entry.name]
            if entry.kind == .directory { pending.append(child) }
            else { files[child.joined(separator: "/")] = try tree.readFile(at: child, maximum: .max) }
        }
    }
    return files
}

/// A database without any constraints, as a foreign or damaged producer may leave it.
func looseDatabase(_ scratch: Scratch, revisions: [SQLiteRawValue] = [.text(Array("r1".utf8))],
                   rows: [(SQLiteRawValue, SQLiteRawValue)]) async throws -> SQLiteDatabase {
    let schema = SQLiteMigration(version: 1, name: "loose", sql: """
        CREATE TABLE meta (key, value);
        CREATE TABLE resources (path, bytes, published);
        """)
    let database = try await SQLiteDatabase.open(SQLiteConfiguration(path: scratch.path("loose.sqlite")), migrations: [schema])
    try await database.write { (tx) throws(SQLiteError) in
        for revision in revisions { try tx.executeRaw("INSERT INTO meta VALUES ('revision', ?)", [revision]) }
        for (path, bytes) in rows { try tx.executeRaw("INSERT INTO resources VALUES (?, ?, 1)", [path, bytes]) }
    }
    return database
}

func text(_ value: String) -> SQLiteRawValue { .text(Array(value.utf8)) }

/// The `ContentError` that `body` throws; any other outcome is recorded as a failure.
func contentError(_ body: () async throws -> Void) async -> ContentError? {
    do { try await body(); Issue.record("expected an error"); return nil }
    catch let error as ContentError { return error }
    catch { Issue.record("unexpected error \(error)"); return nil }
}
