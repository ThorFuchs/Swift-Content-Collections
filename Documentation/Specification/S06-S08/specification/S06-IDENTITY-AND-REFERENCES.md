# S06 Stable identity and qualified references

Owner: Compiler for policy/index qualification; Core for accepted read values. Requirements S06-R001–S06-R010 are indexed in registers/requirements.json. All work is finite and uses the S03 shared job ledger.

## Entry identity

ContentIdentityPolicy is none, optional(binding) or required(binding). A binding selects a concrete property/index path within the final materialized record, or an explicitly authored aligned source-origin binding. Path access is typed bounded content admission, not a new query language. Complex computed IDs are materialized by JSONTransform before this check. Origin-derived IDs require F01 exposure permission, a versioned mapping and contribution evidence; they are separate metadata unless the transform also writes a field.

The resulting ID must be a nonempty exact string admitted as ContentEntryID over JSONKey. No whitespace trimming, Unicode normalization, case folding, numeric stringify or path repair occurs. Empty/oversized strings fail. Source numbers may be explicitly converted to strings through the qualified transform plan, with collision checks afterward. Null and wrong-kind values fail. For optional binding only an absent path means anonymous; required binding rejects absence. A none policy creates no stable index and must not guess an id property.

All present IDs are unique within one owning records collection, including under optional policy. Equal IDs in different collections are permitted. Duplicate records with the same ID fail even if their exact JSON payloads agree. Duplicate decoded scalar spelling is a collision; composed and decomposed scalar spellings remain distinct. Index comparison/storage must use exact-key semantics rather than ordinary Swift String dictionary equality.

The complete index maps stable ID -> owning ordinal in one generation. The count and root-mode checks agree with the materialized array; an index may cover fewer entries only under optional identity, with anonymous count recorded. Ordinals are assigned from the owning target's final order, not source row numbers or view order. Reordering a collection changes ordinals even when all stable IDs remain the same.

Identity is a declared logical continuity contract. The compiler cannot infer that an ID reused by an author means the same real-world entity; applications needing that rule must declare an additional revisioned semantic check. Deletion and later reuse never allow an old generation-local locator to point at the replacement. Renaming a collection or changing ID policy requires explicit plan evolution and invalidates affected references/views; no automatic alias or redirect is invented.

Documents have no entry index. A document array is still a document and cannot silently become a records reference population. V1 stable semantic reference targets are entries in records collections within the same declared generation scope. Nested-value/document references would need a separately versioned contract; callers may still explicitly prepare typed value paths through their pinned scope.

## Reference rules

A ContentReferenceRule names a relation, typed concrete/evidence source selector, fixed target collection, input-presence policy, null policy and target-resolution policy. V1 selectors locate exact string ID values; arrays use explicit arrayItems selectors, preserving canonical order. The rule does not parse URL-like strings, infer collection names or fetch external data. Dynamic collection selectors are not in V1. Several declared rules can target different collections.

Policies are independent:

| Dimension | V1 choices and meaning |
|---|---|
| Input presence | required rejects an absent selected field; optional records absence |
| Explicit null | forbidden rejects null; allowed records a declared null relation |
| Present nonnull target | required must resolve; optional may record targetMissing |

Thus an optional field can still require every present ID to resolve. A required field may be explicitly nullable if the author says so. Wrong-kind data, invalid ID, incomplete target index, wrong generation, integrity failure, cancellation and limits are errors under every policy; optional resolution only permits ordinary target absence after the complete target census.

Each matched nonnull source string is admitted as a ContentReferenceTarget(collectionID, entryID). Resolution runs against the completed same-candidate identity index after target schema/ID qualification. The accepted ContentReference contains logical target, resolved ContentEntryLocator, source owner/address, relation name and rule/qualification revision. It has no unchecked public initializer and no callback for future resolution. It is a separate semantic facet; canonical JSON stays ID-valued text.

ContentReferenceResolution has resolved(ContentReference), nullValue, or unresolved(ContentReferenceTarget, targetMissing). An absent input is ContentPresence.missing around that resolution, not a fabricated null/empty ID. For many-item rules, each present array item has its own concrete source address and result; array order and duplicates are retained. A missing selected array and an empty present array remain distinct. The compiler stores enough declared relation metadata to expose the difference without hiding an unloaded field.

Required target resolution blocks sealing until every required edge passes. Optional unresolved targets are admitted only by policy and carry an absence/keyspace dependency. A missing target collection is a plan error, not an optional absent entry. A target with no stable identity policy is incompatible with stable-ID reference resolution.

## Cycles and read behavior

A references B and B references A is legal when both entries/identity indexes are complete. Reference validation checks finite edges against completed indexes; it never recursively expands values. A compiler stage cycle where A's materialization needs B's qualified output and vice versa is rejected at plan admission. This remains a stage-DAG constraint rather than a third content root mode.

Core getters return accepted reference metadata/resolution synchronously. They do not load the target, follow a reference or replace an ID string with an object. ContentReadScope.prepareReference(reference,limits:) explicitly loads one complete bounded entry from the pinned generation. Its logical ID, index locator and stored owner must agree; a mismatch is integrity failure, never missing. A reference itself is metadata, not a generation pin; a prepared parent handle retains the shared generation lease.

No recursive expansion API is included in V1. A host may explicitly prepare a finite set/depth with a visited set and charged bounds, returning a separate presentation structure. It must not claim a partial expansion is a complete canonical entry. Templates receive already prepared values without read scopes or recursive loader callbacks.

Reference/deletion changes invalidate dependent products before a new candidate can seal. Removing an entry leaves previous pinned generations intact; it does not rewrite old reference tables. Resolving a durable logical target in a new generation is a fresh explicit operation through that generation, not reuse of an old locator.
