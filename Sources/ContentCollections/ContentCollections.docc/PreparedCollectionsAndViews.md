# References, views and prepared collections

Connect collections, select and order entries, and derive records for rendering.

## Overview

Everything in this article is evaluated while a snapshot loads. A dangling reference, a
view that cannot sort its entries or a transform whose output breaks its schema fails the
load; it never fails later, while a page renders.

## References

A collection declares which fields point at entries of another records collection. The
target collection needs an ID strategy. A trailing `/*` means each element of an array.

```swift
.records("posts", sources: [.directory("posts", matching: "*.json")],
         schema: "schemas/post.schema.json", id: .fileStem,
         references: ["/author": "authors", "/tags/*": "tags"])
```

Every referenced ID must exist. A missing field is allowed (the schema decides whether it
is required); `null` is an error unless the reference is declared with
``ContentReference/init(_:to:nullable:)`` and `nullable: true`. Read the targets with
``ContentSnapshot/resolve(_:at:)`` and ``ContentSnapshot/resolveAll(_:at:)``.

## Views

A view filters, sorts, pages and optionally groups one records collection. Comparisons
use exact JSON equality and must say what happens when a field is missing.

```swift
let recent = ContentViewDefinition(
    "recentPosts", from: "posts",
    filter: .equals("/draft", false, ifMissing: .exclude),
    sort: [.descending("/date")],
    limit: 10
)
let byTag = ContentViewDefinition("postsByTag", from: "posts", groupBy: "/tags/*")
let configuration = ContentConfiguration(collections: collections, views: [recent, byTag])
```

``ContentSnapshot/view(_:)`` returns a ``ContentView`` with its ``ContentView/entries`` and,
for grouped views, its ``ContentView/groups``. Sorting fails the load when the values of
one key have different kinds or are `null`, arrays or objects.

## Prepared collections

A materialization derives a new records collection from a validated base collection with
a transform in Swift-JSON's transformation language. Each output record is validated
against its own schema. Reference bindings hand the transform the exact data of referenced
entries as variables.

```swift
let articles = ContentMaterializationDefinition(
    "articles", from: "posts",
    transform: #"{headline: .title, authorName: $author.name}"#,
    schema: "schemas/article.schema.json",
    bindings: [.reference("author", at: "/author")],
    executionLimits: .init()
)
let configuration = ContentConfiguration(collections: collections, materializations: [articles])
```

A binding must name a reference declared on the base collection. A missing field fails the
load unless the binding says `ifMissing: .null`. Prepared collections can be the source of
views, and they are read like any records collection with ``ContentSnapshot/records(_:)``.

In a `content.json` manifest the transform is a file relative to the content root
(``ContentTransformSource/file(_:)``), and optional `materializationLimits` tighten the
load-wide ceilings in ``ContentMaterializationLimits``. The repository's README shows a
complete manifest, and SPEC.md §9 is the full contract.
