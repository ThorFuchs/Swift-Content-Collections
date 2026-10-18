# SQLite cell mapping, order and row evidence

## Columns and exact mapping

Read and validate all output column names/counts at preparation, including a zero-row result. Names must be nonempty valid UTF-8 and unique by exact decoded scalar bytes. Preserve column ordinal order, even where SQL identifiers have different case rules. Declared types, NOT NULL and origin columns are bounded source hints only; an expression or alias cannot manufacture a target schema assertion. NULL values remain present fields with JSON null; there is no absent column in a prepared row.

Call sqlite3_column_type for every cell before any conversion and dispatch on that native type. Copy complete admitted cell bytes before next step/reset/finalize or returning across await. sqlite3_column_text plus sqlite3_column_bytes must preserve embedded NUL by explicit byte length and validate UTF-8; do not use String(cString:), replacement decoding or SQLite text coercion to infer native kind. A conversion/allocation failure is checked against SQLite error state; a null pointer for zero-length TEXT/BLOB is not automatically JSON null. Bound columns, names, cells, complete resident row, rows, work and hints before retaining a result.

| Native type | Default | Explicit opt-in policies |
|---|---|---|
| NULL | JSON null, present field | none required |
| INTEGER | exact Int64 → public JSONNumber(integer:) | no Double bridge |
| TEXT | exact decoded JSON string | no numeric/date inference |
| REAL | unsupportedSourceKind | roundtrip-decimal-v1 or binary64-text-v1 |
| BLOB | unsupportedSourceKind | base64-text-v1 |

roundtrip-decimal-v1 invokes public JSONNumber.fromFiniteDouble with a conservatively charged public JSONLimits envelope. That API adopts Swift's round-trip decimal text; it does not recover original SQL literal text or the exact mathematical binary64 value. The opt-in mapping and toolchain/library implementation revision are persisted. Nonfinite values reject. Never import/copy the sibling's package-only exactBinary routine or write a second arbitrary-precision number engine here.

binary64-text-v1 maps the observed sqlite3_column_double bit pattern to lowercase `binary64:` plus exactly 16 hexadecimal digits, including observed signed zero/nonfinite bits, as a JSON string with a native REAL mapping hint. This claims fidelity to the value exposed by SQLite's API, not arbitrary on-disk payload preservation. SQLite itself may store/return a submitted NaN as NULL; the adapter honors actual native type rather than inventing hidden bits.

base64-text-v1 maps BLOB bytes to RFC 4648 standard alphabet with padding, no line breaks, as a JSON string; zero bytes maps to empty string. Reserve expanded length 4*ceil(n/3) with checked arithmetic before encoding, and reject before encoding if it exceeds the mapped JSON scalar ceiling (1 MiB) or remaining row/retention limits. Its mapping revision/native-kind hint distinguishes this explicit projection from an ordinary TEXT source when that fact is needed; canonical JSON remains the admitted projection. A byte digest or base64 spelling is not a ContentResource/accepted binary trust handle. Mapping choices are fixed per declared column ordinal (or an explicit whole-query policy), with no data-dependent fallback. Unknown kinds fail even if an earlier row was valid.

## Deterministic source order and keys

The registered query declares either ordered-key-v1 or at-most-one-row-v1. ordered-key-v1 names nonnull output column ordinals, each with a fixed native Int64 or TEXT-UTF8 kind and ascending/descending direction. The authored SQL is responsible for the corresponding total ORDER BY. The provider independently compares consecutive typed tuples using exact Int64 or lexicographic UTF-8 bytes and the declared directions. A wrong type, NULL, duplicate tuple or nonmonotonic step fails; never sort/repair the result or trust SQL text scanning to establish order. Actual query collation/encoding must yield that contract or qualification fails. No implicit rowid/primary-key discovery or keys from row JSON equality.

at-most-one-row-v1 accepts zero or one result and checks that the next step is SQLITE_DONE; a second row fails even if the target wanted only the first. A LIMIT in the template is part of declared selected query scope, never exhaustive whole-database coverage. Query ordering keys/declared primary-key cells are source locators, not automatic content identity. Target IDs still come only from S06's authored policy.

Emit owned JSON objects in column order and observed row order, with zero-based row ordinal, declared source-order key tuple where permitted, query-template revision, capture/database snapshot reference and honest coordinate quality exactLogical. Do not claim a byte span into the SQLite database for a computed result row. No database pagination via separate connections/transactions is included; use one finite cursor or a separately qualified provider contract. Schema/read/query/cleanup errors after useful rows invalidate the whole observation.
