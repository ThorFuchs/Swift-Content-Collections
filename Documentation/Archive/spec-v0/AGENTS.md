# Repository instructions for Codex

Implement the specification as a complete SwiftPM package family. This is an implementation scaffold with explicit compile guards, not a working library. Work autonomously on dependency-independent tasks. Keep unresolved product-policy questions and real upstream gates visible. Do not ask the owner to confirm routine implementation choices already bounded by these contracts.

## Read and authority

Start with CODEX_KICKOFF.md, Documentation/Architecture/AUTHORITY.md, Documentation/Implementation/WAVES.md and task/obligation/API registers. Read each component's complete normative chapter before its implementation, including later S14/S15 refinements. The full original corpus is under Documentation/Specification/S00-S02/canonical. Historical packets are immutable evidence: do not edit them to disguise a failing obligation. Corrections belong in a new explicit decision with a supersession crosswalk. Source snapshots and Python checks establish only their stated evidence level.

## Ownership and package boundaries

Keep the 16 products and 27 ordinary/private target graph in Documentation/Implementation/module-graph.json. The 17 test targets are additional. Do not add a public product or move one of the 239 type owners without an explicit recorded design change. Facade aliases/forwards are explicit, with no duplicate nominal types and no underscored exported imports. Core depends only on public JSON. Storage must not import Compiler. JSON authoring uses an explicit JSON import. HTTP transport and native internals do not leak into public models.

Root dependencies exclude Liquid, Vapor and Swift-Liquid-Vapor. The adapter is a separate package/repository scaffold under Integrations; its five owned public types remain in the shared API register. External consumers are independent packages compiled outside root/sibling source trees against a clean root checkout. An explicit checkout path for the unpublished root is permitted; sibling source overrides and hidden SwiftPM mirrors are not.

## Use actual siblings and backends

Do not implement replacement JSON, exact-decimal, query, JSON Schema, transform, HTML parser, Markdown, YAML, TOML, XML or image engines. Use the selected public products and qualified private native closure. JSONSchema compileWithReport/validateWithReport are public report routes; packageWorkMeter/OperationContext are not callable by this package. JSONTransform is absent at the selected pin: do not write an invented import, evaluator, JSON program codec or token/ordinal channel. Isolate T15 until the actual upstream contract exists. Do not treat ordinary Liquid objects as the required closed system value contract. Coordinate the separate Vapor pin migration explicitly; no root override.

Dependencies/candidates-v1.json records source-inspected candidates, not executed locks. Unset SWIFTCI_USE_LOCAL_DEPS. Produce Package.resolved with the actual resolver and audit it. A different transitively resolved version requires recorded review and appropriate checks; do not rename the candidate file. Prepare native sources and generate Native.lock from actual source, generated/config/notice hashes and toolchain tuples. Namespace every global native symbol; hidden visibility alone is insufficient. Use the shared private CSQLite, not system SQLite. SQLite amalgamation is generated from the chosen source and recorded Tcl/generator; sqlite.h.in is not an amalgamation. Normal builds must not fetch or generate mutable upstream source.

## Semantics and authority

Document and records roots are explicit. Missing, null, empty, failure and EOF differ. Exact scalar identities preserve spelling; generation-local ordinals/addresses do not become stable IDs. Do not inject IDs or synthetic wrappers. Atlas collection-name maps are fixture envelopes; their values are the actual roots. Only qualified owning gateways mint accepted seals, evidence, references, representations and media receipts. Public backend/parser reports are unqualified input. Grants are host-issued, operation/attempt-bound and finite; callbacks must not gain ambient I/O authority.

All required provider/decoder/extractor tails complete before a completed envelope. No source/parser/native error becomes missing, null, empty, successful EOF or optional omission, except the exact S07 eligible data-rejection policy. No resource/locale/native-bound failure falls back to Double or another parser. A false schema verdict may still return a complete actual report: settle measured work before reporting the data failure. Required unsupported capabilities fail admission.

## Budget, failure and lifetime discipline

ContentBudgetContext is synchronous and Sendable, with atomic ancestor charge/reserve/scoped/cancellation/allowance/snapshot behavior. Checked UInt64 ceilings are inclusive, zero denies consumption and target Int/native widths are checked. Cumulative spend is irreversible. Live leases follow actual owners and retain ancestry after scope close. Allowance admission includes spent plus pending at every ancestor; only a trusted invocation-bound report settles once and releases unused escrow. Caller-constructed statistics are not authority. Failed/unreported/ambiguous native calls consume their full allowance. Peak retained bytes are not current result footprint. No lock is held over await, native blocking or host callbacks.

Keep the first observed causal primary error. Preserve independent candidate/commit/output/cleanup facts. Unknown durable mutation has exit precedence 8; known output failure 7; late cancellation does not rewrite committed state. Cooperative cancel checks occur at owned work quanta at most 1024 and around await. Blocking native quarantine has four workers and queue four, retaining inputs/FDs/leases until actual return; no replacement-worker leak or async deinit. Logical bounds do not promise hard RSS, native preemption or disk quotas. Reject stronger unsupported requirements.

Default diagnostics use fixed approved fields/messages; no raw values, keys, paths, SQL, URLs or native Error.description. A digest is not redaction. Source, template and native host code are trusted host code with explicitly limited authority, not a sandbox. Deterministic output binds exact profile/order/time policy; pin the explicit reference time at host/render boundaries.

## Store, compiler and CLI

Follow S09 single-DB DELETE/EXTRA, short transactions, full-token CAS/idempotent request journal, explicit generation pins and quiescent exclusive recovery/GC. No WAL substitution, TTL pin reap or blind retry after unknown activation. Preserve active/history/real pins/publication roots. Storage owns the one canonical codec gateway; Compiler reuses it. Do not certify partial S04 payloads as admitted complete plans. S13 lowering binds all eleven sections, registrations, profiles and effective policy rules as specified.

Implement eleven CLI commands with strict named arguments, explicit grants and finite control files. prepare durably creates the fresh mode-0600 operation file before mutation and ends sealedInactive; it does not activate automatically. validate cannot create an eligible seal. verify checks the chosen stored closure, not upstream freshness. Export uses exact JSON or explicit tabular policy; file output is fresh owned sibling/no-replace with visibility and durability distinguished. stdout can partially fail. Preserve the full S13/S14 exit/disposition contract and signal handling.

## Work and tests

Use the task DAG; complete W00–W01 first. Replace a guard only while adding the actual owner implementation and meaningful positive/negative assertions. Do not create placeholder pass tests, skip required checks, forge fixtures/locks/reports or report an empty filtered suite as passing. Root test filters do not isolate native compilation; Tests/Portable and separate public consumers provide the early Core boundary. Test names/IDs and reached fault hooks must be linked to each applicable obligation, not just a suite label.

Run python3 Scripts/audit_scaffold.py after structural changes. Use python3 Scripts/preflight.py, actual SwiftPM commands and Scripts/audit_lock.py on a qualified host. The command plan is Documentation/Implementation/checks-v1.json. run_check.py captures execution observations; zero exit alone remains executedUnqualified until actual semantic/provenance review. run_faults.py/run_cli.py do not turn missing drivers or unreached checkpoints into success. Swift/native failures are implementation work; absence of Swift/SDK is a precise blocker, never a pass.

Read the return contract before ending a work tranche. Keep actual code/branch/lock/native/fixture/build identities, exact commands, complete bounded original evidence, changed APIs, test assertions, blockers and next tasks. Store local uncommitted runs under Evidence/runs; protect private raw evidence in an authorized return. Update progress separately from immutable normative packets. Only actual scoped evidence promotes a capability. S04 and rich-host blockers may remain while independent work progresses; they prevent full-repository/release completion.
