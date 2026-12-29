# Reader: one work in two editions

A client for a small invented text in an English and a German edition. It looks up a passage, follows a reference to a
person and shows the public address of both. The reader works on a snapshot and does not know where the files came from.

Up to version 1.2 this example also read SQLite tables. For content in a database, or files and rows that belong together,
start with [Examples/Magazine](https://github.com/ThorFuchs/Swift-Content-Engine/tree/main/Examples/Magazine) of Swift
Content Engine ([ADR 0030](../../Documentation/Decisions/0030-the-engine-owns-the-sqlite-capture.md)).

```bash
swift run --package-path Examples/Reader Reader            # output: expected-reader.txt
swift run --package-path Examples/Reader PublishEditions   # output: expected-publish-editions.txt
swift test --package-path Examples/Reader
```

`expected-reading.json` was written by hand and is decoded with Foundation. The tests compare it with a
directory, a captured copy and files in memory.

## Identity

- `id` names the logical passage. `lamp` exists in both editions, with another text, address and position.
- Each edition is a collection of its own. A lookup needs the edition and the ID; `lamp` alone is reported as ambiguous.
  Both editions in one collection would be refused with `duplicateID`.
- `position` only orders. Moving a passage changes the reading order and not what `lamp` means.
- The schema of each edition fixes its `edition` value and the prefix of its addresses. A German record in the English
  edition is refused, with file, item and pointer.

## An export and its announcement

`PublishEditions` publishes complete exports. The host owns a `PublicationDescriptor`: the name of an immutable export and
the SHA-256 of each of its files. The manifest knows nothing of it. Valid content cannot stand in for it: an export that
still holds one file of an older state can satisfy every schema and reference, and a test shows that. A refresh works like
this:

1. Read the descriptor. Copy the export it names and check every digest.
2. Read the descriptor again. If it changed, the capture is refused, and the next refresh gets the new publication.
3. Load the captured files, then read the permission and activate the result at once. A withdrawal during the load counts.

The publisher writes a new export first and replaces the descriptor last, by an atomic rename. Nobody changes an export
after it was named.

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

This is host code. It does not write to its source.

## Outside this repository

An example that builds next to its library proves little about a real client. This script writes two packages elsewhere
and runs them against a release or a checkout:

```bash
Scripts/qualify-external-reader.sh --release 1.2.0
Scripts/qualify-external-reader.sh --checkout .
```

- **client** has the published library as its only dependency. It reads the files and compares them with
  `expected-reading.json`.
- **publication** adds the descriptor, the permission and the tests of this package, with copies of `DirectoryCapture` and
  `PublicationControl` from [Examples/Publication](../Publication/README.md), which are example code and no products.

`swift package show-dependencies` has to list the requested Content Collections, once. CI repeats the checkout run on
Linux and tests this package on macOS.

To read your own content, use the same files and pass their path. Nothing is copied into this repository:

```bash
Scripts/qualify-external-reader.sh --checkout . --project DIR
```

These runs use the invented text. They show that the code works outside the repository, not that another project has
adopted it.
