# S14 compatibility, public owners and qualification boundaries

Profiles are exact versioned contracts, not loose semantic-version ranges. A plan/artifact/native backend must declare its required codec, semantic and capability profiles. Unknown required versions, missing complete codecs, incompatible build options and unsupported target capabilities fail admission/open. There is no silent downgrade, content rescan under new defaults, automatic migration or alternate parser fallback. A source-inspected main commit is evidence; S15 selects a coherent immutable release pin and tests it through actual public consumers.

The stock CLI diagnostic catalogue is the exact builtin code set in this packet. An admitted custom owner-code registry requires its complete revisioned catalogue and matching closed diagnostic schema; it cannot add uncontrolled fields to the default envelope. The stock CLI projects an unmapped custom native error to upstreamFailure rather than emitting arbitrary code/message strings.

The compatibility matrix distinguishes authored envelope, canonical plan, SCCV/SCCD/SCCT/SCCC frames, storage schema/native profile, format/source semantics, schema annotations, representation/publication qualification, Liquid system extension and CLI result/diagnostic formats. A reader that understands framing but cannot execute a semantic profile may expose bounded opaque metadata only where S07/S09 explicitly permit it, under existing read authority. It cannot reconstruct a trusted handle, activate, render or claim semantic verification from that opaque view. Known optional surfaces remain unavailable with their recorded reason; unknown required dependency closure always fails.

Default expansion is versioned and included in the resolved canonical registrations/defaults snapshot. S14 scc-operational-v1 is a new policy choice, not an in-place rewrite of prior plan revisions. All complete requested caps and budget configuration use the existing S13 canonical configuration node codec. No floating JSON number or locale-dependent textual policy conversion is introduced. Every altered semantic option or implementation-sensitive qualifier revision changes its appropriate dependency identity. Host-effective tighter caps are recorded as operational evidence; they cannot expand what the admitted plan requested.

Store migration remains unsupported in initial V1. A future migration must create a separately specified verified destination with exact source/destination profiles and explicit activation/authority transition; it cannot mutate old pins/identities in place. Integrity verification can report “unsupported required profile” distinctly from corruption. Reopening a source with a new parser/profile is a new build, not migration of the accepted old generation. No total-repository macOS/Linux/WASM/iOS support is inferred from a pure Core target; each S15 capability lane states exactly which products/native backends it can build and qualify.

## Public contract targets

Existing 228 ownership rows are unchanged. Eleven Core types are added; root products remain 16 and targets 26. No telemetry, diagnostics, policy or global runtime package is added. ContentCollectionsCore imports its actual Swift-JSON carrier dependency and defines pure Sendable value/port contracts. Core does not import Acquisition, Storage, Compiler, Liquid or Vapor. The facade aliases the public Core contract types as with earlier milestones; separate Liquid types retain their separate repository owner.

| Type | Public semantic surface |
|---|---|
| ContentFailure | Error/Sendable immutable safe cause; code/category/phase/sequence/resource; no arbitrary Error payload |
| ContentFailureCode | Exact registered builtin constants plus closed admitted owner-code registry; no free-form policy authority |
| ContentFailureCategory | Closed categories in error catalogue |
| ContentOperationPhase | Closed phases in error contract |
| ContentOperationDisposition | Candidate/activation/output/cleanup facts; restricted mutation by executing owner |
| ContentDiagnostic | Bounded safe observation envelope; fixed message reference and numeric details |
| ContentBudgetAllowance | Opaque root/invocation-bound cumulative escrow; public close/consumeRemaining; measured settlement owner-restricted |
| ContentBudgetSnapshot | Immutable spent/pending/live/peaks and terminal code; observations only, never mutable ledger authority |
| ContentOperationalPolicy | Exact profile plus complete finite caps/local profile refs/deadlines; validates before issuing work |
| ContentCapabilityRequirement | Exact named profile/version/build/target requirement with requiredness and requested guarantee |
| ContentCapabilityEvidence | Source-inspected/built/runtime-qualified evidence record, exact build/pins/target/check digest; no grant or self-authentication claim |

ContentBudgetContext retains charge/reserve/checkCancellation/scoped and adds beginAllowance/snapshot. ContentBudgetMetric is the versioned shared roster. ContentBudgetLease retains idempotent region ownership semantics. ContentBudgetFailure remains the resource failure carrier and can project to ContentFailure without losing metric/limit/overflow or terminal scope. Concrete ledger implementations stay inside the existing executing owners: Acquisition's provider roots, Compiler's compilation roots and Storage's read/export/maintenance roots. They must use the same Core port semantics and qualify the same tests; they may share private implementation within allowed graph edges, but must not add a Core-to-owner edge or duplicate a JSON engine. Native host-request code composes one parent context for Storage/exposure and optional Liquid children.

A public host creates the finite operational policy and supplies a trusted ledger port to coordinator/read preparation APIs; defaults construct it through the respective owner service. A custom port is trusted host implementation, not an unforgeable framework guarantee. Public structs describing reports, capabilities and errors can be copied as observations. Restricted issuer handles, authority grants, pins, safe-fragment handles and settled allowance transitions remain controlled by their actual producers/verifiers. Serialization never upgrades observations into authority.

## Qualification evidence levels

sourceInspected means the recorded exact public files were read and their Git blobs matched. built means an actual external consumer compiled/linked at the exact target/build options/pins. runtimeQualified adds the named behavioral/fault/cancellation/resource cases with reproducible test commands/results and code revision. None implies all possible operations are qualified. A source-inspected record cannot satisfy a requirement demanding runtimeQualified. A declaration's own JSON cannot certify itself; the trusted host/CI attestation policy verifies evidence provenance. The initial evidence schema is a contract for those records, not a new signing protocol.

S15 owns native macOS/Linux lanes, Swift strict concurrency/lifetime compilation, public API consumer checks, allocation/report bridges, checkpoint/fault tests, privacy corpus and coherent dependency/build pins. S16 owns the complete repository tree, Package.swift/AGENTS/CI, implementation work order and Codex kickoff/return conditions. S04 remains blocked on the actual public JSONTransform package. Rich Liquid and Vapor, image/media qualification, hard-quota/isolation requirements and native atomic output remain explicit gates. S14 closes the shared specification choices; it does not mark the full repository ready or claim a runtime proof from its static fixtures.
