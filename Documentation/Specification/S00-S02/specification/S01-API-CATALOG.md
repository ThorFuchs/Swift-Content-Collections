# S01 Public read API catalog

These are intended signatures, not compiled declarations. JSON, JSONKey, JSONNumber, JSONLimits and JSONComparison are actual public sibling names at the inspected pin.

| Owner/type | Public surface | Semantics |
|---|---|---|
| Logical name IDs | init(exact: JSONKey); exact | Trusted wrapper; bounded request admission separately |
| Generation/revision IDs | Opaque read-only identity/display | No unchecked initializer; S08 decode |
| ContentRootMode | document, records | Authored topology |
| ContentPresence<T: Sendable> | missing, present(T) | Missing is not null |
| ContentPathSegment | property(JSONKey), index(UInt64) | Concrete address |
| ContentValuePath | init(segments:), segments | No wildcard/query |
| ContentEntryLocator | generationID, collectionID, ordinal | Generation-local target position |
| ContentValueAddress | generationID, collectionID, path | Node identity |
| ContentCollection | id, definitionRevision, rootMode, schemaIdentity, schemaAuthority, recordCount | Catalog, not full resident corpus |
| ContentEntry | locator, stableID?, value | Complete object |
| ContentField | key, value, descriptor, address | Shared member projection |
| ContentValue | address, kind, descriptor, semanticFacets, json: JSON | Complete resident subtree |
| ContentValue.member | member(JSONKey) throws -> ContentPresence<ContentValue> | Object-only |
| ContentValue.field | field(JSONKey) throws -> ContentPresence<ContentField> | Present member projection |
| ContentValue.element | element(at: UInt64) throws -> ContentPresence<ContentValue> | Array-only |
| ContentValue scalar access | stringValue(), booleanValue(), numberValue() throws | Exact typed access |
| ContentValue equality | equalsJSON(other, limits: JSONLimits) throws -> Bool | Bounded exact comparison |
| ContentValue output | representation(named: JSONKey) throws -> ContentRepresentationAvailability | Status/handle only |
| ContentDescriptor | id, title, description, origins, schema/variant identity, constraint knowledge | Effective immutable metadata |
| ContentConstraintKnowledge<T> | known(T), notApplicable, undetermined(reason) | Does not mask errors |
| ContentReference/View | Qualified target/reference/catalog metadata | Same-generation ownership |
| Representation/body/resource | Qualified metadata/handles, explicit resident payload type | No hidden I/O/conversion |

Storage owns ContentReader, ContentReadScope, ContentGenerationSelection, ContentReadLimits and continuations. Core owns page payloads. S09/S13 finish page/token wire details without changing pin/order/bound invariants.

## Fixed error codes

wrongValueKind; wrongRootMode; generationMismatch; stableIdentityUnavailable; unknownRepresentation; representationUnavailable; readScopeClosed; noActiveGeneration; artifactIntegrityFailure; readLimitExceeded; cancelled.

These never become missing or empty strings. The stable diagnostic envelope and primary/secondary precedence belong to S14.

## Inspected public foundation

At Swift-JSON commit f975ac1c5a18af9b422db0994cbc551fd37eee2f, JSON retains exact scalar-text/mathematical-decimal equality, JSONKey retains decoded scalar spelling, and JSONComparison.equals accepts finite JSONLimits. Direct key construction and ordinary equality/hash are unmetered, so bounded admission is still required.

Pinned source metadata/text is preserved under evidence/github. This is source inspection, not a future release lock or a compiled Content Collections consumer.

