# Acquisition Constitution v0.1 — Reconciliation with Architecture Baseline v0.1

This is a **scoped amendment** to the previously authored `Swift-Content-Collections-Architecture-v0.1/ARCHITECTURE.md`, not a replacement for the whole Content Collections architecture.

| Topic | Baseline v0.1 | Constitutional precision introduced here |
|---|---|---|
| Product identity | Semantic compiler, not thin JSON wrapper | Acquisition code obeys provider/decoder/extractor separation |
| Source input | Files, HTTP, DB, in-memory | Host scope/grant precedes source session; provider cannot silently choose format |
| Source candidate | Exact JSON + optional body/resources | Distinct source envelope and source-record provenance; native-only types retained ephemerally |
| Normalization | Structural transforms before schema | `JSONTransform` sole general JSON query authority; no hidden decoder coercions |
| Schema | Authored, declared or inferred and frozen | Source adapters yield observational hints; compiler alone synthesizes from normalized candidates |
| Semantic values | Canonical JSON carrier + dedicated Content Value API | Source distinctions preserved until mapping; all semantic type/representation qualification remains later |
| Generation | Immutable, all-or-nothing | Acquisition completion and input snapshot evidence are separately declared; activation requires both |
| Host rendering | `site`, `page`, `content` projection | Acquisition does not import Liquid and cannot be invoked by template tags or `.$` properties |
| Resource control | Finite work, provenance | Source/network/decompression/concurrency quotas complement native Swift-JSON quotas |
| Portability | Core platform-light; optional adapters | Per-source-profile Apple/Linux/WASI proof; no inferred portability from declarations |

## Stage wording reconciliation

The baseline's S0–S6 or C0–C11 stage sequences describe *logical boundaries* at different levels of detail. This constitution names C0–C11, with C0–C3 constituting acquisition/extraction, C4–C10 content compilation/sealing, and C11 host binding. Neither stage numbering is intended as a public API or materialization requirement; if the full architecture is consolidated in a future version, use **one explicitly versioned stage map** rather than leaving both normative.

## Questions deliberately not reopened

- Whether a public `ContentValue` needs its own enum or a generation-backed facade is still a separate implementation decision.
- Whether `ContentCollectionsLiquid` depends on a new `LiquidValue` enum case or a separate environment remains open.
- Whether the eventual CLI accepts YAML/JSON manifest files is a host-adapter choice, not an acquisition data semantic.
- How Content body and resource blobs are physically stored is the Content Value/media track; source references must still be preserved here.
- HTML `.$html` naming and trust semantics belong to the already agreed Swift-Liquid System Values design.

## Review checklist before ratification

- [ ] Accept the 80 AC constitutional laws in `ACQUISITION-CONSTITUTION.md`.
- [ ] Confirm source provider, decoder and extractor are independent authorities.
- [ ] Confirm raw decoding never silently applies content type coercion.
- [ ] Confirm source revision/consistency is not equated with immutable generation.
- [ ] Confirm generated-schema origin/weakness and freezing are mandatory.
- [ ] Confirm the initial release may implement only a qualified subset of the adapter matrix.
- [ ] Keep public API details open until compiled ownership/security/portability experiments.
- [ ] Schedule a separate implementation briefing after architecture ratification.
