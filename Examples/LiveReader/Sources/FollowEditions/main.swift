import EditionPublication
import Foundation
import LiveEditions
import LiveRefresh
import PublicationControl

// Follows publications while an application writes them. Nobody calls `refresh` here; only changes that the database
// cannot report are announced with `check()` or `requestResync()`.
let examples = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
let root = FileManager.default.temporaryDirectory.appendingPathComponent("live-\(UUID().uuidString)")
defer { try? FileManager.default.removeItem(at: root) }

let press = try await LivePress(project: examples.appendingPathComponent("Reader/project"), root: root)
let publications = PublicationStore<PublishedEditions>(press.source)
let (reports, reported) = AsyncStream.makeStream(of: RefreshReport.self)
// Without a timer the output is the same in every run: no longest age, and a retry after the refused C that comes long
// after D. A server keeps the default.
let policy = RefreshPolicy(maximumAge: nil, firstRetry: .seconds(30))
let live = LiveRefresh(publications, following: press.database.releases(), policy: policy, report: { reported.yield($0) })

func nextReport() async -> RefreshReport? { await reports.first { _ in true } }

func show(_ step: String, after report: RefreshReport?) async throws {
    let (output, failure) = await publications.state()
    let reasons = report?.reasons.map(\.rawValue).sorted().joined(separator: ", ") ?? "none"
    print("\(step)\n  refresh \(report?.number ?? 0), reason: \(reasons)")
    let text = try output?.passage("lamp", in: "en")?.text ?? "nothing"
    print("  serves \(output?.descriptor.publication ?? "-"): \(text); editions: \(output?.served.editions.sorted().joined(separator: ", ") ?? "-")")
    if let failure { print("  refused: \(failure)") }
}

try await press.publish("A")
let running = Task { await live.run() }
try await show("A is there when the reader starts", after: await nextReport())

try await press.publish("B")
try await show("B is announced, then its rows are committed", after: await nextReport())

// Another table: no refresh. The next report has the next number.
try await press.database.recordVisit("one")

try await press.publish("C", broken: true)
try await show("C is committed with a passage by an unknown person", after: await nextReport())

try await press.publish("D")
try await show("D repairs it", after: await nextReport())

try press.publisher.permit(["en"])
live.check()
try await show("the German edition is withdrawn, and the host calls check()", after: await nextReport())

try press.announce("E")
try await press.writeOutsideTheStore("E")
press.database.store.requestResync()
try await show("E is written with raw SQL, and the writer calls requestResync()", after: await nextReport())

running.cancel()
await running.value
await press.database.close()
print("the reader has ended; it still has publication \(await publications.current?.descriptor.publication ?? "-")")
