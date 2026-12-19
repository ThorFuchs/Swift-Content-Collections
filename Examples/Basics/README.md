# Basics example

Loads a records collection (`authors`, one JSON file per author, ID from the `slug` field) and a document collection (`site`) with JSON Schema validation.
The Basics executable also cancels a reload and verifies that the previously published snapshot remains current.

```bash
swift run Basics                 # uses ./content
swift run Basics /path/to/root   # any other content root
swift run IDLookup               # how ID values become lookup keys and reference targets (SPEC §7, §9.1)
swift run SourceRevisions        # a source that changes during a load vs a captured tree (SPEC §4.1)
swift run ResidentLiquid         # the same validated data in Liquid's closed-system profile
swift run TabSeparated           # tab-separated records from ./catalog, configured in Swift and in a manifest
```

`TabSeparated` loads `catalog/data/products.tsv` (real tab separators, CRLF line ends, a quoted tab, doubled quotes, non-ASCII text and a price beyond binary64 integer precision) once with `.csv(delimiter: .tab, typing: .schema)` and once from `catalog/content.json` with `{"csv":{"delimiter":"tab","typing":"schema"}}`, and checks that both give the same IDs, values and locations. It then appends a row with a decimal comma to a scratch copy and shows that the failed reload names the file, line and column and keeps the previous snapshot. The same catalog works with the CLI: `swift run swift-content export --root Examples/Basics/catalog`.

Break a file (for example set `"name": 7` in `content/authors/ada.json`) to see the collected errors with file, line, JSON Pointer and schema location. No snapshot is produced while any error remains.
