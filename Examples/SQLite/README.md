# SQLite: content captured from a database

This package loads a content project whose files are stored in a SQLite database. It is host code over the
`ContentCollections` core and [Swift-SQLite](https://github.com/ThorFuchs/Swift-SQLite). The library itself has no
database dependency and no SQL in its manifest
([ADR 0026](../../Documentation/Decisions/0026-sqlite-in-an-example-package.md)).

```bash
swift run --package-path Examples/SQLite DatabaseBlog       # files in a table; output: expected-database-blog.txt
swift run --package-path Examples/SQLite DatabaseRecords    # records in tables; output: expected-database-records.txt
swift run --package-path Examples/SQLite DatabaseCatalog    # a native client; output: expected-database-catalog.txt
swift test --package-path Examples/SQLite
```

Both commands are the same on Linux and macOS. Linux compiles the SQLite that Swift-SQLite brings along; Apple
platforms use the system's SQLite. For iOS, build the library with Xcode:

```bash
cd Examples/SQLite && xcodebuild -scheme SQLiteContent -destination 'generic/platform=iOS' build
```

## How it works

```swift
let captured = try await ContentCapture().capture(contentsOf: path, mode: .live)
let snapshot = try await store.reload(files: captured.files)
```

1. **Read.** One read transaction returns the revision marker and all files with `published = 1`. A commit that happens
   meanwhile is either completely in the result or not at all. The source may read and call only what the capture
   declares.
2. **Close.** The transaction has ended and the file is closed before anything is checked, loaded or rendered. An
   application that already has the database open passes its own `SQLiteDatabase` instead.
3. **Check.** Every row must have a text path and BLOB bytes. The first problem rejects the capture as a whole.
4. **Load.** The result is a `ContentMemoryFileTree`. The unchanged loader reads the manifest, schemas, transforms and
   content from it, and an identical directory has the same generation.

## What a capture refuses

| Problem | Why it matters |
|---|---|
| A path that is not UTF-8, contains NUL, is absolute, or has an empty, `.` or `..` segment | it means different things in SQL, Swift and a filesystem |
| Two paths, or two directories, that differ only in Unicode spelling | SQLite sees two, a Swift dictionary keeps one |
| A path given twice, or used as both file and directory | the tree would depend on the order of rows |
| A path that a record query writes | a stored file could replace the records |
| A missing, empty, repeated or non-text revision | the capture could not say what it is |
| Too many files, a file or total that is too large, too much time or too many SQLite instructions | `CaptureLimits`, all finite |

A cancelled task gets `CancellationError`. Database errors are reported by their code only, because SQLite's messages
can contain statements, values and local paths. A failed capture never reaches `reload(files:)`, so the active
generation stays.

## Records from tables

A `RecordQuery` adds one JSON array file to the captured project. All queries run in the same read as the files:

```swift
RecordQuery("tags", file: "records/tags.json",
            sql: "SELECT slug, label, withdrawn FROM tags ORDER BY slug",
            columns: [.init("slug", .text), .init("label", .text), .init("withdrawn", .boolean)],
            tables: ["tags"])
```

The manifest declares `records/tags.json` like any other source. IDs, references, schemas, materializations and views
work as they do for files. The mapping is exact or it fails:

| Declared | Accepts | Becomes |
|---|---|---|
| `.integer` | INTEGER | the same integer, also above 2^53 |
| `.boolean` | INTEGER 0 or 1 | `false` or `true` |
| `.text` | TEXT in valid UTF-8 | a string; `007` stays `"007"` |
| `.json` | TEXT with one JSON value and no duplicate keys | that value; `12.00` stays `12.00` |

- **NULL** becomes `null`, or leaves the member out with `ifNull: .omit`. The schema sees the difference.
- **REAL and BLOB** are refused. Store a decimal as TEXT and declare it `.json`. Do not extract it with `->>` or
  `json_extract`: those return REAL and can change its digits.
- **SQL** comes from host code only. Values are bound. The result's column names must equal the declared ones, in order.
- **Order** needs a unique last sort key. Without one, equal content can load in a different order.
- **No rows** are `[]`. They also carry no column names, so test each query against at least one row.
- **Do not join required relations.** An inner join drops a post whose author is missing. Select the author's ID and let
  the loader report `danglingReference`. `DatabaseRecords` shows both.

Errors name the query, the row (`item`, from 0) and the column as a JSON Pointer, never a value.

The queries in `BlogRecords` read drafts and private fields as well. What readers may see is decided by
[`PublicBlog`](../Publication/README.md), the same code as for files, and a test compares the two.

## Consumers in this repository

**A native client.** `DatabaseCatalog` runs the client of [Examples/CoreOnly](../CoreOnly/README.md) on tables. The
client's code is unchanged; only its capture is new. The graph has no template engine, CLI or server.

**A website.** `ImportBlog` writes `Examples/Blog/content` into a database, with authors and tags as rows and everything
else as resources. The site renders the same bytes from it as from the directory:

```bash
swift run --package-path Examples/SQLite ImportBlog /tmp/blog.sqlite
CONTENT_DATABASE=/tmp/blog.sqlite swift run --package-path Examples/Website Website serve
```

**A reader of editions.** [Examples/Reader](../Reader/README.md) has tables of its own and no files in the database. It
also builds in a package outside this repository.

| | Website | Native catalog | Reader |
|---|---|---|---|
| Tables | `meta`, `resources`, `authors`, `tags` | `meta`, `resources`, `authors`, `books` | `release`, `person`, `passage` |
| Manifest and schemas | in the database | in the database | from the host |
| Revision | `meta` | `meta` | `release.label`, compared with a descriptor |
| Permission | `PublicBlog`, after the capture | the columns and rows that the SQL selects | a set of editions, read after the content |
| Transaction | opens the file for one read | opens the file, or the app's own connection | opens the file for one read |
| Column rules | booleans, missing text | text and integers | missing text as an absent member |
| Order | unique `slug` | `year, id` | `ordinal, passage_id` |
| Publication | prepared HTML; dropped if no longer allowed | newest requested snapshot | files and rows of one publication only |
| Limits | defaults | defaults | defaults |
| Used unchanged | all of `SQLiteContent` | all of `SQLiteContent` | all of `SQLiteContent`, after `CaptureLayout` was added for it |
| Written by the host | import, queries, permission | queries | layout, queries, descriptor |

The capture, its limits, the path checks and the diagnostics are shared. Everything else belongs to the host.
[ADR 0028](../../Documentation/Decisions/0028-sqlite-capture-stays-an-example.md) explains why this is still an example and
not a package.

| Package graph | adds to the core |
|---|---|
| `Examples/CoreOnly` | nothing |
| `Examples/SQLite`, `Examples/Reader` | Swift-SQLite 1.7.0 |
| `Examples/LiveReader` | Swift-SQLite, pinned to a revision after 1.7.0 |
| `Examples/SQLiteBuilder` | Swift-SQLite 1.7.0 and Swift-SQL, pinned to a revision |

The core is Content Collections without traits: Swift-JSON 2.0.1 and the format packages, one version each.

## Limits of the example

`resources` and `meta` are this example's tables. Another project has its own schema and passes a `CaptureLayout` with
its statements, and `files` for what is not in the database. [Examples/Reader](../Reader/README.md) does so.

The producer must change `revision` in the same transaction as the content: the marker is trusted, not computed. Compare generations to find out whether the content really changed. Overlapping captures need an order; see
SPEC §4.1.

Use `.immutable` only for a sealed file, such as the copy `ContentDatabase.seal(into:)` writes. SQLite does not lock it
or notice a change.
