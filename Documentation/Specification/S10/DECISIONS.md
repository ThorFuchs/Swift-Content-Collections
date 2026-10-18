# S10 decisions and explicit amendments

| ID | Decision | Consequence |
|---|---|---|
| D-S10-01 | Every built-in uses the versioned closed profile catalogue | No file/MIME sniffing, parser fallback or automatic dialect widening |
| D-S10-02 | Reuse public Swift-JSON JSONStreaming pull sequences | Add an explicitly specified pull decoder route alongside S03's input-driven pump; no package-only token machine imports |
| D-S10-03 | CSV/TSV/text use small repository-owned grammar adapters | These adapters do not implement JSON parsing or general transformation semantics |
| D-S10-04 | YAML uses vendored LibYAML events with repository-owned JSON-oriented resolution | No Yams Codable/Any construction, anchors/aliases, merge expansion or implicit timestamp conversion |
| D-S10-05 | TOML uses vendored toml++ behind a C ABI; numbers use recovered source tokens | No Double-to-JSON export; explicit restricted profile rejects unsupported ranges/constructs |
| D-S10-06 | XML uses vendored Expat SAX callbacks and an ordered JSON tree projection | Reject DTD before subset parsing; no external entity loader, XInclude, schema or XSLT processing |
| D-S10-07 | Markdown uses vendored cmark-gfm core, with repository-owned AST renderers | CommonMark core only in V1; no GFM extensions/directives; raw HTML is escaped |
| D-S10-08 | Strict HTML uses vendored Lexbor fragment parsing, both error streams and serialize/reparse | Keep S07 fragment-v1 error rejection and allowlist; no silent sanitizer policy weakening |
| D-S10-09 | URL parsing uses private WebURL; narrow temporal recognition is repository-owned | No Foundation URL/DateFormatter semantic dependency; network authority remains S11 |
| D-S10-10 | Root remains 16 products; add private parser/support targets; Markdown takes the permitted Compiler edge | Markdown product includes representation registration; decoder-only separate product is not added |
| D-S10-11 | Native engines have explicit bounded-buffer and cancellation capabilities | Refine S03's cooperative pump wording: an admitted opaque native call has input ceilings and boundary checkpoints, not a hard wall-time/RSS guarantee |
| D-S10-12 | Inspected commit snapshots are reproducible design evidence, not release qualification | S15 must lock a security-reviewed exact revision and build configuration, rerun the corpus and produce notices |

D-S10-02 refines the proposed S03 signature/erasure vocabulary, preserving its authority, single-owner, provisional-output, retention and terminal-evidence semantics. It does not replace the input pump or let data receive a provider cursor. D-S10-10 settles S02's previously optional Markdown→Compiler edge. D-S10-11 clarifies measurable limits without promising preemption a native API does not provide. Stronger host requirements fail admission unless independently supplied and qualified.

S07 strict fragment policy, S08 logical identities and S09 stored codecs remain unchanged. Parser repairs are rejected when reported as errors; error-free standard insertion rules can change a derivative tree, which must pass the complete allowlist and round trip. No runtime backend qualification or release pin is claimed by a source inspection.
