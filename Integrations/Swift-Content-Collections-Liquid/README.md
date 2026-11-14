# ContentCollectionsLiquid

Exposes a `ContentSnapshot` to [Swift-Liquid](https://github.com/ThorFuchs/Swift-Liquid) 2.x as plain Liquid values. A separate package, so the core never depends on Liquid.

```swift
let liquid = try ContentLiquid(snapshot: snapshot)            // projected once per snapshot
let html = try await liquid.engine().render(template: source, context: liquid.context)
```

- `collections.<name>`: array of entries (records) or one entry (document); `views.<name>`: entries, or `{ key, entries }` groups.
- Entries are their data fields plus `id`, `content` (Markdown HTML) and `source`; use `.nested` projection to put data under `data`.
- `{{ post.author | content_ref: "authors" }}` and `{{ post.tags | content_refs: "tags" }}` look up entries in the same snapshot.
- Numbers: `.lossless` (default) passes integers as `Int` and decimals whose `Double` round-trips; anything else is an error naming the field. `.string` passes those as exact decimal text instead.

See Documentation/SPEC.md §13 in the root repository and `Examples/Website` for a Vapor site.
