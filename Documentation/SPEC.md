# Swift Content Collections — Specification v1

**Status:** The 1.x contract, released with 1.0.0 on 21 December 2026 and extended in 1.1.0 (`ContentStore.reload(files:)`, §4.1). Changes within 1.x stay compatible with it. First drafted 14 November 2026.

This is the single, living specification for v1. It changes by pull request. It supersedes the S00–S15 packets, which are no longer binding and were archived out of `main` (see [Archive/README.md](Archive/README.md)). The reasons are in the [zero-based audit](Archive/Reviews/2026-11-14-ZERO-BASED-AUDIT.md).

---

## 1. Purpose

Swift Content Collections loads structured content from files into **named collections**. It validates every entry against a **JSON Schema** and produces an **immutable, fully validated snapshot**. Websites, static-site builds and apps read content from that snapshot.

Think "Astro content collections for Swift", built on the portfolio's exact JSON model.

The first consumers are:

1. A Vapor website rendering Liquid templates. The snapshot is reloaded atomically when content changes.
2. A static-site build. A separate publisher package renders and writes files from a snapshot.

### Principles

- **P1 – Load before render.** Templates and request handlers never read files, parse content or resolve references. They receive a finished snapshot.
- **P2 – All or nothing.** A snapshot exists only if every collection loaded and validated completely. A failed reload leaves the previous snapshot in place.
- **P3 – Exact values.** Content is represented as Swift-JSON `JSON`:
  - Numbers keep their exact decimal value.
  - Object key order is preserved.
  - Missing, `null` and a value of the wrong kind are always distinguishable. Nothing is silently defaulted or coerced, except where a rule in this spec says so explicitly.
- **P4 – Every collection has an authored schema.** Validation errors name the file, the JSON Pointer and the reason.
- **P5 – No invented data.** We never generate IDs, wrapper objects or fields without an authored instruction. An explicitly authored materialization may produce fields in a prepared collection; it does not invent identities. The documented entry projection also exposes `id`, `body` and source location.
- **P6 – Deterministic.** The same configuration and the same input bytes produce the same snapshot, the same order and the same exports.
- **P7 – Bounded.** Explicit limits on file size, total size, entry count and nesting depth. When a limit is exceeded, loading fails with a clear error instead of degrading.
- **P8 – Reuse, don't reimplement.** JSON, JSON Schema, Markdown, YAML, TOML and CSV come from portfolio packages. This package owns only the content semantics.
- **P9 – Optional consumers.** The core package has no dependency on Liquid, Vapor, NIO or any web framework.

### Non-goals for v1

- No site generator, router, template engine or HTTP server.
- No CMS, database or persistent store. The snapshot lives in memory.
- No network sources: HTTP and databases come later, if needed.
- No schema inference or freezing. An authored schema is required.
- No custom transformation engine, implicit derivation, recursive materialization or arbitrary collection queries. Explicit materializations use Swift-JSON's released compiler (§9.3).
- No image processing or media metadata.
- No custom Liquid grammar or preprocessing. The optional adapter supports ordinary Liquid 4.0 values and Swift-Liquid's released closed-system profile.

---

## 2. Concepts

| Term | Meaning |
|---|---|
| **Collection** | A named set of entries. Each collection has one mode, one or more sources, one format and one schema. Names match `[a-z][a-z0-9_-]*`. |
| **Mode** | Either `records` or `document`. |
| **Records collection** | An ordered list of entries. Each entry's data must be a JSON **object**. |
| **Document collection** | Exactly one entry whose data may be **any** JSON value: object, array or scalar. |
| **Entry** | One validated item: its data, an optional ID, an optional Markdown body and the source location it came from. |
| **Source** | Where the bytes come from: a file, a directory with a glob, or inline bytes supplied from Swift. |
| **Format** | How bytes become JSON values. Formats are JSON, Markdown with frontmatter, YAML, TOML and CSV. |
| **Reference** | A declared field whose value is the ID of an entry in another collection. References are checked at load time. |
| **View** | A declared, named, ordered selection over one records collection: filter, sort, limit, group. Views are computed at load time. Names match `[A-Za-z][A-Za-z0-9_-]*`, so `recentPosts` works in Liquid. |
| **Snapshot** | The immutable result of a successful load. It is `Sendable` and thread-safe. |
| **Store** | An actor that holds the current snapshot and replaces it atomically on a successful reload. |

---

## 3. Configuration

Configuration can be written in Swift or as a `content.json` manifest. Both have the same structure, and the manifest decodes into the Swift value.

All paths are **relative to the content root**. A path must not escape the root: `..`, absolute paths and symlinks pointing outside the root are rejected.

### 3.1 Swift

```swift
let configuration = ContentConfiguration(
    collections: [
        .records("posts",
                 sources: [.directory("posts", matching: "**/*.md")],
                 format: .markdown(frontmatter: .yaml),
                 schema: "schemas/post.schema.json",
                 id: .relativePathWithoutExtension,
                 references: ["/author": "authors", "/tags/*": "tags"]),
        .records("authors",
                 sources: [.directory("authors", matching: "*.yaml")],
                 format: .yaml,
                 schema: "schemas/author.schema.json",
                 id: .field("/slug")),
        .records("products",
                 sources: [.file("data/products.csv")],
                 format: .csv(emptyCell: .missing, typing: .schema),
                 schema: "schemas/product.schema.json",
                 id: .field("/sku")),
        .document("site",
                  sources: [.file("site.toml")],
                  format: .toml,
                  schema: "schemas/site.schema.json"),
    ],
    views: [
        .init("recentPosts", from: "posts",
              filter: .equals("/draft", false, ifMissing: .include),
              sort: [.descending("/date")],
              limit: 5),
        .init("postsByTag", from: "posts", sort: [.descending("/date")], groupBy: "/tags/*"),
    ],
    limits: .default)
```

### 3.2 Manifest (`content.json`)

```json
{
  "version": 1,
  "collections": {
    "posts": {
      "mode": "records",
      "sources": [{ "directory": "posts", "matching": "**/*.md" }],
      "format": { "markdown": { "frontmatter": "yaml" } },
      "schema": "schemas/post.schema.json",
      "id": "relativePathWithoutExtension",
      "references": { "/author": "authors" }
    },
    "authors": { "mode": "records", "sources": [{ "directory": "authors" }],
                 "format": "yaml", "schema": "schemas/author.schema.json", "id": { "field": "/slug" } }
  },
  "materializations": {
    "articles": { "from": "posts", "transform": "transforms/article.jq", "schema": "schemas/article.schema.json",
                  "bindings": { "author": { "reference": "/author" } } }
  },
  "materializationLimits": { "maxSourceBytes": 1048576 },
  "views": {
    "recentPosts": {
      "from": "posts",
      "filter": { "equals": { "pointer": "/draft", "value": false, "ifMissing": "include" } },
      "sort": [{ "pointer": "/date", "order": "descending" }],
      "limit": 5
    }
  },
  "limits": { "maxFileBytes": 8388608 }
}
```

### 3.3 Manifest decoding rules

- Unknown keys are an error. Duplicate keys are an error, which is checked by the Swift-JSON parser.
- Every error carries the manifest file, the JSON Pointer of the offending key and its line. All errors are reported together.
- `format` is a registered name (`"json"`) or an object with exactly one name and its options (`{ "json": { "layout": "array" } }`). Format targets register their names in a `ContentFormatRegistry`.
- `id` is `"none"`, `"fileStem"`, `"relativePathWithoutExtension"` or `{ "field": "/pointer" }`.
- A reference is a collection name, or `{ "collection": "authors", "nullable": true }`.
- Sources are `{ "file": … }` or `{ "directory": …, "matching": … }`, each with optional `"optional": true`. Inline sources exist only in Swift.
- `ContentStore(root:manifest:)` and `ContentStore(files:manifest:)` re-read the manifest on every reload; a broken manifest fails the reload and keeps the previous snapshot.
- `version` is required and must be `1`.
- A mistyped option is always an error. It never falls back to a default.
- Collection order in the manifest is preserved. It defines collection order in the snapshot and in exports.
- `materializations` is an ordered object. Each declaration requires `from`, root-relative `transform` file and `schema`; its ordered `bindings` object maps ASCII variable names to `reference` and optional `ifMissing` (`error` or `null`). References must exactly match declarations on the base source.
- Optional `materializationLimits` accepts the established load-wide limit names as finite nonnegative integers. Omitted values use the Swift defaults. Native per-definition metric configuration remains a Swift API.
- Manifest decoding does not read transform files. Malformed declarations report manifest-relative locations and JSON Pointers.
- Optional top-level `$schema` is a string for editors. The loader checks its type and otherwise ignores it; it does not enter the generation.
- Optional top-level `formatAssertion` is a boolean (default `false`), see §8.
- `Schemas/content.schema.json` (Draft 2020-12) describes this grammar for editors and other tools: `"$schema": "https://raw.githubusercontent.com/ThorFuchs/Swift-Content-Collections/main/Schemas/content.schema.json"`. The loader stays the authority; tests keep the schema in step with it (every committed manifest is valid, structural mistakes are invalid). Format options are only described as one-key objects, because format targets register their own options.

---

## 4. Loading pipeline

`ContentLoader.load(configuration:root:)` runs these phases.

1. **Validate configuration.** Check names, paths, referenced collections, view sources and schema files.
2. **Discover.** Expand directories and globs.
   - Files are ordered by their relative path, compared as UTF-8 bytes.
   - Hidden files and directories (names starting with `.`) are skipped unless the glob names them explicitly.
   - Symlinked directories are not followed. A symlinked file is read only if its target is inside the root.
   - Each visited entry and opened directory counts against the load-wide discovery limits, even if it does not match. Descent depth is measured from the source directory. Enumeration is incremental and cancellable.
   - A source that matches no files is an error unless it is declared `optional`.
3. **Read.** Read each file within the limits (§11).
4. **Decode.** The format turns bytes into one or more decoded items (§6). Each item carries its data, an optional body and a location.
5. **Apply defaults.** Collection-level `defaults` (§8) are applied.
6. **Identify.** The records/object rule is checked and IDs are extracted according to the ID strategy (§7).
7. **Validate.** Each entry's data is validated against the collection's compiled schema. Duplicate IDs among valid entries are an error.
8. **Resolve references.** Every declared reference must point to an existing entry in the target collection.
9. **Materialize.** Only after all base collections and references are valid, execute each declared materialization over its base records and validate every output against its authored schema (§9.3).
10. **Build views.** Declared views over base or prepared records are evaluated (§9).
11. **Seal.** The immutable `ContentSnapshot` is assembled with its generation ID (§10).

### 4.1 File trees

A loader reads every file (manifest, sources, schemas, transform files) through a `ContentFileTree` (ADR 0022):

```swift
public protocol ContentFileTree: Sendable {
    func entries(inDirectory path: [String], maximumEntries: Int) throws -> [ContentFileTreeEntry] // .file, .directory, .other
    func readFile(at path: [String], maximum: Int) throws -> [UInt8]
}
```

- `ContentLoader(root:configuration:)`, `ContentStore(root:…)` and `ContentConfiguration.manifest(_:root:)` read a directory on disk under the rules above; the directory is resolved at each load. The `files:` variants take any tree. `ContentMemoryFileTree` holds files in memory; its paths follow the path rules of §3 and a path may not be both a file and a directory.
- Trees only list and read. The loader validates paths before calling a tree, checks every listed name (not empty, not `.`/`..`, no `/` or NUL, no duplicates; else `readFailed`), sorts, matches globs, counts discovery and byte limits and hashes. A result longer than the admitted allowance is `limitExceeded`, whatever the tree returned. Entries of kind `.other` count as visited and are never read or followed.
- Errors a tree throws keep their code and get the path's location and the collection filled in. Equal files and bytes give the same snapshot and generation whichever tree supplied them.

**Source revisions.** Three things are distinct:

- The **source revision** is the host's name for one consistent state of its files, such as a Git commit, a database transaction or a release directory. The loader never sees it.
- The **generation** (§10) is a hash of the configuration and of exactly the bytes that one load read. Equal bytes give an equal generation, so returning to earlier content returns to an earlier generation. Generations are not ordered.
- The **publication order** is the order of `ContentStore` reloads (§10). The latest successful reload becomes `current`, even when its content is older.

A load reads the manifest, schemas, sources and transform files one after another. The loader guarantees bounds, path and name checks, sorted discovery, diagnostics with relative locations, cancellation, and that a failed or cancelled load publishes nothing. It cannot tell whether those reads came from one revision. If a tree changes during a load, the result can be a valid snapshot of a mix that no revision contained, for example old data passed through a new transform. That snapshot is published like any other, and its generation is the exact hash of the mix.

One revision per load is the host's guarantee. The host gives each load a tree that does not change while the load runs:

- an immutable `ContentMemoryFileTree` captured from the live source;
- a tree over a pinned commit or tree of a version-control system;
- a tree that reads inside one database read transaction or snapshot, opened for the duration of the load.

`ContentStore.reload(files:)` takes such a tree for one reload (ADR 0025). The tree supplies every file of that attempt: the manifest if the store uses one, schemas, sources and transform files. A fixed configuration stays fixed. The next `reload()` reads the store's own files again. `ContentLoader(files:)` takes a tree per call when the host manages publication itself.

Capturing is outside the store, so its order is the host's responsibility. The store orders reloads by their admission. If two captures overlap, the older one can reach the store last, and its older content is then published last. A host that captures asynchronously does one of two things:

- it runs capture and reload as one unit and starts the next unit only after the previous one has ended (`CatalogHost` in `Examples/CoreOnly`);
- it numbers each attempt before the first suspension and checks the number when it activates the result (`PublicationStore` in `Examples/Publication`).

Making the host an actor is not enough, because another call can enter an actor method while it awaits.

If one publication combines two sources that change on their own, such as a file export and a database, each capture can be consistent and the pair still wrong. References do not show it when both revisions use the same IDs. The host then has to name the revisions that belong together and compare them with what it captured before it reloads. Swift Content Engine does this for several sources (ADR 0030); `PublishEditions` in `Examples/Reader` compares one export with its announcement.

A directory on disk (`root:`) is read in place: it is one revision only while nothing writes to it during a load. Hosts that update a directory should update a copy and switch to it, or capture a tree first.

### Error handling

- Phases 3–8 **collect** errors instead of stopping at the first one, up to `limits.maxErrors` (default 100).
- If any error was collected, loading throws a single `ContentLoadFailure` containing all of them in deterministic order: configuration errors first, then by collection (configuration order), file (UTF-8 path order), line and item index.
- References of entries that passed their own checks are verified even when other entries of the same collection failed, as long as the target collection loaded completely. One run therefore shows reference problems next to schema or decode problems.
- **No partial snapshot is ever returned.**
- Cancellation is checked between files and every 1,024 entries. A cancelled load throws `CancellationError` and returns nothing. It is never reported as a content error.

---

## 5. Values and entries

```swift
public struct ContentEntry: Sendable {
    public let collection: String
    public let id: String?              // nil only when the collection declares no ID strategy
    public let data: JSON               // exact, schema-validated
    public let body: ContentBody?       // Markdown collections only
    public let location: ContentLocation
}

public struct ContentBody: Sendable {
    public let markdown: String         // exact source text after the frontmatter
    public let html: String             // rendered by Swift-GFM with the configured options
}

public struct ContentLocation: Sendable, Hashable {
    public let file: String             // relative to the content root
    public let line: Int?               // 1-based, where the format can provide it
    public let index: Int?              // item index inside a multi-record file (CSV row, JSON array element)
}
```

### Rules

- A records collection preserves order:
  - Files in discovery order.
  - Inside a file, the order of the items it contains.
  - The order is never re-sorted implicitly. Use a view to sort.
- Lookups distinguish three outcomes:
  - `entry.value(at: "/subtitle")` returns Swift-JSON's `JSONPresence`: `.absent`, `.null` or `.value(JSON)`.
  - A key or array index that does not exist is `.absent`.
  - Traversing *through* a scalar or `null` throws `wrongKind`; it is never reported as missing.
  - Array indices must be canonical decimal (`0`, `12`, not `01` or `-`), otherwise `invalidPointer`.
- `entry.decode(T.self, coding:)` decodes `data` into a `Decodable` model with Swift-JSON's value decoder (exact integers, no defaults). A failure is a `modelDecoding` error with the entry's collection, location and the instance pointer the decoder reports; cancellation stays `CancellationError`.
- The `ContentEntry` projection is the only place where this package adds fields: `id`, `body` and `location`.
  - The author's `data` is never modified.
  - The one exception is collection defaults, which are explicit configuration.

---

## 6. Formats

Each format implements one internal protocol:

```swift
public protocol ContentFormat: Sendable {
    /// Stable identity included in the snapshot generation; change it when decoding behavior changes.
    var identity: String { get }
    /// Decodes one file into zero or more items. Must respect `context.limits` and report positions where possible.
    /// Throws `ContentError` (`decode` or `limitExceeded`).
    func decode(_ bytes: [UInt8], context: ContentFormatContext) throws -> [ContentDecodedItem]
}
```

A parser package is wrapped by a thin adapter in its own target. The core target does not depend on YAML, TOML, CSV or Markdown.

| Format | Parser package | One file yields |
|---|---|---|
| JSON | Swift-JSON | **Records:** one object per file, or the elements of a top-level array of objects (`layout: .array`). **Document:** the root value. |
| Markdown with frontmatter | Swift-GFM; Swift-YAML for frontmatter | One record. Frontmatter is the data and the rest is the body. A file without frontmatter has data `{}`. |
| YAML | Swift-YAML 0.1 | **Records:** every document of a `---` stream is one record (`layout: perFile`), or the elements of a top-level sequence (`layout: array`). **Document:** exactly one YAML document. |
| TOML | Swift-TOML 0.1 | Records: one table per file, or an array of tables named by `arrayKey`. Document: the root table. |
| CSV | Swift-CSV 0.1 | One record per row. Records mode only (a document collection is a `configuration` error). |

### Mapping rules into exact JSON

The new parser packages must satisfy these rules.

**All formats**
- Duplicate keys are an error.
- Non-finite numbers are an error.
- Key order is source order.

**YAML** (implemented by Swift-YAML 0.1, which passes the YAML Test Suite for everything JSON can represent)
- `ContentLimits.maxFileBytes` and `maxDepth` map to Swift-YAML's input and depth limits; Swift-YAML's limit errors become `limitExceeded`, all other YAML errors `decode` with file and line.
- Manifest: `"yaml"` or `{ "yaml": { "layout": "array" } }`, after `ContentFormatRegistry.registeringYAML()`. Frontmatter: `.markdown(frontmatter: .yaml)`, or `registeringMarkdown(frontmatter: ["yaml": .yaml])` for manifests.
- Uses the YAML 1.2 core schema.
- Mapping keys must be strings.
- Anchors and aliases are expanded, subject to a limit on expansion size.
- Custom tags are an error.
- Timestamps, and anything else that is not a core-schema scalar, stay **strings** with their exact source text.
- Numbers keep their exact decimal text.

**TOML (1.0)** (Swift-TOML 0.1, which passes all 679 TOML 1.0 cases of toml-test)
- Manifest: `"toml"` or `{ "toml": { "arrayKey": "products" } }`, after `ContentFormatRegistry.registeringTOML()`.
- Integers and floats are exact JSON numbers. `inf` and `nan` are an error.
- Date-time values become strings with their exact source text.
- Tables keep source order.

**CSV (RFC 4180)** (Swift-CSV 0.1)
- The header row is required; duplicate or empty header names and rows with a different field count are `decode` errors.
- `typing: .schema` reads `properties.<column>.type` at the root of the collection's schema (formats receive the authored schema document in `ContentFormatContext.schema`). `$ref` and nested schemas are not followed. A type list with one entry counts; with more entries the cell stays a string.
- Conversion uses the strict JSON number grammar (no `+`, no separators). The first cell of a file that does not convert is a `decode` error naming the column; the rest of that file is not reported until it is fixed.
- Manifest: `{ "csv": { "delimiter": "semicolon", "emptyCell": "null", "typing": "schema" } }` (delimiters `comma`, `semicolon`, `tab`, `pipe`), after `ContentFormatRegistry.registeringCSV()`.
- Header row required by default. Cells are UTF-8 strings.
- `emptyCell` decides what an empty cell becomes: `missing` (the default, which omits the key), `null` or `emptyString`.
- `typing: .schema` converts a cell to an integer, number or boolean only when that property's schema has exactly one such `type`. A failed conversion is an error. It never falls back to keeping the string.
- **Tab-separated values** are this format with `delimiter: .tab` (manifest `{ "csv": { "delimiter": "tab" } }`). There is no separate TSV format, alias or parser, and the format identity names the delimiter (`csv-v1/tab/…`). The dialect is Swift-CSV's RFC 4180 dialect with U+0009 as the separator: a field that contains a tab, a quote or a line break must be quoted, `""` is a quote inside quotes, LF and CRLF both end a record, a line break inside quotes is kept byte for byte, nothing is trimmed, and there are no backslash escapes (`\t` is two characters). A quoted empty field and an unquoted empty field are both empty cells.

**Markdown**
- Frontmatter starts with a `---` line at the very start of the file (after an optional UTF-8 BOM) and ends at the next `---` or `...` line. Trailing spaces and CRLF line endings are allowed on fence lines. An unclosed fence is a `decode` error.
- The frontmatter text goes to a `ContentFrontmatterDecoder`. That protocol lives in the core, so the YAML target can provide `.yaml` without depending on Markdown. Empty frontmatter, or a file without frontmatter, has data `{}`; `requireFrontmatter` makes a missing block a `decode` error.
- The body keeps its exact source text (`ContentBody.markdown`) and is rendered by Swift-GFM with GFM extensions (`ContentBody.html`).
- Raw HTML in Markdown is **filtered by default**. `allowRawHTML` turns it on explicitly. Neither mode is a full HTML sanitizer.
- Manifest: `{ "markdown": { "frontmatter": "yaml", "rawHTML": false, "requireFrontmatter": false } }`. The host registers frontmatter decoders by name with `ContentFormatRegistry.registeringMarkdown(frontmatter:)`.

---

## 7. Identity

| Strategy | ID value |
|---|---|
| `.none` | No ID. References to this collection are not allowed. Entries are addressed by position only. |
| `.fileStem` | File name without extension, for example `hello-world`. |
| `.relativePathWithoutExtension` | Relative path inside the source directory without extension, for example `2026/hello-world`. |
| `.field("/slug")` | The value at a JSON Pointer. A non-empty string is used as is. A JSON number whose value is integral and within the 64-bit signed range becomes its canonical decimal text: `7`, `7.0`, `7e0` and `70e-1` all become `7`, and `-0` becomes `0`. |

### Rules

- IDs are exact UTF-8 strings, compared byte for byte in duplicate checks, snapshot and materialized indexes, references, and ordinary Liquid lookups. There is no case folding, trimming or Unicode normalization; canonically equivalent but byte-distinct IDs remain distinct. Strings are never reinterpreted as numbers: `"007"` and `"7"` are different IDs.
- Integer IDs use their decimal string representation and therefore collide with the identical string ID (`7`, `7.0` and `"7"` are the same ID).
- A missing or `null` ID field is `missingID`. Every other value outside the domain is `invalidID`: the empty string, a fractional number, an integer outside the 64-bit range, a boolean, an array or an object. Both errors name the collection, the entry location and the ID pointer.
- Per entry, the loader applies `defaults`, checks that a record is an object, then determines the ID, then validates the schema. An entry whose ID is rejected is not schema-validated in that load. An accepted ID can still be rejected by the schema, for example an integer where the schema requires a string. Duplicate IDs are checked among entries that passed both steps.
- Lookups (`ContentRecords[id:]`, `ContentSnapshot.entry(_:id:)`) take the projected text. The entry's data keeps the authored value and spelling.
- Other portfolio identities are related but not the same domain. Swift-JSON's `JSONInspection` store gives each collection a typed ID kind, so `7` and `"7"` never meet, and integer IDs are compared by mathematical value without a 64-bit bound. Swift-KV's `KVKey` compares UTF-8 bytes like Content IDs, but rejects U+0000 and keys longer than its byte limit, both of which Content accepts. Sharing an index with either needs an explicit mapping.
- A duplicate ID within a collection is an error that names both locations.
- Document collections have no ID. They are addressed by collection name.

---

## 8. Schemas and defaults

- Every collection names exactly one JSON Schema file using **Draft 2020-12**.
  - Swift-JSON's `JSONSchemaCompiler` compiles it once per load.
  - Swift-JSON's `JSONSchemaValidator` validates each entry.
  - Schema-cache paths use exact UTF-8 identity: canonically equivalent but byte-distinct paths never share a validator or annotation catalogue.
- `$ref` may point inside the same file. It may also point to another schema file listed under `schemas` in the configuration; those files are registered offline. Remote references are an error.
- Validation errors are reported with the entry location, the instance JSON Pointer, the schema keyword location and a message. Annotations never change data.
- **`format`:** by default the `format` keyword is an annotation only (Draft 2020-12 format-annotation vocabulary). `ContentConfiguration.formatAssertion = true` (manifest `"formatAssertion": true`) asserts the formats Swift-JSON knows (for example `date`, `date-time`, `email`, `uri`, `uuid`); a mismatch is a `schemaViolation` at the instance pointer. Unknown formats stay annotations. The setting applies to every collection and materialization schema of the load. `true` adds the tagged field `schema.formatAssertion` to the generation configuration; `false` adds nothing, so existing generations are unchanged.
- Each successful snapshot retains a compact per-collection catalogue of direct
  authored `properties` annotations from the schema used for validation. Only
  string `title`, string `description` and boolean `deprecated` are retained;
  absent annotations stay absent, including distinct empty strings and `false`.
  Malformed values are `invalidSchema` errors, never coerced. Swift-JSON's
  standard vocabulary rejects these types during compilation; the catalogue
  also checks them directly. Exact `JSONKey` identity is preserved.
- The catalogue is authored metadata, not an effective schema: it does not follow
  references, compositions, conditionals, nested properties or array items, and
  does not infer type, requiredness or nullability. Validators are not retained
  by the snapshot solely for this catalogue.
- **Defaults:** a records collection may declare `defaults`, a JSON object. Defaulted keys are appended after the author's keys, in the order of `defaults`.
  - A default is applied **only where a key is missing**. A key that is present, including one set to `null`, is never overwritten.
  - Merging is shallow. It is applied before validation.
  - Schema `default` keywords are **not** applied automatically.

---

## 9. References and views

### 9.1 References

- `references` maps a JSON Pointer pattern to a target collection. The target must be a records collection with an ID strategy. A reference value is projected to ID text exactly as in §7: a non-empty string as is, or an integral number in the 64-bit range as canonical decimal text, so `7`, `7.0` and `"7"` all refer to the ID `7`. Any other value is `invalidReference`; projected text without a target entry is `danglingReference`. Materialization reference bindings (§9.3) use the same projection.
  - A trailing `/*` means each element of an array.
  - Patterns may use `*` only as a whole segment.
  - Duplicate declarations and selection compare parsed pointer segments with exact JSON-key identity; canonically equivalent but byte-distinct property names are distinct.
- At load time:
  - Every matched value must be a string or an integer and must identify an existing entry in the target collection.
  - A missing field is allowed. Whether it is required is the schema's job.
  - `null` is an error unless the pattern is declared `nullable`.
- A dangling reference is a load error that names the source entry, the pointer and the missing ID.
- The snapshot exposes `snapshot.resolve(entry, at: "/author") -> ContentEntry?` (nil when the field is missing or a nullable `null`) and `snapshot.resolveAll(entry, at: "/tags/*") -> [ContentEntry]`. Resolving a pointer that no declared reference covers throws `invalidPointer`.
- Reference errors are reported in entry order (file, then position), then by declared reference.
- Ordinary validation streams matches in document order with finite load-wide traversal-work and occurrence limits; it does not first allocate a complete match list. `resolveAll` uses the same limits independently for each call. Cancellation propagates as `CancellationError`. Its error type is now untyped `throws`, a pre-1.0 source migration for callers that required `throws(ContentError)` specifically.

### 9.2 Views

A view is declared over one records collection.

| Operation | Behavior |
|---|---|
| `filter` | `equals(pointer, value)`, `notEquals`, `oneOf(pointer, values)`, `exists(pointer)`, `missing(pointer)`, combined with `all`/`any`/`not`. `ifMissing: .include/.exclude` must be stated for comparisons. Value comparison is exact JSON equality; `null` is a value. `exists` is true for `null`. |
| `sort` | A list of `(pointer, ascending/descending)`. Numbers compare numerically and exactly. Strings compare by Unicode scalar values. Booleans sort `false` before `true`. If the kinds differ between entries, or a value is `null`, an array or an object, loading fails with `viewEvaluation`. Missing values sort last, unless `missing: .first` is set; placement does not depend on the order. Ties keep collection order, so the sort is stable. |
| `limit` / `offset` | Applied after the sort. |
| `groupBy` | A pointer to a scalar, or with `/*` to an array of scalars. Produces an ordered list of `(key, entries)`; an entry joins each group once. Entries without the value join no group; a `null` key fails. Groups are ordered by first appearance, or by key if `groupOrder: .key`. Grouping applies after `offset` and `limit`. |

Views are evaluated at load time, so a broken view fails the load and never fails a render. A view holds references to entries; it does not copy them. Arbitrary queries remain available to Swift code through ordinary collection APIs on the snapshot.

---

### 9.3 Native single-collection materialization

Swift configuration may declare `ContentMaterializationDefinition` values with a unique output
name, one base records collection, authored transform source, an authored output schema path,
and explicit finite `JSONTransformLimits` for each invocation. Compilation has its own finite
limits. For example:

```swift
let articles = ContentMaterializationDefinition(
    "articles", from: "posts", transform: #"{headline: .title, author: $author.name}"#,
    schema: "schemas/article.schema.json",
    bindings: [.reference("author", at: "/author")], executionLimits: .init()
)
let configuration = ContentConfiguration(collections: baseCollections, materializations: [articles])
```

A binding names an ASCII transform variable and selects exactly one reference declared on
its base source collection, by exact parsed pointer segments. The source declaration alone
selects the target collection and controls explicit-null acceptance. Concrete pointers and
one terminal `/*` are supported; nested or nonterminal wildcards and selections based only on
an overlapping pattern are rejected. Variable names are unique within a definition. A missing
field fails by default; `ifMissing: .null` explicitly supplies JSON null. A nullable scalar
reference preserves explicit null. A wildcard binds an array of target objects in source order,
retaining duplicates and permitted null elements; an empty array stays empty, while a missing
array follows the missing policy. A null or wrong-kind array container remains an error.
Target values are the exact validated entry data, without entry wrappers, metadata or recursive
expansion. Resolution uses this load's base indexes; base references still target base
collections only.

The version 1 manifest may specify a root-relative transform file. Swift callers may use the
existing `transform: String` inline initializer or explicitly pass `transform: .file(path)`.
The public `transform` property is now `ContentTransformSource` (`.inline` or `.file`), a pre-1.0
source API migration; file-backed values never pretend to contain inline source. External input
providers, derived-to-derived inputs, recursive derivation and arbitrary collection access remain
outside this slice.

A transform file is admitted during loading, not manifest decoding. Absolute paths, `..`, NUL,
invalid paths and symlink escapes are rejected. The resolved path is compared to the root by exact
UTF-8 components. The file is opened nonblocking, checked as a regular file, read with a finite
allowance, strictly decoded as UTF-8 without trimming or BOM removal, and checked for cancellation.
Compilation diagnostics identify the relative file and byte offset when available. A file path is
read once per load and cached by its normalized relative path; aliases are separate physical reads.
Each declaration still charges its own source bytes against `maxSourceBytes`. Physical reads count
toward `maxFileBytes`, `maxTotalBytes` and `maxFiles`. The exact admitted bytes go to both the
compiler and generation hash. This is a trusted-local-filesystem model: containment checks and open
are not atomic against adversarial concurrent filesystem mutation; broader hardening is CC05.

After the entire base passes schema, identity and reference checks, the loader compiles each
transform once per load using the released Swift-JSON `JSONTransform` product and exactly its
declared variable names. It runs the plan with exact native `JSON` input and resolved bindings
on each record in source order. Each invocation must yield exactly one object
and then EOF: zero results, a second result, a scalar, array or null, and terminal failure after
the first result all fail the load. No intermediate serialization or numeric coercion is used.
Each generated entry keeps its source entry's optional ID, location and Markdown body; its
collection and data are the new name and transformed object. The base remains unchanged.
Every result is validated against the authored output schema. Direct authored property
annotations come only from that output schema, including when the source is empty. Views,
snapshot lookups, exports and the resident adapter use the existing interfaces. Any failure
prevents publication; a failed reload retains the prior snapshot and its annotations.

A diagnostic for one prepared record has the collection name of the materialization and the file
and line of its source entry. Its JSON Pointer and schema location refer to the output. Its message
ends with the source collection and, if there is one, the source entry's ID: `(prepared from 'posts'
entry 'hello')`. The input field is not named, because a transform can compute an output field from
several. Transform source and instance values are never included.

The generation includes definitions in declaration order, the exact source, output schema
input and finite policies using length-delimited deterministic fields. File-backed definitions
also include their source kind, relative path and admitted bytes. Binding names, exact
patterns, missing policies, declaration order, selected targets, nullability and binding limits
are included when bindings are present. The materialization-specific fields remain absent when
no materializations are declared, and binding-specific fields remain absent without bindings.
The configuration.v2 migration in §10 changes complete generation digests uniformly. Referenced base input changes
also change the generation through normal input hashing. Source and schema files are not
accessed while consuming a completed snapshot.

## 10. Snapshot and store

```swift
public struct ContentPropertyAnnotations: Sendable {
    public let title: String?
    public let description: String?
    public let deprecated: Bool?
}

public final class ContentSnapshot: Sendable {
    public let generation: ContentGeneration          // SHA-256 over configuration + every input file's path and bytes
    public let loadedAt: Date                         // informational only; not part of identity
    public func records(_ collection: String) throws(ContentError) -> ContentRecords      // ordered, RandomAccessCollection
    public func document(_ collection: String) throws(ContentError) -> ContentEntry
    public func entry(_ collection: String, id: String) throws(ContentError) -> ContentEntry?
    public func annotations(in collection: String) throws(ContentError) -> [JSONKey: ContentPropertyAnnotations]
    public func view(_ name: String) throws(ContentError) -> ContentView
    public func resolve(_ entry: ContentEntry, at pointer: String) throws(ContentError) -> ContentEntry?
    public func resolveAll(_ entry: ContentEntry, at pattern: String) throws -> [ContentEntry]  // may throw CancellationError
}

public actor ContentStore {
    public init(root: URL, configuration: ContentConfiguration)
    public init(root: URL, manifest: String = "content.json", formats: ContentFormatRegistry = .standard)
    public var current: ContentSnapshot? { get }
    /// Returns this reload's candidate, publishing it unless a later-started reload already published.
    /// Failure or cancellation before publication leaves the current snapshot unchanged.
    public func reload() async throws -> ContentSnapshot
    /// The same with every file of this one attempt read from `files` (§4.1).
    public func reload(files: some ContentFileTree) async throws -> ContentSnapshot
    /// The current snapshot (if any), then every later publication. Slow consumers see only the newest.
    public func snapshots() -> AsyncStream<ContentSnapshot>
}
```

- **Throws policy.** Synchronous lookups that cannot be cancelled and only fail with a content diagnostic use
  typed `throws(ContentError)`. Everything that can observe cancellation (`load`, `reload`, `resolveAll`,
  manifest decoding) or runs host-supplied code (formats, format factories, transforms) uses untyped `throws`,
  because it may also throw `CancellationError` or the host's own errors.
- Loading does synchronous file I/O and CPU-bound work and never runs on the caller's actor. A host that must
  keep the cooperative pool free runs `load()` or `reload()` under `withTaskExecutorPreference(_:operation:)`
  with its own executor; loading honours that preference.
- `snapshots()` delivers publications in order and never delivers a failed or unpublished candidate. Each call
  creates an independent stream; it ends when the consumer cancels or drops it.

- Readers hold a `ContentSnapshot` reference for as long as they need it. A render that started on generation A finishes on generation A.
- Annotations are captured from the schema used for that successful generation,
  once per shared schema during the load. A retained snapshot keeps its own
  catalogue after files change or disappear; failed reloads do not publish one.
- Overlapping reloads are allowed. A later successful publication cannot be replaced by an earlier reload
  finishing afterwards. A later failure or cancellation does not suppress an earlier successful reload.
  A reload is started when the store actor admits it and assigns its ticket; `reload()` and `reload(files:)` share
  one sequence of tickets. Each successful call
  returns its own candidate even when a newer candidate is current.
- The store checks cancellation after asynchronous preparation and immediately before publication;
  observed cancellation throws `CancellationError` and does not publish. The actor's assignment to
  `current` is the publication point, with no suspension between the final check and assignment.
  Cancellation after publication does not roll back a committed snapshot. Reload ticket exhaustion
  fails with a `ContentLoadFailure` containing `limitExceeded`; ticket arithmetic never wraps.
  This core snapshot contract is separate from the reference host's resident-generation admission.
- Unknown collection or view names throw `ContentError.unknownCollection` or `.unknownView`.
- The generation ID is stable across machines for identical inputs.
- Generation configuration uses the `configuration.v2` domain. Every field is encoded as its
  UTF-8 tag, a NUL byte, the decimal byte length, another NUL, and the exact payload. Counts and
  nonnegative integers are eight-byte big-endian values; booleans and optional-presence markers
  are one byte. Collections, sources, references, views, filters and sort keys carry explicit
  case tags, counts and declaration order. Strings retain exact UTF-8. Filter trees are traversed
  iteratively. JSON defaults and filter values use Swift-JSON's insertion-order, preserved-number
  writer with the finite offline profile (a number built in Swift, such as `JSONNumber(integer: 40)`, is
  written as Swift-JSON 2 spells it, `40`, the same as the parsed token; ADR 0024); serialization failure rejects the load as `limitExceeded`
  and cancellation remains cancellation. Configuration encoding has a checked aggregate logical
  work ceiling equal to the offline JSON profile's work limit. These bounds are not RSS or elapsed-time
  guarantees. `maxErrors` is diagnostic-only; the other core limits participate by resolved value.
  The domain is followed by the thirteen limits in `ContentLimits` declaration order, then the
  collection count and each collection's name, mode, format, schema, ID case and optional pointer,
  source count and typed sources, optional defaults, and ordered references. The view count follows;
  each view encodes its name, source, optional filter tree, ordered sort keys, offset, optional limit,
  optional group pattern and group order. A filter node carries its case, pointer, values and missing
  policy as applicable; `all` and `any` include child counts. Subsequent materialization, binding
  and admitted-file fields retain their existing tagged framing and ordering.
- This v2 domain intentionally changes all generation digests from the earlier unversioned encoding,
  including configurations without views or materializations. The representation remains 64 lowercase
  hexadecimal characters. Consumers persisting a generation as a cache key must invalidate or
  recompute old entries; an old digest must not be relabeled as v2. Historical witnesses remain valid
  for their original encoding. Explicit and omitted equivalent defaults still yield the same generation.
- File watching is the host's job. The Vapor example shows a development-mode watcher that calls `reload()`.

---

## 11. Limits

```swift
public struct ContentLimits: Sendable {
    public var maxFileBytes = 8 << 20          // 8 MiB per file
    public var maxTotalBytes = 256 << 20       // 256 MiB per load
    public var maxFiles = 50_000
    public var maxEntries = 200_000
    public var maxDepth = 128                  // JSON nesting depth, also enforced by the parsers
    public var maxErrors = 100
    public var maxVisitedEntries = 200_000     // all directory entries inspected per load
    public var maxVisitedDirectories = 50_000 // directories opened per load
    public var maxTraversalDepth = 128         // source directory is depth zero
    public var maxGlobMatchWork = 10_000_000   // aggregate matching work per load
    public var maxReferenceWork = 10_000_000   // ordinary reference traversal frames per load
    public var maxReferenceOccurrences = 1_000_000 // matches and wrong-kind outcomes per load
    public var maxViewWork = 10_000_000         // aggregate view preparation steps per load
    public var maxGroupMemberships = 1_000_000 // retained deduplicated memberships per load
    public static let `default` = ContentLimits()
}
```

The manifest is admitted before its own limits are known. It has an independent 8 MiB
bootstrap limit, including for caller-supplied manifest bytes, and is excluded from the subsequent load's byte and file counts. Schema,
content and transformation files are opened nonblocking, checked as regular files on the
opened descriptor and read in bounded chunks with cancellation checks. Inline content
also counts against the per-file and aggregate limits. A schema or transform path is read
once per load; cached transform bytes still count once per definition against the logical
materialization source limit. Counters use checked arithmetic. The new discovery limits may
also be supplied as keys in the manifest `limits` object. Their resolved values participate in
generation identity; omitted and explicitly equivalent defaults are identical.

Glob matching uses iterative dynamic programming over path components and, within a component,
Swift `Character` values. A segment performs at most a row of comparisons for each pattern
character; path matching performs a row for each pattern component and may invoke segment
matching at reachable states. Input scanning and matching steps count toward the load-wide
`maxGlobMatchWork` ceiling across all directory sources. It is a logical work bound, not a
wall-clock guarantee; the cost of a `Character` comparison may depend on its Unicode content.
Matching checks cancellation within this work. Directory descent uses an explicit work list,
so increasing the configured traversal depth does not grow the call stack. Nondefault glob
work limits participate in generation identity; omitted and explicitly equivalent defaults are identical.

Ordinary reference validation counts each visited value or array cursor as one traversal frame;
each value, explicit null or wrong-kind result counts as an occurrence. Missing paths count
traversal work but no occurrence. These counts are independent of materialization binding
limits. `resolveAll` starts fresh counts for each call and uses the snapshot's configured
reference limits. Reference limits participate in generation identity; omitted and explicitly
equivalent defaults are identical. Limits are logical bounds rather than RSS guarantees.

View preparation charges selection, filter steps, sort-key evaluation and scalar text bytes, merge-sort work,
individual sort-key comparisons, grouping decisions and retained slice slots against `maxViewWork`. Group membership is
charged after per-entry deduplication and before retention against `maxGroupMemberships`.
Grouping uses the reference traversal limits with independent aggregate phase counts.
Sorting is stable and checks cancellation during merge work. Nondefault view limits affect
generation identity; omitted and explicitly equivalent defaults are identical. These are logical counts,
not exact CPU-time or RSS limits.

Paths are confined using exact UTF-8 path-component comparisons after symlink resolution.
This assumes a trusted local filesystem that is not adversarially modified during loading:
checking a path and opening it are not atomic. Descriptor-relative `openat` traversal could
provide a stronger boundary but requires a separate cross-platform design for directory and
symlink handling. These limits bound admitted bytes and discovery counts, not process RSS or
all parser allocations. Regular-file and directory operations can still block in the operating
system or filesystem; cancellation is checked at admission boundaries and during matching and
chunked reads, not promised to interrupt arbitrary blocked filesystem calls.

Materializations additionally have finite load-wide ceilings for definition count, aggregate
transform-source UTF-8 bytes, input and output record counts, native transform compilation and
execution work, and conservative retained output logical bytes. Per-definition native
compilation and per-invocation limits also apply. Generated records count toward `maxEntries`.
Successful native `JSONOperationReport` statistics provide transform-owned work; a native JSON
admission independently measures each retained output, with its per-output peak summed as a
conservative logical weight. Schema validation, input loading, caller-owned work and retained
Markdown bodies are not charged as transform work or generated JSON retention. These logical
weights do not bound process RSS or allocator overhead. Checked arithmetic fails closed.
Cancellation remains `CancellationError`; native resource failures map to `limitExceeded`.

The manifest `materializationLimits` keys and defaults match the Swift policy:

| Key | Default |
|---|---:|
| `maxDefinitions` | 64 |
| `maxSourceBytes` | 1,048,576 |
| `maxInputRecords`, `maxOutputRecords` | 200,000 each |
| `maxWorkUnits` | 256,000,000 |
| `maxRetainedOutputBytes` | 268,435,456 |
| `maxBindingsPerDefinition` | 64 |
| `maxBindingDeclarationBytes` | 1,048,576 |
| `maxReferenceItemsPerEntry` | 10,000 |
| `maxReferenceItems` | 1,000,000 |

Caller-owned binding preparation also has finite defaults: 64 bindings per definition,
1 MiB aggregate declaration bytes (UTF-8 names and patterns plus a policy byte per binding),
10,000 reference-item occurrences per input entry, and 1,000,000 occurrences per load.
Null elements and repeated IDs count as occurrences; missing fields and empty arrays count
zero. Capacity is checked before a result array is allocated, and cancellation is checked at
least every 1,024 elements. The native invocation separately admits all supplied binding values
under its existing limits. These ceilings bound this preparation's counts, not RSS, prior base
validation or every caller-owned operation.

Exceeding a limit is an error with the code `limitExceeded` that names the limit and the location. These are logical limits, not hard memory guarantees.

---

## 12. Errors

```swift
public struct ContentError: Error, Sendable, Hashable {
    public let code: Code
    public let collection: String?
    public let location: ContentLocation?
    public let pointer: String?        // instance JSON Pointer
    public let schemaLocation: String? // schema keyword location, for schema violations
    public let message: String         // human-readable, stable wording
}
public struct ContentLoadFailure: Error, Sendable { public let errors: [ContentError]; public let truncated: Bool }
```

| Code | Meaning |
|---|---|
| `configuration` | Invalid configuration: names, duplicates, strategies, empty sources, limits below 1 |
| `fileNotFound` | Missing root, file or directory, or a required source matched no files |
| `pathOutsideRoot` | Absolute path, `..`, or a symlink resolving outside the root |
| `readFailed` | The file exists but cannot be read |
| `decode` | The bytes are invalid for the format, including duplicate keys |
| `invalidSchema` | The schema file is not JSON or not a valid Draft 2020-12 schema |
| `schemaViolation` | An entry fails its schema; one error per failing leaf keyword |
| `recordNotObject` | A records item is not an object |
| `documentCardinality` | A document collection did not yield exactly one item |
| `missingID` | The ID field is missing or `null` |
| `invalidID` | The ID is an empty string, a non-integer, out of 64-bit range or the wrong kind |
| `duplicateID` | The ID is already used; the message names the first location |
| `limitExceeded` | A content, materialization or native resource bound was exceeded |
| `materialization` | A transform failed or did not yield exactly one object |
| `unknownCollection` | Snapshot lookup of a missing name or the wrong mode |
| `invalidPointer` | A malformed JSON Pointer, or a non-canonical array index |
| `wrongKind` | A lookup traversed through a scalar or `null` |
| `danglingReference` | A reference names an ID that does not exist in the target collection |
| `invalidReference` | A reference value is not an ID, is `null` where not nullable, or the pattern reaches the wrong container kind |
| `viewEvaluation` | A view cannot be evaluated: unsortable or mixed-kind values, wrong kinds along its pointers |
| `unknownView` | Snapshot lookup of a view that does not exist |
| `modelDecoding` | `entry.decode` could not decode the entry's data into the requested Swift type |

- `ContentError.Code` is an open set (a `RawRepresentable` struct with static constants, not an enum). Minor releases may add codes; existing raw values never change. Code that switches over codes needs a `default` branch.
- Messages never contain absolute paths or environment details. They may quote short value excerpts, up to 80 characters.
- `ContentLoadFailure` has a readable multi-line `description`, suitable for a terminal or a development error page.

---

## 13. Liquid adapter

The adapter is the `ContentCollectionsLiquid` product of this package (ADR 0018). Only that target depends on Swift-Liquid 4.x, and only with the `Liquid` package trait (on by default, ADR 0021); the `ContentCollections` core target never imports Liquid. Usage notes: [Liquid-Adapter.md](Liquid-Adapter.md).

`ContentLiquid.Options` supplies independent `projectionLimits` and `residentProjectionLimits`.
Each temporary build has inclusive logical ceilings for constructed nodes (default 1,000,000),
collection/object slots including ID-index and group occurrences (1,000,000), accounted UTF-8
text bytes (256 MiB), and converted-value depth (128, with 128 the maximum permitted setting).
For every resident environment, depth is measured in the final logical resident value
tree: the `collections` and `views` root values have depth zero, and each object member or array
element increases depth by one. Collection arrays, view arrays, grouped-view objects and entry
objects therefore count, including empty containers. Liquid decorations, descriptors and attached
representations do not add another value-tree level. The nested projection's `data` member does.
Text accounting includes authored member names, strings and numeric spellings, source paths,
IDs, Markdown bodies and policy identity bytes, selected descriptor text and descriptor-selection names; fixed scaffold keys
have a bounded constant size per charged slot. Repeated values in collections, views and groups
are charged for each construction. An entry is constructed once per build: its collection,
its views and its groups share that value, and each further occurrence is charged only its
slot and, in the resident build, the depth its subtree reaches at that position. Resident
preparation also charges its intermediate ordinary projection and decorated value nodes. Each resident call starts fresh counters. Exhaustion
throws `ContentLiquidError` naming the ceiling; cancellation remains `CancellationError`.
These adapter-local limits do not change snapshot identity and do not replace Swift-Liquid's
independent environment-admission limits. They are logical counts, not RSS or time guarantees.

```swift
let liquid = try ContentLiquid(snapshot: snapshot, options: .init(numbers: .lossless))
let context = liquid.context            // LiquidObject: collections, views
let filters = liquid.filters            // content_ref, content_refs
let engine = try liquid.engine()        // a LiquidEngine with those filters (plus your own)
liquid.entry("posts", id: "hello")      // a projected entry, for routes
```

For resident system-value rendering, explicitly prepare an environment and use
Swift-Liquid's closed-system rendering entry point:

```swift
let environment = try liquid.residentEnvironment() // LiquidSystemEnvironment.Limits, `.site` by default
let template = try LiquidTemplate("{{ collections.site.title.$value }}", extensionProfile: .closedSystemV1)
let registry = try LiquidTemplateRegistry([])
let output = try await engine.render(template, environment: environment, registry: registry)
```

The resident environment decorates every present value in the existing projection;
ordinary access and `.$value` use that value. Order, identity, source, null,
missing fields, number policy and reserved-field rules are the same as in the
ordinary context. Admission and rendering limits are Swift-Liquid's own limits;
admission errors and cancellation propagate. Construction is in memory and
rendering does not read the filesystem. The adapter constructs the resident tree
before Liquid admits it, so those admission limits do not cap temporary projection
allocations. Extracting `.$value` removes decorations
from its subtree, and custom filter results are ordinary Liquid values. The default
resident environment prepares no descriptors or representations. The plain context
and rendering API remain available unchanged.

### Resident Markdown representations

The host may explicitly authorize selected collections for reviewed HTML
flow-fragment placement:

```swift
let policy = try ContentLiquid.MarkdownPolicy.trustedLocalAuthors(collections: ["posts"])
let environment = try liquid.residentEnvironment(markdown: policy)
// In a .closedSystemV1 template: {{ article.body.$html }}
```

The policy is a host assertion that the selected local authors and the insertion
site are trusted. It is not inferred from schema validation, file format, body
existence or the Markdown raw-HTML option. Its identity is versioned and bounded;
custom policy identities must have nonempty bytes and the `htmlFlowFragmentV1`
context. Neither this policy nor Swift-GFM is a general HTML sanitizer, and
Liquid does not supply context-sensitive autoescaping.

For an entry with a `ContentBody` in a selected collection, `body` and
`body.$value` are the exact existing Markdown source, and `body.$html` is the
existing prepared HTML, qualified for a reviewed DIV-flow fragment. No Markdown
parsing, HTML regeneration or filesystem access occurs during projection or
rendering. `body.$plain` and `body.$htmlText` remain unrequested and fail through
Swift-Liquid's native unavailable errors. Without `descriptors:` no descriptors are prepared. Entries
without a body have no invented `body` field. Existing `content` remains the
ordinary HTML string, including in the ordinary adapter.

In a selected collection, flat projection reserves `body` even when an entry has
no Markdown body. An authored field of that name is a `ContentLiquidError` with
the collection, location and `/body` pointer. In nested projection authored data
remains at `data.body`, independently of the prepared `body`. Collections not
selected by the policy and the ordinary adapter do not reserve `body`.

### Authored property descriptors

Descriptor preparation is explicitly selected by collection and may be combined
with the Markdown policy:

```swift
let environment = try liquid.residentEnvironment(descriptors: ["posts"], markdown: policy)
// {{ article.title.$descriptor.title | escape }}
// {{ article.body.$html }}
```

The adapter attaches a Swift-Liquid descriptor only to a present top-level
authored data field with at least one retained annotation. This includes explicit
null and fields supplied by collection defaults; it does not invent missing fields.
In flat projection descriptors follow the top-level data fields; in nested
projection they follow the fields under `data`. Synthetic `id`, `source`,
`content` and prepared Markdown `body` never acquire property descriptors.
Collections and ordered or grouped views use their originating entries and their
collection's catalogue, including entries without IDs. An unknown selected
collection throws `ContentError.unknownCollection`.

No descriptor is admitted when no supported annotation was authored. Requesting
one then produces Swift-Liquid's native unavailable error. Descriptor text is
ordinary author text and must be escaped explicitly for HTML; it has no HTML
representation authority. Native per-descriptor limits, aggregate environment
limits and cancellation propagate without truncation or a partial environment.
As above, Liquid admission occurs after temporary tree construction; CC05 covers
that construction boundary. The catalogue describes direct declarations only,
not effective or inferred type, requiredness or nullability.

### Context shape

| Key | Contents |
|---|---|
| `collections.<name>` | An array of entries for records collections. The entry value for document collections. |
| `views.<name>` | An array of entries, or for grouped views an array of `{ key, entries }`. |

Each entry is projected to Liquid as:
- `id`, if the collection has IDs;
- `content`: the HTML body, if any;
- `source`: the relative file path;
- the entry's data fields, at the top level, in source order.

A data field named `id`, `content` or `source` is a projection error. So is a document whose data is not an object. Either is resolved by choosing `.nested` projection in the adapter options, for all collections or per collection; the data then goes under `data`. This is an adapter option because the core knows nothing about Liquid.

### Numbers

Liquid 4.0 uses `Int64` and `Double`, so the adapter needs an explicit policy:
- `.lossless` (the default): Swift-Liquid's `LiquidJSONNumberPolicy.shortestRoundTrip`. An integer that fits `Int64` becomes an `Int64`. A decimal becomes a `Double` if Swift's shortest text for that `Double` denotes the same decimal value (`0.1` does, `0.10000000000000000001` does not). Anything else is a `ContentLiquidError` that names the collection, file and pointer.
- `.string`: numbers that are not losslessly representable are passed as their exact decimal text.

`null` stays `null`; a missing field stays missing.

### Filters

- `{{ post.author | content_ref: "authors" }}` returns the referenced entry from the captured snapshot. `nil` input returns `nil`.
- `{{ post.tags | content_refs: "tags" }}` maps an array of IDs to entries.
- An unknown collection or ID is a `LiquidFilterFailure`; references were already checked at load time.
- Both filters declare the origin of their result for Swift-Liquid's output origins: the entry `collections.authors[i]`, where `i` is its place in that collection, and for `content_refs` one such origin per element. Reads from the result continue that path, so `{{ author.name }}` reports `collections.authors[i].name`. `nil` input has no origin.

Projection is in memory. Rendering does no I/O and never touches another generation. The host is responsible for escaping data fields and reviewing HTML placement.

### Vapor

`Examples/Website` shows a Vapor 4 site using the Blog's declarative content. Each request captures one immutable host generation containing its snapshot, ordinary projection, resident environment, templates and rendering policy. Lookups and rendering use that captured generation. That snapshot is the host's public read model (`Examples/Publication`): a second load of the permitted records and fields only. Which records are public is host policy; the core, the adapter and the CLI neither know nor enforce it. A candidate is published only after content loading and resident admission succeed; a later admitted reload cannot be replaced by an earlier completion. A failed reload keeps the preceding generation only while the host can establish that all of its records are still permitted. Development diagnostics are separate from generation identity and are not sent in production responses.

The `/articles` route and the static rendering witness use the same closed-system template, authored output descriptors and explicitly trusted local-author Markdown policy. Their complete HTML bytes agree. External author links must be absolute HTTP or HTTPS URLs admitted by the reference host; malformed or unsupported URLs are omitted. HTML escaping is separate and neither this URL policy nor Markdown trust is a general sanitizer. The host uses Vapor and Swift-Liquid directly, without the unreleased Swift-Liquid-Vapor adapter.

## 14. CLI

The executable is `swift-content` (target `ContentCLI` holds the logic; ADR 0006 adds swift-argument-parser; both need the `CLI` package trait, on by default, ADR 0021). It reads a `content.json` manifest and knows every format: `json`, `yaml`, `toml`, `csv` and `markdown` with `yaml` frontmatter.

| Command | Behavior |
|---|---|
| `swift-content check [--root DIR] [--config FILE] [--format text\|json]` | Loads and validates everything and reports every problem. |
| `swift-content export [--root DIR] [--config FILE] [--collection NAME \| --view NAME] [-o FILE] [--pretty]` | Writes deterministic JSON of the whole snapshot, one collection or one view. |

- **Exit codes:** `0` success; `1` content errors, missing/unreadable/invalid-UTF-8 transform files, transform runtime or output-schema failures, or an output file that cannot be written; `2` usage, malformed manifests, configuration or transform compilation errors (including a missing root and unknown export selection); `130` interrupted.
- **Streams:** stdout carries only the result. `check --format text` prints a summary on success; errors go to stderr as `path:line: error: message [code; collection …; at /pointer; schema …]` lines, which editors and Xcode turn into links, followed by a `✗ N errors in M files` summary. Paths are shown as `--root` + the root-relative path. `check --format json` writes one report object to stdout in both cases (`{"valid": true, "generation", "collections", "views"}` or `{"valid": false, "errors": […], "truncated"}`).
- **Colors** only on a terminal and only when `NO_COLOR` is unset and `TERM` is not `dumb`.
- **Export shape:** `{"generation", "collections": {name: [entry…] or entry}, "views": {name: [entry…] or [{"key", "entries"}]}}`; each entry is `{"id", "source", "data", "html"}` with `id` and `html` only when present. Numbers retain exact values (computed values may use an equivalent exponent spelling), and keys keep source order. Strings are escaped by Swift-JSON's writer (control characters as `\u00XX`).
- **`--output`** writes a temporary sibling file and renames it over the target, so readers never see a partial file. On any content error nothing is written and an earlier export stays in place.
- **Ctrl-C** cancels the load cooperatively and exits `130`; a second Ctrl-C terminates immediately.
- `--help`, `help <command>` and `--version` print to stdout and exit `0`.

## 15. Package layout

| Product / target | Depends on | Contents |
|---|---|---|
| `ContentCollections` | Swift-JSON (`JSON`, `JSONSchema`, `JSONTransform`) | Configuration, loader, JSON format, schemas, identity, references, views, snapshot, store, errors |
| `ContentCollectionsMarkdown` | ContentCollections, Swift-GFM | Markdown + frontmatter format; the frontmatter decoder is injected |
| `ContentCollectionsYAML` | ContentCollections, Swift-YAML | YAML format and the `.yaml` frontmatter decoder |
| `ContentCollectionsTOML` | ContentCollections, Swift-TOML | TOML format |
| `ContentCollectionsCSV` | ContentCollections, Swift-CSV (`CSV` product only) | CSV format with empty-cell policy and schema-directed typing |
| `swift-content` (executable) | `ContentCLI` (all format targets, swift-argument-parser) | CLI; trait `CLI` |
| `ContentCollectionsLiquid` | ContentCollections, Swift-Liquid | Liquid adapter; trait `Liquid` |

### Platforms and tooling

- Swift tools 6.4, Swift 6 language mode.
- macOS 15+, iOS 18+ and Linux, the same floors as Swift-JSON and the format packages (ADR 0019). Linux is required for Vapor deployment. The package has no C dependencies.
- WASI (`wasm32-unknown-wasip1`), static Linux (Musl) and Android (aarch64, API 28+) are supported (ADR 0023) with every product and trait. `Scripts/cross-platform.sh wasi|musl|android` installs the pinned Swift SDKs and tools. On WASI the file-system root works within the host's preopened directories; Ctrl-C handling in `swift-content` is not available. Tests that need threads, FIFOs, sockets, permissions or symbolic links leaving a preopen are compiled out on WASI.
- CI runs `swift build` and `swift test` on macOS and Linux, every test target under wasmtime for WASI, and builds for Musl and Android (their SDKs ship no Swift Testing runtime, or no device to run on).
- The minimum versions are Swift-JSON 2.0.0, Swift-GFM 1.3.0 and 1.0.0 for Swift-YAML, Swift-TOML and Swift-CSV. The `Liquid` trait adds Swift-Liquid from 4.1.0 (the first release with output origins) and the `CLI` trait adds swift-argument-parser from 1.6.0. Every dependency stays within its major version. Lockfiles record the concrete qualified graph (ADR 0024).
- Swift-Liquid 4.0.2 is the first Swift-Liquid release that admits Swift-JSON 2, so the whole graph resolves one Swift-JSON 2 copy. Parsed number spellings and `JSONSHA256` are unchanged, so manifest-configured generations and exports of authored data are byte-identical to the Swift-JSON 1.14.0 graph. Numbers built in Swift or computed by transforms take Swift-JSON 2's spelling (ADR 0024).

---

## 16. Milestones

Every slice ends with:
- green `swift test` on macOS and Linux;
- a runnable example under `Examples/`;
- a merged PR.

| Slice | Scope | Done when |
|---|---|---|
| **S1** ✓ | New package graph; configuration (Swift); JSON format; schema validation; identity; limits; error collection; snapshot and store | `Examples/Basics` loads a JSON records collection and a document collection, and a broken file produces a precise `ContentLoadFailure` |
| **S2** ✓ | References, defaults, views; `content.json` manifest | The atlas-style blog/authors/tags fixture loads; dangling references and bad sorts fail |
| **S3** ✓ | Liquid adapter package; Vapor example with development reload | A Vapor page renders posts and authors; a broken edit keeps the old snapshot and shows the error |
| **S4** ✓ | Markdown + YAML frontmatter, YAML data files | `Examples/Blog` and `Examples/Website` use Markdown posts with YAML frontmatter and YAML authors |
| **S5** ✓ | TOML and CSV formats on Swift-TOML 0.1 and Swift-CSV 0.1 | Product-catalog (CSV) and site-config (TOML) fixtures load with exact values |
| **S6** ✓ | CLI `check` / `export` | CLI tests for exit codes, stdout/stderr separation and atomic output |
| **CC02.1** ✓ | Resident Liquid value projection | A validated snapshot renders using Swift-Liquid's closed-system profile |
| **CC02.2** ✓ | Resident Markdown representations | Explicitly trusted Markdown bodies render as prepared HTML flow fragments |
| **CC02.3** ✓ | Authored schema descriptors | A small, explicitly authored annotation subset is exposed without schema inference |
| **CC03.1** ✓ | Single-collection native materialization | An authored transform produces schema-validated prepared records for resident Liquid |
| **CC03.2** ✓ | Materialization reference bindings | Exact, bounded declared reference bindings prepare self-contained records |
| **CC03.3** ✓ | Declarative materialization | Version 1 manifests and bounded file-backed transforms produce prepared records |
| **CC04** ✓ | Reference consumer and API qualification | One-generation host, static/live rendering equivalence, API review and distribution recommendation |
| **CC05** | Operational correctness and resource hardening | Qualify the bounds and publication contracts listed below without a new resource framework |
| **CC06** | Distribution, documentation and API freeze | Resolve adapter distribution, document and freeze the 1.x API |
| **RC1** | Release-candidate qualification | Qualify the actual release candidates across supported platforms and consumers |
| **v1.0** | Publication | Publish the approved, qualified 1.0.0 release |

CC05 must review bounded file and manifest admission, filesystem trust and confinement,
base-reference traversal bounds, temporary resident-tree construction, cancellation
immediately before publication, overlapping core reloads, and deterministic generation
identity. The static publisher remains a separate post-v1 package.

Swift-YAML, Swift-TOML and Swift-CSV are developed as separate portfolio packages, in parallel with S1–S3. The mapping rules in §6 are their acceptance criteria.

---

## 17. Later (explicitly not v1)

- Schema inference and freezing
- JSONTransform-based views
- HTTP and SQLite sources in the library. A host can capture them itself (§4.1); Swift Content Engine does so for SQLite
  (ADR 0030)
- A persistent snapshot cache
- Incremental reload
- Image metadata
- XML
- A static publisher package. This is the next package after v1.

Each of these gets a short ADR before work starts.
