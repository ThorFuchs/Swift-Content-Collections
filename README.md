# Swift Content Collections

Load JSON, Markdown, YAML, TOML and CSV content into named, schema-validated collections. The result is one immutable snapshot that a Vapor/Liquid website, a static-site build or an app reads from.

> **Status:** being rebuilt as a lean v1 (November 2026). Nothing here is released yet.
>
> - What we are building: [Documentation/SPEC.md](Documentation/SPEC.md)
> - Why the rebuild: [zero-based audit](Documentation/Reviews/2026-11-14-ZERO-BASED-AUDIT.md)
> - How to work in this repository: [AGENTS.md](AGENTS.md)
>
> The earlier S00–S15 implementation is preserved at tag `archive/spec-v0-implementation`.
> Decisions 0001–0004 describe that earlier implementation and are historical; SPEC.md is authoritative for v1. Decision 0005 still records a proposed status even though the repository now follows the v1 specification.

## What it will look like

```swift
import ContentCollections

let store = ContentStore(root: contentURL, configuration: ContentConfiguration(collections: [
    .records("authors", sources: [.directory("authors", matching: "*.json")],
             schema: "schemas/author.schema.json", id: .field("/slug")),
    .document("site", sources: [.file("site.json")], schema: "schemas/site.schema.json"),
]))

let snapshot = try await store.reload()          // all or nothing; a failure keeps the previous snapshot
for author in try snapshot.records("authors") {
    print(author.id!, author.data)               // exact, schema-validated JSON
}
```

## Command line

```bash
swift run swift-content check --root Examples/Blog/content
swift run swift-content export --root Examples/Blog/content --view recentPosts --pretty
```

`check` reports every problem as `file:line: error: …` and exits 1; `export` writes deterministic JSON (to stdout or atomically to `--output`). See `swift run swift-content --help`.

## License

Apache-2.0. See [LICENSE](LICENSE).
