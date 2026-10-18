# F-05 — Illustrative Swift 6.4 API and Manifest Contract

**All types below are architecture pseudocode, not compiling Swift, nor a public API commitment.** The Swift-JSON 1.6.0 repo already provides independent `JSONStreaming`, `JSONSchemaCompiler` and `JSONSchemaValidator`; it does not provide this Content Collections F05 gate or a qualified `JSONTransform` multi-branch API at the inspected revision.

## 1. Policy and evidence sketch

```swift
public struct ContentGenerationAcceptancePolicy: Sendable {
    public let atomicScope: ContentGenerationScope
    public let sourceRequirements: [ContentSourceID: SourceAcceptanceRequirement]
    public let coordinatedSnapshotRequirement: CoordinatedSnapshotRequirement?
    public let inferenceStrengthRequirement: InferenceStrengthRequirement
    public let requiredRepresentations: Set<ContentRepresentationKind>
    public let publicationScope: ContentGenerationScope // not HTML output release
}

public struct SourceAcceptanceRequirement: Sendable {
    public let expectedProjectionFingerprint: ProjectionFingerprint
    public let expectedSelectionFingerprint: SelectionFingerprint
    public let requiredVerification: VerificationScope // wholeSource | selected(scope)
    public let requireVerifiedIntegrity: Bool
    public let requireRevisionPin: Bool
    public let requireSourceSnapshot: Bool
}

public struct ContentGenerationEvidence: Sendable {
    public let buildID: ContentBuildID
    public let planFingerprint: ContentPlanFingerprint
    public let sources: [ContentSourceEnvelope]
    public let fanout: [ContentFanoutDispatchReceipt]
    public let materializations: [ContentMaterializationReceipt]
    public let schemas: [ContentSchemaAuthorityReceipt]
    public let semantics: [ContentSemanticQualificationReceipt]
    public let dependencies: ContentDependencyClosureReceipt
    public let representations: [ContentRepresentationReceipt]
}
```

`ContentSourceEnvelope`, stage receipts and schema/semantic evidence are **issuer-controlled** values. Their constructors should not allow untrusted callers to forge a passed gate. The exact Swift ownership/type-erasure choices remain part of the acquisition-seam/Swift6.4 qualification train.

## 2. Seal, activate and reader handle

```swift
// Conceptual signatures only.
public struct SealedContentGeneration: Sendable {
    public let id: ContentGenerationID
    public let manifest: ContentGenerationManifest
    public let verification: ContentSealVerification
}

public protocol ContentGenerationSealer: Sendable {
    func seal(
        plan: CompiledContentPlan,
        evidence: ContentGenerationEvidence,
        prepared: PreparedGenerationArtifacts
    ) async throws -> SealedContentGeneration
}

public protocol ContentGenerationStore: Sendable {
    // Requires a crash-qualified backend transaction, not just actor isolation.
    func activate(
        _ sealed: SealedContentGeneration,
        replacing expected: ContentGenerationID?
    ) async throws -> ContentActivationReceipt
    func pinActive() async throws -> ContentGenerationHandle
}
```

The handle binds **all collection roots**, schema descriptors, views and representation references to one immutable `ContentGenerationID`. If the API instead exposes per-collection `getCurrent()`, it violates the core isolation requirement.

## 3. Illustrative author manifest

```yaml
sources:
  api:
    provider: https
    projection: json-v1
    selection:
      pages: [1, 2, 3]
    verification: selected-scope
    consistency:
      requireRevisionPin: false
      requireSourceSnapshot: false
    # A strict catalog export would require an actual server snapshot witness.

  authors:
    provider: file
    projection: json-v1
    selection:
      root: /authors
    verification: whole-source

collections:
  products:
    materialize:
      root: records
      from: api
      identity: id
    schema:
      strategy: frozen-or-bootstrap

  authors:
    materialize:
      root: records
      from: authors
      identity: id
    schema:
      strategy: authored
      document: schemas/authors.schema.json

generation:
  atomicScope: [products, authors]
  consistency:
    requireCoordinatedSnapshot: false
  inference:
    allowWeakBootstrap: true
  activation:
    expectedActive: current-at-plan-time
```

This is not the final manifest DSL. The key assertion is that **source coverage and consistency policies are authored and visible**, rather than inferred from provider success or target-schema choice.

## 4. Illustrative sealed evidence JSON (logical, nonsecret)

```json
{
  "manifestFormat": "scc-seal-v1-draft",
  "generationID": "opaque-G42",
  "planFingerprint": "sha256:...",
  "atomicScope": ["products", "authors"],
  "targets": {
    "products": {"rootMode":"records", "rootDigest":"sha256:...",
                 "schemaDigest":"sha256:...", "schemaAuthority":"frozen"},
    "authors": {"rootMode":"records", "rootDigest":"sha256:...",
                "schemaDigest":"sha256:...", "schemaAuthority":"authored"}
  },
  "sources": {
    "api": {"verifiedScope":"selected-pages-1-3", "enumerationClosed":true,
            "integrity":"observed-bytes", "consistency":"per-response-observed"},
    "authors": {"verifiedScope":"whole-file", "enumerationClosed":true,
                "integrity":"verified-local-blob", "consistency":"immutable-captured-blob"}
  },
  "coordinatedSourceSnapshot": false,
  "qualifications": {"schema":true,"semantic":true,"dependencies":true,"representations":true},
  "compilerEvidenceVersion":"f05-draft-1"
}
```

All values above are placeholders. Hashes, source IDs and schema identities need a qualified byte-level encoding and authorization model. Example fields like `"schema":true` are **summaries** of supporting issuer-controlled receipts, not cryptographic proof on their own.

## 5. Status and failure API guidance

Prefer typed failures distinguishing plan admission, source coverage, source consistency, late framing, branch dispatch, target schema, inference integrity, semantic qualification, dependency closure, asset integrity, seal construction, activation CAS conflict, recovery and downstream publication. A failed or canceled generation build must not appear as an empty completed collection.

## 6. Important physical unknowns

- Whether the generation manifest/blob store uses SQLite, a filesystem with atomic pointer replacement, or an injectable host store.
- Whether reader handles and pin/lease accounting are `~Copyable`, actor-owned, reference counted or backend transaction backed.
- Whether the canonical JSON hash is defined on logical exact values, canonical serialized bytes, or separately stored artifact bytes.
- How a rebase after activation conflict retries schema validation and dependent materialization.
- Which platforms support spool disk, host filesystem guarantees, and secure durable recovery.
