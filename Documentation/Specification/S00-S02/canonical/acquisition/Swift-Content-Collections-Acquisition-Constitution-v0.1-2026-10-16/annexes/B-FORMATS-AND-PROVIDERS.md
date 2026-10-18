# Annex B — Providers, Decoders, Extractors and Format Profiles

**Status: proposed capabilities and qualification priorities; none of these claims a shipping Swift Content Collections implementation.** The historical code fragments are separate evidence in Annex F.

## B.1 The composition matrix

A source provider is the *where/how to obtain* axis; a format decoder is the *what syntax* axis; an extractor is the *which candidate records* axis.

| Provider / source | Byte or row output | Potential decoder | Potential extractor |
|---|---|---|---|
| Native Swift `JSON` value | already exact JSON | bypass | object, array elements, JSON Pointer |
| Host-owned byte buffer | byte stream | any permitted decoder | appropriate extractor |
| Authorized local file | bytes | JSON, JSONL, CSV, YAML, TOML, Markdown, text | root, rows, documents |
| Authorized directory | sequence of file sessions | per-file explicit decoder | one per file or selected elements |
| HTTPS read-only endpoint | bounded response bytes | JSON, JSONL, CSV, XML, etc. | JSON Pointer, rows, paginated records |
| SQLite snapshot query | typed result rows | bypass byte parser; row-specific exact conversion | rows |
| GraphQL (later) | JSON response + errors/paging | strict JSON | declared `data` path / pages |
| Archive reader (later) | entry byte sessions | format per selected entry | one/many records per entry |
| Database plugin (later) | typed row/event source | source-native extraction | snapshot-aware records |

**Composition rule:** No multiply duplicated implementations such as `HTTPSCSVParser`, `FilesystemCSVParser` or `ZIPCSVParser`. Layer-specific optimizations MAY exist but must preserve shared grammar and admission semantics.

### Provider requirements

Every provider profile advertises *capabilities that have actually been qualified*; an interface registration alone isn't implementation evidence. Capabilities include byte vs record mode, seekable vs streaming, snapshot/revision evidence, fixed or dynamic pagination, host authority scopes, error taxonomy, maximum supported limits and platform scope.

## B.2 Initial provider shortlist

| Profile | First milestone | Host authority | Primary qualification concern |
|---|---|---|---|
| In-memory exact JSON | **Foundation** | Invocation-owned supplied value | Deep exact admission, no hidden I/O |
| In-memory supplied bytes | **Foundation** | Caller-owned bytes and declared format | Streaming quota, encoding, EOF |
| Filesystem single file | **Foundation** | Root or specifically allowed file | Path, symlink, race, size, revision evidence |
| Filesystem directory | **Foundation/early** | Root and traversal policy | Deterministic traversal, collision, ignore/glob policy |
| Host-supplied async rows | **Early** | Trusted host producer | End-of-stream, cancellation, bounded buffers, row identity |
| HTTPS | **Later acquisition wave** | Destination/network policy + secrets | Redirect and DNS/peer policy, streaming caps, pagination |
| SQLite | **Later acquisition wave** | Read-only path/connection + fixed query | Statements/side effects, snapshot transactions, exact numeric types |
| ZIP/archive | **Later** | Authorized input + selected paths | Traversal, decompression bombs, collision and trailing integrity |
| GraphQL / provider APIs | **Later** | Explicit endpoint + request + credentials | Partial errors, paging, schema hints not semantic authority |
| Arbitrary NoSQL ecosystems | **Deferred** | Per-provider grants | Vendor consistency, cursors, quotas, real integration tests |

**Read-only database nuance:** SQLite's `sqlite3_stmt_readonly` tests whether the prepared statement directly modifies database contents, but its own documentation warns that application functions and virtual tables can still cause indirect side effects. A rigorous SQLite provider must also control connection opening mode, extensions/functions, attachment behavior, permitted pragmas and virtual tables, and transaction policy; `SELECT`-prefix sniffing is unacceptable.

## B.3 Format profile contract

Each decoder must publish a structured contract:

```text
formatID / version / dialect
acceptedTextEncodings / BOM policy
inputFraming / documentCount policy
duplicateKeyPolicy / scalar resolution policy
preservation: source spans, ordering, lexical representation
source-native values not representable in JSON
explicitly unsupported syntax/features
quotas: source bytes, nesting, tokens, alias expansion, work, retention
cancellation / completeness guarantees
qualification corpus and platform receipts
```

The application provides a decoder selection; a file extension can be a hint, never the authority. A failed parser does not trigger an undocumented permissive fallback.

## B.4 Strict JSON — Foundation

- Use the public exact Swift-JSON codec. Do not use Foundation `JSONSerialization`, JSON5 repair regexes or a second JSON AST.
- Distinguish a JSON document, a JSON value sequence and a root-array element stream; select framing explicitly.
- Reject duplicate object keys according to native strict JSON semantics, malformed UTF-8 and trailing data.
- Preserve exact numbers and decoded Unicode scalar identity; do not silently convert to `Double` or coalesce distinct scalar spellings.
- Retain optional `JSONDocument` source spans while source evidence is needed; normalized exported JSON values need not retain original byte spans.

## B.5 NDJSON / JSONL — Foundation

- Define one strict profile with per-record complete JSON syntax and deterministic physical-line/newline handling. A separate profile may allow more flexible JSON value streams; do not conflate the two.
- Empty physical lines, whitespace-only lines, CRLF/LF, final unterminated line, multiline JSON values and BOM handling must be specified and tested.
- The parser must still validate a malformed final record even if a downstream transform wanted only the first records.
- Retain per-record physical-line locator and byte-range evidence where available.

## B.6 CSV / TSV — Early

- Select dialect (RFC 4180-style comma, TSV extension, encoding, line breaks, quote/escape behavior) explicitly; do not infer headers from whether the first line *looks numeric*.
- Respect quoted separators, embedded CRLF/newlines, escaped double quote, whitespace and empty trailing fields.
- `"00123"`, `"true"`, `"null"`, `"2026-10-16"`, `"  A  "` and empty `""` remain **strings** after decoding, unless the declared normalization policy changes them.
- Missing column due to short row is **absent**, not JSON null or empty. Extra columns, duplicates in headers and zero-width records have explicit fail/accept policies.
- Preserve header source position, physical and logical row coordinates and exact original field text where policy requires it.
- Formula-looking cell strings are passive content when decoded; spreadsheet export formula-injection policy belongs to export, not decoding.

**Source basis:** [RFC 4180](https://www.rfc-editor.org/rfc/rfc4180) describes the common CSV framing and quoting conventions. Our chosen strict/extension profiles may differ; they must say how.

## B.7 Markdown with optional front matter — Early

- A Markdown source has two independent products: **front matter metadata** (if explicitly recognized) and **authored body**. The body is not automatically parsed into HTML or deemed safe.
- Front matter delimiters `---` (YAML) and `+++` (TOML) select a **real separately qualified decoder**, not a homegrown shared key/value guesser. Absence of front matter is not a parse failure; malformed recognized front matter is.
- File path, file stem, slug candidates, source bytes, line ranges and modification metadata are observations, not authoritative content IDs or publication dates.
- File system time missing → **absent**, never `Date()` or current time as a silent fallback.
- Markdown resource links remain references; remote fetches cannot occur in parsing without a distinct authorized source provider.
- Markdown version/flavor (e.g. CommonMark/GFM extensions), code fence, emphasis and front matter boundary behavior require a pinned profile and test corpus.

## B.8 YAML 1.2 — Qualified later / optional

- Declare exact YAML 1.2.x profile and selected schema/tag resolution. Do not advertise a restricted indentation parser as full YAML.
- Duplicate keys are failures under the published scalar-tag equality policy; mapping keys that cannot be deterministically projected into exact JSON object keys require explicit normalization or refusal.
- Anchors/aliases and multi-document streams require bounded expansion/graph policies; cycles and unsupported tags must fail explicitly.
- Numeric representations not expressible as exact JSON, custom tags and binary data need source-native admission policies. No arbitrary class construction or code execution from tags.
- Preserve scalar original lexeme and type resolution evidence when it affects normalization.

**Source basis:** [YAML 1.2.2](https://yaml.org/spec/1.2/). YAML permits aliases, tags and mapping-key rules beyond JSON, so direct unqualified conversion is not universally lossless.

## B.9 TOML 1.0 — Qualified later / optional

- Duplicate keys, conflicting table definitions, invalid UTF-8, bare words where unsupported, and malformed array-of-tables must fail per TOML profile.
- TOML supports offset datetimes, local datetimes, local dates, local times, and non-finite floating values. **These are not all ordinary JSON scalar values.** Source-native tokens may remain ephemeral until explicit policy converts them.
- A local datetime must not silently acquire a timezone or become an instant; `nan`/`inf` cannot be encoded as strict JSON numbers without a declared alternative policy or refusal.
- Numeric inputs require exact representation policy, including range and lexeme preservation; no `Double` round-trip silent authority.

**Source basis:** [TOML 1.0.0](https://toml.io/en/v1.0.0).

## B.10 Text, XML, HTML, CBOR, MessagePack — Future profiles

- **Plain text**: decode explicitly chosen Unicode encoding and map to a declared body/text field; no automatic identifier or content format from filename.
- **XML/HTML**: choose parser and namespace/mixed-content/entity policy; external DTD/entities and network fetches are forbidden by default; typed node/tree extraction precedes declared JSON mapping. Do not collapse all repeated tags into unpredictable scalar-vs-array shapes.
- **CBOR/MessagePack**: map binary tags/extensions, bytes, duplicate map keys, exact numeric domain, indefinite lengths and unsupported constructs explicitly; no legacy `Double` promotion. Profiles are optional and independently qualified.
- **Archive**: archive reader is a provider/composite source, not a syntax decoder for the contents. It yields confined entry envelopes, applies compressed/uncompressed/ratio limits, and preserves entry-path provenance. Format dispatch for an entry remains explicit.
- **HTML source** is not a qualified HTML output fragment; output trust is decided in the later representation-qualification stage.

## B.11 Operational guardrails by provider

### Filesystem

The host grants canonical roots or exact file handles. The provider must control symlink traversal, TOCTOU races, hard-link and path aliases where relevant, directory loops, file type (regular vs device/FIFO/special), excluded folders/globs and deterministic ordering. A naive `path.hasPrefix(root)` is not a sufficient security check. Directory enumeration collects explicit source observations and cannot silently skip unreadable matching files in a strict build.

### HTTP(S)

Default deny remote acquisition until a host supplies authorized destination policy, credentials and budgets. Apply endpoint checks to **every redirect, retry and actual connection**; address DNS rebinding/TOCTOU via the chosen client transport or reject where enforcement is unavailable. Distinguish transfer coding decompression from content decoding and cap both wire and expanded bytes. Handle status codes, ETag (weak/strong distinction), conditional requests, pagination and partial response failures; never use received headers as proof of full stream completion. Credentials may not flow to an unauthorized redirected origin. Respect rate limits and bounded, explicit retries.

**Source basis:** [OWASP SSRF Prevention](https://cheatsheetseries.owasp.org/cheatsheets/Server_Side_Request_Forgery_Prevention_Cheat_Sheet.html), [RFC 9110](https://www.rfc-editor.org/rfc/rfc9110).

### SQLite

Open readonly when required, disable or control extension and callback paths, use fixed prepared query templates and bound parameters, enforce statement restrictions in addition to `sqlite3_stmt_readonly`, select an explicit transaction/snapshot policy, and retain exact column types and row identity. Database metadata is a **schema hint**, never a Content Schema verdict. Query pagination and cancellation count toward the build budget.

### Remote document/API stores

Read-only operation, authorized endpoints, deterministic paging, explicit snapshot/revision evidence, bounded refresh and vendor error-state handling. A GraphQL response containing `data` plus `errors` is *not* silently valid complete data; the chosen policy must expose partiality or fail.

## B.12 Qualification order

1. Exact in-memory JSON + JSON/NDJSON decoder/extractor.
2. Constrained file + directory provider, strict CSV/TSV and plain text.
3. Markdown/front matter with qualified YAML/TOML components (or defer front matter until qualified).
4. Independent YAML/TOML decoders and standards corpora.
5. Scoped HTTP/HTTPS, then SQLite.
6. XML/HTML, archive, CBOR/MessagePack, GraphQL and provider APIs independently.

This is a design sequencing recommendation, **not** an implementation sprint authorization.
