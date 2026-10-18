# S08 Generation manifest and closure

ContentGenerationManifest is an immutable, bounded logical metadata document encoded as SCCV-1 under the scc-manifest-v1 field schema. contracts/manifest-v1.schema.json specifies the structural JSON-shaped form for authoring fixtures and tools; SCCV bytes, not arbitrary JSON text serialization, are authoritative. Reserved metadata keys use their schema-defined exact spelling. Semantic cross-field and evidence checks below are additional requirements beyond JSON Schema.

## Required fields

| Field | Meaning and ordering |
|---|---|
| format | scc-manifest-v1; unknown major/version fails admission |
| storeID, scopeID, generationID, buildID | Allocated store/build/generation and exact authored scope identity |
| planRevision | Qualified canonical admitted-plan fingerprint; complete atomic scope and policy |
| planArtifact | Immutable admitted-plan artifact carrying the exact preimage/profile needed to verify planRevision |
| expectedActive | Captured store/scope/selectionEpoch/generationID-or-null/authorityRevision token |
| engineProfiles | Complete relevant engine/adapter/codec/transform/schema/qualifier/profile identities and revisions; sorted by exact name; names unique |
| durabilityProfile | processResident or qualifiedPersistent, with explicit backend profile revision |
| targets | Complete named owning target catalog, sorted by exact collectionID; rootMode/count, root/schema/authority/semantic artifacts and optional identity index |
| removedCollections | Explicit removals relative to expected predecessor, sorted exact names; no collision with targets |
| views | Complete required view catalog, sorted exact viewID; lifetime/duplicates/member count/definition, membership and dependency artifacts |
| productCatalog | Artifact for bounded body/resource/facet/representation associations and availability; concrete owner addresses/revisions/context |
| sourceEvidence | Artifact containing all admitted source/branch envelopes, scoped coverage/consistency facts and authority-safe provenance |
| stageEvidence | All pre-seal materialization/qualification/adoption/accounting receipts; exactly required stage/disposition set |
| dependencyLedger | Positive/absence/membership dependency closure and reuse evidence artifact |
| authorityTransition | Complete selected schema-pin preconditions, proposed pins/evolutions and retired-name tombstones; no activation has happened yet |
| acceptancePolicy | Admitted policy revision with independent coverage/consistency/schema/semantic/representation/durability requirements |
| artifacts | Full immutable artifact-record inventory sorted by revisionID; every dependency and required catalog reference closes over it |

Target catalog entries contain collectionID, definitionRevision, rootMode, recordCount (null for document), rootArtifact, schemaArtifact, authorityArtifact, semanticArtifact and identityIndex (nullable only when identity policy is none). The schema bundle includes exact admitted schema resources and dialect/format policy; compiler-specific in-memory executable plans are not a portable serialized schema authority. Recompilation, if needed on a consumer, is explicit preparation under its own qualified profile rather than a synchronous getter.

View entries contain viewID, definitionRevision, lifetimeMode, duplicatePolicy, memberCount, membersArtifact and dependencyArtifact. A view does not add another owning root or implicit schema. Product catalogs carry all owner-qualified metadata and complete optional availability dispositions; a missing optional payload cannot masquerade as a failed required artifact.

## Semantic manifest checks

- Manifest and expectedActive have identical store/scope IDs; generation/build allocation IDs are new and correctly bound to every current receipt. Predecessor generation cannot equal the candidate's new generation.
- Collection/view/profile names are exact-unique and canonically sorted where specified. Removals agree with the admitted scope transition. A partial successful subset of the old scope is not a valid full replacement.
- Each target root's actual JSON shape/count agrees with authored mode; records items are objects. Stable index coverage, descriptors/facets and owner addresses agree with roots and generation. A document has no record count/index.
- Every artifact record's byteLength, blob digest, domain-separated revision, format/kind and dependencies verify. Every inventory dependency is present; every required catalog/evidence/authority reference reaches a valid matching kind. Artifacts not reachable from declared roots/catalogs/evidence/authority are rejected as unexplained inventory entries.
- Artifact-dependency edges form a finite DAG. The manifest itself and external seal/activation attestations are not inventory nodes. Logical relation cycles use finite qualified addresses and do not create recursive artifact hashes.
- All required products have successful evidence; optional absence/failure is admitted only under its exact existing policy. Evidence issuer/version/input/output checks are performed, not inferred from true summary fields.
- The complete authority transition matches target schema authority and the expected scope pin ledger. A bootstrap proposes a pin; a frozen target cites the selected immutable pin; evolution is explicit. Removed names retain tombstones.
- All artifact bytes are available under the admitted durability profile before seal/activation eligibility. Hash validity cannot replace a backend availability/durability witness or an authorization check.

Closure traversal uses a visited set and bounded counters before loading payloads. Count/length checks precede allocation; deferred required artifact availability is forbidden. An opaque future optional product may be skipped only under an independently verified version/framing/capability profile. V1 manifest schema is strict (no unrecognized fields); future evolution requires a named new format, not ad hoc key ignoring.

## Confidentiality and evidence scope

Manifests contain logical source/profile IDs, redacted provenance and scoped facts. Credentials, raw private paths, signed URLs, bearer tokens and unredacted source data are not embedded as generic audit fields. Captured source artifacts, if requested, are separately access-controlled resources; their presence does not imply public sharing. Hashes and logical names may still be sensitive and receive normal host access control.

Source coverage, consistency evidence and optional freshness attestation remain separate. A seal records what was established for that build, not a global upstream snapshot, semantic truth or future currentness. Inference evidence identifies synthesis integrity and weakness; it is never relabeled authored business validation.

## Examples and limits

fixtures/manifest-example.json is a structural illustration using synthetic artifact digests and allocation IDs. It can pass the JSON Schema shape check without having any real artifact closure. fixtures/manifest-negative-cases.json identifies shape and semantic rejection cases separately. No example is an accepted seal or a runnable generation.

The exact payload schemas/page codecs for semanticMetadata, indexes, catalogs, evidence and authorityTransition are S09 exit requirements. This chapter fixes their logical content, references, identity and invariants; it does not conceal those remaining wire-layout tasks. CLI/YAML authoring syntax is S13 and must lower into this admitted model.
