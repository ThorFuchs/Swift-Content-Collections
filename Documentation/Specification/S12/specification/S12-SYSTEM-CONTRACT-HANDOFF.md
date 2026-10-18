# S12 Required upstream closed system contract

This is a concrete acceptance brief for Swift-Liquid, not a declaration of APIs that exist today. The Content Collections architecture still requires closed System Values & Views. The current source snapshot establishes the gap; it does not supersede that product requirement. Upstream chooses additive public declarations and compatibility/version policy. Before the rich adapter can compile, replace this semantic mapping with a reviewed immutable sibling public pin and real external-consumer calls.

## Required semantic surface

The sibling must admit an immutable finite environment of values with primary behavior plus closed metadata/representation views, using validated typed construction and no arbitrary property resolver/Drop callbacks. Each constructor must make kind/context/availability admission explicit, reject unknown system keys and count resident content. Core and standard Shopify clients must remain source/behavior compatible under the documented version policy. Swift-Liquid must not depend on Content Collections, Swift-JSON or Vapor to implement this facility.

The standard syntax profile must reject the new `.$` segments. A separately selected extended profile parses a distinct system segment kind. A dot-dollar token cannot be lowered to an ordinary key string. Ordinary `article.descriptor`, `article["$descriptor"]`, composed/decomposed content keys and computed bracket lookups retain ordinary behavior. Dollar does not become a generic legal root, assign target, filter name or dynamic registration namespace. The upstream vocabulary is closed and versioned; the names below are requested inherited semantics, provisional until upstream acceptance.

| Requested system property | Content supplier | Required result |
|---|---|---|
| .$value | Exact selected content projected under explicit numeric policy | Undecorated primary value |
| .$descriptor | Visibility-filtered effective S05 descriptor | Immutable bounded public descriptor view |
| .$plain | Qualified plainText representation | Precomputed exact text; carries no HTML trust |
| .$htmlText | Qualified htmlText representation | Once-encoded HTML text payload plus supported-use identity |
| .$html | Qualified htmlFlowFragment representation | Prequalified DIV-flow fragment and policy/context identity |
| .$markdown | Explicit accepted Markdown body/derivative profile, if upstream supports it | Markdown text without HTML trust; unsupported in initial required adapter |

S12 initially requires the first five, with availability explicitly recorded. Markdown access is an extension gate: the adapter cannot register that name itself or expose source body text as HTML. Unsupported optional vocabulary does not block the first five once they are publicly complete. Representation name-to-system mappings are exact plan declarations; there is no guessed `html` label based on media type, annotation or string contents.

## Primary behavior and decoration

Printing a decorated value, truthiness, equality/comparison, membership and normal arithmetic/filter input dispatch use its primary projected Liquid value. Ordinary object member selection/array index selection/iteration returns decorated selected children where those children were admitted. Empty values retain ordinary primary truthiness; null is not missing. An assign pass-through and explicit render binding retain the same qualified wrapper. A value-changing operation such as upcase, append, arithmetic, capture-as-string or JSON reparse returns an ordinary value and cannot retain unproven descriptor/representation trust. Selection-only/reordering operations may preserve selected existing wrappers, but the exact built-in behavior matrix needs upstream tests for map, where, sort, uniq, first/last, slice, reverse, default, concat, include/render and loop bindings. Newly computed containers may contain retained child wrappers without inheriting the original container's descriptor.

`.$value` explicitly removes the decoration; subsequent transformations cannot revive it. Rewrapping arbitrary callback output by copying a field's metadata is prohibited. Descriptor member ordinary lookup exposes only its closed projected fields, with no path to full schema or native object reflection. All system getters are synchronous and bounded, with no I/O, async callbacks, compilation, conversion, sanitization or retry. Descriptors may share backing storage but access/work/output/retained occurrence charges remain finite.

Unknown system names are configuration/syntax errors under the selected extended version. A known but unsupplied representation throws a distinct systemRepresentationUnavailable, preserving notRequested/unavailable/optionalFailure reason in bounded host diagnostics. A missing ordinary content member retains Liquid's standard missing behavior; it must not be confused with failed qualified system access. The rich strict host must use the throwing render API and must not recover unavailable system products as empty output. Native exposure may deliberately omit optional payloads, but a template that accesses the omitted known product still fails explicitly.

## Accounting and qualified placement

Upstream must account cumulative primary nodes/depth, descriptor views/fields/text, representation bytes, aliases, system lookup work, callback-boundary values and output in one invocation's budgets. Current LiquidLimits.contextValues counts values, but does not promise context string/key byte admission. Content host admission supplies a separate explicit bound; it does not fill an undocumented upstream API with fake shared-meter semantics. Cross-render caches need finite eviction/retention and lease ownership. No detached work or lazy store loader may be retained by a system value.

The sibling must document how preencoded htmlText is emitted once and how fragment context is represented/admitted. A type named safe or a Boolean constructor is insufficient as a Content qualification receipt; the adapter verifies the restricted accepted Content representation and policy before invoking a trusted upstream construction API. Placement is a host/template qualification responsibility under S12-RENDER-BOUNDARY.md. This does not require a universal automatic HTML-context checker as a prerequisite: the initial rich mode uses trusted, reviewed immutable template bundles and explicit placement attestations. A future static checker is separate and must expose real output-site/context evidence.

## Acceptance and migration

Required external-consumer proof: compile with public imports only; create primary/decorated/null/array/object values, descriptors and qualified representation slots; extended and standard parsing corpus; literal-dollar collision cases; unknown/unavailable access; decoration preservation/loss matrix; output escaping/contexts; alias budgets; concurrent invocations; cancellation; and original Shopify corpus. Pin manifest, source commit, public API inventory, migration notes and actual results. A source tree lacking any required constructor, environment render overload, context/availability carrier or finite admission path cannot close the gate.

Current `LiquidSyntaxMode` is lax/strict/strict2; none means extended SystemValues. Content Collections MUST NOT reinterpret `.strict2` as an extension switch. Existing String-keyed template identity and a future exact-key template bundle also need coordinated upstream/Vapor acceptance. Separate review work or local checkpoint evidence cannot be silently treated as merged main. S15/S16 must recheck all pins immediately before scaffold manifests are finalized.
