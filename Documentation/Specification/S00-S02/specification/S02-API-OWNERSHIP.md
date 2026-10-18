# S02 Public type ownership and gateways

| Canonical owner | Owns |
|---|---|
| Core | Exact logical IDs, root modes, revision/address/path/presence types, immutable values/collections/entries/fields/descriptors/references/views/bodies/resources/representations and page payloads |
| Schema | Schema definitions/policies, compiled content schemas, inference/reporting and effective descriptor assembly |
| Acquisition | Source declarations/grants, provider/decoder/extractor contracts, sessions/records/headers/envelopes and terminal evidence |
| Storage | Backend/store protocols, ContentReader/ReadScope, selection, limits/tokens, artifact readiness, activation/pins/recovery |
| Compiler | Collection/build plans, stage DAG, bindings, derivations, dependency ledger, semantic/representation preparation and seal coordination |
| Facade | Explicit aliases/forwards to canonical owners |
| Adapters | Their profiles, registration, transport/source/decoder implementations |
| Liquid sibling | Mapping prepared core values into actual public sibling System Values/Views |

Core owns schema-authority metadata needed by readers; Schema owns authoring strategies and evaluation state. Core provenance summaries use opaque/redacted identities without importing the acquisition engine. Active counters/cursors live in their owning higher layer.

## Construction and trust

Qualified handles use package-controlled constructors and named verification gateways. Public data cannot assert schema success or trusted HTML.

External source implementations return raw bytes/records/facts to acquisition coordination. Store backends return catalog/artifact data and evidence to the Storage verifier. Converters return proposals to a registered qualification policy. These gateways mint the accepted internal handles.

Native host extensions are trusted application code. Access control prevents unsupported data paths and accidental construction; it is not adversarial process isolation. Remote coordination witnesses need their own trusted scoped verifier.

## Imports and concurrency

The machine API register identifies aliases and canonical owners. Common read/value/ID types are facade aliases; advanced producer protocols and evaluator/transport internals are not automatically exposed.

Immutable handles are Sendable. Scope mutation is actor-isolated. Mutable source cursors, build state and counters need explicit single-owner/in-flight rules; actor suspension is not sufficient by itself.

No package uses CLI-private symbols or parser internals from a sibling. Liquid vocabulary/grammar remain closed in Swift-Liquid; trusted acquisition/converter registration does not introduce render-time Drops.

## Freeze boundary

S01 specifies semantic read behavior. S02 fixes owner modules and distribution. S03–S14 supply the remaining owned interfaces. Before publishing, Codex compiles Swift 6.4 consumers, checks aliases/accessibility/concurrency and actual sibling compatibility. Necessary spelling changes update this specification; they cannot silently change semantics.

