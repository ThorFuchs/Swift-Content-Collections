# ContentCollectionsLiquid

Exposes a `ContentSnapshot` to [Swift-Liquid](https://github.com/ThorFuchs/Swift-Liquid) 2.x as ordinary values or a resident system-value environment. A separate package, so the core never depends on Liquid.

```swift
let liquid = try ContentLiquid(snapshot: snapshot)            // projected once per snapshot
let html = try await liquid.engine().render(template: source, context: liquid.context)
```

For the explicitly selected closed-system profile:

```swift
let environment = try liquid.residentEnvironment() // optionally pass LiquidSystemEnvironment.Limits
let template = try LiquidTemplate("{{ collections.site.title.$value }}", extensionProfile: .closedSystemV1)
let output = try await liquid.engine().render(template, environment: environment, registry: LiquidTemplateRegistry([]))
```

The resident projection retains the same data and policies as the ordinary context.
Each present value supports `.$value`, which extracts an ordinary value and removes
decorations from its subtree. Custom filter results are ordinary values. No descriptor
or representation is prepared; requesting one reports Swift-Liquid's unavailable
error. Swift-Liquid admits the environment under its own limits. Neither projection
consumption nor rendering reads files. The resident tree is built in memory before
admission, so Liquid's admission limits do not cap that temporary construction.

- `collections.<name>`: array of entries (records) or one entry (document); `views.<name>`: entries, or `{ key, entries }` groups.
- Entries are their data fields plus `id`, `content` (Markdown HTML) and `source`; use `.nested` projection to put data under `data`.
- `{{ post.author | content_ref: "authors" }}` and `{{ post.tags | content_refs: "tags" }}` look up entries in the same snapshot.
- Numbers: `.lossless` (default) passes integers as `Int` and decimals whose `Double` round-trips; anything else is an error naming the field. `.string` passes those as exact decimal text instead.

See Documentation/SPEC.md §13, `Examples/Basics` for the resident example, and `Examples/Website` for a Vapor site.
