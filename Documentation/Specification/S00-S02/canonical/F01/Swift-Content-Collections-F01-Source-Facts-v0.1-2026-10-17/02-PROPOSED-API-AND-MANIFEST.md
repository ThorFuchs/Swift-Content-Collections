# F-01 — Binding Surface (Illustrative, Not Frozen)

The syntax below expresses the **observable contract** only. The future public `JSONTransform` SwiftPM product, multi-input API, expression grammar and `ContentCollectionsCompiler` implementation are not assumed available.

## A. Source-to-collection manifest: identity external to JSON

```yaml
# NON-EXECUTABLE DSL SKETCH
sources:
  posts:
    from: folder
    path: posts/
    format: markdown-frontmatter-v1
    selection:
      files: "**/*.md"

collections:
  posts:
    root: records
    source: posts
    materialization:
      engine: JSONTransform
      input: sourceJSON
      plan: "map frontMatter.title -> title; body -> body"
    identity:
      fromSourceFact:
        profile: filesystem-path-v1
        field: logicalRelativePath
    schema: {strategy: infer}
```

The target JSON has no automatically inserted `id` field. `identity` indexes its entries outside the exact target root, and may require a stronger authored identity expression for multiple entries from one file.

## B. Explicit metadata to *content* field

```yaml
# NON-EXECUTABLE DSL SKETCH
collections:
  posts:
    root: records
    source: posts
    materialization:
      engine: JSONTransform
      inputs:
        data: sourceJSON
        origin:
          from: sourceFacts
          profile: filesystem-path-v1
          expose: [logicalRelativePath, fileStem]
      plan: "map data.frontMatter.title -> title; origin.fileStem -> slug; data.body -> body"
    identity:
      fromSourceFact: {profile: filesystem-path-v1, field: logicalRelativePath}
    schema: {strategy: infer}
```

The `origin` binding is created by the compiler after host-policy checks; no mutable dictionary of arbitrary `Any` types is exposed. The `plan` strings are pseudocode, not current Swift-JSON query syntax. The extra fact input is not a separate Source JSON document or a new content collection.

## C. Conceptual Swift types

```swift
// Design sketch only; not an implemented or compiler-checked public API.
public struct ContentSourceRecordInput: Sendable {
    public let value: JSON
    public let origin: ContentSourceOriginReference
}

public struct MaterializationOriginBinding: Sendable {
    public let profile: SourceFactProfileID
    public let requestedFields: Set<SourceFactFieldID>
    public let value: JSON  // exact, immutable, finite and authorized
}

public struct ContentMaterializationInput: Sendable {
    public let data: JSON
    public let origin: MaterializationOriginBinding? // nil unless declared
    public let lineage: ContentSourceOriginReference
}

public struct ContentIdentityPolicy: Sendable {
    // Content-field-based identity and qualified source-fact-based identity
    // are distinct variants; no string expression grammar is proposed here.
}
```

If the host's public transform facade supports named JSON values, pass `data` and `origin` as separate input bindings. Otherwise the coordinator may construct an explicit temporary composite JSON root as shown in the architecture chapter. Whether `~Copyable` ownership or an internally type-erased session is chosen remains an acquisition-transport design gate.

## D. Safe root-relative path profile

For an authorized folder root `posts/`, example logical paths:

| Provider fact | Exposed `logicalRelativePath` | Notes |
|---|---|---|
| `posts/research.md` | `research.md` or `posts/research.md`, **depending on declared root namespace** | Pick one path namespace in the source plan and never change it silently |
| `posts/a/intro.md` | `a/intro.md` within `posts/` root | `fileStem="intro"` may collide |
| `posts/b/intro.md` | `b/intro.md` within `posts/` root | Different ID, same stem |
| Absolute host path `/Users/.../posts/intro.md` | **Never automatically exposed** | Provider may use it internally after root confinement |

**Important:** The examples' project-root coordinate `posts/research.md` assumes the authorized logical root is the project root. If the grant root is `posts/`, the fact must be `research.md`. The chosen namespace is part of the versioned source specification and identity policy. **Do not infer it from filename spelling at runtime.**

A file with unusual Unicode spelling or case may be a distinct logical path; do not silently perform Unicode normalization/case folding. A file rename changes the path fact even if its contents are byte-identical. Host-owned root-confinement enforcement must be stronger than string-prefix matching.

## E. Explicitly unavailable facts

For in-memory JSON, `logicalRelativePath` is unavailable unless the host deliberately supplies a qualified logical path. The compiler may carry an independent SourceID, but shall not fabricate a filename from it. For database rows, a primary key may be content JSON or a provider-qualified locator; an implicit row number must not become stable identity.
