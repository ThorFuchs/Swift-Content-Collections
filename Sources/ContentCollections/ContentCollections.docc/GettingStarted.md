# Getting started

Declare collections, load them once, and read entries by pointer.

## Declare the content

A ``ContentConfiguration`` names each collection, where its files are and which JSON
Schema every entry must satisfy. Paths are relative to the content root.

- `.records` collects many entries, for example one file per author. An ID strategy
  such as `.field("/slug")` makes entries addressable with ``ContentSnapshot/entry(_:id:)``.
- `.document` reads exactly one entry, for example site settings.

A project can also keep the same declaration in a `content.json` manifest next to the
content; the `swift-content check` tool validates it. `Schemas/content.schema.json` in the
repository describes the manifest for editors: point the manifest's `$schema` key at it.
Set ``ContentConfiguration/formatAssertion`` (manifest `"formatAssertion": true`) to make
schema `format` keywords such as `date` or `email` assert instead of only annotate.

## Load a snapshot

``ContentLoader/load()`` reads, parses and validates everything and either returns a
complete ``ContentSnapshot`` or throws one ``ContentError`` with a code, a file and a JSON
Pointer. There is no partial result.

```swift
let snapshot = try await ContentLoader(root: root, configuration: configuration).load()
```

## Read values

Entries hold their data as Swift-JSON `JSON`. ``ContentEntry/value(at:)`` keeps
"missing", `null` and a value apart:

```swift
let site = try snapshot.document("site")
switch try site.value(at: "/tagline") {
case .absent: print("no tagline field")
case .null: print("tagline explicitly null")
case .value(let tagline): print(tagline)
}
```

Markdown entries also carry a ``ContentBody`` with the source and the rendered HTML.

## Reload safely

A server keeps one ``ContentStore``. ``ContentStore/reload()`` builds a new snapshot
and publishes it only when it is complete; readers keep the snapshot they started with.
Compare ``ContentSnapshot/generation`` values to tell whether content changed, for
example for an `ETag`.
