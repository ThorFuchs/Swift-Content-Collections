# Source Basis and Evidence Boundaries

**Prepared:** 2026-10-16 · **Evidence types distinguished:** historical user-provided source fragments, previous accepted architecture, independently published standards/security guidance and current Swift-JSON baseline.

## A. User-supplied legacy material (static study)

The following six original artifacts were reviewed in the adjacent source-audit phase. They are retained as **historical design evidence**, not as current qualified packages:

- `DataSource.zip` — 12 Swift files, source-loaded RhoeLiquid data sources, registry, conversions and `DataValue`.
- `RhoeJSONFormatKit.zip` — 7 Swift files with restricted YAML/TOML/XML parsers and export encoders.
- `RhoeJSONBinaryCodec.zip` — 5 Swift files with CBOR/MessagePack and source-level reader/writer algorithms.
- `RhoeDataKit.zip` — 14 Swift files with actor/database-client APIs, several REST source clients, schema hints and some stubs.
- `DataSourceArchitecture.md` — historical RhoeLiquid architecture, including loader registry and template-stage `{% data %}`.
- `DataFilters-Reference.md` — historical template-time filter grammar/examples and performance advice.

Previously created audit: `Swift-Content-Collections-Legacy-Acquisition-Source-Audit-2026-10-16.md`. See [Annex F](annexes/F-LEGACY-CROSSWALK.md) for per-file findings and limitations. In total 38 Swift source files / 14,086 Swift lines across the four archives were statically inspected; no complete build/test/CI package or live integration was provided by the fragments.

## B. Architecture inherited from the ongoing design discussion

- `Swift-Content-Collections-Architecture-v0.1/ARCHITECTURE.md` — mandatory compiled Content Schemas, qualified semantic values, descriptor interning, representation preparation, sealed immutable generations, host-bound environments and `$` system property access.
- `Swift-Content-Collections-Architecture-v0.1/DECISION-REGISTER.md` — accepted design choices D01–D22 and implementation-open topics O01–O15.
- `Swift-Content-Collections-Loading-and-Transformation-Peer-Audit-2026-10-16.md` — comparative observations across Astro, Hugo, Jekyll, MkDocs and Zensical; especially acquisition/build/presentation boundary.
- Swift-JSON public 1.6.0 source at [`f975ac1c5a18af9b422db0994cbc551fd37eee2f`](https://github.com/ThorFuchs/Swift-JSON/commit/f975ac1c5a18af9b422db0994cbc551fd37eee2f). Existing Swift-JSON products include `JSON`, `JSONSchema`, `JSONStreaming`, `JSONPatch`, `JSONNavigation` and others. The 1.7.0 `JSONTransform` promotion is a **separate implementation train**, not yet accepted as qualified by this constitution.
- Swift-Liquid's proposed closed `ValueView`/`ObjectView` and `.$descriptor`/`.$html` extension is a **separate design/implementation dependency**, not a completed acquisition capability.

## C. Official format and security references, consulted for this packet

- [RFC 4180 — Common Format and MIME Type for CSV](https://www.rfc-editor.org/rfc/rfc4180) — quoting, record breaks, optional header semantics. This is an informational RFC; our stricter profile must be explicit.
- [YAML 1.2.2 specification](https://yaml.org/spec/1.2/) — tags, anchors/aliases and mapping-key uniqueness.
- [TOML 1.0.0 specification](https://toml.io/en/v1.0.0) — dates/times, nonfinite floats, UTF-8 and table/key constraints.
- [RFC 9110 — HTTP Semantics](https://www.rfc-editor.org/rfc/rfc9110) — representation metadata, weak/strong ETags, transfer and status semantics.
- [OWASP SSRF Prevention Cheat Sheet](https://cheatsheetseries.owasp.org/cheatsheets/Server_Side_Request_Forgery_Prevention_Cheat_Sheet.html) — destination allowlists, DNS/actual connection validation, redirects.
- [SQLite `sqlite3_stmt_readonly` API](https://www.sqlite.org/c3ref/stmt_readonly.html) — direct changes only; indirect user function/virtual table side effects remain possible.
- [JSON Schema Draft 2020-12](https://json-schema.org/draft/2020-12) — schema assertions/annotations. JSON Schema validation itself does not turn external data into a qualified Content Entry or a trusted HTML fragment.

These references support claims about external formats and recommended threats; they do not certify any selected future Swift parser, HTTP client, SQLite driver, or operating system profile.

## D. Architecture choices not derived from the sources

The **80 AC requirements, suggested public types, proposed provider/decoder priority order, consistency tiers, schema hint protocol, quarantine constraints, qualification gates, and decision register** are new architectural recommendations for Swift Content Collections. They should be reviewed and ratified as choices, not represented as behavior already implemented in RhoeLiquid, Swift-JSON or Swift-Liquid.

## E. What has and has not been verified in this turn

- **Verified in this turn:** local Markdown/JSON/CSV/fixture syntax where tool checks are available, internal link structure, package archive integrity and checksum manifest (on final completion).
- **Not performed:** compiling or executing Swift source; importing the historical frameworks; running CI; accessing a live DB; testing real HTTP authorization; creating a Git repository; implementing `JSONTransform`; deploying a sandbox; or building Content Collections.
