# Decision Register — Swift Content Collections Architecture v0.1

**Purpose:** Separate settled product/semantic boundaries from implementation mechanisms that remain unqualified. References point to `ARCHITECTURE.md` sections and companion ADRs. This register is normative *within this design draft*; no code is changed by its publication.

## A. Accepted architectural directions

| Key | Decision | Boundary / rationale | Reference |
|---|---|---|---|
| D01 | Product is `Swift Content Collections` | General content not just JSON or websites | B |
| D02 | Content Collections owns meaningful compilation | Acquisition plan, normalize, map, join, validate, derive, seal | C, G |
| D03 | Swift-JSON remains exact carrier/algorithm foundation | No duplicate parser, numeric semantics, schema engine | C, D |
| D04 | Public content has dedicated semantic value model | Distinguish typed dates/URLs/bodies and descriptors from bare JSON | D |
| D05 | Every collection has a compiled schema | Authored optional; compiled validation never optional | E |
| D06 | Generated schema does not silently evolve | Freeze inference; explicit version/migration | E |
| D07 | Descriptors exposed on all entries and fields | `title`, `description`, constraints, provenance without manual schema lookup | E |
| D08 | Shared descriptor table per generation | No O(entries × schema-description-size) duplication | E |
| D09 | Effective descriptors respect actual branch evaluation | Do not equate raw declaration with effective annotation | E |
| D10 | Prequalified representations, not dynamic Liquid transformations | `.html`, `.plain`, `.htmlText` are prepared before render | F |
| D11 | Output safety is contextual | HTML fragment ≠ safe URL/attribute/JS/CSS; sanitizers explicit | F, K |
| D12 | Sealed generation is atomic/immutable | Failed next candidate cannot partially replace published state | G |
| D13 | Host binds finite environment | Explicit `site`, `page`, `content`; no ambient Request/credentials | I |
| D14 | Liquid cannot load/query/transform collection sources | No content-acquisition or JSONPath extensions in templates | H, I |
| D15 | Swift-Liquid gains closed System Values & Views | `ValueView`/`ObjectView`, no arbitrary public Drop callbacks | H |
| D16 | Swift-Liquid owns system properties via `.$` | Avoids reserving ordinary content property names | H |
| D17 | `field` renders primary, `field.$descriptor` reads metadata | Author-friendly direct value use and explicit metadata lookup | H |
| D18 | System values are general to Swift-Liquid | Collections adapter uses them, does not define new language syntax | C, H |
| D19 | Shopify-core existing behavior is conserved | Standard-only syntax mode remains possible, extension separate corpus | H |
| D20 | Liquid/Vapor/CLI/output adapters are optional | Core does not import a rendering engine or network stack | C, I, J |
| D21 | Resource work and data provenance are explicit | Bounded derivation, inspectable errors, deterministic plan semantics | K |
| D22 | Peer group locked: Astro, Hugo, Jekyll, MkDocs, Zensical | Reference architectures, not compatibility target list | B |

## B. Previously explored positions now superseded

| Earlier position | Replacement |
|---|---|
| `Swift-JSON-Collections` as repo/product name | `Swift-Content-Collections`, with JSON as exact carrier |
| Collections are a thin JSONValue wrapper | Semantic compiler owning normalized content, references, body and descriptors |
| Every field exposed as `field.value` | Ordinary `field` emits primary value; `field.$value` is optional explicit form |
| Use `.descriptor`, `.html`, `.plain` directly as ordinary properties | Dedicated `.$descriptor`, `.$html`, `.$plain` property syntax |
| No Swift-Liquid changes required | Closed System Value runtime plus narrow lexing/parsing extension |
| Content description copied into each entry | Shared immutable descriptor table, entry-local handles |
| Format declaration alone enforces Base64/HTML trust | Explicit Content Schema qualifier; JSON Schema annotations retain original meaning |
| Renderer performs presentation transformations as needed | All declared required representations prequalified before render |
| All `site.collections` entries automatically visible | Explicit, bounded exposure profiles and derived views |
| Jekyll-like syntax implies Jekyll compatibility | Familiar conventions without compatibility promise |

## C. Important implementation-open decisions

| Key | Open question | Needed evidence | Guardrail |
|---|---|---|---|
| O01 | Public `ContentValue` enum storage vs semantic facade over JSON | Matched fixture, memory, Sendable, serialization and lookup tests | Dedicated semantic API regardless |
| O02 | Versioned schema synthesis and weak-schema threshold | Empty/mixed records, source drift, schema evolution cases | Every collection compiled, no silent drift |
| O03 | Effective annotation conflict precedence | oneOf/anyOf/allOf/dynamicRef qualification corpus | No arbitrary 'first description' choice |
| O04 | `LiquidValue` new case or additive typed environment | Existing Swift-Liquid client source compatibility and tests | No open Drop callbacks |
| O05 | Lexical `.$` token implementation and syntax mode | Lexer/parser expressions, bracket/dot, punctuation, strict modes | Never redefine ordinary keys |
| O06 | Canonical System Property enum spelling | Schema and template public API design review | Namespace closed, versioned |
| O07 | Optional unavailable representation error semantics | Strict profile runtime tests and template preflight | No hidden conversion or empty-string fallback |
| O08 | HTML-qualification policy specifics | Sanitizer/formatter source, target-context test corpus | Qualified fragment is not universal safety |
| O09 | Host profile static path-inspection APIs | Template AST traversal qualification | No required grammar change beyond `.$` |
| O10 | JSON FilterRuntime public reuse mechanism | Product API+ABI and exact-meter qualifications | Don't copy evaluator into Collections |
| O11 | SwiftPM split for optional Liquid/Vapor/YAML providers | Clean consumer dependency resolution | Core remains light/portable |
| O12 | Actual deployment targets | Native Linux/WASI/Apple qualification, no inference from manifest | No unsupported platform claims |
| O13 | Contentpack serialization, digest, schema evolution | Cross-platform roundtrip, tamper and source lineage tests | Not a prerequisite for first content generation |
| O14 | Incremental dependency scheduler | Correct full-build baseline first | No partial generation activation |
| O15 | Exact type of `ContentBody` and resource blobs | Media-type, limits, provenance & output tests | No ambient data loading |

## D. Explicit incompatibilities requiring a superseding ADR

- Content fetching or schema compilation initiated by Liquid syntax/property reads.
- General publicly user-implemented asynchronous Drop resolution for System Values.
- Silent conversion of exact JSON decimals/integers to imprecise `Double`.
- Schema inference that adjusts itself to accept a malformed refresh without explicit migration.
- Publishing a candidate with unresolved required references or warnings masking validation failure.
- Reinterpreting `article.descriptor` / `article["$descriptor"]` as system access.
- Claiming prepared HTML fragment is safe in arbitrary HTML, JavaScript, CSS, attribute or URL contexts.
- Mandatory Vapor, Swift-Liquid, HTTP or platform-specific provider dependency of the portable core.

## E. Future change control

Before implementation, settle O01–O05 through focused design/qualification spikes. Other open decisions may be safely deferred so long as their corresponding interfaces are not publicly frozen. Change the register and architecture together; do not leave an old draft's statements in effect accidentally.
