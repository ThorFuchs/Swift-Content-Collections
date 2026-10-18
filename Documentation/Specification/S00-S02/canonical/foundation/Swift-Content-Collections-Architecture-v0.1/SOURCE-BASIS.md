# Sources and Evidence Basis — Architecture Baseline v0.1

**Compiled:** 16 October 2026  
**Evidence classes:** locally available predecessor architecture documents; user-supplied legacy source archives reviewed in this conversation; publicly inspected GitHub source code; proposed architecture reasoning. These classes are **not equivalent** to executed tests.

## 1. Previously produced architecture artifacts

The baseline is self-contained; older documents are *background*, not controlling specifications where they differ. Exact local source snapshots checked in this session:

| Source file | SHA-256 | Role in consolidation |
|---|---|---|
| `Swift-Content-Collections-ADR-001-Host-Bound-Environments-v1.0.md` | `0b7c3a7d0a33088d65996b518f459ee92b3e0703b962e7573223acfa5cdd0bad` | Host-controlled preparation, Liquid hard boundary, CLI/Vapor symmetry |
| `Swift-Content-Collections-Peer-Discovery-2026-10-16.md` | `4d64fa376126f4e8b526eeeb32461b40837866bd484773a750f1a362680b3f87` | Five-peer content model study |
| `Swift-Content-Collections-SSG-Pipeline-Crosscheck-2026-10-16.md` | `5fcce6d124ab41434c4cbfe510a454ee1ddfc6f05ed83c6865f4312899217423` | Read/generate/render distinction and environmental binding |
| `Swift-Content-Collections-Loading-and-Transformation-Peer-Audit-2026-10-16.md` | `eac33542caa6370a8682c579cbdd882161c3c63f0662c258a1cabfafd139f073` | Acquisition / normalize / derive / bind stage partition |
| `Swift-Content-Collections-Legacy-Pipeline-Review-and-Semantic-Model-v0.2.md` | `1e73e706720d2c0a7dfdb38c39d61d41887f663122a6299655ed1cc6b0f897d8` | Legacy source audit and revised semantic value model |

**Supersession notice:** The legacy v0.2 report left open whether any dedicated content value model was needed, and older host ADR expected no Swift-Liquid grammar changes. The design conversation **after** those documents approved a dedicated public content semantic model and proposed Swift-Liquid `.$` system-property syntax. This v0.1 baseline therefore supersedes those points. It does not claim prior authorship or tests for the new designs.

## 2. Earlier user-supplied legacy source archives

| File | SHA-256 | Grounded conclusion |
|---|---|---|
| `Structural.zip` | `ec745f154cf78e3c5768a6a31d5e68867152ff16ad5b9060ebfbef3c09b4119d` | 10 Swift source files; five conceptual operation families and 62 registered names |
| `Pipeline.zip` | `c92228e7be6aa0eaea2623b4334a8c2803b7da4f26d1bdf86706724fb9c1efa7` | 23 Swift files: versioned pipeline, mapping, compiler, joins, adapters, lineage, diagnostics |
| `Integration.zip` | `f352a585bd645a020f1d4837ad31fd27ca4b978652a432446f0b9207d1bec5ef` | Prior provider/format/connector architecture with capabilities and host operations |

Together `Structural.zip` and `Pipeline.zip` contain 33 Swift source files and 43,479 lines as documented in the prior detailed audit. These archives were **not** independently compiled or run for this architecture pass, have missing legacy package dependencies and MUST NOT be presented as verified new Swift-JSON modules. Hazards identified by prior audit: missing/error string sentinels, null conflation, lossy numeric conversion, joins suppressing selector errors, soft failure following schema invalidity, mutable `@unchecked Sendable`, blocking sync-on-async executor, and unconstrained host effects.

## 3. Public source pins used to confirm contracts

Sources are cited as `repository @ SHA` followed by exact relevant files. These SHA pins are source-inspection identities; no release qualification is implied.

### Swift-JSON

[ThorFuchs/Swift-JSON](https://github.com/ThorFuchs/Swift-JSON)  
Source-inspection pin: `f975ac1c5a18af9b422db0994cbc551fd37eee2f`

- [`Sources/JSON/Value/JSON.swift`](https://github.com/ThorFuchs/Swift-JSON/blob/f975ac1c5a18af9b422db0994cbc551fd37eee2f/Sources/JSON/Value/JSON.swift): exact JSON cases and scalar identity.
- [`Sources/JSONSchema/Compilation/CompiledJSONSchema.swift`](https://github.com/ThorFuchs/Swift-JSON/blob/f975ac1c5a18af9b422db0994cbc551fd37eee2f/Sources/JSONSchema/Compilation/CompiledJSONSchema.swift): immutable compiled schema, `validate`, raw `node(at:)` inspection.
- [`Sources/JSONSchema/Inspection/JSONSchemaNodeView.swift`](https://github.com/ThorFuchs/Swift-JSON/blob/f975ac1c5a18af9b422db0994cbc551fd37eee2f/Sources/JSONSchema/Inspection/JSONSchemaNodeView.swift): declared vs effective annotation distinction.
- [`Sources/JSONSchema/Inspection/JSONDeclaredAnnotations.swift`](https://github.com/ThorFuchs/Swift-JSON/blob/f975ac1c5a18af9b422db0994cbc551fd37eee2f/Sources/JSONSchema/Inspection/JSONDeclaredAnnotations.swift): declared metadata, missing/null semantics.
- [`Sources/JSONSchema/Output/JSONValidationResult.swift`](https://github.com/ThorFuchs/Swift-JSON/blob/f975ac1c5a18af9b422db0994cbc551fd37eee2f/Sources/JSONSchema/Output/JSONValidationResult.swift): evaluation annotations and semantic verdict.
- [`Sources/JSONSchema/Limits/JSONSchemaOptions.swift`](https://github.com/ThorFuchs/Swift-JSON/blob/f975ac1c5a18af9b422db0994cbc551fd37eee2f/Sources/JSONSchema/Limits/JSONSchemaOptions.swift): output annotation retention, format assertions, finite quotas.
- [`Sources/JSONSchema/Construction/JSONSchemaBuilder.swift`](https://github.com/ThorFuchs/Swift-JSON/blob/f975ac1c5a18af9b422db0994cbc551fd37eee2f/Sources/JSONSchema/Construction/JSONSchemaBuilder.swift): currently available checked schema construction.

### Swift-Liquid

[ThorFuchs/Swift-Liquid](https://github.com/ThorFuchs/Swift-Liquid)  
Current HEAD at latest check: `1c37b11f1487453772aaae9e6be0cfd75ab2af01` (documentation-only change relative to immediately previous inspection; implementation snippets reviewed at `e058abb790427cbef51c988297c214d6f8594dc5`).

- [`Sources/Liquid/LiquidValue.swift`](https://github.com/ThorFuchs/Swift-Liquid/blob/1c37b11f1487453772aaae9e6be0cfd75ab2af01/Sources/Liquid/LiquidValue.swift): public `LiquidValue` cases; typed `LiquidObject` and exact key handling.
- [`Sources/Liquid/LiquidEngine.swift`](https://github.com/ThorFuchs/Swift-Liquid/blob/1c37b11f1487453772aaae9e6be0cfd75ab2af01/Sources/Liquid/LiquidEngine.swift): renderer and context admission budgets.
- [`Sources/Liquid/Syntax/Lexer.swift`](https://github.com/ThorFuchs/Swift-Liquid/blob/1c37b11f1487453772aaae9e6be0cfd75ab2af01/Sources/Liquid/Syntax/Lexer.swift): current property tokenization; no `.$` extension yet.
- [`Sources/Liquid/Rendering/Renderer.swift`](https://github.com/ThorFuchs/Swift-Liquid/blob/1c37b11f1487453772aaae9e6be0cfd75ab2af01/Sources/Liquid/Rendering/Renderer.swift): optimized dotted-path property evaluation.
- [`Sources/Liquid/Rendering/Renderer+Expressions.swift`](https://github.com/ThorFuchs/Swift-Liquid/blob/1c37b11f1487453772aaae9e6be0cfd75ab2af01/Sources/Liquid/Rendering/Renderer%2BExpressions.swift): object/scalar access and filters.
- [`Documentation/Language.md`](https://github.com/ThorFuchs/Swift-Liquid/blob/1c37b11f1487453772aaae9e6be0cfd75ab2af01/Documentation/Language.md): Shopify-core surface and autoescape policy.

### Shopify Liquid / LiquidJS / liquid-rust

- [Shopify/liquid](https://github.com/Shopify/liquid) @ `4e39ae4cc3da73921923c0669e0fc84a66b2f696`: [`lib/liquid/lexer.rb`](https://github.com/Shopify/liquid/blob/4e39ae4cc3da73921923c0669e0fc84a66b2f696/lib/liquid/lexer.rb) `IDENTIFIER` excludes `$`; [`lib/liquid.rb`](https://github.com/Shopify/liquid/blob/4e39ae4cc3da73921923c0669e0fc84a66b2f696/lib/liquid.rb) and `variable_lookup.rb` distinguish normal segments and bracket lookup.
- [harttle/liquidjs](https://github.com/harttle/liquidjs) @ `920166e3f5bf14412fad2dc4c6be687ecb5f7f60`: `src/drop/drop.ts`, `src/util/underscore.ts` (`toValue`/`toLiquid`), `src/context/context.ts` (property resolution), `test/integration/drop/drop.spec.ts` (valueOf, assignments, filters, nested property access).
- [cobalt-org/liquid-rust](https://github.com/cobalt-org/liquid-rust) @ `55768356999c35e50fbc88885e407ddd1f941fbe`: `crates/core/src/model/value/view.rs` (`ValueView`), `crates/core/src/model/object/mod.rs` (`ObjectView`), `crates/core/src/model/find.rs` (property path dispatch), `crates/core/src/runtime/variable.rs`.

### SSG peer architecture

Earlier comparison used public documentation and source, especially:

- [Astro content collections](https://docs.astro.build/en/guides/content-collections/).
- [Hugo content adapters](https://gohugo.io/content-management/content-adapters/).
- [Jekyll `Site#process`](https://github.com/jekyll/jekyll/blob/master/lib/jekyll/site.rb) read → generate → render → cleanup → write.
- [MkDocs build pipeline](https://github.com/mkdocs/mkdocs/blob/master/mkdocs/commands/build.py) files/navigation → Markdown → page context → Jinja.
- [Zensical workflow](https://github.com/zensical/zensical/blob/master/crates/zensical/src/workflow.rs) revision-aware source facts and derived page/nav relations.

Five peers are **architecture references only**, not an explicit compatibility or parity commitment.

## 4. Qualification boundary

This architecture package is a **design artifact**. JSON example syntax checks, Markdown link verification and ZIP checksum verification are **artifact packaging tests only**. They do not validate any proposed Swift public APIs, Liquid `.$` parsing, Content Schema `x-content` semantics, rich HTML policy, WASI binaries, Vapor 5 integration or real performance. Those belong to future code qualification and are explicitly open in `qualification/ACCEPTANCE-CONTRACT.md`.
