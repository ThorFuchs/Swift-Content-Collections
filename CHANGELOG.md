# Changelog

Notable changes to Swift Content Collections. The project follows
[Semantic Versioning](https://semver.org); from 1.0.0 on, the public API of the library
products is stable within a major version.

## Unreleased

No change to the library products.

### Examples

- `Examples/SQLite` is gone. The maintained capture is `ContentEngineSQLite` of
  [Swift Content Engine](https://github.com/ThorFuchs/Swift-Content-Engine), with `Examples/Magazine` as the example to
  start from. [ADR 0030](Documentation/Decisions/0030-the-engine-owns-the-sqlite-capture.md) has a note for copies.
- `Examples/SQLiteBuilder` and `Examples/LiveReader` are gone with it.
- `Examples/Reader` and `Examples/Load` work on files only. `Examples/Website` no longer reads `CONTENT_DATABASE`.

## 1.2.0 (2026-12-26)

Lookups that declare where their result came from, for Swift-Liquid 4.1's output origins. Code written for 1.1
compiles unchanged and renders the same output; the `Liquid` trait now needs Swift-Liquid 4.1.0.

### Library

- `content_ref` and `content_refs` declare where their result came from, so Swift-Liquid's output origins
  (`LiquidReportOptions(recordOrigins:)`) name the looked-up entry: `{{ author.name }}` reports
  `collections.authors[0].name` instead of an unknown origin. Output and failures are unchanged.

### Examples

These are packages to read and copy, not products.

- `Examples/Reader` reads a text in two editions from files or from SQLite tables of its own design.
  `Scripts/qualify-external-reader.sh` builds it outside the repository, against a release or a checkout.
- `Examples/Reader` also binds a file export and a database release to one publication (`PublishEditions`): mixed
  revisions, stale files and a publication that changes during the capture are refused.
- The capture in `Examples/SQLite` takes the statements for another schema (`CaptureLayout`) and files from the host.
- `PublicationStore` in `Examples/Publication` works with any output and authorization. It moved to the target
  `PublicationControl`, and `DirectoryCapture` is a target as well.
- `Examples/LiveReader` is an experiment that refreshes a publication when a database reports a commit. It pins an
  unreleased revision of Swift-SQLite, in a graph of its own; the examples it builds on stay on 1.7.0.
- `Examples/Search` searches the entries of a snapshot by text, with typing errors, and translates `ContentFilter` to SQL.
  It needs Swift-SQLite 1.9.0, in a graph of its own.
- `Examples/Load` and `Scripts/measure-load.sh` measure loads of generated records from files, stored files and rows.
- `Examples/LineRecords` reads one JSON object per line (NDJSON) with a format of the host. The library has no such format.

### Dependencies

- The `Liquid` trait needs Swift-Liquid 4.1.0 (was 4.0.2), the first release with output origins. A package that turns
  the trait off resolves no Swift-Liquid, as before.
- The lockfiles of the package and its examples select Swift-JSON 2.0.2, which parses with source positions about five
  times as fast. A load of 25,000 records takes about a third less time than with 2.0.1. The minimum stays 2.0.0.

## 1.1.1 (2026-12-23)

Faster loading of large JSON array files. API, results, generations and error locations are the same as in 1.1.0.

- Loading records from one JSON array file takes time proportional to its size. Finding the line of each record searched
  the whole file again. In a measurement with 5,000 small records, a load takes 0.14 seconds instead of 1.25. Rows
  captured from a database, as in `Examples/SQLite`, are loaded from such files.
- `Examples/Basics` shows how a host turns the keys of a JSON object into record IDs (`ObjectKeys`).

## 1.1.0 (2026-12-23)

Content from a database or another changing source, one captured revision per reload. Code written for 1.0 compiles
unchanged, and the dependencies and platforms are the same.

### Library

- `ContentStore.reload(files:)` loads one reload from a file tree that the host captured for it. The next `reload()`
  uses the store's own files again (ADR 0025).
- Errors in a prepared record also name the source collection and entry: `(prepared from 'posts' entry 'hello')`. Codes,
  locations and pointers are unchanged. Code that compares whole messages has to be adapted.
- A new DocC article explains the difference between preparing, listing and publishing records.

### Examples

These are packages to read and copy, not products. The library has no database dependency.

- `Examples/SQLite` captures a content project from a SQLite database in one bounded read transaction and loads it with
  the unchanged loader. Records can also come from declared queries whose rows become JSON array files, with exact
  integers and decimals (ADR 0026). It also runs the native catalog of `Examples/CoreOnly` on tables.
- `Examples/SQLiteBuilder` builds the same queries with Swift-SQL and compares them with handwritten SQL. Swift-SQL is
  pinned to a revision there and is in no other graph (ADR 0027).
- `Examples/Publication` derives one public snapshot from an editorial project and `Examples/Website` serves only
  that: lists, detail pages, references, prepared articles and exports apply the same rule. Drafts and withdrawn posts
  no longer have a detail page in the example site.
- `Examples/Website` can read its project from a SQLite database (`CONTENT_DATABASE`).
- `Examples/Blog` shows a prepared article in Swift and Liquid. `Examples/Basics` shows directory metadata as host code
  and why a host must check a paged download itself.

### Dependencies

- The lockfiles of the package and its examples select Swift-JSON 2.0.1. The minimum stays
  2.0.0. With 2.0.1, a nested `$schema` that repeats the dialect in effect loads instead of
  failing with `invalidSchema`.

## 1.0.0 (2026-12-21)

The first release. No earlier version was published; development builds from before
1.0.0 are not supported.

### Products

- `ContentCollections`: Swift configuration and `content.json` manifests, JSON sources,
  JSON Schema (Draft 2020-12) validation, ID strategies, references, defaults, views,
  declarative materialization with Swift-JSON transforms, `ContentSnapshot` and
  `ContentStore` with atomic publication, `ContentFileTree` and `ContentMemoryFileTree`.
- `ContentCollectionsMarkdown`, `ContentCollectionsYAML`, `ContentCollectionsTOML` and
  `ContentCollectionsCSV` (including tab-separated values): format adapters.
- `ContentCollectionsLiquid` (trait `Liquid`): renders a snapshot with Swift-Liquid 4.
- `swift-content` (trait `CLI`): `check` and `export`.

### Requirements

Swift-JSON 2.0.0, Swift-GFM 1.3.0, Swift-YAML, Swift-TOML and Swift-CSV 1.0.0, and with
their traits Swift-Liquid 4.0.2 and swift-argument-parser 1.6.0, each within its major
version (ADR 0024).

### Platforms

macOS 15, iOS 18, Linux (x86_64, arm64, static Musl), WASI and Android (aarch64, API 28).
Swift 6.4 or later.

### Notes for early adopters

- Generation identities use the versioned `configuration.v2` encoding. Values computed by
  earlier development builds differ; recompute any persisted cache keys.
- On Swift-JSON 2 a number built in Swift (for example a `JSONNumber(integer: 40)` default)
  is identified by its plain spelling `40`, so such Swift configurations get a new generation;
  transform results use Swift-JSON 2 number spellings in exports (ADR 0024).
- A package that only loads content can depend on this package with `traits: []` and
  resolves neither Swift-Liquid nor swift-argument-parser.
