# S03 API targets and state machine

These are intended public contracts. Signature spelling may be adjusted only to satisfy actual Swift 6.4/external-consumer constraints while preserving these semantics and updating the API register. No Swift implementation is included.

## Public facade

| Type / member | Intended surface and meaning |
|---|---|
| ContentAcquisition | Host-constructed coordinator; init(registry, authorizer, budget); open(specification) async throws -> ContentSourceSession |
| ContentSourceSession | Public actor; header getter; next() async throws -> ContentSourceRecord?; finish() async throws -> ContentSourceEnvelope; abort(reason) async -> ContentCleanupReport |
| ContentSourceSpecification | Admitted immutable plan fields listed in S03-ACQUISITION; cannot carry live credentials |
| ContentSourceHeader | Read-only source/attempt/provider/profile identities, declared route/media, provisional revision facts |
| ContentSourceRecord | Read-only admitted exact JSON and separate bounded origin/body/resource/hint references |
| ContentSourceEnvelope | Read-only completed observation; restricted initializer controlled by Acquisition |
| ContentSourceRegistry | Frozen host registry of compatible provider factories and typed decoder/extractor pipelines |
| ContentSourceProvider | Registered Sendable factory opening one provider cursor under a scoped grant and budget |
| ContentProviderCursor | Single-owner next(maximumUnitBytes:) async throws -> ContentProviderUnit?; finalize() async throws -> ContentProviderReport; abort(reason) async -> ContentCleanupReport |
| ContentProviderUnit | Closed bytes(ContentByteChunk) or structured(ContentStructuredSourceValue) route; an opening cannot mix routes |
| ContentStructuredSourceValue | Exact JSON, provider locator and explicit source-kind mapping revision, with admitted retention lease |
| ContentByteChunk | Immutable admitted buffer, sequence, owner/retention lease; no mutable borrowed storage escaping its owner |
| ContentFormatDecoder / ContentRecordExtractor | Typed associated-event pump protocols below; paired and erased only through checked registration |
| ContentProviderReport | Adapter observations: consumed scope, exhaustion, counts, revisions and finalization; not a completion certificate |
| ContentDecoderReport | Profile revision, admitted input/output counts and accepted terminal grammar state |
| ContentStructuredInputReport | Direct route's exact-value ownership, mapping, ordering and exhaustion report |
| ContentExtractorReport | Profile revision, accepted/emitted counts, selection/cardinality checks and lineage coverage |
| ContentCompletionRoute | Closed sum: decoded(decoderReceipt) or direct(structuredAdmissionReceipt); never a nullable decoder success |
| ContentCleanupReport | Bounded secondary failures and cleanup disposition; never an eligible source envelope |

Provider factories open asynchronously under the selected grant/context. Provider next returns nil only at actual provider exhaustion; finalize is legal only then and can still fail. maximumUnitBytes is a hard inclusive bound for either a byte chunk or the admitted structured unit's accounted resident footprint, not just serialized JSON length. The provider must reserve before retaining a unit where controllable. A route mismatch fails incompatibleAdapterProfile. A structured unit cannot hide a driver blob or a borrowed cursor buffer inside JSON.

All source, attempt and profile identities are bound by the coordinator to one opening. Public reports may be constructed by trusted adapters; receipt constructors and envelope assembly are restricted. Provider-supplied sequence/count fields are verified against coordinator observations. The actor exposes no raw provider cursor and no unchecked factory for accepted records or completion receipts.

## Session states

| Current state | Operation/event | Next state / result |
|---|---|---|
| opening | grant/registry/open succeeds | ready |
| opening | denial/open error/cancel | failed or aborted; cleanup |
| ready | next | reading, set exclusion before first suspension |
| reading | one record admitted | ready; return record |
| reading | complete declared scope, parser and extractor terminal | exhausted; return nil |
| ready / reading | stage failure | failed; latch primary; abort resources |
| ready / reading | cancellation or abort | aborting, then aborted; never EOF |
| exhausted | next | return nil; no new work |
| exhausted | finish | finishing, validate reports/consistency; finished plus envelope, or failed |
| ready | finish | sourceNotExhausted; no success; session remains ready |
| reading / finishing | next or finish | concurrentSourceOperation; owning operation stays exclusive |
| finished | finish / next | sourceSessionFinished |
| failed | next / finish | rethrow retained primary terminal failure |
| aborted | next / finish | sourceSessionAborted |
| any terminal state | abort | idempotent cached cleanup report; cannot revoke an already issued envelope |

Reading/finishing always installs an in-flight operation token before await and checks it on resume. A duplicate caller cannot issue another read or consume the same output. Abort may enter while an operation is suspended: it invalidates that operation token, invokes the registered cancellation route once, and prevents a late callback from returning a record/envelope. Final envelope issuance is one atomic coordinator transition after the final cancellation check. Cancellation arriving after issuance does not retroactively invalidate evidence; the build still checks its own cancellation before seal and activation.

Actor message ordering provides no promise about which concurrent caller wins. The winning operation is deterministic only within its coordinator sequence. Dropping the actor reference is not a supported asynchronous cleanup strategy: the build owner MUST defer explicit abort/close on every unsuccessful path. Implementation must bound cleanup duration and retained state; final backend guarantees are recorded in S11/S14 qualification.

## Typed decoder/extractor pump

Registrations pair a decoder's associated Event with a matching extractor. Private erasure occurs only after that compatibility is checked. The API MUST preserve these pump semantics, even if implementation uses a private generic wrapper:

- Decoder advance(input, budget) throws -> step accepts a finite byte slice, drain, or endOfInput. Step reports consumed prefix length plus exactly one event, needInput, or finished(report). A slice stays owned and charged until its unconsumed suffix and all leases are released. A producer may consume a prefix without emitting an event; it must make measurable progress.
- The coordinator does not feed another slice while a suffix remains. Drain lets a decoder yield buffered events without fresh bytes. endOfInput is signaled exactly once after actual provider EOF; subsequent drain calls may finish buffered work. needInput after EOF is an incomplete-input error. finished before EOF is not source completion; extra bytes must be consumed under the declared grammar or rejected.
- An extractor advance(event/endOfInput/drain, budget) has the analogous one-output bound and reports whether an input event was consumed. It can retain an admitted event only under its retention lease. It finishes only after decoder/direct-admission exhaustion and its own required terminal checks.
- Each pump call is bounded and cooperatively checks cancellation. A no-input/no-output/no-terminal step with no declared work progress fails stalledAdapter; progress ticks themselves are metered. Bounded buffering cannot hide an infinite loop or unbounded event-to-record expansion.
- Document-oriented backends may buffer a whole finite input under an explicitly charged maximum; they must not advertise memory proportional only to chunk size. One-output pumping does not imply constant total memory.

The pump uses narrow backend events rather than a new public recursive AST. Exact JSON is used as soon as source-kind distinctions have been explicitly resolved. Full-document JSON, streaming JSON events and CSV rows may therefore have different typed pairs. S10 selects actual public sibling event names and backends.

## Evidence assembly

The envelope binds build/plan revision, source and attempt IDs, provider/profile revisions, completion route, extractor receipt, selected scope/coverage, observed revision/consistency facts, origin coverage and relevant budget-accounting references. Optional source digest means bytes actually observed under its digest profile; it is never an invented revision certificate.

The coordinator checks: provider EOF/finalization; decoder or structured terminal acceptance; extractor completion; monotonically observed counts; every record's attempt identity; selection coverage; declared consistency predicates; no latched failure/cancel; no unreleased forbidden state. Counts from a fan-out branch distinguish provider units, decoded units, selected records and downstream materialized records. The envelope does not claim those counts are identical.

Operational error codes added by S03: sourceNotExhausted, concurrentSourceOperation, sourceSessionFinished, sourceSessionAborted, invalidSourceReport, incompatibleAdapterProfile, unsupportedSourceKind, incompleteSourceInput, extractionIncomplete, stalledAdapter, sourceConsistencyUnsatisfied, sourceCoverageUnsatisfied, sourcePermissionDenied, sourceLimitExceeded. S14 supplies the stable diagnostic wire format.
