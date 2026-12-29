# ``ContentCollections``

Load content files into schema-validated, immutable snapshots.

## Overview

Content Collections reads JSON, Markdown, YAML, TOML and CSV files from a directory
(or any ``ContentFileTree``, such as files held in memory),
validates every entry against a JSON Schema and returns a ``ContentSnapshot``: named
collections, single documents, views, groups and resolved references. Values are
Swift-JSON `JSON` values, read with JSON Pointers. Every snapshot carries a
``ContentGeneration``, a SHA-256 over the configuration and every input byte, so equal
inputs give equal generations on every machine.

The package is a general content provider. Rendering with Swift-Liquid and the
`swift-content` tool are optional parts behind package traits; see <doc:UsingWithoutLiquid>.
For content in SQLite, Excel or a Git commit, and for a comparison with database queries, see <doc:ChoosingAPackage>.

```swift
import ContentCollections

let configuration = ContentConfiguration(collections: [
    .records("authors", sources: [.directory("authors", matching: "*.json")],
             schema: "schemas/author.schema.json", id: .field("/slug")),
    .document("site", sources: [.file("site.json")], schema: "schemas/site.schema.json"),
])
let snapshot = try await ContentLoader(root: contentRoot, configuration: configuration).load()
for author in try snapshot.records("authors") {
    print(author.id ?? "?", try author.value(at: "/name"))
}
```

## Topics

### Essentials

- <doc:GettingStarted>
- <doc:ChoosingAPackage>
- <doc:UsingWithoutLiquid>
- <doc:PreparedCollectionsAndViews>
- <doc:PreparedViewedPublished>
- ``ContentConfiguration``
- ``ContentLoader``
- ``ContentSnapshot``

### Declaring collections

- ``ContentCollectionDefinition``
- ``ContentMode``
- ``ContentSource``
- ``ContentIDStrategy``
- ``ContentReference``
- ``ContentReferences``

### Views

- ``ContentViewDefinition``
- ``ContentFilter``
- ``ContentMissingPolicy``
- ``ContentSortKey``

### Prepared collections

- ``ContentMaterializationDefinition``
- ``ContentTransformSource``
- ``ContentReferenceBinding``
- ``ContentMaterializationLimits``

### Reading entries

- ``ContentRecords``
- ``ContentEntry``
- ``ContentBody``
- ``ContentLocation``
- ``ContentPropertyAnnotations``
- ``ContentView``

### Reloading

- ``ContentStore``
- ``ContentGeneration``

### Reading from other places than a directory

- ``ContentFileTree``
- ``ContentFileTreeEntry``
- ``ContentMemoryFileTree``

### Formats

- ``ContentFormat``
- ``ContentFormatRegistry``
- ``JSONContentFormat``
- ``ContentFrontmatterDecoder``
- ``ContentFormatContext``
- ``ContentDecodedItem``
- ``ContentLineMap``

### Limits and errors

- ``ContentLimits``
- ``ContentError``
- ``ContentLoadFailure``
