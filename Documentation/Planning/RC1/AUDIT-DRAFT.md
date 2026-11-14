# Repository audit for RC1 planning

28 October 2026 · discussion draft · source `5407bbfd2845af8cd4d4123ab9b594c2d82ffedf` · branch `codex/w00-w01-core`

We have a tested Core and private physical-storage foundation. We do not yet have a usable public content-compilation and storage package family. The architecture still matches the agreed ownership boundaries, but the remaining work is a release programme across public services, native engines, compiler semantics and qualification. Continuing with isolated private codecs alone would postpone the first useful end-to-end product too far.

The recommendation is to repair the trust foundation first, settle the real upstream bindings immediately, and then build complete public vertical slices. Keep the original CAP-01–CAP-15 scope as the default RC1 target until we explicitly approve a narrower claim. A Mac-only primitive preview can be an intermediate milestone; it must not silently become full V1 acceptance.

This is our planning baseline. It makes no new specification decision, public API change, dependency migration or release claim. Original packets and historical evidence remain authoritative. The unrelated untracked `Documentation/Specification/S15.zip` is preserved.

## What is present

| Area | Current source and evidence | Remaining boundary |
|---|---|---|
| Package architecture | 16 products, 27 ordinary/private targets, 17 root test targets, 239 public owners; Core → JSON; Storage → Core/JSON/private digest; digest → Crypto | 24 ordinary targets still contain explicit compile guards. No root Liquid/Vapor dependency or new public codec product was introduced. |
| Core | All 95 specified local Core declarations; exact IDs, presence, typed paths, resident values, descriptors/carriers, policies, ledger/leases/escrow and first-cause/disposition helpers | Declaration and local helper qualification do not supply production schema, store, sealer or host gateways. Two operational defects remain open. |
| Crypto | Actual SHA-256 and incremental SCCD domains through selected public Crypto | No native-engine, accepted artifact or seal authority follows from a digest. |
| Private Storage | SCCV, SCCK, canonical SCCP/SCCT, two closed row codecs, finite complete value directory, typed root/directory artifact pair and complete identity projection/validation/lookup | All 30 public Storage owners remain absent. No descriptors/node-semantics/product/reference/view/schema/evidence/plan/policy/authority table family, complete manifest/SCCC, public memory store, reader/pin or SQLite store exists yet. |
| Schema, acquisition, providers, compiler, representations/media, facade and CLI | Contracts, fixtures, topology and explicit guards | Their actual production services remain to be implemented. A test fixture provider is not a filesystem/HTTP/SQLite backend. |
| Separate Liquid/Vapor integration | Scaffold and a precise sibling interface handoff | Five public adapter owners remain pending; exact registry, rich environment and host migration are separate gates. |
| Qualification | CC08 has exact-source Mac debug evidence for 86 Storage / 56 Core / 14 Portable tests, 92 digest plans, 129 public and 10 constructor access refusals | These counts do not qualify all public services, full root, native durability, other platforms or release. New audit runs are listed separately in `evidence-summary.json`. |

The complete mutable obligation register has **62 inProgress and 1,064 notRun rows, with zero whole obligations completed**. That describes coordination state, not a percentage of implementation. The 144 other public owners include 139 root owners and five separate adapter owners. No complete CAP family is release-qualified.

The machine census covers every root target, all 239 owners, all 1,126 obligation keys/source hashes, all 23 tasks and all 15 capabilities. Manual review focuses on implemented authority/accounting/lifetime paths, the CC08 delta and release-critical composition; the prior whole-codebase audit is reused only for unchanged source. This is same-author engineering review, not independent security certification or an executed proof of every normative sentence.

## Findings and release gaps

### RCA-01 Ledger topology is outside finite admission

**P1 · reproduced implementation defect · existing AUDIT-01 remains open.** `BudgetLedger.swift` allocates an ancestor array in `chain()` under the domain mutex and allocates new nodes/cap dictionaries in `child()` without topology admission. The original real-module probe creates 1,024 descendants with zero work, operations and retained-byte caps, with all usage still zero. The source is unchanged; the current audit driver refreshes that observation on the new compiler tuple.

Before widening operational claims, give node/depth/metadata ownership a finite admitted bound and remove proportional unadmitted allocation from locked paths. Preserve atomic ancestor changes, irreversible cumulative spend, escrow and final lease release after close. This requires a cost/ownership contract refinement, not a weaker boundedness promise.

### RCA-02 Effective cancellation policy is lost

**P2 · reproduced implementation defect · existing AUDIT-02 remains open.** The policy accepts/tightens a quantum down to 1, but the ledger drops it and the JSON bridges select their local quantum up to 1,024. The actual encode probe observes requested 1 and executed 1,024. Carry the effective minimum through scopes and opaque-call options, or reject unsupported stricter admission explicitly. Requalify affected cost schedules; do not rewrite historical observations or claim native preemption.

### RCA-03 A clean checkout corrupts the exact fixture basis

**P1 · current fresh-checkout reproduction.** `* text=auto` normalizes 20 CRLF fixtures in Git. The current working originals pass the historical-byte audit; a real clean checkout of `5407bbf` fails it. The differing bytes predate CC01. We must correct byte-preserving attributes and commit the already retained original bytes, with an explicit old/new blob crosswalk and a passing fresh-checkout audit. The immutable inventory and original target bytes must not change to fit Git's normalized representation.

### RCA-04 The coarse task order hides Compiler build prerequisites

**P2 · coordination gap.** The module graph is acyclic, but Compiler already depends on `_ContentURLSupport`, `_ContentHTMLSupport`, CContentHTML and CContentMedia. URL support belongs to T13, HTML support to T16, and full T16 acceptance itself waits for Compiler. Following aggregate task order literally would stall the first compiled Compiler slice.

Split early real URL/HTML/media/native support from later HTTP/representation/media integration acceptance. Keep the 16/27 graph and owners. No empty target or copied helper is needed. Native work is on the critical path for Compiler builds, even while public Core/Schema/Acquisition/Storage can progress independently.

### RCA-05 Upstream availability has changed, but the required contracts are not all satisfied

**P2 · current source and published-ref inspection.** Our lock remains at Swift-JSON `1a0306d…`, which lacks JSONTransform. Published Swift-JSON main is now `8557badef562cf2f059e964c113d4a7f60ecbe6c`; its manifest and real sources expose `JSONTransformProgram.compile`, synchronous guarded execution, native output handles, limits and reports. The clean local JSON checkout is an older candidate `15aa7e4…`. Neither has been adopted here.

The inspected public transform surface compiles query source; it does not expose the required canonical program codec or a dedicated generation/owner ordinal-token channel. Its `tokens` limit counts compiler query tokens, not content membership tokens. A product with the right name is insufficient. Replace the blanket “upstream absent” planning assumption with an explicit S04 binding/contract-gap and migration work item. Do not invent a second evaluator or silently weaken S13's complete sections.

Liquid has local exact-registry/render/inspection work at `f1626c3…`, while published main remains `80fc06c…`. The local Vapor response at `d64691c…` still pins Liquid `fb81cf4…` and Vapor `88754c7…`; published Vapor main remains `2bdfb66…`. The handoff explicitly identifies seven missing closed-rich capabilities. Exact registry is useful local work, not rich-host completion, and its independent failed conformance observations remain open. No unpublished local source path is a release dependency override.

### RCA-06 Private qualification profiles do not establish stock-policy usability or production scale

**P2 · qualification gap, not a claim that a local cap is wrong.** The 80-record long-key CC08 producer reads 3,622 proof objects / 42,950,363 bytes and spends about 1,398,197,300 logical work units. Its test helper explicitly uses 100,000,000,000 work, 1,000,000,000 numeric work and 1,024-byte logical IDs. Stock build defaults use 1,000,000,000 work and 256-byte logical IDs. Larger finite test profiles are valid stress qualification, but do not prove this input is supported under stock defaults.

Define representative RC1 workloads and run them under the actual default and documented tightened profiles. Preserve the finite resident profile and all smaller bounds. Measure repeated proofs/full unreported call costs before selecting optimizations, additional spool/replay/external-sort lanes or new defaults. Refusal under a smaller policy is legitimate; hidden escalation and unbounded-streaming claims are not.

### RCA-07 Public carrier ownership must be completed before exposure

**Release integration gate.** The existing Core `ContentArtifactRecord` has no retained context/dependency owner. CC07/CC08 correctly keep their results private with real bundles and leases. That carrier must not become the public bridge unchanged merely because its declaration exists. Complete the private retained region and owning gateway contract before public artifacts/manifests/readers emit it. Similarly, physical root/identity completion cannot substitute for schema/semantic qualification: public records must still contain objects and IDs remain explicitly authored.

### RCA-08 Current indexes and principal documentation still drift

**P3 · partly corrected in CC08.** Canonical task states now match progress, and Storage navigation is current. Root README still says no Content implementation exists, Core's dependency note is stale, test-family indexes still say notImplemented for real mirrored families, and the older artifact A11 register uses five descriptive aliases rather than actual constructor IDs. These need one current claim/coverage authority plus historical crosswalks. Refreshing documentation must not promote any unqualified capability.

### RCA-09 Reproducible qualification needs operational infrastructure

**P2 · current host observation.** CC08 used Swift 6.4.0 in Xcode-beta; the installed host now uses Swift 6.4.2 in Xcode 27.2. The old developer path is gone. Initial audit script creation failed for disk space. Only named reproducible generated caches were reclaimed; retained products/evidence and the user's archive were preserved. A later capacity check admitted bounded builds/runs on the actual new tuple.

Treat toolchain discovery, minimum free-space admission, per-run artifacts, sequential large captures and nonempty test discovery as CI prerequisites. One exploratory Python discovery hit the wrong directory and ran zero tests; it is retained as invalid evidence and was corrected to the actual ten-test suite. No successful exit from that empty run counts as a pass.

## Specification assessment

The central design has held up: exact JSON ownership, explicit roots, separate presence/error states, one evaluator, closed issuer authority, complete tails before acceptance, first-cause history, ancestor escrow/leases, separate sealing/activation, full-token CAS and truthful native/host/platform claims remain valuable. No evidence justifies removing these guarantees.

The learning argues for additive clarifications and implementation decisions: finitely admitted ledger topology; observable effective policy; byte-preserving source materialization; explicit private/public profile boundaries; a real S04 binding against the now-present engine; expanded scheduling beneath the fixed target graph; and representative default-policy workloads. A narrow RC1/platform/scale claim would be a product decision with a supersession/claim crosswalk, not a quiet edit to immutable packets. See `DECISIONS-DRAFT.md`.

## Fresh execution on the current host

The audit used explicit Xcode 27.2 at `Xcode.app`, Swift 6.4.2 (`swiftlang-6.4.2.1.9`), SDK 27.2, language mode6 and owned deployment floor27. Storage's actual root target build passed. The 56 Core,14 Portable,86 Storage tests and92 digest plans passed on that tuple; the six-observation private driver reproduced RCA-01/RCA-02 and four numeric positive/negative controls. The ten real evidence-admission tests and both four-check scaffold suites passed. Public129/constructor10 checks are reused only from unchanged-source CC08's original6.4.0 tuple; they were not rerun here.

The full root build returned exit1 at `Sources/ContentCollectionsSQLiteStore/Scaffold.swift:2`. The24 guarded-target count is source inventory, not24 separately reached compiler failures. Readiness enforcement returned3 as expected. An actual fresh clean checkout returned1 from the immutable-byte audit. Original failures and an invalid zero-test discovery remain in the bounded evidence; none is reclassified as a feature pass.

## Readiness judgment

The repository is suitable for the next implementation programme, not RC1 release. Full root build, public service lifecycles, native source/allocator/namespace closure, durable state/races, the complete atlas, host contracts, complete public consumers, optimized/sanitizer/platform qualification and benchmark baselines remain open. We should close these through user-visible milestones, keeping exact evidence and an internal decision ledger, rather than wait for another control-tower dispatch.

## Source and authority references

- [Architecture authority](../../Architecture/AUTHORITY.md), [canonical task waves](../../Implementation/WAVES.md), [current progress](../../Implementation/progress-v1.json) and [CC08 scope](../../Implementation/CC08-NOTES.md).
- [S14 ledger](../../Specification/S14/specification/S14-BUDGET-LEDGER.md), [S14 accounting](../../Specification/S14/specification/S14-SIBLING-ACCOUNTING.md), [S09 artifact profiles](../../Specification/S09/specification/S09-ARTIFACT-PROFILES.md), [S15 platform lanes](../../Specification/S15/specification/S15-PLATFORM-LANES.md) and [acceptance](../../Specification/S15/specification/S15-ACCEPTANCE-AND-RETURN.md).
- [Actual ledger source](../../../Sources/ContentCollectionsCore/BudgetLedger.swift), [record carrier](../../../Sources/ContentCollectionsCore/GenerationMetadata.swift), [identity owner](../../../Sources/ContentCollectionsStorage/IdentityIndex.swift) and [stress profile](../../../Tests/ContentArtifactCodecTests/CC08IdentityTests.swift).
- Published Swift-JSON at observed immutable main: [manifest](https://github.com/ThorFuchs/Swift-JSON/blob/8557badef562cf2f059e964c113d4a7f60ecbe6c/Package.swift), [program API](https://github.com/ThorFuchs/Swift-JSON/blob/8557badef562cf2f059e964c113d4a7f60ecbe6c/Sources/JSONTransform/JSONTransformProgram.swift), [execution/output API](https://github.com/ThorFuchs/Swift-JSON/blob/8557badef562cf2f059e964c113d4a7f60ecbe6c/Sources/JSONTransform/JSONTransformExecution.swift). This is source inspection, not a selected dependency or passing Content integration.
- [Local sibling identities](local-sibling-identities.json), [published refs](upstream-public-refs.json), [actual fresh-checkout byte reproduction](fresh-checkout-bytes.json), [reached evidence](evidence-summary.json), and [full audit logs](../../../Evidence/runs/rc1-audit-2026-10-28/).
