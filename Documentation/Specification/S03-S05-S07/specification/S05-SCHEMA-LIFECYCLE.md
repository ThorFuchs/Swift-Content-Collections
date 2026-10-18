# S05 Schema authority and lifecycle

Status: specified for this milestone; Swift-JSON consumer qualification and activation encoding pending. Owner: ContentCollectionsSchema for authoring, inference and evaluation; Compiler coordinates the build; Core owns accepted immutable metadata.

## Exactly one authority selection

| Authority | Input | Required behavior |
|---|---|---|
| authored | An admitted JSON Schema document, offline resource registry and policy revision | Compile and validate this authority; a failure never falls back to inference |
| declarationGenerated | A deterministic schema declaration lowered to ordinary JSON Schema, with its declaration/generator revisions | Record generated schema and source declaration; validate normally; no reflection-based guess at business meaning |
| initialInferredBootstrap | Explicit inference profile and acceptance predicates, when no selected frozen pin exists | Summarize all admitted postmaterialization values, generate a schema, validate synthesis integrity, then propose a pin for activation |
| frozenInferred | An explicitly selected previously activated inference pin | Load the immutable pinned schema/profile and validate current materialized content; no silent widening |

Authority selection is part of the admitted collection definition. A missing, corrupt, unsupported or mismatched frozen pin is an error. A caller must explicitly choose bootstrap for a genuinely unpinned initial collection; storage failure or an unsuccessful pin lookup cannot trigger a fresh inferred authority. Automatic first-run selection uses an authoritative pin-state read under S08/S09, not existence of a local filename.

Root mode is authored independently: document schemas govern the exact root, including scalars/arrays/null; records schemas govern the ordered owning array and its object items. The schema subsystem never wraps a document, invents an id field or turns a document array into records. Materialization and target identity are completed before target inference/validation. Source hints are potential declaration inputs only through an explicit revisioned generator.

## Standard schema and semantic sidecar

The schema is ordinary Draft 2020-12 JSON Schema using the qualified Swift-JSON JSONSchema public interface. Compiler construction, dialect/vocabulary handling, reference resolution, validation and exact JSON numeric semantics belong to that sibling. Content Collections does not implement a second schema validator or reference engine.

ContentSchemaDefinition holds authority selection, a standard schema document or inference request, an offline resource registry, evaluation/descriptor policies and a ContentSemanticPlan. The semantic plan is a separate versioned declaration, lowered identically from future Swift and manifest authoring. It can declare descriptor overrides, facet recognizers, body/resource associations, reference requirements and representation requests at typed concrete/evidence paths. It has no general expression evaluator, network hook or template callback.

V1 uses the sidecar, not inline x-content execution. The Content schema loader detects an x-content request in schema locations and rejects unsupportedInlineContentVocabulary rather than quietly discarding apparent semantics. Recognition of schema locations must use the qualified sibling traversal; arbitrary user data inside const/default/examples is not recursively scanned as a schema. If that traversal cannot be qualified, reject the requested extension profile at admission rather than implementing an approximate schema walker. Other dialect vocabulary behavior follows the sibling's actual supported contract.

Semantic-plan selectors are ContentValuePath for exact nodes and ContentEvidencePath for explicitly declared array-item patterns. Literal property("*") never aliases arrayItems. Selectors enumerate finite matches over the admitted resident/staged value; no query language is introduced. Each override has a numeric precedence. At one node/field the highest matching precedence wins; different values at that same precedence fail. Same-value contributors may coalesce with all origins retained. Authored order is not a hidden tiebreaker.

## Offline compilation and evaluation

The build admits a finite immutable schema-resource registry keyed by resolved schema URI identity. Duplicate conflicting resources fail. References resolve only through this registry and the supported compiled schema snapshot. Schema $id or $ref values never grant HTTP/file access. A host may acquire a schema as an authorized source before compilation; it must then be pinned as an ordinary build dependency.

Each compilation binds schema content identity, dialect/vocabulary support, registry revisions, format-assertion policy and finite budget profile. Validation uses explicit JSONSchemaOptions on every call; compilation defaults are not assumed to become evaluation defaults. Format annotation is distinguished from assertion. Defaults, examples, readOnly and writeOnly do not mutate content or grant access control.

Validation false is ordinary schema invalidity and blocks the required candidate. Operational failure (resource exhaustion, cancellation, invalid configuration or unsupported capability) throws and is not reported as false. Effective descriptors use complete successful-branch annotation collection; a validity-only fast path is insufficient for descriptor admission. S05-DESCRIPTORS defines the actual public integration route.

## Bootstrap, refresh and evolution

Bootstrap proceeds: fully materialize -> finish all required acquisitions -> finalize inference summary -> generate/admit/compile schema -> validate all owning roots -> derive descriptors and qualify semantic products -> seal complete candidate -> atomically activate content and proposed frozen pin. Earlier stages may overlap provisionally, but no provisional summary or schema is authority before successful activation.

A synthesized schema accepting the observations from which it was generated proves construction consistency. It is not independent business validation. The report identifies authority, inference profile, evidence coverage, weakness/acceptance predicates and any explicit semantic constraints supplied by the author. User interfaces and CLI output must retain that distinction.

Refresh under a frozen pin validates against the same schema identity and profile. An incompatible value fails; it does not produce a union with the new observation. A structural-v1 schema may deliberately allow new properties or missing fields because it did not infer closedness/requiredness; that is acceptance under the pin, not widening. Root-mode mismatch still fails independently.

Schema evolution is an explicit plan with old pin precondition, new authority/schema/profile, compatibility policy and a new candidate. It must validate all affected retained and new content. Activation compares the expected active generation and pin state; a concurrent winner causes conflict, never overwrite. S08/S09 specify the transaction and recovery mechanism. Failed/cancelled/CAS-losing candidates leave both previous active content and previous pins intact.

## API targets

| Owner: Schema | Contract |
|---|---|
| ContentSchemaPolicy | Explicit authority/freeze/evaluation/descriptor and acceptance policies; immutable part of the definition |
| ContentSchemaDefinition | Immutable selected authority, schema/declaration/inference inputs, registry, policies and semantic plan |
| ContentSchemaDeclaration | Checked deterministic authoring/lowering to ordinary JSON Schema; no runtime reflection promise |
| ContentSemanticPlan | Versioned finite typed-path declarations, explicit override precedence and profile references |
| ContentSchemaCompiler | compile(definition, registry, budget) throws -> ContentCompiledSchema; no I/O |
| ContentCompiledSchema | Immutable wrapper over actual public CompiledJSONSchema plus Content policies/identity; evaluate(value, budget) throws -> ContentSchemaEvaluation |
| ContentSchemaEvaluation | Validity, complete admitted annotation evidence, bounded issues, effective descriptor candidates; no activation authority |
| ContentInferenceProfile | structuralV1 or observedRequiredV1; no implicit custom executable manifest profile |
| ContentInferenceAccumulator | observe exact admitted materialized values; finish only after complete declared coverage; bounded summary |
| ContentInferenceReport | Counts, typed-path evidence, weaknesses, acceptance verdict and generated schema identity |

Core metadata: ContentSchemaIdentity, ContentSchemaAuthority, ContentDescriptor, ContentDescriptorOrigin and ContentConstraintKnowledge. Restricted accepted constructors are mediated by a qualified Compiler/Schema gateway or verified Storage decoder. Use package-access admission within the root Swift package, with internal accepted constructors where possible. A third-party native adapter returns proposals/reports through public protocols; it never calls the accepted constructor. Verified Storage decoding uses the same package gateway. The dedicated Liquid sibling consumes public accepted read types. Swift access-control mechanics across modules must be consumer-tested; a public unchecked initializer is not an acceptable shortcut.
