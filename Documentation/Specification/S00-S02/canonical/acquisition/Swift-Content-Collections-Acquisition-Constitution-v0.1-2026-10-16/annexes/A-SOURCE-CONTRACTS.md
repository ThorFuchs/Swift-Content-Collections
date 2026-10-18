# Annex A — Source Contracts and Candidate Swift Interfaces

**Status: design sketch, not compilable code or frozen Swift API.** Names and generic constraints require a Swift 6.4 ownership/platform proof before publication. The contracts, not their initial declaration syntax, are proposed as the stable part.

## A.1 Acquisition entities and lifetime

```mermaid
flowchart TB
    H["ContentBuildRequest + HostAuthority"]
    S["SourceSpecification"]
    P["Registered SourceProvider"]
    G["Scoped SourceGrant"]
    L["SourceSession"]
    E["ContentSourceEnvelope"]
    B["Byte chunks OR structured records"]
    D["Declared Decoder"]
    X["Declared Extractor"]
    R["ContentSourceRecord + hints + diagnostics"]
    H --> S
    H --> G
    S --> P
    P --> L
    G --> L
    L --> E --> B
    B --> D --> X --> R
```

- `ContentSourceID` identifies one logical source declaration within a build plan. It is not derived from credentials or an accident of URL spelling.
- `ContentSourceLocator` retains the requested and resolved location but has a redaction boundary. Source content and credentials never appear automatically in a user-facing display string.
- `ContentSourceRevision` records evidence for an observed version. The strongest portable fallback is a digest of all accepted input bytes/structured data under an explicitly defined canonical encoding; an ETag is not automatically a snapshot identifier.
- `ContentSourceEnvelope` is the *evidence-bearing result of a session*, not simply a `Data` buffer. Metadata may be updated as the stream completes, but consumers see an immutable final observation only when completion succeeds.
- `ContentDecodedDocument`/`ContentDecodedRecord` are **temporary**, source-oriented forms. They are not publicly published Content Entries or canonical Content Values.
- `ContentSourceRecord` retains an unqualified structural candidate, document body/resource slots, source locator, and hints until mapping and schema authority decide its meaning.

## A.2 Host registration and authority model

**Illustrative Swift declarations:**

```swift
// PROPOSED API — not implemented; not a compile-tested Swift 6 sketch.

public struct ContentSourceSpecification: Sendable {
    public let sourceID: ContentSourceID
    public let providerID: ContentProviderID
    public let locator: ContentSourceLocator
    public let decoderID: ContentDecoderID?
    public let extractorID: ContentExtractorID
    public let options: ContentSourceOptions
}

public struct ContentSourceGrant: Sendable {
    // Constructed by the host authority only; no public initializer.
    // Encapsulates permitted source, operations, resource quotas and
    // trust boundary. Never present in Liquid or serialized manifests.
}

public enum ContentSourcePayload: Sendable {
    case bytes(ContentByteSequence)
    case records(ContentRecordSequence)
    case inMemoryJSON(JSON)
}

public protocol ContentSourceProvider: Sendable {
    var identity: ContentProviderIdentity { get }
    var capabilities: ContentSourceCapabilities { get }

    // SourceSession is invocation-owned. The host performs selection and
    // supplies an authorized grant; no global environment lookup.
    func open(_ specification: ContentSourceSpecification,
              grant: ContentSourceGrant,
              context: ContentAcquisitionContext) async throws -> ContentSourceSession
}

public struct ContentSourceSession {
    public let source: ContentSourceID
    public let payload: ContentSourcePayload
    public let observation: ContentSourceObservation
    // A real implementation must specify structured close/drain/finish.
}
```

A single public `ContentSourceProvider` protocol is useful for host-controlled extensibility, but its grants must be validated at the host boundary and enforced by built-in providers. Custom provider code is still **trusted host code**: a library interface cannot sandbox arbitrary compiled Swift. A host MUST NOT claim OS-enforced sandbox protection solely from a typed capability parameter.

**No runtime code-loading registry.** Registration is deterministic configuration of statically linked implementations; no source data can register a Swift plugin through text or a schema keyword.

## A.3 Strict decoder contract

```swift
// PROPOSED API — shape only.
public protocol ContentFormatDecoder: Sendable {
    var identity: ContentFormatIdentity { get }
    var acceptedEncodings: [ContentTextEncoding] { get }
    var declaredFeatures: ContentFormatFeatureSet { get }

    func decode(_ bytes: ContentByteSequence,
                profile: ContentDecodingProfile,
                context: ContentDecodeContext) async throws -> ContentDecodedDocument
}

public protocol ContentRecordExtractor: Sendable {
    var identity: ContentExtractorIdentity { get }

    func extract(_ document: ContentDecodedDocument,
                 plan: ContentExtractionPlan,
                 context: ContentExtractionContext) async throws -> ContentRecordSequence
}
```

The real implementation may use concrete enums, borrowed streams or async iterators instead of public protocols. Contractually:

1. The decoder has **no locator, grant or credential accessor**; it reads only provided bytes, with a declared encoding/dialect.
2. The extractor selects records and separately identified bodies/resources; it has **no provider** and no Content Entry constructor.
3. A database provider may skip byte decoding and supply structured rows with the same per-record evidence.
4. A decoder can yield progressively, but the build cannot claim success until the decoder returns complete framing/EOF validation. No “successful early stop” for short-circuit filters unless the declared input protocol guarantees there is no required unread tail.
5. The application may provide custom decoders/record extractors as pre-registered trusted Swift components, but they must satisfy boundedness, determinism and error contracts; they cannot bypass final compiler validation.

## A.4 Proposed source record

```swift
// PROPOSED API — conceptual, no claim of implementation.

public struct ContentSourceRecord: Sendable {
    public let source: ContentSourceID
    public let locator: ContentSourceRecordLocator
    public let structuralPayload: ContentSourceStructure
    public let body: ContentSourceBody?
    public let resources: [ContentSourceResourceReference]
    public let hints: [ContentSourceSchemaHint]
    public let provenance: ContentSourceProvenance
}

public enum ContentSourceStructure: Sendable {
    case exactJSON(JSON)
    case textualTableRow(ContentTextTableRow)
    case documentMetadata(ContentDocumentMetadata)
    case formatNative(ContentNativeTokenTree)
}
```

The examples show possibilities, **not a mandate to create a second recursion-capable universal value type**. The `ContentNativeTokenTree` name is shorthand for a *decoder-owned ephemeral typed representation*, probably inaccessible outside the owning adapter and normalizer. Its existence is a focused design/prototype question. Ideally the common route from JSON, JSONL and simple CSV is direct exact `JSON`, with separate metadata/source spans rather than a wholesale wrapper for every node.

## A.5 Envelope/observation fields

| Field | Semantics | Evidence/status |
|---|---|---|
| `sourceID` | Stable logical declaration | Host-defined |
| `providerID`, `providerVersion` | Exact provider implementation profile | Required |
| `requestedLocator`, `resolvedLocator` | Requested and observed location | Redacted public projection |
| `decoderID`, `decoderVersion` | Exact grammar selection | Required for byte decoders |
| `extractorID`, `extractorVersion` | Record-selection policy | Required |
| `mediaType` | Claimed/detected MIME with provenance | Not a proof of syntax |
| `textEncoding` | Declared/recognized charset and selected policy | Must be explicit and traceable |
| `revisionEvidence` | Strong/weak/unknown source-version evidence | Must not overclaim |
| `observedBytes`, `observedRecords` | Numbers actually accepted | Completion-dependent |
| `bodyDigest` | Optional hash over exact observed bytes | Digest algorithm and span declared |
| `sourceConsistency` | Single read / repeatable read / verified snapshot / unknown | Backed by mechanism |
| `completion` | Complete / failed / cancelled / partial-for-diagnostics | Only complete may feed successful build |
| `diagnosticLocator` | Byte/line/record/pointer coordinates | Accuracy qualified |
| `authorizationScopeID` | Stable redacted scope reference | Never credential payload |

### Revision identity is layered

A provider-supplied ETag or database token may be useful but is not a substitute for the actual bytes a successful compilation used. A content digest of the observed bytes is strong **integrity evidence for those bytes**; by itself it does **not** prove the source didn't change during an unprotected multi-read, nor that other sources represent the same transaction. Repeatable-read or snapshot claims need provider-specific evidence.

## A.6 Consumption and stream-ownership state machine

```mermaid
stateDiagram-v2
    [*] --> Authorized
    Authorized --> Open : provider open
    Open --> Reading : first chunk/record
    Reading --> Reading : bounded next
    Reading --> Draining : extractor/transform finishes early
    Reading --> Complete : all required sources and checks at EOF
    Draining --> Complete : remainder checked
    Open --> Failed : open error
    Reading --> Failed : decode/io/revision/limit error
    Draining --> Failed : malformed late tail
    Open --> Cancelled : cancellation
    Reading --> Cancelled : cancellation
    Draining --> Cancelled : cancellation
    Complete --> [*]
    Failed --> [*]
    Cancelled --> [*]
```

A task-scoped iterator is not complete just because it returned a requested number of rows. For example, a 10-row preview of 100,000 NDJSON records may be useful for **diagnostics**, but cannot certify completion or publish a generation if the contract requires parsing every remaining input row.

A provider stream may support `finish()` returning a verifiable completion report; a compiler MAY instead drain/check to EOF, but not conceal a late error. Cleanup and resource release are required even when evaluation fails.

## A.7 Proposed public API isolation

- `ContentCollections`: immutable generation, entry, schema descriptor, read-only JSON bridge; **no filesystem or HTTP imports**.
- `ContentCollectionsCompiler`: source-plan orchestration, normalizer, schema-selection, validation, semantic assembly, staged sealing; depends on qualified Swift-JSON public products.
- `ContentCollectionsFormats`: independently selected pure decoders/extractors; can be split later by dependency/platform need.
- `ContentCollectionsSources`: host-authorized filesystem/in-memory/optional network providers; may be split into smaller targets if a platform dependency requires it.
- `ContentCollectionsLiquid`: later optional projection, **never imported into acquisition code**.

Keep one Git repository for the new content project. Avoid publicly freezing all five product names before we have proved cross-platform and dependency behavior.
