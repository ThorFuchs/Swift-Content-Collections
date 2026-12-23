# Reader: one work in two editions, from files or from SQLite

A client for a small invented text in an English and a German edition. It looks up a passage, follows a reference to a
person and shows the public address of both. The content comes from a directory or from another application's SQLite
tables; the reader does not know which.

```bash
swift run --package-path Examples/Reader Reader      # output: expected-reader.txt
swift test --package-path Examples/Reader
```

`expected-reading.json` was written by hand and is decoded with Foundation. The tests compare it with both sources.

## Identity

- `id` names the logical passage. `lamp` exists in both editions, with another text, address and position.
- Each edition is a collection of its own. A lookup needs the edition and the ID; `lamp` alone is reported as ambiguous.
  Both editions in one collection would be refused with `duplicateID`.
- `position` only orders. Moving a passage changes the reading order and not what `lamp` means.
- The schema of each edition fixes its `edition` value and the prefix of its addresses. A German row in the English
  edition is refused, with file, item and pointer.

## What was reused from the SQLite capture

`SQLiteContent` from [Examples/SQLite](../SQLite/README.md) is used as it is, not copied. For a database that has no
`meta` and `resources` tables, the capture had to learn two things:

| Assumption before | Now |
|---|---|
| The revision is `meta.value` for the key `revision` | `CaptureLayout.revisionSQL`; here `SELECT label FROM release` |
| The manifest and the schemas are rows of `resources` with a `published` flag | `storedFiles` is optional, and `files` adds what the host supplies |

The bounded read transaction, the table allowlist, the path checks, `RecordQuery`, the exact column mapping, the limits
and the error rules did not change. This reader has no permission flag: it reads what the host's queries select.
`CaptureLayout.resources` is the default, so the other examples work as before.

A generation covers all input bytes. The rows are written by the capture in its own formatting, so files and rows have
different generations although every passage is equal. The same bytes on disk do have the same generation, and a test
checks it.

## Outside this repository

An example that builds next to its library proves little about a real client. This script writes two packages elsewhere
and runs them against a release or a checkout:

```bash
Scripts/qualify-external-reader.sh --release 1.1.1
Scripts/qualify-external-reader.sh --checkout .
```

- **client** has the published library as its only dependency. It reads the files and compares them with
  `expected-reading.json`.
- **capture** adds SQLite. The capture is example code and no product of any release, so the script copies
  `SQLiteContent` and `DirectoryCapture` into the package. This tests the reuse, not a published adapter.

`swift package show-dependencies` has to list the requested Content Collections, once.

| Run | Swift | Platform | Content Collections | Swift-JSON | Swift-SQLite | client | capture |
|---|---|---|---|---|---|---|---|
| Release | 6.4.2 | Linux x86_64 | 1.1.1 | 2.0.1 | 1.7.0 | as expected | 9 tests, same output |
| Checkout | 6.4.2 | Linux x86_64 | this version | 2.0.1 | 1.7.0 | as expected | 9 tests, same output |

There is no difference between the two: this reader needs nothing newer than 1.1.1. CI repeats the checkout run on Linux
and tests this package on macOS.

To read your own content, use the same files and tables and pass their paths. The database is opened read-only, and
nothing is copied into this repository:

```bash
Scripts/qualify-external-reader.sh --checkout . --project DIR --database FILE
```

These runs use the invented text. They show that the code works outside the repository, not that another project has
adopted it.
