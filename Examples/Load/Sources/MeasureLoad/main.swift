import ContentCollections
import Foundation
import JSON
import LoadCases
import SQLiteSwift

#if canImport(Glibc)
import Glibc
#elseif canImport(Darwin)
import Darwin
#endif

// MeasureLoad environment
// MeasureLoad generate DIRECTORY COUNT [--shards SIZE]
// MeasureLoad verify   DIRECTORY COUNT [--shards SIZE] [--raised]
// MeasureLoad time     DIRECTORY COUNT SOURCE [--shards SIZE] [--raised] [--prepared | --unchecked] --repeats N
// MeasureLoad compare  DIRECTORY COUNT SOURCE [same options] --repeats N
// MeasureLoad memory   DIRECTORY COUNT SOURCE [same options] [--retain | --idle]
//
// Each call measures one case, so that the peak memory belongs to that case alone. `Scripts/measure-load.sh` makes the calls.

/// The largest resident size of this process so far, in bytes.
func peakMemory() -> Int {
    #if os(Linux)
    // Not `getrusage`: on Linux its value can come from the process that started this one.
    let status = (try? String(contentsOfFile: "/proc/self/status", encoding: .utf8)) ?? ""
    let line = status.split(separator: "\n").first { $0.hasPrefix("VmHWM:") }
    return (line?.split(whereSeparator: { $0 == " " || $0 == "\t" }).dropFirst().first.flatMap { Int($0) } ?? 0) * 1024
    #else
    var usage = rusage()
    getrusage(RUSAGE_SELF, &usage)
    return usage.ru_maxrss
    #endif
}

func milliseconds(_ duration: Duration) -> Double { duration / .milliseconds(1) }
func text(_ value: Double) -> String { String(format: "%.1f", value) }
/// Median, then the smallest and the largest value.
func spread(_ durations: [Duration]) -> String {
    let sorted = durations.map(milliseconds).sorted(), middle = sorted.count / 2
    guard let first = sorted.first, let last = sorted.last else { return "-" }
    let median = sorted.count.isMultiple(of: 2) ? (sorted[middle - 1] + sorted[middle]) / 2 : sorted[middle]
    return "\(text(median)) (\(text(first))-\(text(last)))"
}
func fail(_ message: String) -> Never { FileHandle.standardError.write(Data((message + "\n").utf8)); exit(64) }

var arguments = Array(CommandLine.arguments.dropFirst())
@MainActor func flag(_ name: String) -> Bool {
    guard let index = arguments.firstIndex(of: name) else { return false }
    arguments.remove(at: index)
    return true
}
@MainActor func number(_ name: String) -> Int? {
    guard let index = arguments.firstIndex(of: name) else { return nil }
    guard index + 1 < arguments.count, let value = Int(arguments[index + 1]), value > 0 else { fail("\(name) needs a positive number") }
    arguments.removeSubrange(index...(index + 1))
    return value
}
let shardSize = number("--shards"), repeats = number("--repeats") ?? 5
let options = Dataset.Options(validates: !flag("--unchecked"), prepares: flag("--prepared"), raisesLimits: flag("--raised"))
let retains = flag("--retain"), isIdle = flag("--idle")

guard let mode = arguments.first else { fail("missing mode") }
if mode == "environment" {
    let database = try await SQLiteDatabase.open(.inMemory(), migrations: [])
    let version = try await database.read { (tx) throws(SQLiteError) in
        try tx.queryOne("SELECT sqlite_version()").map { (row) throws(SQLiteError) in try row.text(0) }
    }
    await database.close()
    print("SQLite \(version ?? "?"), \(ProcessInfo.processInfo.operatingSystemVersionString), \(ProcessInfo.processInfo.activeProcessorCount) CPUs")
    exit(0)
}
guard arguments.count >= 3, let count = Int(arguments[2]), count > 0 else { fail("expected MODE DIRECTORY COUNT") }
let directory = URL(fileURLWithPath: arguments[1], isDirectory: true), dataset = Dataset(count: count, shardSize: shardSize)

if mode == "generate" {
    try await dataset.write(to: directory)
    let files = dataset.recordFiles()
    print("\(count) passages and \(dataset.authors.count) authors, \(files.count) files, \(files.values.reduce(0) { $0 + $1.count }) bytes, largest file \(files.values.map(\.count).max() ?? 0)")
    exit(0)
}
if mode == "verify" {
    // Equal bytes give equal generations, so this also compares the snapshots with each other.
    var generations = Set<ContentGeneration>()
    for source in LoadSource.allCases {
        for prepares in [false, true] {
            var checked = options
            checked.prepares = prepares
            let test = LoadCase(dataset, source: source, options: checked, in: directory)
            do {
                let snapshot = try await test.run().snapshot
                try test.verify(snapshot)
                if !prepares { generations.insert(snapshot.generation) }
            } catch {
                guard let reason = rejection(error) else { throw error }
                print("  \(source.rawValue)\(prepares ? ", prepared" : ""): rejected, \(reason)")
            }
        }
    }
    guard generations.count <= 1 else { fail("the sources give different content") }
    print("  equal content from every source that loads: \(generations.isEmpty ? "nothing loads" : "yes")")
    exit(0)
}

/// The message of an exceeded limit. Any other error is a mistake in the measurement.
func rejection(_ error: any Error) -> String? {
    let errors = (error as? ContentLoadFailure)?.errors ?? [error as? ContentError].compactMap { $0 }
    return errors.first { $0.code == .limitExceeded }.map { "\($0)" }
}

guard arguments.count == 4, let source = LoadSource(rawValue: arguments[3]) else { fail("expected a source: directory, stored or query") }
let test = LoadCase(dataset, source: source, options: options, in: directory)
let profile = (shardSize == nil ? "one file" : "files of \(shardSize ?? 0)") + (options.raisesLimits ? ", raised limits" : "")
let name = "\(count) | \(profile) | \(source.rawValue)\(options.prepares ? ", prepared" : "")\(options.validates ? "" : ", unchecked")"

do {
    switch mode {
    case "time":
        // The first run in a new process: no parsed schema, nothing allocated. The file system has the files in memory.
        let first = try await test.run().phases
        var phases: [LoadCase.Phases] = []
        for _ in 0..<repeats { phases.append(try await test.run().phases) }
        print("| \(name) | \(text(milliseconds(first.total))) | \(spread(phases.map(\.total))) | \(spread(phases.map(\.read))) | \(spread(phases.map(\.transaction))) | \(spread(phases.map(\.project))) | \(spread(phases.map(\.load))) |")
    case "compare":
        // Paired, because the library does not report its steps: the record files parsed for their values only, parsed
        // with the position of every value as a load does it, a load, and a load with activation by `reload`.
        var unused = LoadCase.Phases()
        let files = try await test.capture(&unused), configuration = try ContentConfiguration.manifest(files: files), clock = ContinuousClock()
        let store = ContentStore(files: files, configuration: configuration)
        try await store.reload()
        let records = dataset.recordFiles().values.map { Data($0) }
        var parses: [Duration] = [], locatedParses: [Duration] = [], loads: [Duration] = [], reloads: [Duration] = []
        for index in 0..<(2 * repeats) {
            if index.isMultiple(of: 2) {
                var start = clock.now
                for bytes in records { _ = try JSONParser().parse(bytes) }
                parses.append(start.duration(to: clock.now))
                start = clock.now
                for bytes in records { _ = try JSONParser().parseDocument(bytes) }
                locatedParses.append(start.duration(to: clock.now))
            }
            let start = clock.now
            // The order changes, so that neither side always runs second.
            if index % 4 == 0 || index % 4 == 3 {
                _ = try await ContentLoader(files: files, configuration: configuration).load()
                loads.append(start.duration(to: clock.now))
            } else {
                try await store.reload(files: files)
                reloads.append(start.duration(to: clock.now))
            }
        }
        print("| \(name) | \(spread(parses)) | \(spread(locatedParses)) | \(spread(loads)) | \(spread(reloads)) |")
    case "memory":
        // With `--retain`, one snapshot is served while the next is prepared from the same content.
        let retained = retains ? try await test.run().snapshot : nil
        if !isIdle { _ = try await test.run() }
        let peak = peakMemory()
        withExtendedLifetime(retained) {
            print("| \(isIdle ? "- | - | no load" : name)\(retains ? ", one retained" : "") | \(text(Double(peak) / 1_048_576))")
        }
    default: fail("unknown mode \(mode)")
    }
} catch {
    guard let reason = rejection(error) else { throw error }
    print("| \(name) | rejected: \(reason.split(separator: "\n").last ?? "")\(String(repeating: " |", count: mode == "time" ? 6 : 1))")
}
