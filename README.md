# Swift Content Collections

Load JSON, Markdown, YAML, TOML and CSV into named, schema-validated collections. A successful load produces one immutable snapshot for a Liquid website, static build or app. No release has been published yet; [SPEC.md](Documentation/SPEC.md) is the binding specification.

Generation identities use the versioned `configuration.v2` encoding. This changes previously
produced generation digests; consumers that persist them as cache keys must invalidate or recompute
those entries. Generation values remain 64-character hexadecimal strings.

## A declarative content project

Create this directory under the content root:

```text
content/
  content.json
  schema.json
  authors/ada.json
  posts/hello.json
  transforms/article.jq
```

`content/content.json` declares collections, references, a prepared collection and a view:

```json
{
  "version": 1,
  "collections": {
    "authors": {
      "mode": "records", "sources": [{ "file": "authors/ada.json" }],
      "schema": "schema.json", "id": "fileStem"
    },
    "posts": {
      "mode": "records", "sources": [{ "file": "posts/hello.json" }],
      "schema": "schema.json", "id": "fileStem",
      "references": { "/author": "authors" }
    }
  },
  "materializations": {
    "articles": {
      "from": "posts", "transform": "transforms/article.jq", "schema": "schema.json",
      "bindings": { "author": { "reference": "/author" } }
    }
  },
  "views": { "publishedArticles": { "from": "articles" } }
}
```

Use an authored schema (`content/schema.json`):

```json
{ "$schema": "https://json-schema.org/draft/2020-12/schema", "type": "object" }
```

The two input files are `content/authors/ada.json` and `content/posts/hello.json`:

```json
{"name":"Ada"}
```

```json
{"title":"Hello","author":"ada"}
```

`content/transforms/article.jq` uses the released Swift-JSON transform language:

```jq
{headline: .title, authorName: $author.name}
```

Run from this repository:

```bash
swift run swift-content check --root ./content
swift run swift-content export --root ./content --collection articles
swift run swift-content export --root ./content --view publishedArticles
```

The source reference declaration selects the target; bindings default to an error for a missing field. Set `"ifMissing": "null"` to opt into a JSON null. Transform paths are relative to the content root, read during each load, checked for regular files and finite byte limits, and decoded as exact UTF-8. Limits can be tightened with the optional `materializationLimits` manifest object. Confinement assumes a trusted local filesystem without adversarial concurrent changes; see [SPEC §9.3](Documentation/SPEC.md#93-native-single-collection-materialization).

In Swift, `ContentStore(root:)` loads the same manifest and replaces its snapshot only after the entire candidate succeeds. The `ContentCollectionsLiquid` product can render prepared fields, output-schema descriptors and explicitly trusted Markdown bodies. See the [Blog example](Examples/Blog/README.md).

`swift-content` exits 0 on success, 1 for content, transform-file and runtime/output failures, 2 for usage, manifest, configuration or transform-compilation failures, and 130 on cancellation. `export --output` replaces the file atomically only after a successful load.

The earlier S00–S15 implementation remains at tag `archive/spec-v0-implementation`; [the audit](Documentation/Reviews/2026-11-14-ZERO-BASED-AUDIT.md) explains the v1 rescope.

## License

Apache-2.0. See [LICENSE](LICENSE).
