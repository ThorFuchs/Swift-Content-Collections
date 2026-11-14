# Roadmap to RC1

29 October 2026 · version 0.1, discussion revision 5 · scope/upstream route agreed; M0 begun; complete roadmap not yet committed

We should aim for a complete, usable package family with a defensible release claim. The immediate change is in how we sequence work: repair trust defects, resolve the actual upstream contract gaps, and connect the existing primitives to public workflows. Keep byte and failure semantics stable while qualification grows with each workflow.

On 29 October we agreed to keep the full original CAP-01–CAP-15 RC1 scope, with an earlier scoped Mac preview. The target remains 16 root products, 27 implementation targets, 239 public owners including the separate adapter, the original scoped platform requirements, and all applicable S00–S15 obligations. The owner then reported upstream acceptance/start of the1.8 request and authorized continuing independent Content work. M0 F01 byte preservation and F02/F03 control topology/quantum repairs are committed and scoped-qualified; F04 public carrier ownership remains next; [current status](../../Implementation/rc1-foundations-status-v1.json) records its exact scope. Input-scale and delivered S04 profile/qualification decisions remain open; no delivery date or dependency migration is implied. Earlier Mac debug evidence retains its exact source/build scope.

## Milestones and exit conditions

| Milestone | Concrete result | Main existing tasks | Exit condition |
|---|---|---|---|
| M0 Trust and reproducibility | Byte-preserving fresh checkout, bounded ledger topology, honored effective quantum, truthful current indexes and sustainable evidence capture | T00/T01/T02/T20 | Fresh checkout audits pass; zero/exact/deep/concurrent ancestry and lease-after-close tests pass; actual native options match tightened policy; no hidden profile/fixture changes. |
| M1 Real dependency contracts and build foundations | An agreed S04 binding candidate, selected rich-host work plan, actual native source preparation, URL/HTML/media support needed by Compiler | T03/T04/T13/T15/T16/T17/T19 preparation | Public-only dependency spikes reach their required contracts or enumerate precise remaining API gaps. Actual source/config/notices and real shims replace guards only with meaningful checks. No dependency pin or target-owner change is implicit. |
| M2 First complete public workflow | Direct native JSON and a small JSON/NDJSON source through admission, authored schema/descriptor qualification, supported primitive plan, inactive memory generation, public read/verify and exact JSON preparation | T05/T07/T08/T09/T14; T18 facade preparation | An independent consumer imports public products and builds, seals and reads an actual generation. Late malformed input, missing/null/wrong-kind, duplicate ID, quota and cancellation cannot issue acceptance. Every required plan section exists; a required unavailable transform is refused, never omitted. This is a bounded milestone, not full Compiler or RC1 acceptance. |
| M3 Complete semantic/compiler and canonical artifact model | Remaining typed row/context families, schema authority/inference/freeze, actual S04 materialization, identity/references/views/dependencies/reuse, full plan/manifest/receipt/seal closure | T05/T07/T14/T15 | Real evaluator plus public membership/channel contract; all eleven S13 sections and required typed payloads; exact manifests/SCCC/seal transport; absence/membership invalidation and late-failure tests; no caller-minted accepted artifacts. |
| M4 Durable store and read lifetimes | Shared private SQLite, preparation/seal persistence, full-token CAS/idempotent activation, pinned readers/continuations, quiescent recovery/GC | T03/T05/T06 | Real process/crash/reopen/race faults show old/new/unknown truth, DELETE/EXTRA/no-WAL semantics, journal idempotence and pin/GC safety. No in-memory substitute for durability. |
| M5 Complete source and format roster | Confined filesystem, real TLS/peer-aware HTTP, readonly SQLite source, JSON/NDJSON/CSV/TSV/text/YAML/TOML/XML/Markdown pipelines | T08–T13/T16 | Complete provider/decoder/extractor tails, source triads and fanout/replay; strict numeric/key/order mapping; directory/SQL/peer/redirect/retry races and late source errors; actual selected engines. |
| M6 Qualified products and host preparation | Descriptor/facet/body/resource/representation associations, real HTML/URL/Markdown qualifiers, all five media profiles, bounded exposure/publication preparation | T01/T05/T14/T16/T17 | Actual engines, allocator/worker/queue/cancellation tests and supported placement/context receipts. Whole admitted resident subtrees retain metadata and lease owners. No rendering-time I/O or invented trust. |
| M7 Complete application surfaces | Explicit facade, eleven-command CLI, exact JSON/tabular exports, separately distributed rich Liquid adapter and coordinated Vapor/resource consumer | T18/T19 | Real public library/CLI/host consumers; strict named arguments/grants/control files; durable operation file before mutation; EPIPE/disk-full/unknown commit/signal dispositions; exact registry and rich propagation matrix. Root remains renderer/server-free. |
| M8 RC1 qualification and freeze | Complete declared tuple/feature matrix, atlas/counterexamples, public surface and symbol closure, optimized/sanitizer runs, correctness-gated benchmarks, notices and compatibility decisions | T20/T21/T22 | Every applicable obligation has reviewed exact evidence or an approved claim exclusion; all required gates for the selected RC1 claim pass. Fresh-checkout root build/test/consumers reproduce. Remaining blockers cannot be renamed passed. Publication/tagging remains a later explicit action. |

These are acceptance milestones, not a requirement to finish every row serially. M1 support preparation and schema/acquisition/storage work can overlap after the relevant M0 repairs. Native source preparation, the S04 contract and rich-host contracts should start early because they can determine the critical path. M4/M5/M6 can progress around a proven M2 spine. M8 coverage and platform discovery start early, while final acceptance waits for complete implementations.

The simplified acceptance path is below. Early preparation can proceed before a milestone is accepted; the work-package graph carries the precise prerequisites.

```mermaid
flowchart LR
  M0[Trust and reproducibility] --> M1[Dependency and native foundations]
  M0 --> M2[First public workflow]
  M1 --> M2
  M2 --> M3[Full semantics and artifacts]
  M2 --> M4[Durable store]
  M2 --> M5[Source and format roster]
  M2 --> M6[Representations and media]
  M3 --> M7[CLI and rich hosts]
  M4 --> M7
  M5 --> M7
  M6 --> M7
  M1 --> M7
  M7 --> M8[RC1 qualification and freeze]
```

## Work packages beneath the milestones

| ID | Owner and deliverable | Prerequisites | Required witness |
|---|---|---|---|
| F01 | Correct Git serialization of exact fixtures and preserve original byte inventories | None; approved D02 | New committed-blob crosswalk and actual fresh clone passing the immutable audit. |
| F02 | Core topology/metadata admission and bounded locked traversal | Approved D03 | Root/child/descendant zero/exact/overflow/deep/concurrent/close/release tests; no unbounded locked allocation. |
| F03 | Effective quantum inheritance, snapshots/bridges and cost-profile impact | Approved D04 | Actual JSON/Crypto/native options and checks at requested tighter quantum; failed-call full debit and first cause preserved. |
| F04 | Public carrier retained regions, claim/index cleanup and evidence infrastructure | F02/F03 | Public/negative constructor checks; actual owner lifetime; source-bound nonempty discovery; bounded per-run artifacts/disk admission. |
| U01 | S04 public-contract spike against a fixed inspected public JSON revision | None; no pin migration yet | Compile/evaluate/report/cancel/output lifetime; canonical program encoding and owner ordinal/token channel resolved explicitly. Preserve one evaluator. |
| U02 | Liquid exact/rich contract and coordinated adapter migration plan | None; ordinary/exact work inventoried | Exact-registry failure reconciliation; seven missing rich capabilities; public environment/render/propagation API; actual selected published candidate and independent consumers before migration. |
| N01 | Private filesystem + generated/prefixed SQLite closure | T03 source selection; F04 capture | Source/config/generator/license/symbol/allocator identities and real OS/SQLite smoke tests. |
| N02 | Early WebURL, Lexbor HTML and media build-owner implementation | Source selection; F02/F03 | Real private URL/HTML/media APIs and shims through existing graph; no guard removal for an empty shell. |
| N03 | Remaining YAML/TOML/XML/cmark and complete media native profiles | Source selection; F02/F03 | All declared backend flags/limits/namespace/notice closures and real error/terminal tests. |
| P01 | Schema/descriptor authority and actual public JSONSchema reports | F02/F03 | Authored schema first; then inference, applicable annotations, empty/sparse/heterogeneous cases, bootstrap/frozen authority and false-verdict report settlement. |
| P02 | Acquisition single-owner coordinator and direct/native input routes | F02/F03/T04 primitive | Explicit grants/session/attempt identities, matching triad/tails, fanout/backpressure/staging/replay and complete terminal receipts. |
| P03 | Independent Storage row/context codecs and public store/read contracts | F04 | Complete independent typed codecs and metadata/lease contracts; owner-dependent payload/acceptance stays with C01/C02. No arbitrary backend rows/reports mint completion. |
| P04 | Memory backend, read lifetime and seal/read transport implementation | P03 | Real process-resident storage, verification and pin/continuation ownership. Integrated public acceptance is witnessed with C01, rather than minted by test reports. |
| C01 | Compiler primitives and complete supported primitive-plan path | P01/P02; N02; P03/P04 | Public document/records workflow with complete supported plan sections and accepted receipts/closure; explicit refusal of unsupported required profiles. |
| C02 | Full S04 materialization and semantic plans/derivations/references/views/reuse | U01 accepted; C01; remaining P03 codecs | Full public S04 consumer, exact ownership/membership, acyclic stages, absence/population dependencies and all required late failures. |
| S01 | Persistent backend protocol and native source | N01; P04/C01 seal/read model | Crash/reopen/journal/CAS/pins/GC, actual durability disposition and true concurrent writers/readers. |
| A01 | Source/format roster and branch semantics | P02; N01/N03 where needed | Real files/TLS/SQLite/native formats, exact projections, consistency/inventory/peer policy, no tail omissions or fallback parsers. |
| R01 | Representations/media/resource qualification | C01; N02/N03; P01/P03 | Actual five media decoders, Markdown/HTML two-pass/resource mapping, fixed policy/time identities and qualified association/placement behavior. |
| H01 | Exposure/publication and separate rich hosts | F04/P04/R01; U02 for rich host | Finite native projection, trusted-host placement, exact registry/availability/propagation, real resource delivery, no Encodable flattening of rich values. |
| L01 | Facade and all CLI/config/export operations | C02/S01/A01/R01 | Public aliases only; all eleven commands and adverse output/operation/activation/signal contracts. CLI parsing/output preparation may begin earlier. |
| Q01 | Continuous obligation/public/native/lane coverage | Every implemented package | Exact reached assertions and applicability, root-link/symbol/negative consumers, debug/optimized/sanitizer and source-to-seal faults. |
| Q02 | Benchmark and distribution qualification, RC1 review | Q01; all required public workflows | Repeated correctness-gated measurements, default-profile workloads, source/license/security/compatibility reconciliation and reviewed claim matrix. |

The machine roadmap records exact dependencies. T14/T16 are deliberately split: early private HTML support unblocks Compiler; the later Markdown/representation integration still depends on Compiler. No target or public owner moves. Storage owns its codecs; Compiler supplies its actual typed payloads and reuses the canonical gateway.

## What the first public workflow must prove

Use a small explicit document and records plan, then one actual JSON/NDJSON source with an authored schema. Do not call the thirteen atlas cases complete until their full authored pipelines and counterexamples run. The milestone should demonstrate the real path from source completion through schema/semantic metadata and accepted inactive generation to public preparation/readback. Include explicit activation separately once the real activation path exists.

Public `ContentValue` preparation must load complete node metadata, not just the existing private JSON directory. Public artifacts must retain contexts/dependencies. A physical identity index is not a stable locator, pin or semantic receipt. Show missing versus null versus wrong kind and generation mismatch through the public consumer. Use stock policies for a representative supported workload; keep larger stress profiles separately named.

For a primitive plan, all mandatory S13 sections remain present and their actual codecs/cross-bindings are checked. An empty optional programme set is valid only when the authored plan requires none. A required unimplemented S04 programme is rejected at admission. This permits useful independent progress without pretending full S04 or full plan-profile support is finished.

## RC1 completion checklist

- Agree and record the exact feature/profile/platform claim. Default remains the original complete scope; any change needs a decision and applicability crosswalk.
- Preserve the 16 products, 27 implementation targets and 239 owners, or explicitly approve a separate architecture decision before changing them.
- Remove guards only alongside real implementation, positive/negative behavior and owner/access witnesses. Full root, facade, CLI, reader and separate-host consumers must actually build and run.
- Complete every required typed schema/semantic/product/evidence/plan/authority/manifest/SCCC/seal profile; reject unknown required codecs.
- Generate real Native.lock, source/config/notices closure and symbol/allocator inventories. Use the shared private SQLite and the specified confinement/durability protocols.
- Run all thirteen complete atlas cases/counterexamples, reached native/peer/SQL/race/crash/cancellation/cleanup/output faults and release-relevant privacy checks.
- Qualify native Mac arm64 and the required Linux x86_64/arm64 tuples; qualify iOS device/simulator selected interfaces and WASI Core under their actual lane scopes. Intel remains discovery-only. Any RC1 narrowing is a new explicit claim, not implicit waiver of S15.
- Preserve separate Liquid/Vapor locks and rich-host consumers. Ordinary render objects do not satisfy the rich contract.
- Review exact public API/signature/constructor/module boundaries, complete root-link symbols and all applicable obligation mappings. Do not convert a suite label or assignment into acceptance.
- Run optimized/sanitizer configurations and correctness-gated benchmark repetitions. Record unknown allocation/RSS/native-preemption observations honestly; no unmeasured performance claim.
- Freeze candidate bytes, compiler/SDK/native/dependency/fixture identities and notices; reproduce from a fresh checkout. Review the resulting RC1 package before a separately authorized tag/publication.

## Decisions for our discussion

1. **RC1 claim — agreed 29 October:** full original scope, with an earlier clearly scoped Mac preview. The preview does not replace full RC1 acceptance.
2. **Input scale:** which realistic default-policy datasets must the first public workflow and RC1 comfortably admit? Preserve the current finite resident reference lane, and design any additional bounded staging/streaming lane from measured requirements rather than promise unbounded input.
3. **S04 binding — upstream request accepted, implementation pending:** the owner reports that the Swift-JSON1.8 session accepted [the bounded request](SWIFT-JSON-1.8-REQUEST-DRAFT.md) and started work. Expect that interface while independent M0 work proceeds. Actual delivery, public-only qualification and an audited pin migration are still required; T15 remains blocked. The Content-owned binding remains only a separately reviewed fallback.

The remaining choices are explained in [Input scale and S04 binding](INPUT-SCALE-AND-S04.md). Independent M0 repairs are authorized now; committing the complete schedule still waits for the outstanding scale/profile decisions. Dates and staffing estimates should follow the dependency spikes and native build proofs; assigning a calendar now would hide the dominant uncertainty. Routine algorithms/file organization and already-fixed contracts do not need repeated approval.
