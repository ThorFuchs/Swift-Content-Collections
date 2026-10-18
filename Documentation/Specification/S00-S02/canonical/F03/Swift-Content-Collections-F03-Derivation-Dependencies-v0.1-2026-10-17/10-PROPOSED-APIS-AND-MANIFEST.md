# F-03 — Proposed Swift API and Authored Manifest

**Illustrative public surfaces only.** Names, generic constraints, actor isolation, ownership, Swift 6.4 features and public JSONTransform operations are **not verified**. This is a semantic contract proposal rather than a repository patch. The config syntax is an invented draft for review, not an implemented DSL.

## 1. Manifest: Markdown inheritance, join and view

```yaml
sources:
  docs:
    location: docs/**
    projection: markdown-frontmatter-v1
    sourceSelection: { files: "**/*.md" }
    exposeOrigin: [logicalRelativePath]
  docDefaults:
    location: docs/**/.meta.yml
    projection: yaml-json-subset-v1
    exposeOrigin: [logicalRelativePath]
  authors:
    location: authors.json
    projection: json-strict-v1

collections:
  documents:
    materialize:
      root: records
      inputs:
        page: docs
        defaults:
          source: docDefaults
          resolve: # compiler plans aligned scoped JSON layers; no merge execution here
            kind: ancestorMetadata
            pageOrigin: page.origin.logicalRelativePath
            metadataOrigin: defaults.origin.logicalRelativePath
            scope: segmentDescendant
            order: rootToLeaf
            includePageFrontMatter: true
      transform: # pseudo references; JSONTransform syntax not qualified
        plan: transforms/documents.jsontransform
        params: { precedence: pageWins, arrays: replace, objects: replace }
      identity: { from: sourceOrigin, field: logicalRelativePath }
    schema: { strategy: inferOrFrozen }

  authors:
    materialize:
      root: records
      source: authors
      transform: transforms/authors.jsontransform
      identity: { field: id }
    schema: { strategy: authored, file: schemas/authors.schema.json }

  articles:
    materialize:
      root: records
      inputs:
        page: documents # declared dependency on qualified output; compiler plans stage barrier
        people: authors
      join:
        leftKey: page.authorId
        rightKey: people.id
        cardinality: manyToOne
        unmatched: error
        keySemantics: exactJSON
      transform: transforms/articles.jsontransform
      identity: { field: id }
    schema: { strategy: authored, file: schemas/articles.schema.json }

views:
  latestArticles:
    input: articles
    kind: references
    selector: transforms/published.jsontransform
    order: [ {path: publishedAt, descending: true}, {identity: ascending} ]
    onMissingSortKey: error
```

This manifest deliberately separates: adapter projection, source fact exposure, scope resolution, JSONTransform execution, target schema, semantic identity, and view creation. A real DSL should probably be smaller; syntax is not the architectural decision.

**Important:** `docs/**/.meta.yml` is conceptual scope syntax, not a promise every filesystem glob implementation treats that pattern identically. Source namespace, path policy, and watcher census must be versioned independently.

## 2. Swift conceptual interfaces

```swift
// NOT COMPILED; shapes only. No public API is shipped here.
struct CompilationStageID: Hashable, Sendable { let rawValue: String }
struct InputDependencyScope: Sendable {
    // Static conservative scope; may be narrowed only by evidence.
}
struct ScopedMetadataRule: Sendable {
    // Scope, precedence, conflict, merge policy, and origin fact requirements.
}
struct DeclaredJoin: Sendable {
    // Named inputs, exact key expressions, cardinality, missing policy, budgets.
}
struct DerivedReferenceViewDefinition: Sendable {
    // Qualified target, predicate/order plan, stable-ID requirements.
}
struct CompilationStageReceipt: Sendable {
    // Inputs observed, versioned producer, completion, statistics and dependency evidence.
}

// `JSON` and `JSONTransform` are the sole structural value and generic transform
// authorities; ContentCollections coordinates named bindings and stage execution.
```

Possible compiler components (internal implementation roles, *not* SwiftPM products):

- `ContentCompilationPlanner`: resolves all stage dependencies before open, authorizations, profiles, quota plans.
- `ScopedInputBinder`: binds F-01 origin and ordered source JSON metadata layers; does not interpret generic merge syntax.
- `ContentTransformExecutor`: delegates to public JSONTransform and records stage receipts.
- `ContentIdentityQualifier`: validates declared IDs, missing/duplicates, indexes and semantic reference constraints.
- `ContentViewCompiler`: stores ordered reference lists over identified candidate entries; generic selection/order semantics ideally use JSONTransform compiled plans.
- `ContentDependencyLedger`: records sound direct/negative dependencies and invalidation closure.
- `ContentGenerationCoordinator`: verifies all stage, source and semantic receipts and seals candidate or retains old generation.

## 3. Tension to prototype

We must not require the initial `JSONTransform` public API to magically expose a complete observed read-set. v0.1 may conservatively register stage-wide/collection-wide dependencies; fine-grained reads are optimizations to qualify later.

Similarly, the compiler's scope binder may need to enumerate *which metadata values apply to a page*, but cannot perform arbitrary content-field merge logic outside `JSONTransform`. The public API needs a way to pass finite ordered JSON bindings or streams of metadata layers, without materializing unbounded arrays.

If a qualified `JSONTransform` executor cannot yet consume multiple named input streams, use the F-01 explicitly namespaced ephemeral JSON binding option only as a qualified fallback. The wrapper is neither Source JSON nor final Content JSON and requires finite staging limits.
