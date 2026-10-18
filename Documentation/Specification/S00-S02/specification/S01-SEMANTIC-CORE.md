# S01 Semantic core contract

**Status:** specified behavior and intended public names. Swift 6.4 compilation and external consumer checks precede public API freeze.

## Exact value and root model

ContentValue is an immutable prepared view over exact Swift-JSON JSON, with an address, applicable descriptor and admitted semantic facets. ContentValueKind has null, boolean, number, string, array and object. Dates, URLs, bodies, references and derivatives are separate facets/products, not another JSON engine.

A document owns one exact value of any JSON kind. Records own an ordered array of objects. Root mode is authored before materialization and retained in metadata. A document gets no synthetic record wrapper/ID. A records schema qualifies the owning array; each entry has its applicable item descriptor.

ContentCollection is bounded immutable catalog metadata, not a promise that all records are resident. Read preparation is explicit.

## Identity and names

| Type | Meaning |
|---|---|
| ContentCollectionID | Exact logical collection name |
| ContentEntryID | Authored stable ID within a records collection |
| ContentViewID | Exact logical view name, separate from definition revision |
| ContentGenerationID / ContentRevisionID | Opaque versioned identity, encoded under S08 |
| ContentEntryLocator | Generation + collection + materialized target ordinal |
| ContentValueAddress | Generation + collection + typed path from owning JSON root |
| ContentDescriptorID | Generation-local shared descriptor identity |

Logical name wrappers reuse JSONKey exact decoded scalar identity. Ordinary Swift String dictionary equality must not collapse composed/decomposed spellings. Different JSON escapes for the same decoded scalar sequence denote the same key.

Construction from an existing JSONKey is a trusted wrapper operation, not a bounded admission claim. Plans/read requests re-admit names under finite profiles. Empty/length restrictions belong to the authored admission profile; no silent repair or normalization occurs.

Target ordinals are not source rows. They are generation-local. Stable IDs are separate optional metadata and are never injected into canonical JSON automatically. Declared identity collisions reject qualification.

## Paths and presence

ContentValuePath contains property(JSONKey) or index(UInt64) segments. Empty path means owning root. A records entry's first index is its materialized ordinal, preserved through view/page selection. Platform index conversion is checked.

ContentEvidencePath is a different type and can contain arrayItems patterns. Literal star properties, concrete indices and schema-item patterns never share an authoritative display-string key. Paths are addresses, not a new query language.

ContentPresence has missing and present(T). Present null remains a ContentValue of null kind. Empty string/array/object are present. Errors, pruning and unavailable output are not ContentValue cases.

member(key) on an object and element(at:) on an array return presence. Wrong-kind access throws. Scalar access returns String, Bool or exact JSONNumber without coercion.

Every prepared ContentValue is a complete finite subtree. No unloaded data is represented as missing. An oversized subtree fails its explicit read budget; callers can prepare a smaller path or record page. Partial exposure has a distinct projection type, never a false complete entry.

ContentField is a lightweight present-member projection containing its exact key and child value, with forwarding descriptor/address access. It shares storage. field(key) has the same kind/missing behavior as member lookup.

## Descriptors

Every accessible node has an immutable effective descriptor. Tables are shared per generation instead of copying verbose schema metadata per field.

Title/description are nonoptional strings. Default title fallback is the exact property spelling for property nodes, otherwise empty, with displayFallback origin. An absent description is empty with absent origin; no explanatory prose is fabricated.

ContentConstraintKnowledge distinguishes known(T), notApplicable and undetermined(reason). Requiredness is parent membership; it is not applicable to an owning scalar root. Undetermined cannot hide failed evaluation or exhausted budgets. S05 fixes applicability/annotation conflicts and supported profiles.

Successful branches and dynamic scope determine effective annotations. Agreeing meanings can share a descriptor. Conflicts require an explicit override or fail under strict policy. Raw schema inspection cannot substitute.

Default, format, readOnly/writeOnly and contentEncoding/mediaType keep standard semantics. They cannot mutate values, grant access, enforce semantic date conversion or qualify HTML by themselves.

## Facets references and resources

ContentSemanticFacets is a closed versioned set: date/time, URL, body, content reference and resource association. A facet records its qualifying policy/revision and original value address. Its getter is pure.

Date forms distinguish instant, local date, local date-time and offset-bearing values. URL qualification retains exact text and explicit scheme policy without fetching. Bodies retain canonical media/source identity, provenance and derivative/resource associations. Their detailed payloads/registries are assigned to S05/S07.

ContentReference denotes a stable logical target and its resolved locator in the same generation. Required references resolve before seal. Optional unresolved relations have explicit declared status, not invented targets or swallowed operational failures.

Reference-only ContentViews preserve owners/order/provenance without owning duplicate records. Anonymous entries may appear by generation-local locator. Durable cross-generation references require stable IDs. Newly derived JSON is a new owning target with its own qualification.

Resources retain semantic identity and immutable revision. Equal blob bytes do not merge semantic identities. A reference never implicitly acquires a path/URL.

## Representations

ContentRepresentation identity includes canonical address, name, qualifier policy/version, converter revision and target context. Availability distinguishes qualified, not requested, unavailable and permitted optional failure. Unknown names are errors; required failure blocks seal.

Getters never convert, sanitize, perform I/O or return implicit empty strings. PreparedContentRepresentation contains explicitly loaded bounded resident payload. HTML text, element fragments, attributes, URLs and script/style contexts are not interchangeable.

## Equality construction and trust

ContentValue has no automatic deep Equatable/Hashable promise. Address identity and bounded exact JSON equality are separate. equalsJSON(other, limits:) uses JSONComparison and can throw; it ignores descriptor/representation identity.

Swift Hasher is not stable storage identity; S08 owns encoding/hash domains. Arbitrary synthesized Codable is not authoritative persistence.

Qualified handles have no unchecked public initializer. Package-owned accepted-generation/read-verification gateways mint them. External backends return data/evidence to those gateways. Native host code is trusted application code; access control is not an adversarial in-process sandbox.

