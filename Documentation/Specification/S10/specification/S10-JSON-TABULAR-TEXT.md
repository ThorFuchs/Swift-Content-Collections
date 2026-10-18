# JSON, CSV/TSV and text

## Exact JSON profiles

json-document-v1 admits one strict JSON value of any kind; no wrapper or invented ID. Strict parsing, duplicate decoded-key rejection, exact numbers, string escapes and trailing-data checks are delegated to the qualified public Swift-JSON route. Preserve object member order. Array-elements extraction is an explicit different selection; arrays are never guessed to mean records. json-array-v1 requires a root array and emits each exact element with its zero-based index. The extractor for records mode still requires every selected element to be an object. Anonymous records are allowed under the authored identity policy. Empty array is a completed empty population, not missing data.

ndjson-v1 uses the sibling NDJSONValueSequence: LF-delimited JSON values with optional CR before LF as JSON whitespace; valid last record may omit LF. Blank or malformed physical records fail without recovery. Every JSON kind may be decoded; records extraction separately requires objects. An empty byte source is a complete zero-record NDJSON stream. A final LF does not create another empty record. A blank line after it does. No comments, BOM, JSON5 or multi-root-without-line-boundary fallback. Provider EOF and parser finalization remain mandatory after the last apparently valid record.

JSON full-document locators use the root and selected concrete path. Root-array locators use UInt64 source element index; NDJSON uses one-based physical record number. Token spans are unavailable through the inspected value sequences. Record indices are not collection entry IDs. Error offsets may use actual public sibling failure locations; never report invented byte-exact success spans.

## csv-v1 / tsv-v1 grammar

Both are UTF-8, with comma or TAB respectively, double-quote quoting, doubled double quote as the sole quote escape, and LF or CRLF record boundaries. A bare CR outside quotes is rejected. Quoted fields may contain delimiters and CR/LF, preserving their bytes exactly. No backslash escapes, comment rows, trim, quote recovery, delimiter sniffing, numeric/date/null inference, or spreadsheet formula execution. Outside quoted fields a quote is legal only as the first field byte. After a closing quote only delimiter, record boundary or EOF is legal. A trailing delimiter produces a final empty cell. Empty source produces zero rows. A nonempty physical blank line is one row with one empty cell; no empty-row skipping. EOF in a quoted field or after a bare CR fails. EOF after a closed field or final delimiter completes the row. Record and field counts are checked before append.

The finite recognizer states are fieldStart, unquoted, quoted, afterQuote, pendingRecordCR and terminal. A quoted CR is field data, including a split CRLF; pendingRecordCR exists only outside quotes. State and incremental UTF-8 validation cross chunk boundaries. Each advance consumes a reported prefix and emits at most one row; remaining suffix stays charged. Row locator is a one-based logical row plus exact observed source start/end byte offsets (half-open including its record terminator when present); physical line counts are separate because a quoted cell may span lines.

Decoded row cells are strings only. An explicit extractor configuration chooses firstRowHeaders or suppliedHeaders([JSONKey]); there is no default header guess. firstRowHeaders consumes exactly the first row as headers and fails if no header exists. Supplied headers may accompany an empty source. Header set is nonempty, each header is nonempty, decoded exact duplicates fail, and composed/decomposed names remain distinct. The header row is structural evidence, never a data record. Empty headers fail rather than synthesize column names.

Each data row must have exactly the header width. Reject extra or missing cells; do not drop, pad with null, or interpret empty string as missing. Output is one exact JSON object with fields in header order. For example `id,amount` plus `00123,1.00` produces {"id":"00123","amount":"1.00"}. Missing field and empty field never alias. An explicit later JSONTransform can create typed/new JSON; the decoder does not infer schema authority. Header hints are observations only.

TSV has the same quoted-field grammar, explicitly including embedded tabs/newlines. It does not claim every producer's unquoted/backslash TSV dialect. Different dialects need different profile identities.

## text-document-v1 / text-lines-v1

text-document-v1 emits exactly one canonical JSON string, including for empty input. Preserve decoded scalars and all newline sequences. It also may provide a separately declared textual-body candidate, only when requested by the source profile; the JSON string and body are distinct products.

text-lines-v1 splits LF boundaries, removes one immediately preceding CR as part of CRLF, and otherwise retains line scalars exactly. A bare CR is data. Empty input emits no lines. `a\n` emits one string; `a\n\n` emits a and empty; a nonempty final line need not end in LF. No trimming, empty-line skipping or comment syntax. Locator is the one-based line with half-open original byte span including terminator. Lines are JSON strings, so records mode requires an explicit value-changing transformation to objects. These profiles do not silently create a field named text.
