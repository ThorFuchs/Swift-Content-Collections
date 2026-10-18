# Remaining specification and integration gates

| Gate | Owner | Exit requirement |
|---|---|---|
| JSONTRANSFORM | Swift-JSON sibling / S04 | Actual public multi-input/termination/accounting contract; view selection membership channel; qualified order/ties; F01/F02/F03 lowering. No competing local evaluator. |
| STORE-PHYSICAL | S09 | Single metadata transaction and blob handoff protocol; exact table/page/index/evidence/authority codecs; durability configuration and recovery scans. |
| STORE-LIFETIME | S09 | Atomic capture/pin, durable multi-process leases/fencing, retained-handle lifetime, GC roots and safe request/tombstone retention. |
| STORE-DISPOSITION | S09 | Immutable activation request binding, durable receipt journal, ambiguous outcome/status/retry behavior and bounded commit cancellation. |
| CODEC-CONSUMER | S08 implementation / S09/S15 | Real Swift SCCV and digest framing against vectors; public numericText/parsing/JSONObject construction; exact keys/iteration and finite accounting. No private sibling imports. |
| PLAN-LOWERING | S13 | Canonical admitted-plan bytes and versioned plan/semantic/evidence schemas. The compiler cannot compute plan identity from unqualified pretty JSON/YAML. |
| SCHEMA | S05 implementation | Complete successful-branch/dynamic annotation consumer checks at selected pin; supported constraint-knowledge derivations. |
| FORMAT-TRUST | S07/S10 | Pinned parsers/converters/HTML serializer/URL profile, licences and strict representation qualification. |
| PROVIDERS | S11 | Real grant confinement, source consistency witnesses, read cancellation, HTTP redirects/encoding and filesystem/database guarantees. |
| LIMITS | S14 | Finite numerical defaults/counters, staging/manifest/index/closure limits, diagnostics and commit-disposition wire envelope. |
| LIQUID | Dedicated sibling / S12 | Actual closed Swift-Liquid SystemValue/View projection, context-preserving prepared output and resource publication. |
| RELEASE | S15/S16 | Toolchain/platform policy, dependency locks/licences/CI, external-consumer tests, complete scaffold/AGENTS instructions and phased Codex handover. |

S06's content-facing reference/view semantics and S08's lifecycle/encoding/manifest semantics are specified for this milestone. Neither has executed Swift qualification. S08 deliberately leaves physical layouts and native crash guarantees to S09; their gate cannot be removed just because a manifest schema exists.

Continue with S09. The native design should keep one activation authority transaction and explicitly decide whether large blobs live inside that database or use a separately crash-qualified persistence/retention handoff. SQLite is still the preferred metadata candidate, not an already qualified implementation. Cross-database WAL transactions and filesystem renames must not be treated as a free global atomicity guarantee.

Do not add runtime architecture proofs merely to inflate evidence. The selected identity/view/epoch/idempotency decisions are in the high-confidence implementation corridor. Run narrow feasibility checks early only if the real public sibling surface or a physical store choice exposes an architecture-changing constraint. Routine concurrency, codecs, parsers, crash injection and incremental/full equivalence belong to Codex implementation acceptance.
