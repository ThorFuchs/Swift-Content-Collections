# SQLite: content captured from a database

This package loads a content project whose files are stored in a SQLite database. It is host code over the
`ContentCollections` core and [Swift-SQLite](https://github.com/ThorFuchs/Swift-SQLite). The library itself has no
database dependency and no SQL in its manifest
([ADR 0026](../../Documentation/Decisions/0026-sqlite-in-an-example-package.md)).

```bash
swift run --package-path Examples/SQLite DatabaseBlog    # output: expected-database-blog.txt
swift test --package-path Examples/SQLite
```

Both commands are the same on Linux and macOS. Linux compiles the SQLite that Swift-SQLite brings along; Apple
platforms use the system's SQLite. For iOS, build the library with Xcode:

```bash
cd Examples/SQLite && xcodebuild build -scheme SQLiteContent -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO
```

## How it works

```swift
let captured = try await ContentCapture().capture(contentsOf: path, mode: .live)
let snapshot = try await store.reload(files: captured.files)
```

1. **Read.** One read transaction returns the revision marker and all files with `published = 1`. A commit that happens
   meanwhile is either completely in the result or not at all. The source may read two tables and call two functions,
   nothing else.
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
| A path the host reserved for files it adds itself | a stored file could replace them |
| A missing, empty, repeated or non-text revision | the capture could not say what it is |
| Too many files, a file or total that is too large, too much time or too many SQLite instructions | `CaptureLimits`, all finite |

A cancelled task gets `CancellationError`. Database errors are reported by their code only, because SQLite's messages
can contain statements, values and local paths. A failed capture never reaches `reload(files:)`, so the active
generation stays.

## Limits of the example

`resources` and `meta` are this example's tables. Another project has its own schema and changes the three statements in
`ContentCapture`. The producer must change `revision` in the same transaction as the content: the marker is trusted, not
computed. Compare generations to find out whether the content really changed. Overlapping captures need an order; see
SPEC §4.1.

Use `.immutable` only for a sealed file, such as the copy `ContentDatabase.seal(into:)` writes. SQLite does not lock it
or notice a change.
