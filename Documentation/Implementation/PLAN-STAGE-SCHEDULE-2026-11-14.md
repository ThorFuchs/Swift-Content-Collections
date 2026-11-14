# Private plan-stage scheduling observation

The Compiler owns a new package-only stage scheduling helper. Given borrowed
stage identifiers and dependency identifiers, it detects exact duplicate
names, unresolved references and cycles, and chooses the next ready stage by
unsigned UTF-8 byte order. Composed and decomposed Unicode spellings remain
distinct. Repeated edges have ordinary graph meaning; this helper does not
decide whether a particular authored codec permits their declaration.

The helper enforces S13's 65,536 graph-node, 262,144 graph-edge and 256-byte
name ceilings as well as actual ancestor clamps. It charges stages and work,
checks cancellation while inspecting names, resolving edges and choosing
ready nodes, reserves scratch and output before constructing its indexes,
and retains the output lease after the parent scope closes. Output traversal
is a synchronous borrow; a caller retaining an independent copy must admit
that copy under its own owner. The deliberately simple algorithm can exhaust
work before reaching the maximum permitted graph size; the profile ceilings
are not a throughput or successful-admission claim.

This helper does not parse an authored plan, resolve typed cross-namespace
references, construct the complete execution graph, validate producers,
classify payloads, bind eleven typed sections or issue a plan revision. No
admitted plan, source envelope, semantic seal, generation, pin or exposure is
created. The Compiler scaffold stays in place. This is independent work
toward admission, not an accepted admission or a supported public API.

The source-compiled private diagnostic linked the current helper against
existing actual Core/JSON modules on Mac arm64 with explicitly selected Xcode
27.2, Swift 6.4.2 and macOS SDK 27.2. Debug and optimized runs each reached
`PLAN_SCHEDULE_001`–`007`: deterministic readiness and exact Unicode,
duplicate/missing/cyclic references, repeated/empty cases and identifier
bounds, exact retained capacity and lifetime, ancestor/zero-work limits,
cancellation with preserved signal, and fixed graph/name over-limit cases.
The 256-byte name boundary was exercised; successful execution at the maximum
node or edge count was not. A separate external typecheck could not name the
package-only helper. Its first attempt failed earlier due to a restricted
module-cache path; the successful access-control observation uses an explicit
task cache. This is not a clean external SwiftPM consumer or a compiled root
Compiler target.

An actual Compiler-target build against the cached root graph reached the
intentional HTML and media native guards. A separate earlier attempt failed
while fetching dependencies because network resolution was unavailable; both
logs are retained. The root selected lock and existing graph remain unchanged.
The task-run evidence records source, binaries, compiler tuple, lock, reached
assertions and both failed build attempts under
`Evidence/runs/rc1-plan-schedule-2026-11-14/`.

The next admission owner must assemble the complete typed graph from actual
resolved plan sections and registrations, verify one owning producer and all
typed dependency/capability rules, and bind canonical bytes and policies before
issuing anything. The source session still needs its public opening, concurrent
final cleanup and complete attempt-bound terminal evidence. Native closure,
S04, Liquid and Vapor remain separate visible gates.
