# LineRecords: one JSON object per line

NDJSON (also JSON Lines) as a `ContentFormat` of the host. The library ships no such format; the
[measurements](../Load/README.md) and this experiment are meant to help decide whether it should.

```bash
swift run --package-path Examples/LineRecords ReadLines   # output: expected-read-lines.txt
swift test --package-path Examples/LineRecords
```

`LineRecordsFormat` splits the file into lines and gives each one to Swift-JSON's `JSONParser`. In Swift, a collection uses
`format: LineRecordsFormat()`. For a manifest, the host registers a name (`registeringLineRecords()`). Another host or the
command-line tool refuses such a manifest with "unknown format".

## Rules

| Input | Result |
|---|---|
| LF, CRLF, no end after the last line | records |
| A file without any byte | a valid collection without records |
| Blank line, line of spaces, two line ends at the end | `decode` at that line |
| CR that is not part of CRLF | `decode` at that line |
| Byte order mark, invalid UTF-8, duplicate key, two values on a line | `decode` at that line |
| A value that is not an object | `recordNotObject` with line and item |
| Schema violation, duplicate ID, unknown reference | the usual error, with line, item and pointer |

Any of them refuses the whole load, and the active snapshot stays. The first line that is not JSON ends the file, so
later lines are not reported. Schema and ID errors are all reported, as for other formats.

Missing and `null` stay different. Numbers keep every digit. Changing LF to CRLF changes the bytes, so also the generation.

Swift-JSON has a reader of its own, `NDJSONValueSequence`. The tests compare both: the values are equal, and it refuses the
same input with two exceptions. It accepts a CR inside or after a record, because JSON treats it as a space, and it
accepts values that are not objects.

## Limits

The loader reads the complete file before it calls the format. `maxFileBytes`, `maxTotalBytes`, `maxEntries` and
`maxDepth` apply as they do to a JSON array. The parser's own limits count for each line and not for the file, so a large
file does not reach them. File, parsed values and snapshot are in memory at the same time. **This is not streaming.**

Reading from a slow or endless source would need another contract: an asynchronous source, limits that apply while bytes
arrive, a rule for input that ends early, and an answer to the question when a snapshot is complete. `ContentFormat` is
synchronous on purpose, and waiting inside it for asynchronous work would block a thread.

## Is a format in the library justified?

Not yet. No known project keeps its content this way, and a host needs about 80 lines, as shown here.

- **For it:** the rules above are easy to get wrong. Each line gives the position of its record for free, so no source map is
  needed; the pull request that added this has a comparison with a JSON array.
- **Against it:** a manifest option is a promise. Once it is in `{"json": {"layout": …}}`, its rules for blank lines, CR and byte
  order marks cannot change without a new major version.

A real project with such files would change this. The proposal would then be `{"json": {"layout": "lines"}}` and
`.json(layout: .lines)` with exactly these rules, an ADR, and tests that Swift and manifest agree. Adding a case to the
public enum `JSONContentFormat.Layout` can break a `switch` in a host's code, so it needs a look at compatibility.
