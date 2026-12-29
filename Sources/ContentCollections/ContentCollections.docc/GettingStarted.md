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

Content that is not in a directory, for example embedded in the binary or fetched by the
host, loads through a ``ContentFileTree``. ``ContentMemoryFileTree`` holds files in memory;
a host can also implement the two calls of the protocol itself. Equal files give equal
generations, whichever tree supplied them.

```swift
let files = try ContentMemoryFileTree(texts: ["content.json": manifest, "site.json": site, "any.json": schema])
let snapshot = try await ContentLoader(files: files, configuration: .manifest(files: files)).load()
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

To work with Swift types, decode an entry. Integers stay exact; a mismatch is a
``ContentError`` with code `modelDecoding` and the pointer of the failing value:

```swift
struct Author: Decodable { let slug: String; let name: String }
let authors = try snapshot.records("authors").map { try $0.decode(Author.self) }
```

## Reload safely

A server keeps one ``ContentStore``. ``ContentStore/reload()`` builds a new snapshot
and publishes it only when it is complete; readers keep the snapshot they started with.
Compare ``ContentSnapshot/generation`` values to tell whether content changed, for
example for an `ETag`.

### Give each reload one revision of the source

A load reads files one after another. If the source changes meanwhile, the result can mix two states. A host
therefore captures the source first and passes the copy to ``ContentStore/reload(files:)``:

```swift
let store = ContentStore(files: try capture())
try await store.reload()
// Later, when the source has changed:
try await store.reload(files: try capture())
```

Three things are easy to confuse:

- The **source revision** is your name for a state of the source, for example a commit or a database transaction. The
  library never sees it.
- The **generation** identifies content. Equal configuration and equal bytes give an equal
  ``ContentSnapshot/generation``, so going back to old content goes back to an old generation. Generations have no order.
- The **publication order** is the order in which the store admits reloads. A reload that was admitted earlier and
  finishes later does not replace a newer snapshot; it still returns its own.

Returning a snapshot is therefore not the same as publishing it. Read ``ContentStore/current`` or
``ContentStore/snapshots()`` for the active one.

If capturing is asynchronous, two captures can overlap and the older one can reach the store last. The store cannot
tell. Run capture and reload one after the other, as `CatalogHost` in `Examples/CoreOnly` does, or number the attempts
before the first `await` and check the number before activating a result.

For a database, a Git commit or several sources, [Swift Content Engine](https://github.com/ThorFuchs/Swift-Content-Engine)
already does all of this; see <doc:ChoosingAPackage>.
