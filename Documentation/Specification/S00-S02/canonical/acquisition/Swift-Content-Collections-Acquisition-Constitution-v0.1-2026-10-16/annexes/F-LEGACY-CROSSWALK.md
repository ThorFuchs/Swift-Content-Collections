# Annex F — Legacy Acquisition Source Crosswalk

**Evidence scope:** supplied archives (`DataSource.zip`, `RhoeJSONFormatKit.zip`, `RhoeJSONBinaryCodec.zip`, `RhoeDataKit.zip`), `DataSourceArchitecture.md` and `DataFilters-Reference.md`, as statically inspected in `Swift-Content-Collections-Legacy-Acquisition-Source-Audit-2026-10-16.md`. The archives provide source fragments **without independently verified complete build manifests, dependencies, integration receipts or portability tests**.

The older RhoeLiquid description says `DataLoaderRegistry` selects loaders by filename extension or URL scheme, `DataValue` becomes the unified model, and a `{% data %}` tag may load material from inside templates. The previous filters reference includes `where`, `map`, `group_by`, `sort_by`, `find`, `sum`, `pluck`, `limit`, `offset` and more. These facts describe the **old** product. They are not current behavior or a design requirement for Swift Content Collections.

## F.1 Reuse taxonomy

- **Carry forward:** tested conceptual boundary or clear source-level algorithmic pattern, but independently implemented/qualified with new contracts.
- **Study/test fixture:** use behavior and edge cases to construct adversarial tests; do not reuse implementation until correctness evidence exists.
- **Do not carry forward:** directly contradicts exact JSON, compiler-owned schema authority, source capability or no-render-time-work laws.

| Legacy part | Source-level evidence | Reuse disposition | New constitutional boundary |
|---|---|---|---|
| `DataSource/DataSource.swift` loader registry | Registry selects by scheme/extension; `DataSource` couples fetching, value conversion, schema validation | **Carry forward concept** of typed registry/options only | Split provider / decoder / extractor; ambiguous registration fails |
| `DataSource/DataValue.swift` | Null, Int, Double, String, Date, Data, arrays/maps; absent lookup returns `.null`; permissive `Any` bridging | **Do not carry forward** canonical model | Exact `JSON` + narrow ephemeral format-native tokens; missing ≠ null |
| `DataSource/JSONDataSource.swift` | Foundation JSON serialization and comment/trailing-comma cleanup fallback | **Do not carry forward** parser/fallback | Swift-JSON strict decoder; JSONC explicit opt-in dialect |
| `DataSource/CSVDataSource.swift` | Real row parser, header guesses, implicit empty/null/bool/number/date conversions | **Study/fixtures** for quoting and row edge cases | Strict text preservation; explicit header and normalization policies |
| `DataSource/MarkdownDataSource.swift` | Front matter/body/slug/source location extraction; YAML/TOML front matter ambiguity and wall-clock metadata | **Carry forward decomposition**, not parsers | Separate body/front matter; real decoders; no invented timestamps |
| `DataSource/YAMLDataSource.swift` | Uses Yams for some targets, string fallback/target-dependent branches | **Study** portability/options | Independently qualified YAML profile per platform, no unknown-to-string fallback |
| `DataSource/TOMLDataSource.swift` | Restricted parser; nested table assignment may fail to propagate local copy | **Fixtures only** | Standards-qualified TOML and duplicate/path conflict checks |
| `DataSource/XMLDataSource.swift`, `XMLHelpers.swift` | Shapes XML into JSON-like structures using groupings of attributes/text/children | **Study** representation policies | Explicit namespace/mixed-content extractor and no external entities |
| `DataSource/SQLiteDataSource.swift`, `SQLiteHelpers.swift` | Prefix-based `SELECT` check | **Do not carry forward** read-only check | Read-only connection + prepared statement + callback/extension restrictions |
| `DataSource/GraphQLDataSource.swift` | May construct fallback introspection query | **Do not carry forward** implicit request | Explicit host-authorized GraphQL plan, errors/pagination/snapshot policy |
| `RhoeJSONFormatKit/JSONStructuredParsers.swift` | Restricted YAML and TOML with duplicate overwrite; Foundation XML | **Study/fixtures**, independent qualification | No silent duplicate and no comprehensive conformance claim without corpus |
| `RhoeJSONFormatKit/JSONValue+Format*.swift` | Mostly export serializers, sometimes representational/lossy | **Separate export layer**, not acquisition | Never imply source parser based on an export writer |
| `RhoeJSONBinaryCodec/CBORCodec.swift` / `MessagePackCodec.swift` | Byte reader/writers and explicit depth/trailing checks; noninteger numbers via `Double`, duplicate keys overwritten | **Study** binary format algorithms | Exact numeric policies, duplicate key control, typed unsupported features |
| `RhoeDataKit/DataSourceClient.swift`, `NoSQLClient.swift` | Actor-based connector lifecycle, metadata and CRUD/query protocols | **Carry forward read-only subset** | Provider capability, no CRUD as content loading API |
| `RhoeDataKitSQLite/SQLiteClient.swift` | `PRAGMA table_info` metadata | **Carry forward observational hints** | Central Content Schema compiler owns requiredness and constraint contract |
| `RhoeDataKitCosmosDB/CosmosDBClient.swift`, `RhoeDataKitCouchDB/CouchDBClient.swift` | First-type-observed inference, every encountered field marked required | **Do not carry forward** inference semantics | Deterministic, conservative, full-observation or declared-sampling synthesis |
| `RhoeDataKit/HTTPCompat.swift` | Fully buffers before max-bytes check in one path | **Do not carry forward** resource enforcement | Streaming caps before retention, redirect and SSRF policy |
| `RhoeDataKitDynamoDB/` and `...Redis/` | Some source-level stubs or no-op results | **Not implemented for this purpose** | Unavailable means capability failure, not successful empty input |
| `DataFilters-Reference.md` | Template-time selection, grouping, sum that ignores nonnumeric fields | **No render-time reuse** | General computations go to JSONTransform; content derivation to compiler |

## F.2 Five implementation-pattern candidates worth exploring

1. **Deterministic source registry**: split the old loader selector into three explicit registries with versions, limits and non-overlapping identifiers.
2. **Rich source envelope**: preserve old source URL/filename/body/front matter concepts without adopting `DataValue` or granting I/O during rendering.
3. **Provider observational schema hints**: reuse database metadata structures and line/column diagnostics, but route all schema synthesis to one authority.
4. **Checked binary readers**: the existing codecs illustrate how to reject trailing bytes and constrain recursion; requalify exact number and map semantics.
5. **Adversarial format fixtures**: old implicit-conversion bugs become test cases in Annex E, and each repaired decoder gets a source-specific independent oracle when one exists.

## F.3 What the supplied sources do not establish

The source fragments do **not** establish live HTTP/SQLite/NoSQL interoperability, complete YAML/TOML/XML/CBOR/MessagePack standards conformance, a fully bounded memory model, cross-platform execution, safe SSRF prevention, a working manifest runner, or equivalence to the current Swift-JSON 1.6.0 value semantics. These remain evidence gates. The accompanying docs' use of “active” refers to the historical RhoeLiquid architecture, not to a current new Content Collections release.

## F.4 Preservation and future review

Preserve the six original user-supplied artifacts unchanged as provenance. A later implementation team may build small **independently qualified** ports or algorithms, but MUST maintain original licenses/notices as applicable, establish a separate correctness corpus and never treat this audit as a broad modernization/porting request.
