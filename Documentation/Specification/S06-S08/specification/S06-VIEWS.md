# S06 Reference-only views

A ContentView is a named, immutable ordered reference list over already-qualified records entries in one candidate/generation. It owns membership/order metadata, not duplicate record JSON, a new schema or modified descriptors. Aggregation, projection that changes fields, joins that add fields, and summary records are new owning document/records targets governed by their own target schema.

## Definition and lifetime

ContentViewDefinition contains exact view ID, definition revision, finite declared population collections, selection/order program references and parameters, lifetime mode, duplicate policy, dependency scope and limits. Every population is an admitted records collection in the same scope. The stage DAG declares all prerequisites, including descriptor/representation inputs used by selection. Unknown populations and evaluation cycles fail before source acquisition.

| Mode | Admission | Cross-generation meaning |
|---|---|---|
| stableMembers (default) | Every emitted member has a qualified stable entry ID | Logical collection/ID tuples can be explicitly re-resolved; sealed membership/order remains a fact about its original generation |
| generationLocal | Every emitted member has a valid same-generation owner/ordinal; stable ID may be absent | Positional membership cannot be exported as durable identity or transplanted into another generation |

A stable view over an optional-ID collection is valid only if every selected member is identified. Unselected anonymous entries remain part of the population dependency. A generationLocal view can contain both identified and anonymous members, but its declared lifetime stays generation-local. Persisting such a view inside an immutable generation is allowed; persisting its ordinal as a durable cross-generation relation is not.

ContentView metadata records generationID, viewID, definitionRevision, lifetimeMode, duplicatePolicy, population/dependency revision, memberCount and member artifact identity. A declaration fingerprint is not membership identity. An empty completed view is valid and records its complete population dependency; it is not a missing/unexecuted view.

## Selection without loss of owner identity

JSONTransform remains the sole general filtering/sorting/selection authority. The Content binding supplies a finite declared population with coordinator-issued selection tokens identifying candidate owners/ordinals, alongside or within explicitly separate selection input. The output channel must yield those tokens or qualified bounded ordinals under an actual public sibling contract. Tokens are unqualified result data until the compiler validates them against the declared complete population and candidate.

Never identify an output row by deep JSON equality, an id-looking field, array object identity or arrival position after an arbitrary transform. Two distinct entries can have identical JSON. An output token must designate an existing unchanged member; unknown owner, out-of-range ordinal, stable-ID/locator disagreement, cross-generation token or undeclared population fails viewMembershipInvalid. A result that contains newly constructed row JSON is not automatically a view and must use a new owning target.

This is a required S04 binding capability, not an invented JSONTransform method. If the eventual public API cannot carry/output the required membership channel for a profile, admission fails unsupportedViewProfile until the sibling supports it or an explicitly reviewed alternative binding is qualified. The main repository does not fill the gap with a second predicate/sort evaluator.

## Order, ties and duplicates

The final ordered token stream is authoritative view order. Plans choose producerSelectionOrder, or an explicit qualified JSONTransform order with typed key/missing/null handling and a deterministic total tie policy. No ambient locale, process hash iteration, wall clock or filesystem enumeration order may decide a tie.

For stable mode a tie policy may use exact collection/ID UTF-8 order; for generation-local mode an explicit final tie key may use declared population rank and owning ordinal. These policies must be bound into the actual transform program/binding. The compiler does not secretly apply a second sorting implementation. If no total deterministic order can be qualified, reject the profile rather than claim reproducibility.

Duplicate policy defaults to reject, comparing the resolved generation/collection/ordinal tuple. preserveOccurrences is explicit and retains each repeated member in its exact output position. A repeat does not allocate a new record or stable ID. The view ordinal is a separate zero-based UInt64 occurrence coordinate, distinct from the owning target ordinal. Multiple collections with the same stable ID are distinct members. All expanded counts and member storage are bounded before sealing.

## Metadata and dependencies

Each member references its original schema-qualified entry, descriptor, provenance, body/resource associations and representations. A view does not retitle a field, generate HTML, change canonical JSON or infer another item schema. View-level display metadata may describe the view itself under a declared metadata profile; it cannot be confused with per-entry overrides.

Selection depends on the complete declared population, including absent/future matches and nonmembers whose data/order keys could change. Positive member lineage is insufficient. Initial V1 uses conservative whole-population revisions plus any schema/descriptor/representation policy read by the selector. Narrower key/range membership evidence is an optional later qualified optimization. A newly inserted top-ranked record must invalidate latest-N even if no previous member changed.

Deleting a selected entry requires recomputing/requalifying the view; a dangling required member blocks seal. All declared stored views are required products in V1. Optional view omission would need a separately versioned availability contract; a failed selector must not become an empty view. View-on-view populations are not a distinct V1 authoring route: compose the selection program over declared owning populations through JSONTransform, or define a new target if content changes.

## Paging

Core ContentViewEntryReference contains owning locator and optional stable logical target. ContentViewItem adds viewOrdinal plus a complete prepared ContentEntry for record-page preparation. ContentViewPage contains ordered items and an explicit continuation. Repeated members may share resident immutable entry storage but preserve their separate occurrences.

ContentReadScope.prepareViewRecords(view,after:limit:limits:) explicitly performs bounded preparation and returns a page of complete entries with their member metadata. Member/view order is immutable; count/byte/depth bounds can force a smaller page or readLimitExceeded, never a truncated entry. The continuation binds generation, view/definition revision, lifetime/duplicate/order profile and next view ordinal. A plain token is not a lease. S09/S13 define physical indexing and wire admission.

The getter never acquires sources, reruns selection or silently resolves against current active content. Existing prepared pages survive parent-scope close under the shared generation lease. Passing a view or continuation to another generation fails generationMismatch even when stable IDs look the same.
