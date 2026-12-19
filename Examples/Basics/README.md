# Basics example

Loads a records collection (`authors`, one JSON file per author, ID from the `slug` field) and a document collection (`site`) with JSON Schema validation.
The Basics executable also cancels a reload and verifies that the previously published snapshot remains current.

```bash
swift run Basics                 # uses ./content
swift run Basics /path/to/root   # any other content root
swift run IDLookup               # how ID values become lookup keys and reference targets (SPEC §7, §9.1)
swift run ResidentLiquid         # the same validated data in Liquid's closed-system profile
```

Break a file (for example set `"name": 7` in `content/authors/ada.json`) to see the collected errors with file, line, JSON Pointer and schema location. No snapshot is produced while any error remains.
