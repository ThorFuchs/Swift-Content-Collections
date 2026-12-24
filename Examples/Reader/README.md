# Reader: one work in two editions, from files or from SQLite

A client for a small invented text in an English and a German edition. It looks up a passage, follows a reference to a
person and shows the public address of both. The content comes from a directory or from another application's SQLite
tables; the reader does not know which.

```bash
swift run --package-path Examples/Reader Reader            # output: expected-reader.txt
swift run --package-path Examples/Reader PublishEditions   # output: expected-publish-editions.txt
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

## Files and rows of one publication

`PublishEditions` keeps the manifest, schemas and title in a file export and the passages in SQLite. Both change on their
own. A transaction covers one database, and references stay valid when the text of another edition is behind the same IDs,
so the loader would accept the files of A with the rows of B. A test shows that.

The host therefore owns a `PublicationDescriptor`: the name of an immutable export, the SHA-256 of each of its files and
the revision that the database must have. The manifest knows nothing of it. A refresh works like this:

1. Read the descriptor. Copy the export it names and check every digest.
2. Read rows and revision in one bounded transaction, end it, and compare the revision.
3. Read the descriptor again. If it changed, the capture is refused, and the next refresh gets the new publication.
4. Load the captured files, then read the permission and activate the result at once. A withdrawal during the load counts.

**Who updates what.** The producer changes rows and revision in one transaction. The publisher writes a new export first,
then the rows, and replaces the descriptor last by an atomic rename. In between, readers refuse the pair and keep what
they have. Nobody changes an export after it was named.

| | Meaning | Where it is |
|---|---|---|
| Source revision | what was captured | `PublicationDescriptor` |
| Admission order | which refresh is newer | a number in `PublicationStore`, taken before the first suspension |
| Generation | which bytes were loaded | `PublishedEditions.generation` |
| Permission | what may be served now | `EditionPermission`, read by each refresh |

| A refresh fails, and … | Then |
|---|---|
| the permission still covers the served editions | the last publication stays |
| a served edition is no longer permitted, or the permission cannot be read | nothing is served until a refresh succeeds |
| it was cancelled before activation | nothing changes |

The last complete snapshot stays readable for the host as `lastPrepared` in all cases. It is not for serving.

**Outputs and caches.** `PageCache` stores pages by generation and asks the store first, so a page of a withdrawn
publication is not found although its bytes still exist. `purge(keeping:)` removes them. Going back to earlier content
gives the earlier generation and its pages again. Files already written, sent responses and caches elsewhere are out of
reach: the host has to delete or rebuild them.

This is host code. It is not a distributed transaction and does not write to either source.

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
  `SQLiteContent`, `DirectoryCapture` and `PublicationControl` into the package. This tests the reuse, not a published adapter.

`swift package show-dependencies` has to list the requested Content Collections, once.

| Run | Swift | Platform | Content Collections | Swift-JSON | Swift-SQLite | client | capture |
|---|---|---|---|---|---|---|---|
| Release | 6.4.2 | Linux x86_64 | 1.1.1 | 2.0.2 | 1.7.0 | as expected | 18 tests, same output |
| Checkout | 6.4.2 | Linux x86_64 | this version | 2.0.2 | 1.7.0 | as expected | 18 tests, same output |

There is no difference between the two: this reader needs nothing newer than 1.1.1. CI repeats the checkout run on Linux
and tests this package on macOS.

To read your own content, use the same files and tables and pass their paths. The database is opened read-only, and
nothing is copied into this repository:

```bash
Scripts/qualify-external-reader.sh --checkout . --project DIR --database FILE
```

These runs use the invented text. They show that the code works outside the repository, not that another project has
adopted it.
