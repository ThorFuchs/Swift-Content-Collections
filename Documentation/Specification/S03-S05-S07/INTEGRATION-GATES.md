# Integration gates and remaining specification

The design contracts in this packet do not depend on guessing future sibling APIs. The following gates identify the actual evidence or decisions still required before implementation completion. They are not claims that a backend or sibling capability is absent merely because this packet did not execute it.

| Gate | Owner/chapter | Required exit evidence |
|---|---|---|
| DEP-TRANSFORM | Swift-JSON sibling / S04 | Published JSONTransform public declarations for exact inputs/results, streaming termination/cardinality, named inputs, work accounting and failure/cancellation. Content maps F01/F02/F03 rules onto those actual APIs; no local evaluator. |
| DEP-SCHEMA | Schema / S05 implementation | External consumer exercises complete successful annotations, references/dynamic scope, exact instance-path mapping and incomplete-diagnostic behavior at the selected pin. Any unsupported constraint summaries remain explicitly undetermined or fail a required-knowledge policy. |
| DEP-BUDGET | Core/Acquisition/Compiler / S14 | Cumulative job ledger, actual sibling allowance bridge, conservative backend allocation bounds and finite defaults; no per-record reset loophole. |
| DEP-ADAPTERS | Formats/Markdown/YAML/TOML/XML / S10 | Actual parser APIs, source-kind mappings, duplicate-key policies, event pump ownership, package pins/licences and accepted input grammars. |
| DEP-FRAGMENT | S07/S10 | Selected HTML parser/serializer and URL implementation, context/error API, strict allowlist conformance and stable serialize/reparse corpus. Until qualified, fragment-v1 is unavailable as a registered production profile. |
| DEP-PROVIDERS | Filesystem/HTTP/SQLiteSource / S11 | Scoped grants at real I/O boundaries; read cancellation and cleanup; HTTP DNS/redirect/encoding limits; directory/symlink and database snapshot guarantees. |
| DEP-ACTIVATION | Compiler/Storage / S08/S09 | Complete candidate seal, CAS authority/content/schema-pin co-activation, failed-candidate preservation, crash recovery and generation lease/GC protocol. |
| DEP-ENCODING | Storage / S08/S09 | Exact identity encoding, artifact/descriptor/representation validation, version admission, bounded resident loads and resource integrity. No loss through ordinary JSONEncoder/Double. |
| DEP-REFERENCES | Compiler/Core / S06 | Stable IDs, reference resolution, logical views/new-target distinction, absence/membership dependencies and graph validation. |
| DEP-LIQUID | Dedicated Liquid sibling / S12 | Actual Swift-Liquid closed SystemValue/View contract, $ namespace projection, context-preserving representation delivery and resource publication mapping. Main repository adds no Liquid dependency. |
| DEP-AUTHORING | Compiler/CLI / S13 | Swift authoring and manifest wire schema lower to identical admitted plans; exact path/ID/version validation and CLI error/status contract. |
| DEP-TOOLCHAIN | Root package / S15/S16 | Swift 6.4 and platform policy, dependency locks, external-consumer fixtures, CI, licence/notices, AGENTS instructions, scaffold and phased Codex handoff. |

## Sequencing

Continue with S06 and S08 next; they can be specified against these semantic contracts while JSONTransform is pending. Then S09 makes the transaction, persistence and preparation protocols concrete. S10/S11 resolve backend alternatives and costs. S13/S14 make plan syntax and numeric bounds executable. S12 qualifies the separate renderer bridge, and S15/S16 turn the whole specification into a buildable scaffold with acceptance work ordered by dependency.

Do not mark the repository ready merely because all chapters have prose. The final readiness gate requires complete API/error ownership, manifest/schema equivalence, dependency contracts, recovery and qualification criteria, resolved backend choices, and a scaffold whose package graph actually builds. Narrow runtime proofs should be used early only if an unresolved choice can change this architecture; routine actor races, parsers, transaction tests and external-consumer checks belong to implementation.
