# S00 Reconciled architecture baseline

**Status:** specified working architecture v1.0 reconciled candidate, revision 1. This is a logical/specification baseline, not an implemented release.

## Authority and lifecycle

Swift Content Collections is a renderer-independent semantic content compiler. CAP-01–CAP-15 in the scope packet remain the full product scope. The full source contracts under canonical remain binding detailed inputs; this overview does not weaken them. Historical API sketches remain provisional where their assigned specification chapter is unfinished.

The host declares an atomic build scope, grants, sources, authored target modes, schema strategies, derived products, consistency predicates and budgets. Providers acquire, decoders/direct-record adapters admit exact values, and extractors complete their declared scope. The single-owner coordinator issues a completed envelope only after matching terminal evidence.

F01 binds separately allowed origin facts. F02 preserves branch-specific views over compatible shared acquisition. The compiler executes authored JSONTransform materialization, coordinates the F03 stage DAG and dependency ledger, and applies F04 target schema/semantic qualification.

F05 accepts a complete immutable candidate only after evidence and artifact closure. Sealing and activation are distinct. Activation atomically commits generation authority and schema pins against the expected predecessor. Readers pin one generation. Publishers own their downstream release transaction.

## Consolidated invariants

| ID | Logical obligation |
|---|---|
| BL-01 | Useful without HTML, Liquid, Vapor or websites. |
| BL-02 | Exactly two authored owning root modes: document and records. |
| BL-03 | Swift-JSON owns exact JSON and general algorithms; this compiler owns content semantics. |
| BL-04 | Provider, decoder and extractor roles are separate; pure transforms/schemas have no ambient I/O. |
| BL-05 | The host grants scoped authority; configuration is not permission and secrets are private. |
| BL-06 | Payload, source facts, hints and optional origin bindings remain separate. |
| BL-07 | Source identity, source coordinates, stable content IDs and generation-local addresses differ. |
| BL-08 | Exact scalar/key/numeric identity, presence and authored ordering are preserved. |
| BL-09 | Sessions are single-owner and bounded; useful prefixes do not prove terminal completion. |
| BL-10 | Cancellation/failure abort; successful selection completes all validation required by its scope. |
| BL-11 | Shared acquisition preserves independent branch semantics and completion. |
| BL-12 | Backpressure, finite staging or revision-qualified replay bound work; no lossy broadcast. |
| BL-13 | One public JSONTransform evaluator; no private query/transform fork. |
| BL-14 | A declared acyclic stage DAG is not a third content topology. |
| BL-15 | Inheritance, join cardinality, unmatched handling and output order are explicit. |
| BL-16 | Views reference qualified entries; newly materialized targets receive their own qualification. |
| BL-17 | Positive, absence and membership dependencies govern reuse; unknown read sets recompute. |
| BL-18 | Every owning target has one compiled Draft 2020-12 schema; source-domain checks are separate. |
| BL-19 | Authored, declaration-generated, bootstrap and frozen schema authority are distinguishable. |
| BL-20 | First inference describes completed observations and discloses weakness; no invented business meaning. |
| BL-21 | First freeze commits with activation; refresh cannot silently widen a frozen schema. |
| BL-22 | Effective descriptors use actual applicable context and conflict policy, not raw declarations. |
| BL-23 | Schema annotations do not mutate content, grant authorization or certify output trust. |
| BL-24 | Identity, references, descriptors, required views, representations and resources have separate checks. |
| BL-25 | Representations are prepared and context-qualified; byte equality does not erase policy identity. |
| BL-26 | Coverage, consistency, qualification and activation are independent; freshness is separately stated. |
| BL-27 | Required receipts bind plan/build/attempt/input versions and designated issuers. |
| BL-28 | Hashes, ETags, timestamps or completed joins cannot invent coordinated upstream snapshots. |
| BL-29 | A seal closes over immutable, available, integrity-checked roots and all required artifacts. |
| BL-30 | Activation commits authority/schema pins together with a predecessor check. |
| BL-31 | Reads pin one generation; live handles retain artifact lifetime through recovery and GC. |
| BL-32 | Pre-activation failure preserves active content/schema authority; inactive seals are not current. |
| BL-33 | Applicable work, retention, staging, retries and expansion budgets are finite; excess fails. |
| BL-34 | Errors retain stage/disposition, bounded redaction and no error-as-content sentinels. |
| BL-35 | Reproducibility includes all relevant policy/engine revisions; Swift Hasher is not persistent identity. |
| BL-36 | Hosts prepare finite resident environments; Liquid owns grammar/vocabulary and getters never acquire. |
| BL-37 | Generation activation and website/files/CDN publication are separate transactions. |
| BL-38 | Actual adapter/platform evidence governs support; product declarations do not establish capability. |
| BL-39 | Native host extensions are trusted code; in-process grants are not a native-code sandbox. |
| BL-40 | Real Swift external-consumer qualification precedes public API/release freeze. |

## Semantic and evidence planes

Canonical validation uses exact JSON. Immutable addresses, applicable descriptors, admitted facets and references provide the semantic plane. Prepared derivatives carry output policy/context. No plane silently replaces another.

A document may be any JSON value. Records contain objects, may be anonymous, and have explicit order. Stable IDs are optional authored metadata. Typed value paths and schema item-pattern paths cannot collide.

Selected-scope verification is coverage. Revision stability and snapshots are consistency predicates. Unsupported stronger requirements fail explicitly. A seal describes the constructed result, not editorial truth, future freshness or globally synchronized upstreams.

The in-memory store is a reference implementation. SQLite remains the preferred native metadata candidate; S08/S09 must select the exact transaction/blob durability protocol. New runtime proofs were unnecessary for this tranche.

## Downstream specification owners

S03 owns session/receipt signatures; S04 actual transform calls; S05 schema/annotation resolution; S07 facets/converters/resources; S08 encoding/manifests; S09 persistence/read recovery; S10/S11 backends; S12/S13 hosts/CLI; S14/S15 diagnostics, counters, platform support and qualification.

