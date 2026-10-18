# S03 Acquisition: source observation and completion

Status: contracts specified for this milestone; implementation and backend qualification pending. Owner: ContentCollectionsAcquisition. Requirements S03-R001–S03-R016 are indexed in registers/requirements.json.

## Plan and authority

A source declaration identifies the logical ContentSourceID, provider selection and revision, typed locator, declared payload route, decoder/extractor profiles, source-kind mapping profile, finite limits, consistency predicates and permitted metadata exposure. Admission resolves these against a host-built immutable registry. Unrecognized versions, incompatible provider/decoder pairs, duplicate registry identities and ambiguous automatic format selection fail before opening a resource.

Only a provider receives a scoped host grant. A locator is data, not permission. A decoder receives admitted bytes or a paired adapter's typed events; an extractor receives decoded events. Neither receives credentials, a path opener, a transport client or a callback for acquiring another source. Normalization through JSONTransform remains S04 work. Format selection is explicit, or a named bounded detection profile whose result and revision are recorded; speculative fallback among parsers after a failure is prohibited.

Registries are constructed in Swift by the host, frozen before the build, and addressed by exact names plus revisions. A manifest selects registered implementations; it cannot install code or raise capabilities. Each registration states supported media/profile versions, input route, event contract, deterministic behavior, cancellation and resource bounds. Core-only clients need not import native format backends.

## Three stages

| Stage | Produces | Completion means |
|---|---|---|
| Provider | Ordered immutable byte chunks, or admitted structured values through a declared direct route | Actual input exhaustion, required transport/cursor finalization, observed revision facts and cleanup obligations satisfied |
| Decoder or structured admission | Typed syntax/events or exact JSON values | Full declared grammar and terminal state accepted; for direct values, ownership/type/ordering/source mapping checks completed instead |
| Extractor | Ordered ContentSourceRecord values | Required selection policy completed, cardinality/header/shape checks passed, every retained record has honest lineage |

The open header is provisional. It may contain declared media type and preliminary revision hints, never a successful final digest or isComplete bit. The coordinator creates a completed ContentSourceEnvelope only after all three stages are complete, their counts agree, and the declared coverage and consistency predicates hold.

Returning enough useful records does not complete acquisition. A consumer that selects the first record must still drive the required source scope through decoder and extractor completion before sealing. It cannot discard trailing raw bytes and call that validation. A malformed final row, late transport error, unsupported native token or extractor-finalization error fails the attempt even when every previously emitted record looked valid.

The declared scope may be a single selected file, one database query, one HTTP response or an authored directory enumeration. Completion proves that scope, not an undeclared larger universe. A query limit or server pagination limit is recorded as scope/coverage; it must not be disguised as exhaustive source coverage. Directory ordering and pagination termination policies must be explicit. New acquisitions for required linked resources are separate authorized source observations.

## Source record handoff

ContentSourceRecord has sourceID, attemptID, sequence, locator, payload: JSON, originFacts reference, optional body candidates, resource candidates and schema-hint references. Every variable-sized part is admitted under the job ledger. The exact carrier can be any JSON value; the downstream authored target determines document versus records and records require objects. An extractor never creates ContentEntry, ContentValue, a stable target identity or an accepted descriptor.

The locator has a typed coordinate family and precision (exactByteRange, exactLogical, approximate). Coordinates can include exact JSON pointer tokens, line/row indices, a granted-root-relative path or driver-reported key cells. Coordinates, source identity, attempt identity, stable entry identity and generation ordinal are distinct. No synthetic byte span is attached to generated JSON. Multiple output records from one decoded document retain their own lineage.

Pure source-kind mapping is explicit and profile-versioned: e.g. textual CSV cells remain strings; a database blob requires a declared binary mapping or rejection; a TOML local date preserves its native distinction until mapped to declared text plus a facet candidate. This mapping does not perform a general query, join, schema-default insertion or business transformation. Narrow adapter-owned native cell/event types do not cross the public exact-JSON record boundary.

Absent cells, explicit nulls, empty strings, empty containers and unsupported native kinds stay distinct. A parser error is never null. There is no implicit numeric/date promotion, Unicode normalization, header guessing, key case folding or resource fetching. JSON duplicate-key policy and format-native key restrictions are recorded by the selected profile; no last-wins fallback may silently erase a collision.

## Origin, hints and named transform input

Origin facts are bounded, redacted observations: source/profile revisions, honest coordinates, declared versus observed metadata and coverage. They are separate from payload JSON and from F01 named input. Only an authored allowlist projection may expose selected facts to JSONTransform in S04. Credentials, grants, opaque cleanup handles and raw sensitive locators never become named JSON input or reader metadata by default.

Schema hints record provenance, trust class, observed/declarative status and sample coverage. They are not authoritative target schemas. A decoder can report a SQL declaration or native date token; S05 decides whether a declared-generated schema or facet policy consumes it. A failed source attempt's provisional hints may survive in bounded diagnostics but cannot become an active schema.

## Fan-out, staging and retries

F02 remains authoritative: one physical source owner may share a compatible decoder/projection while branch logical views and extraction receipts remain independent. Per-branch queues, staging and replay are bounded. When a branch stops early, the owner either continues validating the full required source for all branches or aborts the candidate. Branch cancellation cannot silently truncate siblings. A branch failure prevents activation unless an authored independent target policy explicitly removes that branch before candidate construction.

Retries create a new attempt identity and restart all relevant completion evidence. Records from incomplete attempts cannot be spliced together. A resume/replay optimization requires revision-qualified immutable staged input, authenticated coverage metadata and the same profiles; otherwise reacquire. Source revision equality is a fact with a stated scope, not proof of a cross-source snapshot.

## Coverage and consistency

ContentSourceCoverage records the selected scope, units visited/emitted, omission reasons and whether every declared scope component terminated. ContentSourceConsistencyEvidence is a finite set of typed facts (e.g. transaction snapshot, provider version token, verified immutable revision, observation interval) with scope and limitations. Requirements are explicit predicates over those facts. There is no misleading total ordering from weak to strong, and no promotion of an ETag, digest, timestamp or individually repeatable read into common multi-source snapshot isolation.

These results support later candidate qualification; they do not seal or activate a generation. Acquisition success, materialization success, schema validity, representation qualification, candidate sealing and active selection remain separate events.
