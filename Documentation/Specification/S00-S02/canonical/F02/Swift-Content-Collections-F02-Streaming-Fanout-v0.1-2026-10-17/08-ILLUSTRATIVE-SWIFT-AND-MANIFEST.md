# F-02 — Illustrative Swift Surface and Manifest

**All declarations here are conceptual, deliberately uncompiled, and not assertions about Swift-JSON 1.7.0's emerging public API.** The goal is to freeze host-observable semantics before choosing implementation types.

## 1. Authored manifest — one JSON source, three targets

```yaml
# NOT FINAL MANIFEST SYNTAX
sources:
  library:
    file: library.json
    projection: {format: json-strict-v1}
    verification: whole-source
collections:
  siteSettings:
    source: library
    sourceSelection: {jsonPointer: /site}
    root: document
    transform: {engine: JSONTransform, operation: identity}
    schema: {strategy: infer}
  authors:
    source: library
    sourceSelection: {jsonPointer: /authors}
    root: records
    transform: {engine: JSONTransform, operation: identity}
    identity: {field: id}
    schema: {strategy: infer}
  articles:
    source: library
    sourceSelection: {jsonPointer: /articles}
    root: records
    transform: {engine: JSONTransform, operation: identity}
    identity: {field: id}
    schema: {strategy: infer}
```

`identity` is a Content compiler index rule; it doesn't automatically inject an `id` field. `transform` uses one general-purpose JSON transform authority. Native selectors do not perform generic transformations.

## 2. Conceptual type responsibilities

```swift
// Swift-shaped pseudocode — NOT compiled/qualified.
struct SourceProjectionGroupPlan: Sendable {
    let source: SourceID
    let profile: SourceProjectionProfileID
    let authorizedSelection: NativeSelectorPlan
    let requiredCoverage: SourceCoverageRequirement
    let branches: [MaterializationBranchPlan]
}

struct MaterializationBranchPlan: Sendable {
    let target: ContentCollectionID
    let selection: NativeSelectorPlan
    let root: ContentRootMode  // .document | .records
    let transformPlan: JSONTransformPlanHandle
    let originFacts: MaterializationFactBindingPlan?
    let branchLimits: ContentBranchLimits
}

struct RoutedSourceUnit: Sendable {
    let value: JSON                       // Exact Source JSON unit or fragment
    let origin: SourceOriginReference     // Typed F-01 evidence, not injected data
    let sourceCoordinate: SourceCoordinate
}

struct FanoutDispatchCompletion: Sendable {
    let sourceAttempt: ContentSourceAttemptID
    let projectionProfile: SourceProjectionProfileID
    let selectorPlanDigest: ContentDigest
    let completedTargets: [ContentCollectionID]
    let branchCoverage: [ContentCollectionID: SourceSelectionCoverage]
}

// The coordinator alone has exclusive access to the provider session.
// Conceptual flow — any actual async signature and ~Copyable design is open.
let session = try await provider.open(qualifiedSourcePlan)
let router = try FanoutCoordinator.compile(allAuthorizedBranches)
while let unit = try await session.nextProjectedUnit() {
    try await router.routeAndAcknowledge(unit) // bounded demand; may block upstream
}
let sourceEnvelope = try await session.finishWithCompletionTriad()
let fanoutReceipt = try await router.finish(sourceEnvelope)
let branchCandidates = try await router.finishTransformations()
let generation = try compiler.qualifyAndSeal(
    sourceEnvelope: sourceEnvelope,
    fanoutReceipt: fanoutReceipt,
    candidates: branchCandidates
)
```

This sketch deliberately hides the decoder/extractor ownership and the fact that there may be more than one provider projection group. `finishWithCompletionTriad` denotes the logical receipts, not a currently available API. The generation coordinator must own cleanup and rollbacks on all errors.

## 3. What Swift-JSON currently proves and does not prove

Pinned source basis: `ThorFuchs/Swift-JSON` commit `f975ac1c5a18af9b422db0994cbc551fd37eee2f` (1.6.0 release base).

- Public `JSONStreaming.JSONEventSequence` accepts one caller-owned async sequence of `JSONByteChunk`, emits provisional `startObject`, `key`, scalar etc., and finally `documentCompleted(JSONStreamSummary)` for a single document. Iterator calls must be serial; no prefetch task is installed by that facade.
- `JSONTopLevelArraySequence` exposes provisional complete elements plus `documentCompleted`. It covers top-level arrays only, not nested `/articles` extraction from arbitrary object roots.
- Neither API alone constitutes a public nested JSON Pointer-based streaming router, branch-aware projection or revision-safe fan-out.
- The planned 1.7.0 `JSONTransform` module seeks reusable immutable transformation plans and host-supplied pull inputs; its Codex brief explicitly leaves the final public API and async integration to qualification. Don't build F-02 on unverified shape assumptions.

Links to inspected source, fixed SHA: [JSONEventSequence.swift](https://github.com/ThorFuchs/Swift-JSON/blob/f975ac1c5a18af9b422db0994cbc551fd37eee2f/Sources/JSONStreaming/JSONEventSequence.swift), [JSONEvent.swift](https://github.com/ThorFuchs/Swift-JSON/blob/f975ac1c5a18af9b422db0994cbc551fd37eee2f/Sources/JSONStreaming/JSONEvent.swift), [JSONTopLevelArraySequence.swift](https://github.com/ThorFuchs/Swift-JSON/blob/f975ac1c5a18af9b422db0994cbc551fd37eee2f/Sources/JSONStreaming/JSONTopLevelArraySequence.swift).

## 4. Required external consumer proof

One Swift 6.4 library consumer must:

1. Read a single nested JSON file using one authorized source attempt;
2. Select `/site`, `/authors`, `/articles` without constructing the full `library.json` parent in memory when streaming projection is supported;
3. Route branch-specific source JSON views with exact original source-coordinate evidence and no accidental extra fields;
4. Use a public `JSONTransform` API for each target, with 0/1/N results and bounded accounting;
5. Reject malformed late JSON, missing required pointers, duplicate identity and denied selection union;
6. Preserve the previous sealed generation on all failures;
7. Repeat under constrained queues, slow branches, quota exhaustion and Linux/Apple targets; qualify WASI only where supported.

Anything less demonstrates only a component, not this architectural interface.
