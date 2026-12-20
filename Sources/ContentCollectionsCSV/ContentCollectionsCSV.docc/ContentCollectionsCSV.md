# ``ContentCollectionsCSV``

Load CSV and tab-separated files as records.

## Overview

Each row after the header row is one record; the header names its fields. CSV follows
RFC 4180 via Swift-CSV. A duplicate or empty header name, or a row with a different number
of fields, is a `decode` error. CSV is for records collections only.

Cells are strings by default. Two options change that:

- `emptyCell`: an empty cell is omitted (`.missing`, the default), `null` (`.null`) or an
  empty string (`.emptyString`).
- `typing: .schema`: a cell becomes an integer, number or boolean when the column's
  property schema (`properties.<column>.type` at the schema root) names exactly one of
  those types. A cell that does not convert is a `decode` error naming the column; it is
  never kept as a string.

```swift
import ContentCollections
import ContentCollectionsCSV

let configuration = ContentConfiguration(collections: [
    .records("products", sources: [.file("data/products.csv")],
             format: .csv(emptyCell: .null, typing: .schema),
             schema: "schemas/product.schema.json", id: .field("/sku")),
])
```

### Tab-separated values

TSV is this format with `delimiter: .tab`. Quoting follows the same rules: a field with a
tab, quote or line break is quoted and `""` escapes a quote.

```swift
.records("products", sources: [.file("data/products.tsv")],
         format: .csv(delimiter: .tab, typing: .schema),
         schema: "schemas/product.schema.json", id: .field("/sku"))
```

### Manifests

Add the format with ``ContentCollections/ContentFormatRegistry/registeringCSV()`` and write,
for example, `"format": { "csv": { "delimiter": "tab", "emptyCell": "null", "typing": "schema" } }`.
Delimiters are `comma`, `semicolon`, `tab` and `pipe`.

## Topics

### Format

- ``CSVContentFormat``
