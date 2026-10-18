# Qualification plan

These 44 scenarios are planned implementation acceptance work, not executed proof results. They extend the previous packets and canonical F03/F05 matrices. Existing Python models and the old Swift 6.2.1 spike retain their original scope; this packet does not rerun or upgrade them.

Use actual Swift 6.4 external-consumer tests, public sibling APIs and real storage/backend fault injection where required. Literal SCCV/digest examples are documentary fixtures; a self-authored Python encoder is not offered as architecture proof or production codec.

| Check | Requirement | Trigger | Required outcome |
|---|---|---|---|
| Q-S06-001 | S06-R001 | none/optional/required policies over final transformed records | no guessed identity; final materialized binding only |
| Q-S06-002 | S06-R002 | equal IDs, numeric IDs and composed/decomposed scalar strings | duplicate exact strings fail; numeric rejected; distinct scalars retained |
| Q-S06-003 | S06-R003 | optional ID absent/null/empty versus valid string | only absent becomes anonymous; others reject as specified |
| Q-S06-004 | S06-R004 | file rename/origin ID binding with changed exposure policy | explicit provenance/authority dependency; no injected JSON ID |
| Q-S06-005 | S06-R005 | reference target is document, unknown collection or another scope | plan admission fails without remote/implicit resolution |
| Q-S06-006 | S06-R006 | missing/null/empty ID/ordinary target absence/operational exhaustion | distinct presence/null/unresolved outcomes; operational errors propagate |
| Q-S06-007 | S06-R007 | forward reference emitted before complete target census | wait for complete qualified index; late duplicate/missing required edge fails seal |
| Q-S06-008 | S06-R008 | A->B->A domain cycle and A/B materialization stage cycle | finite relation cycle accepted; evaluation cycle rejected pre-open |
| Q-S06-009 | S06-R009 | reference from G0 prepared in G1 scope; locator/index mismatch | generationMismatch or referenceIntegrityFailure; no silent missing/current lookup |
| Q-S06-010 | S06-R010 | optional absent author later inserted or duplicate key added | absence/uniqueness dependencies dirty affected products |
| Q-S06-011 | S06-R011 | view selector copies/changes row with same ID | requires new owning target/schema; no equality-based owner reconstruction |
| Q-S06-012 | S06-R012 | anonymous member selected under stableMembers then generationLocal | stable mode rejects; explicit local mode accepts without durable positional export |
| Q-S06-013 | S06-R013 | equal JSON in two owners; output token foreign/out of range | right token selects right owner; invalid token rejected |
| Q-S06-014 | S06-R014 | equal sort keys, missing keys and unstable iteration order | qualified total tie policy or rejection; no hidden second sorter |
| Q-S06-015 | S06-R015 | repeated owner under reject and preserveOccurrences | default duplicate failure; explicit repeats have separate view positions |
| Q-S06-016 | S06-R016 | view tries to retitle entry or treat Markdown body as HTML | entry descriptors/products retained; new qualification required for changed meaning |
| Q-S06-017 | S06-R017 | insert new top-ranked nonmember into latest-N population | view invalidated despite unchanged prior positive members |
| Q-S06-018 | S06-R018 | dynamic selector read-set unavailable; cache appears byte-equal | whole-population dependency/recompute; current source/evidence obligations still apply |
| Q-S06-019 | S06-R019 | page repeats entries; large entry exceeds bound; parent scope closes | complete bounded items/positions; limit error; returned handles stay valid/pinned |
| Q-S06-020 | S06-R020 | view/representation prerequisites cycle or one required view fails | admission rejects cycle; candidate fails without empty-view substitution |
| Q-S08-001 | S08-R001 | old scope has two targets; candidate silently omits one | scope transition rejected unless explicit removal is admitted |
| Q-S08-002 | S08-R002 | generation addresses allocated before artifacts; manifest points to own digest | allocated-ID design has no fixed point; self-hash inventory rejected |
| Q-S08-003 | S08-R003 | pipelined stages overlap; duplicate seal/write races across await | independent running work allowed; sealing exclusive; seal immutable |
| Q-S08-004 | S08-R004 | right receipt count but stale build/input/issuer or duplicate stage | evidenceMismatch; typed required set checked |
| Q-S08-005 | S08-R005 | completed HTTP pages/ETags supplied as coordinated snapshot/latest claim | coverage can pass; unmet consistency/freshness predicate fails without upgrading |
| Q-S08-006 | S08-R006 | late invalid record, required reference/view/representation failure | no seal; previous active state preserved |
| Q-S08-007 | S08-R007 | all metadata present but blob missing, mutable or undurable | no eligible seal/activation under required profile |
| Q-S08-008 | S08-R008 | sealed candidate never activated or loses CAS | never becomes current implicitly; immutable seal remains historical/inactive |
| Q-S08-009 | S08-R009 | exact Unicode keys, member reorder, arrays and malformed SCCV frames | scalar/order fidelity; invalid framing rejected; no lossy decode |
| Q-S08-010 | S08-R010 | 1/1.000/-0 and long fraction/large exponent through real public APIs | canonical equal-number vectors agree; exact fraction retained; original lexeme not claimed |
| Q-S08-011 | S08-R011 | equal payload under different artifact domains/context and raw blob role | domain framing/revision checks; bytes alone confer no trust |
| Q-S08-012 | S08-R012 | unknown fields/version, duplicate names and root/count mismatch | strict structural plus semantic manifest admission failure |
| Q-S08-013 | S08-R013 | missing dependency, orphan artifact and artifact cycle versus reference cycle | closure/DAG failures rejected; finite domain cycle remains valid |
| Q-S08-014 | S08-R014 | epoch/generation/authority/store mismatch and UInt64 max | full-token conflict; no wrap or ID-only CAS |
| Q-S08-015 | S08-R015 | fault before/after native activation commit and schema pin update | complete old or new state with receipt; never mixed selection/authority |
| Q-S08-016 | S08-R016 | concurrent bootstrap/evolution and remove/re-add tombstoned collection | one CAS winner; retained pin cannot be bypassed by fresh inference |
| Q-S08-017 | S08-R017 | same key retried identically, changed args, and later G2 current | original receipt for exact retry; changed args fail; G2 stays selected |
| Q-S08-018 | S08-R018 | commit succeeds but ack/cancellation/status lookup fails | committed or explicit unknown; no false rollback; status/retry resolves journal |
| Q-S08-019 | S08-R019 | stale seal amended with current token or automatically force-activated | reject request; new build/requalification required |
| Q-S08-020 | S08-R020 | active switches while reader captures/pins; explicit inactive read | atomic selection/pin; one generation per scope; inactive read explicitly marked |
| Q-S08-021 | S08-R021 | prepared handle survives parent close; cross-process collector races | live lease keeps full closure; no deletion from local counter/guessed expiry |
| Q-S08-022 | S08-R022 | crash in each preparation/seal/commit window; later active corruption | qualified old/new outcome; explicit integrity error, no silent newest/predecessor fallback |
| Q-S08-023 | S08-R023 | in-memory/native/WASI capabilities lack durable guarantees | processResident honest; persistent request rejected absent qualified backend profile |
| Q-S08-024 | S08-R024 | content activation succeeds but publisher deploy fails; audit contains secret | separate publisher outcome; redacted bounded manifest/audit, no secret disclosure |

## Required evidence at implementation exit

- External imports and package-access admission compile without private Swift-JSON components or unchecked accepted constructors. Actual JSONTransform carries the required view membership channel and deterministic order.
- Full and incremental rebuilds agree on owning JSON/order, schemas/authority, identity indexes, relation statuses, view membership/order and qualified products under the same source/plan evidence.
- Real SCCV round trips preserve exact scalar strings/keys, canonical decimal values and content object order. Distinct normalized values and malformed/noncanonical frames are rejected correctly. The large-exponent vector requires a finite qualification profile admitting absolute exponent at least 10000; it is not a promise about default JSONLimits.
- Native storage has process/crash injection at every activation/pin/blob/receipt boundary, cancellation races, concurrent writers/readers and lost acknowledgements. Explicitly separate process kill, OS crash and power-loss/storage-failure claims.
- GC/leases protect all returned handles across parent close and multiple processes under the actual backend; idempotency pruning never turns an unknown historical request into an unsafe fresh write.

S09 supplies the physical acceptance mechanism; S10/S11 backends and S14 numerical bounds must be selected before full repository readiness. A narrow early feasibility proof is warranted only if an actual public API or storage choice can change this architecture.
