# Basics example

Loads a records collection (`authors`, one JSON file per author, ID from the `slug` field) and a document collection (`site`) with JSON Schema validation.
The Basics executable also cancels a reload and verifies that the previously published snapshot remains current.

```bash
swift run Basics                 # uses ./content
swift run Basics /path/to/root   # any other content root
swift run IDLookup               # how ID values become lookup keys and reference targets (SPEC §7, §9.1)
swift run SourceRevisions        # a source that changes during a load vs a captured tree (SPEC §4.1)
swift run ResidentLiquid         # the same validated data in Liquid's closed-system profile
swift run DirectoryMetadata      # fields inherited from directories, as host code; output: expected-directory-metadata.txt
swift run IncompletePages        # why a host must check a paged download itself; output: expected-incomplete-pages.txt
swift run ObjectKeys             # {"ann": {...}}: object keys as record IDs, as host code; output: expected-object-keys.txt
swift run TabSeparated           # tab-separated records from ./catalog, configured in Swift and in a manifest
```

`TabSeparated` loads `catalog/data/products.tsv` (real tab separators, CRLF line ends, a quoted tab, doubled quotes, non-ASCII text and a price beyond binary64 integer precision) once with `.csv(delimiter: .tab, typing: .schema)` and once from `catalog/content.json` with `{"csv":{"delimiter":"tab","typing":"schema"}}`, and checks that both give the same IDs, values and locations. It then appends a row with a decimal comma to a scratch copy and shows that the failed reload names the file, line and column and keeps the previous snapshot. The same catalog works with the CLI: `swift run swift-content export --root Examples/Basics/catalog`.

`DirectoryMetadata` gives posts the fields of `_meta.json` files in the directories above them. The nearest directory wins over its parents, and the post's own frontmatter wins over both, also with an explicit `null`. This is a `ContentFormat` of the host, not a feature of the library. A metadata file that did not exist before takes effect with the next full reload. Its limits:

- The host reads the metadata itself, so it must put its content into the format's `identity`. Otherwise a change would not change the generation.
- The load needs one captured tree, or metadata and posts can come from different states.
- Whole fields are inherited. Nested objects and arrays are not merged.
- An error in an inherited value names the post, not the `_meta.json` it came from.
- The schema describes the merged record. The library does not report which file a field came from.

`IncompletePages` downloads products from a simulated paged source. If a page is missing, the rest is still valid content, and the loader publishes it without an error. The host has to collect every page of one revision first and compare the count. Only then does it call `reload(files:)`.

`ObjectKeys` loads authors from one JSON object whose keys are the IDs. A `ContentFormat` of the host writes each key into the field `slug`, so the schema, the ID and references work as usual. A record that already has a `slug` is refused with its line, even if the value is the same as the key. The format never overwrites a value.

Break a file (for example set `"name": 7` in `content/authors/ada.json`) to see the collected errors with file, line, JSON Pointer and schema location. No snapshot is produced while any error remains.
