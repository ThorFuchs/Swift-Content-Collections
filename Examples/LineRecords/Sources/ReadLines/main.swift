import ContentCollections
import Foundation
import LineRecords

// Loads readings that are stored one per line, then shows what a bad line does to a running store.
let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("project")
let formats = ContentFormatRegistry.standard.registeringLineRecords()
var files: [String: [UInt8]] = [:]
for path in ["content.json", "stations.json", "readings.ndjson", "schemas/station.schema.json", "schemas/reading.schema.json"] {
    files[path] = Array(try Data(contentsOf: root.appendingPathComponent(path)))
}
let tree = try ContentMemoryFileTree(files)
let store = ContentStore(files: tree, configuration: try .manifest(files: tree, formats: formats))
let snapshot = try await store.reload()
for reading in try snapshot.records("readings") {
    let station = try snapshot.resolve(reading, at: "/station")
    let serial = try reading.decode(Serial.self).serial
    print("\(reading.id ?? "?") on line \(reading.location.line ?? 0): \(serial) at \(try station?.decode(Name.self).name ?? "?")")
}
struct Serial: Decodable { let serial: Int64 }
struct Name: Decodable { let name: String }

@MainActor func attempt(_ step: String, adding text: String) async throws {
    var changed = files
    changed["readings.ndjson", default: []] += Array(text.utf8)
    do {
        try await store.reload(files: try ContentMemoryFileTree(changed))
        print("\(step): \(try await store.current?.records("readings").count ?? 0) readings")
    } catch let failure as ContentLoadFailure {
        for error in failure.errors { print("\(step): \(error)") }
        print("  still served: \(await store.current === snapshot)")
    }
}
try await attempt("a cut-off line", adding: #"{"id":"r4","station":"quay","#)
try await attempt("a negative level", adding: #"{"id":"r4","station":"quay","level":-1,"serial":4}"# + "\n")
try await attempt("an unknown station", adding: #"{"id":"r4","station":"pier","level":1,"serial":4}"# + "\n")
try await attempt("a blank line", adding: "\n")
try await attempt("a good line", adding: #"{"id":"r4","station":"quay","level":1,"serial":4}"#)
