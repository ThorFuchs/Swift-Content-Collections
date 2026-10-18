# F-04 — Proposed API and Manifest (Illustrative, Unimplemented)

These are **architecture sketches**, not checked Swift 6.4 code or final JSONTransform APIs.

## User-facing declaration examples

```yaml
sources:
  memberCsv:
    file: data/members.csv
    decoder: csv-headers-v1
    selection:
      columns: [id, display_name, joined_at]

collections:
  members:
    source: memberCsv
    materialization:
      root: records
      select: ".[]"
      project: "."
      identity: id
    schema:
      strategy: infer
      profile: structural-v1
      bootstrap: autoFreezeWithReport
      minimumStrength: allowWeak
```

```yaml
collections:
  researchCatalog:
    source: catalogJson
    materialization:
      root: document
      select: "."
    schema:
      strategy: authored
      file: schemas/research-catalog.schema.json
      registry: localSchemas
      # No inferred schema fallback if authored validation fails.
```

```yaml
collections:
  tutorials:
    source: markdownPages
    materialization:
      root: records
      select: ".[]"
      identity: "$origin.logicalRelativePath"   # Explicit F01 identity admission
    schema:
      strategy: declarations
      fields:
        title: {type: string, required: true, description: "Page heading"}
        body: {type: string, required: true}
```

`select/project` syntax is an illustration only; the qualified JSONTransform public surface is under development. `strategy: declarations` produces schema assertions backed by developer intent. `autoFreezeWithReport` is proposed ergonomic bootstrap, not a currently deployed policy.

## Conceptual Swift type roles

```swift
// Design pseudocode; not offered as compilable library source.
enum ContentTargetSchemaStrategy {
    case authored(SchemaDocumentReference)
    case generatedFromDeclarations(ContentSchemaDeclarations)
    case inferred(ContentInferenceProfile, bootstrap: BootstrapPolicy)
    case frozen(ContentSchemaRevision)
}

struct ContentInferenceEvidence {
    let authority: SchemaAuthority
    let profileVersion: String
    let targetCoverage: TargetCompletionEvidence
    let observations: ShapeEvidenceSummary
    let gaps: [InferenceGap]
    let schemaRevision: ContentSchemaRevision?
}

struct QualifiedContentTarget {
    let root: ContentRootContract          // document / records
    let canonicalTarget: SealedJSONValue    // exact, finite ownership
    let compiledSchema: CompiledJSONSchema
    let evidence: ContentInferenceEvidence?
    let semanticQualification: SemanticQualification
}
```

`CompiledJSONSchema` is a real Swift-JSON library type, and `JSONSchemaCompiler.compile`/`JSONSchemaValidator.validate` are real APIs in the pinned 1.6.0 code. The other types and their signatures are conceptual. Be careful about using a `JSON` raw value alone to represent streamed target storage or a potentially huge document; the physical representation is still open.

## Execution skeleton

```text
plan schema authority BEFORE acquisition
  if authored / declaration-generated / frozen:
      resolve + compile schema (offline)
      stream/stage exact target, validate applicable assertions
  if inferred bootstrap:
      accumulate bounded shape summaries from exact target events
      demand target completion receipt
      synthesize candidate Draft 2020-12 schema + evidence
      compile candidate schema
      replay/stage target and verify candidate acceptance
      apply minimum-strength and bootstrap-freeze policy
  perform identity, cross-collection semantic, and representation checks
  F05 seals candidate target and (if new) frozen schema atomically
```

The grammar of `ContentInferenceProfile` should be deliberately small. Do **not** embed an ad hoc template/filter language; schema synthesis is not materialization.
