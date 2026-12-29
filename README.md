# Swift Content Collections

**Load JSON, Markdown, YAML, TOML and CSV into named, schema-validated collections, and render one immutable snapshot with Liquid.**

[![CI](https://github.com/ThorFuchs/Swift-Content-Collections/actions/workflows/ci.yml/badge.svg)](https://github.com/ThorFuchs/Swift-Content-Collections/actions/workflows/ci.yml)
[![Swift 6.4](https://img.shields.io/badge/Swift-6.4-F05138.svg)](https://www.swift.org)
[![Platforms: macOS 15+ | iOS 18+ | Linux | WASI | Android](https://img.shields.io/badge/platforms-macOS%2015%2B%20%7C%20iOS%2018%2B%20%7C%20Linux%20%7C%20WASI%20%7C%20Android-lightgrey.svg)](#requirements)
[![License: Apache-2.0](https://img.shields.io/badge/license-Apache--2.0-blue.svg)](LICENSE)

A successful load produces one immutable snapshot for a Liquid website, a static build or
an app. A failed load changes nothing: the previous snapshot stays in place.

- **Schema-validated.** Every record is checked against a JSON Schema (Draft 2020-12)
  before it enters a collection; references between collections are resolved and checked.
- **Exact values.** Content is held as [Swift-JSON](https://github.com/ThorFuchs/Swift-JSON)
  values: numbers stay exact decimals, keys keep their order.
- **Server-agnostic.** No web framework dependency. The snapshot works with Vapor,
  Hummingbird, a static site build or an app.
- **Library and CLI.** `ContentStore` in Swift, `swift-content check` and
  `swift-content export` on the command line.

**[Website and API reference](https://thorfuchs.github.io/Swift-Content-Collections/)** · [Try the book catalog](https://thorfuchs.github.io/Swift-Content-Collections/#catalog) · [Get started](https://thorfuchs.github.io/Swift-Content-Collections/#get-started)

> **Status:** 1.2.0, stable. See [CHANGELOG.md](CHANGELOG.md).
> [SPEC.md](Documentation/SPEC.md) is the binding specification.

## Products

| Product | What it adds |
|---|---|
| `ContentCollections` | Manifest, schema validation, references, prepared collections, views, `ContentStore` |
| `ContentCollectionsMarkdown` | Markdown sources with frontmatter, GitHub Flavored Markdown via [Swift-GFM](https://github.com/ThorFuchs/Swift-GFM) |
| `ContentCollectionsYAML` | YAML sources via [Swift-YAML](https://github.com/ThorFuchs/Swift-YAML) |
| `ContentCollectionsTOML` | TOML sources via [Swift-TOML](https://github.com/ThorFuchs/Swift-TOML) |
| `ContentCollectionsCSV` | CSV sources via [Swift-CSV](https://github.com/ThorFuchs/Swift-CSV) |
| `ContentCollectionsLiquid` | Rendering a snapshot with [Swift-Liquid](https://github.com/ThorFuchs/Swift-Liquid) (trait `Liquid`, on by default) |
| `swift-content` | Command-line tool: `check` and `export` (trait `CLI`, on by default) |

## Requirements

| Requirement | Supported |
|---|---|
| Swift | 6.4 or later, Swift 6 language mode |
| Apple platforms | macOS 15, iOS 18 and later; the libraries are built for iOS in CI |
| Linux | x86_64 and arm64 (glibc); CI runs the full test suite on Linux. Static Linux (Musl) is built in CI |
| WebAssembly | WASI (`wasm32-unknown-wasip1`): CI runs every test target under wasmtime |
| Android | aarch64, API 28 and later: CI builds the package and its tests |
| Dependencies | Swift-JSON (from 2.0.0), Swift-GFM, Swift-YAML, Swift-TOML and Swift-CSV (each from 1.0.0). The `Liquid` trait adds Swift-Liquid (from 4.1.0) and the `CLI` trait adds swift-argument-parser. See [Package.swift](Package.swift) for version ranges. |

## Installation

Add the package to your `Package.swift`:

```swift
// Package.swift
dependencies: [
    .package(url: "https://github.com/ThorFuchs/Swift-Content-Collections.git", from: "1.2.0"),
],
targets: [
    .target(name: "App", dependencies: [
        .product(name: "ContentCollections", package: "Swift-Content-Collections"),
        .product(name: "ContentCollectionsLiquid", package: "Swift-Content-Collections"),
    ]),
]
```

### Without Liquid or the CLI

The Liquid adapter and the `swift-content` tool sit behind the package traits `Liquid`
and `CLI`, both on by default. A package that only loads content turns them off and then
resolves neither Swift-Liquid nor swift-argument-parser:

```swift
.package(url: "https://github.com/ThorFuchs/Swift-Content-Collections.git", from: "1.2.0", traits: []),
```

See [Examples/CoreOnly](Examples/CoreOnly) and
[ADR 0021](Documentation/Decisions/0021-optional-liquid-and-cli-traits.md).

Generation identities use the versioned `configuration.v2` encoding. Values produced with
earlier development builds differ; consumers that persist them as cache keys must
recompute them. Generation values remain 64-character hexadecimal strings.

## Which package do I need?

| You want to | Use |
|---|---|
| load a directory, or files that you already have in memory, into a validated snapshot | Swift Content Collections alone |
| load from SQLite, Excel or a Git commit, combine several sources, or lead an entry back to its row | [Swift Content Engine](https://github.com/ThorFuchs/Swift-Content-Engine), which uses this library |
| search, filter or page while somebody types | a query against a database of your app, for example with [Swift-SQLite](https://github.com/ThorFuchs/Swift-SQLite) |

A view is computed once, while content loads, and is the same for every reader. It does not replace an interactive query.

**Content in a SQLite database:** start with [Examples/Magazine](https://github.com/ThorFuchs/Swift-Content-Engine/tree/main/Examples/Magazine) of
Swift Content Engine. The former `Examples/SQLite` of this repository is gone; if you copied it, read the
[migration note](Documentation/Decisions/0030-the-engine-owns-the-sqlite-capture.md#if-you-copied-the-example).

**Files from an API or another place:** copy one revision of the source into a `ContentMemoryFileTree` and pass it to
`ContentStore.reload(files:)` (since 1.1). The tree must be complete; the library cannot notice a missing page of a
download.

- [Examples/Reader](Examples/Reader) reads two editions of a text and publishes only the announced, permitted state.
- [Examples/Search](Examples/Search) searches the entries of a snapshot by text, with typing errors and the filters of
  the views (experimental).
- [Examples/Load](Examples/Load) measures loads of up to 25,000 records.
- [Examples/LineRecords](Examples/LineRecords) reads one JSON object per line (NDJSON) with a format of the host.
- [Examples/Publication](Examples/Publication) keeps drafts and private fields out of everything that is served.

## A declarative content project

Create this directory under the content root:

```text
content/
  content.json
  schema.json
  authors/ada.json
  posts/hello.json
  transforms/article.jq
```

`content/content.json` declares collections, references, a prepared collection and a view (add `"$schema": "https://raw.githubusercontent.com/ThorFuchs/Swift-Content-Collections/main/Schemas/content.schema.json"` for editor completion; [`Schemas/content.schema.json`](Schemas/content.schema.json)):

```json
{
  "version": 1,
  "collections": {
    "authors": {
      "mode": "records", "sources": [{ "file": "authors/ada.json" }],
      "schema": "schema.json", "id": "fileStem"
    },
    "posts": {
      "mode": "records", "sources": [{ "file": "posts/hello.json" }],
      "schema": "schema.json", "id": "fileStem",
      "references": { "/author": "authors" }
    }
  },
  "materializations": {
    "articles": {
      "from": "posts", "transform": "transforms/article.jq", "schema": "schema.json",
      "bindings": { "author": { "reference": "/author" } }
    }
  },
  "views": { "publishedArticles": { "from": "articles" } }
}
```

Use an authored schema (`content/schema.json`):

```json
{ "$schema": "https://json-schema.org/draft/2020-12/schema", "type": "object" }
```

The two input files are `content/authors/ada.json` and `content/posts/hello.json`:

```json
{"name":"Ada"}
```

```json
{"title":"Hello","author":"ada"}
```

`content/transforms/article.jq` uses the released Swift-JSON transform language:

```jq
{headline: .title, authorName: $author.name}
```

Run from this repository:

```bash
swift run swift-content check --root ./content
swift run swift-content export --root ./content --collection articles
swift run swift-content export --root ./content --view publishedArticles
```

The source reference declaration selects the target; bindings default to an error for a missing field. Set `"ifMissing": "null"` to opt into a JSON null. Transform paths are relative to the content root, read during each load, checked for regular files and finite byte limits, and decoded as exact UTF-8. Limits can be tightened with the optional `materializationLimits` manifest object. Confinement assumes a trusted local filesystem without adversarial concurrent changes; see [SPEC §9.3](Documentation/SPEC.md#93-native-single-collection-materialization).

## Loading the project in Swift

`ContentStore` loads the same manifest. It publishes a new snapshot only after the entire
candidate succeeds; a failed `reload()` throws a `ContentError` and keeps the previous snapshot.

```swift
import ContentCollections
import Foundation

let store = ContentStore(root: URL(filePath: "content"))
let snapshot = try await store.reload()

for article in try snapshot.view("publishedArticles").entries {
    if case .value(let headline) = try article.value(at: "/headline") {
        print(article.id ?? "-", headline)   // hello "Hello"
    }
}
```

`value(at:)` keeps a missing field, `null` and a value apart. Records can also be read with
`snapshot.records("posts")`, looked up with `snapshot.entry("posts", id: "hello")` and
decoded into your own `Decodable` types. `ContentStore(root:)` reads JSON; pass
`formats:` to register the Markdown, YAML, TOML and CSV products. The DocC article
*Getting started* covers the Swift API, including configuration without a manifest and
content held in memory.

The `ContentCollectionsLiquid` product can render prepared fields, output-schema
descriptors and explicitly trusted Markdown bodies. See the [Blog example](Examples/Blog/README.md).

`swift-content` exits 0 on success, 1 for content, transform-file and runtime/output failures, 2 for usage, manifest, configuration or transform-compilation failures, and 130 on cancellation. `export --output` replaces the file atomically only after a successful load.

The earlier S00–S15 implementation remains at tag `archive/spec-v0-implementation`; [the audit](Documentation/Archive/Reviews/2026-11-14-ZERO-BASED-AUDIT.md) explains the v1 rescope.

## Documentation

- [Website](https://thorfuchs.github.io/Swift-Content-Collections/): quick starts, runnable examples and the DocC reference of all six
  libraries for the newest release. [How it is built](Documentation/Documentation-Site.md)
- [SPEC.md](Documentation/SPEC.md): the binding specification
- [Decisions](Documentation/Decisions/): architecture decision records
- [Liquid adapter](Documentation/Liquid-Adapter.md)
- [Dependency policy](Documentation/PORTFOLIO-DEPENDENCY-POLICY.md): how version ranges are chosen
- [CHANGELOG.md](CHANGELOG.md): notable changes per release
- [Examples](Examples/): Basics, Blog, CoreOnly, LineRecords, Load, Publication, Reader, Search, Website
- [Archive](Documentation/Archive/README.md): earlier specification packets, no longer binding
- [CONTRIBUTING.md](CONTRIBUTING.md) and [AGENTS.md](AGENTS.md): how to build, test and propose changes
- [SECURITY.md](SECURITY.md): how to report a vulnerability

## License

Apache-2.0. See [LICENSE](LICENSE).
