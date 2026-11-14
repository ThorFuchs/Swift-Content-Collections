# Swift Content Collections

A Swift package family for acquiring typed content, compiling declared collections, validating schemas, sealing immutable generations and reading them under explicit ownership and finite budgets.

**Implementation in progress; full RC1 is not ready.** Core contains real exact-value/identity/presence contracts, failures, shared ledger/escrow and resident ownership. Storage has private finite SCCV/SCCK/SCCT, directory, artifact-pair and identity-index primitives. Their exact Mac evidence does not qualify public Storage/Compiler services, native backends, other platform lanes or release.

The fixed graph has 16 products, 27 ordinary/private implementation targets, 17 root test targets and 239 public owners. Unfinished boundaries retain compile guards. Start with [current status](Documentation/Implementation/CURRENT-STATUS.md), [AGENTS.md](AGENTS.md), [architecture authority](Documentation/Architecture/AUTHORITY.md) and the [development process](Documentation/Decisions/0001-lean-development.md). Historical [CODEX_KICKOFF.md](CODEX_KICKOFF.md) and specification packets remain unchanged. Current work follows the dependency DAG and scoped evidence, not a declaration or suite total.

## Repository map

| Path | Purpose |
|---|---|
| `Package.swift`, `Sources/`, `Tests/` | Concrete SwiftPM topology and named implementation boundaries |
| `Documentation/Specification/S00-S02` through `S15` | Complete unchanged earlier packet contents, including original canonical corpus and evidence |
| `Documentation/Architecture/` | Current authority, scope, graph and fixed decisions |
| `Documentation/Contracts/` | Navigation to actual normative interfaces, profiles and sibling gates |
| `Documentation/Implementation/` | Tasks, all obligation/API mappings, checks, progress and return contract |
| `Dependencies/`, `Vendor/`, `Legal/` | Immutable candidates, actual-lock procedures and notice requirements |
| `Fixtures/` | Convenient copies of every stage's fixtures, with source inventory |
| `Examples/`, `Tests/Portable/` | Separate public-consumer/early-test packages; copied outside the source tree for qualification |
| `Integrations/` | Separately distributable Liquid adapter scaffold; no root dependency |
| `Benchmarks/` | Separate SwiftPM executable package and S15 workload contracts |
| `Scripts/`, `.github/workflows/` | Executable static audits, honest execution records and explicit qualification gates |

## Starting commands

From this root, run `python3 Scripts/audit_scaffold.py` and `python3 Scripts/preflight.py`. With a suitable installed Swift 6.4 toolchain, run `env -u SWIFTCI_USE_LOCAL_DEPS swift package dump-package`, then `env -u SWIFTCI_USE_LOCAL_DEPS swift package resolve` and `python3 Scripts/audit_lock.py`. Record the actual toolchain and complete resolver output. Package.resolved is the actual selected nine-pin resolver lock. Native.lock and native engines remain unimplemented gates; candidates are source inspection, not vendored native closure.

For the implemented Core boundary, `swift build --target ContentCollectionsCore`, `swift test --package-path Tests/Portable`, and `python3 Scripts/run_external.py --consumer core --output <fresh-absolute-directory>` are the independent public boundary. The consumers require a clean committed root checkout. They explicitly seed the actual root lock, verify resulting resolver pins, admit observed free staging space and serialize build/retention. Run Core and Storage consumers sequentially. The full native build, CLI, media and atlas suites become executable as their tasks finish. See CHECKS.md for exact planned commands and evidence requirements.

## Dependency and support status

The manifest uses five direct S15 candidates: Swift-JSON revision 1a0306d, NIO exact 2.104.0, NIOSSL revision 15e0b9e, Crypto exact 5.0.1 and WebURL revision 9306a96. Full values and inspected closure candidates are in Dependencies/candidates-v1.json. Even Core-only consumers resolve root package dependencies; compilation remains product-specific. Ordinary builds must use vendored native source once prepared, without downloads or system-engine substitution.

Swift language mode is 6, tools version 6.4, declared Apple floors macOS 27/iOS 27. Later implementation work has executed scoped Swift tests on macOS; see [current status](Documentation/Implementation/CURRENT-STATUS.md) and its linked records. Native stores and decoders, other platform lanes and full release qualification remain open. The earlier S16 authoring environment had no Swift/Clang toolchain; its historical observation is not the current test status.

Required public JSONTransform/S04 is absent at the selected sibling pin. Swift-JSON 1.9.0 supplies a public candidate interface, but its Content integration, accounting and provenance migration remain unqualified. The separately distributed rich Liquid adapter and coordinated Vapor host also remain unqualified. Full Compiler integration and dependent atlas work remain gated. No local transform evaluator or ordinary-object rich-value fallback is allowed. Candidate pins become release claims only after actual resolution/build, source/notice closure and the required tuple-specific checks.

The scaffold selects Apache-2.0, aligned with Swift-JSON. See LICENSE and Legal/README.md. No remote publication, release or external messaging is implied by local implementation.
