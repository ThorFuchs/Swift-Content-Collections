# ContentCollectionsLiquid

Exposes a `ContentSnapshot` to [Swift-Liquid](https://github.com/ThorFuchs/Swift-Liquid) 4.x as ordinary values or a resident system-value environment. It is the `ContentCollectionsLiquid` product of this package; the `ContentCollections` core target never imports Liquid.

```swift
let liquid = try ContentLiquid(snapshot: snapshot)            // projected once per snapshot
let html = try await liquid.engine().render(template: source, context: liquid.context)
```

For the explicitly selected closed-system profile:

```swift
let environment = try liquid.residentEnvironment() // one entry point: optional descriptors:, markdown:, descriptorLimits:, limits: (`.site` by default)
let template = try LiquidTemplate("{{ collections.site.title.$value }}", extensionProfile: .closedSystemV1)
let output = try await liquid.engine().render(template, environment: environment, registry: LiquidTemplateRegistry([]))
```

The resident projection retains the same data and policies as the ordinary context.
Each present value supports `.$value`, which extracts an ordinary value and removes
decorations from its subtree. Custom filter results are ordinary values. The default
environment prepares no descriptors or representations. Swift-Liquid admits the
environment under its own limits, by default `LiquidSystemEnvironment.Limits.site`, which
holds a site of about 1,000 Markdown entries shown in a collection and several views;
`.default` is too small for that. `engine()` likewise defaults to `LiquidLimits.site`. Neither projection
consumption nor rendering reads files. The resident tree is built in memory before
admission, so Liquid's admission limits do not cap that temporary construction.

To use existing Markdown and HTML for explicitly trusted local authors:

```swift
let policy = try ContentLiquid.MarkdownPolicy.trustedLocalAuthors(collections: ["posts"])
let environment = try liquid.residentEnvironment(markdown: policy)
// In a closed-system template: {{ article.body.$html }}
```

For selected entries with a body, `body` and `body.$value` are the original
Markdown, while `body.$html` is the already prepared HTML for a reviewed DIV-flow
fragment. `body.$plain` and `body.$htmlText` are unrequested. Entries without a
body gain no field. The existing `content` HTML string and ordinary adapter are
unchanged. In selected collections, authored `body` fields conflict with flat
projection; use `.nested` to keep authored data at `data.body`. Unselected
collections retain their ordinary field behavior.

The policy is the host's assertion about the selected authors and insertion site;
schema validation and Markdown configuration do not establish trust. Neither this
policy nor Markdown rendering is a general sanitizer or context-sensitive escaping.
Custom identities must use `htmlFlowFragmentV1` and nonempty, versioned policy
bytes. The example under `Examples/Blog` renders a partial using this opt-in.

To expose direct authored property annotations, select the collections explicitly:

```swift
let environment = try liquid.residentEnvironment(descriptors: ["posts"], markdown: policy)
// {{ article.title.$descriptor.title | escape }}
// {{ article.body.$html }}
```

The snapshot owns a compact catalogue extracted from the schema used for
validation. It includes only direct top-level property `title`, `description`
and `deprecated` declarations, preserving empty strings, explicit false and exact
Unicode keys. Missing fields acquire no descriptor; present nulls and values added
by collection defaults can. In flat projection descriptors follow authored fields;
in nested projection they follow `data` fields. Synthetic entry metadata and the
prepared Markdown body do not receive property descriptors. Unknown collection
selections fail with `ContentError.unknownCollection`.

This is not effective-schema introspection: references, composition, conditionals,
nested properties, array items and inferred types or requiredness are not exposed.
Malformed supported annotations are rejected as `invalidSchema`. Descriptor text
is ordinary author text, not trusted HTML; templates must escape it for HTML.
Swift-Liquid's per-descriptor and aggregate environment limits and cancellation
apply without truncation. As above, they do not cap temporary tree construction.

- `collections.<name>`: array of entries (records) or one entry (document); `views.<name>`: entries, or `{ key, entries }` groups.
- Entries are their data fields plus `id`, `content` (Markdown HTML) and `source`; use `.nested` projection to put data under `data`.
- `{{ post.author | content_ref: "authors" }}` and `{{ post.tags | content_refs: "tags" }}` look up entries in the same snapshot.
- Numbers: `.lossless` (default) uses Swift-Liquid's `LiquidJSONNumberPolicy.shortestRoundTrip`: integers that fit `Int64` become `.integer`, decimals whose shortest `Double` spelling denotes the same value become `.number`; anything else is an error naming the field. `.string` passes those as exact decimal text instead.

See Documentation/SPEC.md §13, `Examples/Basics` for the resident example, and `Examples/Website` for a Vapor site.
