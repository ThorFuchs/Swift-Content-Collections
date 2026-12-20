# ``ContentCollectionsTOML``

Load TOML 1.0 files as records or documents.

## Overview

TOML is read with Swift-TOML and mapped to exact JSON: integers and floats become exact
JSON numbers, date-time values become strings with their exact source text, tables keep
their source order, and `inf`, `nan` or any violation of the TOML specification is an
error.

```swift
import ContentCollections
import ContentCollectionsTOML

let configuration = ContentConfiguration(collections: [
    // The root table of site.toml is the document.
    .document("site", sources: [.file("site.toml")], format: .toml,
              schema: "schemas/site.schema.json"),
    // Each [[products]] table of catalog.toml is a record.
    .records("products", sources: [.file("catalog.toml")], format: .toml(arrayKey: "products"),
             schema: "schemas/product.schema.json", id: .field("/sku")),
])
```

For a manifest, add the format with
``ContentCollections/ContentFormatRegistry/registeringTOML()`` and write `"format": "toml"`
or `"format": { "toml": { "arrayKey": "products" } }`.

## Topics

### Format

- ``TOMLContentFormat``
