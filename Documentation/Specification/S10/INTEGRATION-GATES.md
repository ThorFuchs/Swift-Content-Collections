# Remaining integration gates

S10's architecture decisions and profile semantics are fixed sufficiently to implement the adapters. The following execution evidence is still required; no profile may be advertised as qualified until it exists.

| Gate | Owner | Required evidence |
|---|---|---|
| Public pull bridge | implementation/S15 | Swift 6.4 isolation/type-checking, one-owner no-prefetch/abort/EOF and cumulative-limit tests against public JSONStreaming |
| TOML exact projection | implementation/S15 | Span recovery for all scalar classes/Unicode/CRLF/EOF; no Double export; fixed locale-independent conversion configuration |
| XML | implementation/S15 | DTD pre-subset stop, zero extra I/O, namespace/mixed-text normalization, allocation/stop-latch tests |
| Strict fragment | implementation/S15 | Both error streams and mandatory tokenizer observer/forbidden syntax checks, complete tree walk and two-pass equivalence/resource remapping corpus |
| Native engines | S15 | Maintained exact revisions/source hashes/configuration/notices; macOS/Linux build, sanitizers, malformed-input/fault/cancellation accounting |
| JSONTransform | sibling/S04 | Actual public product/contracts, token/membership channel and semantic payload codecs; no surrogate evaluator |
| Providers/HTTP | S11 | Scoped files, HTTP transport/peer/redirects/pagination, SQLite source snapshot and provider completeness policies |
| Renderer | S12 | Actual public Liquid SystemValues/flow-context contract and publication/delivery integration |
| Authoring/accounting | S13/S14 | Admitted-plan canonical bytes/options, manifest source profiles, cumulative limit defaults and stable diagnostics |
| Shipping scaffold | S15/S16 | SwiftPM manifests/pins/platform matrix, CLI consumers, Codex handoff instructions and acceptance commands |

The full repository is not yet implementation-ready. Core and independent adapter implementation may progress behind the stated gates. Missing JSONTransform must not be hidden by dummy imports or an invented compatibility API.
