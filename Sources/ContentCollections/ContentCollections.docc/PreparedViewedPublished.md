# Prepared, listed, published

Three steps that are easy to confuse: a materialization changes what a record contains, a
view chooses which records a list shows, and publication decides who may see them.

## Overview

| | Materialization | View | Publication |
|---|---|---|---|
| Question | What does a record contain? | Which records, in which order? | What may a reader get? |
| Input | one validated record and its declared references | one validated collection | a complete snapshot |
| Result | one new record with the same ID, body and location | references to existing records | a separate snapshot |
| Declared in | ``ContentMaterializationDefinition`` | ``ContentViewDefinition`` | the host's code |

All of it is evaluated before anyone reads the result. Nothing runs while a page renders.

## A materialization prepares values

`articles` in the repository's Blog example turns a post into what a page needs: author name
instead of author ID, labels instead of tag IDs, a tag count. The base collection stays as it
is, and every post has exactly one article. A transform cannot leave out a record; a result
that is not one object fails the load.

The loader checks the base first. Duplicate IDs and missing required references are reported
for the source records, so a transform cannot hide them. Then each result must satisfy the
output schema. Annotations such as ``ContentPropertyAnnotations/title`` come from the output
schema, also when the collection is empty.

A transform may normalize, and it should do so on purpose. `$author.website` is null for an
author without a website and for one whose website is an explicit null. Both are different in
`authors` and equal in `articles`. If the difference matters, let the transform use
`$author | has("website")`.

Native code and templates read the same prepared record:

```swift
struct Article: Decodable {
    let headline: String
    let authorName: String
    let authorURL: String?
}
let article = try snapshot.entry("articles", id: "hello")?.decode(Article.self)
```

When a result breaks its schema, the error names all sides of the problem:

```
posts/release.md:1 [articles]: schemaViolation: value has the wrong type
  (prepared from 'posts' entry 'release') (at /tagCount) (schema /properties/tagCount/type)
```

The file, line and entry are those of the input. The pointer and the schema location belong to
the prepared record. There is no pointer into the input, because a transform can compute one
field from several.

## A view selects and orders

Views filter, sort, group and limit records that have passed validation, base records and
prepared ones alike. They copy nothing. A record that a filter or a limit leaves out is still
in the snapshot: ``ContentSnapshot/entry(_:id:)`` finds it.

So a view is not a permission. A list of the five newest published posts neither hides the
sixth nor protects a draft.

## Publication is a decision of the host

Which records are public depends on rules the library does not know. The host applies them to
a complete, trusted snapshot and builds a second one that contains nothing else. Every list,
lookup, reference and template then reads the second snapshot. `Examples/Publication` in the
repository does this and also decides what a failed refresh may keep.

"Publication" has a second, narrower meaning in ``ContentStore``: making a new snapshot
current. That happens only when a load succeeds completely. It says nothing about readers.
