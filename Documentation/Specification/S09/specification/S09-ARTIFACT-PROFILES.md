# S09 Logical artifact and row profiles

Artifact records keep the S08 fields/revision domains. Every payload has a seal-bound SCCK layout in context. A SCCT descriptor also declares its row-profile ID; its authenticated page root is enumerated as a physical root. All structured row objects use SCCV-1 with exact metadata keys sorted by UTF-8. Arrays retain their schema-defined order. Unknown required versions/fields fail; there is no Any/Codable/reflection persistence authority.

contracts/row-profiles.json and contracts/row-types.json define the V1 field/key algebra. These are wire contracts, not a new runtime schema evaluator. The native implementation uses typed codecs; standard JSON Schema may validate JSON-shaped authoring where applicable. Executable plans, closures, live schema validators, grants, database pointers and source sessions are never serialized.

| Artifact kind | V1 payload / row profile | Required content |
|---|---|---|
| exactRoot | sccv-1 | Exact canonical JSON; target usage requires complete value-directory dependency. Schema/annotation document usage is explicitly marked and may prepare as a whole bounded document. |
| semanticMetadata | scct-1 / value-directory, descriptors, node-semantics | Root navigation; interned descriptor payloads; per-node descriptor/facet/representation/reference associations |
| identityIndex | scct-1 / identity | Exact UTF-8 entry-ID key -> owning ordinal; context binds generation/collection/root revision/policy/counts |
| referenceTable | scct-1 / reference | nodeID8||relationNameUTF8 -> qualified resolved/null/unresolved result and rule revision |
| viewMembers | scct-1 / view-member | viewOrdinal8 -> owning collection/ordinal and nullable stable ID; context binds generation/view/definition/lifetime/duplicate/order/population |
| schemaBundle | scct-1 / schema-resource | Exact resolved URI key -> exact schema-document artifact; bundle header includes dialect/registry/format/engine profile, never portable executable validator |
| body, resource, representation | raw-utf8-1 / raw-bytes-1 | Complete immutable payload; owner/media/revision/profile/trust/context metadata is in product catalog |
| productCatalog | scct-1 / product | Body/resource/representation metadata, dependencies and explicit availability |
| dependencyLedger | scct-1 / dependency | Stage/edge ordinal keys; positive, absence, membership, policy/authority facts and granularity |
| evidence | scct-1 / evidence | Typed issuer/build/plan/stage/input/output/completion/adoption headers, bounded limitations/counters and versioned detailed payload references |
| plan, policy | scct-1 / plan-section, policy-section | Checked admitted sections and actual versioned payload encodings; actual transform/authoring formats remain S04/S13 integration gates |
| authorityState | scct-1 / authority | Complete exact collection-name key -> selected pin/tombstone record, plus declared transition metadata |

## Common addressing and types

Generation-local metadata uses collectionRank (position in the manifest's exact-sorted target list) and nodeID from that root's value directory. Public ContentValueAddress remains generation/collection/typed path; ranks/node IDs are private physical coordinates. They are revalidated/rebound when the target catalog/root changes. U64 values are exact integers in SCCV; SQL caches use BLOB8. Logical IDs are admitted exact strings; artifact/revision/physical IDs are domain-checked fixed digest values.

Large annotations/default/example values are exactRoot artifacts referenced from descriptor rows, preserving their own content object order. Descriptor rows contain the S05 nonoptional title/description, origins, schema/variant and constraint knowledge. NotApplicable/undetermined are explicit tagged records, never omitted because an evaluator failed. Facet payloads use closed temporal/URL/body/reference/resource tags and qualifying revisions; the exact JSON value remains in its root.

The node-semantics table maps nodeID8 to descriptorID, facet set and declared association references. Planning separates pre-product descriptor/facet prerequisite artifacts from final association catalogs: a producer cannot depend on the catalog containing its own result. Owner-address links remain finite data, while actual artifact/stage dependencies must stay acyclic. Descriptors are in an explicit dependency table, not duplicated per field. Preparing a complete subtree loads admitted semantics for every exposed node; it cannot present partial metadata as a complete ContentValue. Body/representation metadata does not load payload bytes automatically.

Reference rows exist for present matched nodes. Missing source input is established from the complete value directory plus declared rule catalog and its accepted evidence, yielding ContentPresence.missing. For a present matched node, a missing required result row is integrity failure. Explicit null and optional unresolved target are stored tags. Required absence checks are pre-seal semantic evidence, not fabricated entries at nonexistent paths.

Product keys are 00||resourceIDUTF8 for resources, 01||collectionRank8||nodeID8||bodyNameUTF8 for bodies, 02||collectionRank8||nodeID8||representationNameUTF8 for representations. Availability is stored even for permitted inapplicable/optional-failure requests; payload references are nullable only for those cases. Unknown name differs from known notRequested. Resource associations bind semantic resource ID/revision, not a path opener.

Authority tables retain active pins and retired-name tombstones. Their schema bundle dependencies keep the required schema resources alive independently of old content generations. The S08 authority-state revision still hashes the canonical complete sorted SCCV ledger stream; the SCCT descriptor is its physical access format, not a replacement semantic hash. Compute that semantic revision during preparation; activation swaps the preverified immutable ledger root/revision under CAS rather than rehashing an unbounded ledger inside its transaction.

## Detailed payload boundaries

Evidence/plan/policy section rows have a fixed typed header plus payloadProfile, payloadRevision and optional payloadArtifact reference. Required payloads use a registered deterministic codec owned by their stage/chapter; an unknown profile cannot be carried as a successful opaque receipt. The container supplies exact bytes/references/framing and closed enum cases; it does not invent a JSONTransform bytecode or serialize package-private schema plans. S04/S13 must supply their actual public-program/authoring encodings before those required profiles can seal.

All referenced payload artifacts occur in manifest closure. A header's successful summary never substitutes for the issuing gate's typed receipt validation. A native backend returns unqualified rows/bytes; Storage/Compiler verifies them through package-controlled gateways. Physical serialization does not elevate untrusted data into accepted semantics.

## Seal transport envelope and read catalog

After the full S08 manifest is encoded and verified, the sealer builds an authenticated SCCT read catalog mirroring its admitted metadata. Keys are 00 for bounded header; 01||collectionNameUTF8 for target metadata; 02||viewNameUTF8 for view metadata; 03||artifactRevision32 for artifact records; 04||profileNameUTF8 for engine profiles. The header binds store/scope/generation/build, manifest revision/blob/layout, counts and authority snapshot/proposal identities. Whole-manifest traversal proves the projection has exactly the declared rows/values.

ContentSealVerification's external storage envelope binds this catalog descriptor/layout, manifest layout, verified physical root-set digest/count, verifier/profile and the original semantic manifest revision. It is small, strictly bounded SCCV metadata stored inline in the seals row with a domain-separated checksum. It is not a signature or adversarial filesystem-authentication claim. Root rows are exact {objectID,role} metadata, sorted by role UTF-8 then raw object-ID bytes; duplicate role/object pairs fail. The root-set revision is H(D("scc.physical-root-set.v1", [canonical SCCV-1 root-row array])). Roles are artifact/<revision>/payload, artifact/<revision>/descriptor, artifact/<revision>/table when applicable, manifest/bytes, catalog/bytes and catalog/table. The envelope checksum is H(D("scc.seal-storage-envelope.v1", [canonical SCCV-1 envelope bytes])) and is stored outside those bytes. The envelope does not contain itself in its root set. Catalog/manifest transport roots are outside the semantic manifest inventory but inside the external seal's checked physical closure, so no hash fixed point occurs.

An active open verifies the selected seal envelope and bounded read-catalog header/proof; it need not load the entire artifact inventory. prepareManifest(limits:) explicitly returns the complete ContentGenerationManifest or fails its bound. Catalog paging and individual target lookup use authenticated table proofs. No unloaded manifest subtree is represented as missing.
