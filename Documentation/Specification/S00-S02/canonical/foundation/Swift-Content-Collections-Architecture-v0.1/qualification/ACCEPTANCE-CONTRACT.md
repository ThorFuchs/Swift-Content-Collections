# Architecture Qualification Contract — Proposed Tests, Not Executed

**Purpose:** Make the design falsifiable before it becomes implementation sprints.  
**Status:** Proposed architecture-level acceptance gates; not test results.  
**Project versions/target OS levels:** Must be pinned by each executing workstream, not inferred from this document.

## Q0. Cross-library boundaries

| ID | Assertion |
|---|---|
| Q0.01 | `ContentCollectionsCore` compiles and has no Swift-Liquid/Vapor/HTTP dependency |
| Q0.02 | `Swift-Liquid` system model compiles without importing Swift-JSON/Collections/Vapor |
| Q0.03 | Liquid root/partial source contains no operator/tag to load, query or create collections |
| Q0.04 | Host source/manifest may prepare the identical logical generation without relying on Liquid |
| Q0.05 | Strict content profile has no effectful runtime property callbacks; existing public custom-filter API remains independent |

## Q1. Value and schema admission

| ID | Assertion |
|---|---|
| Q1.01 | Authored Draft 2020-12 schema compiles; invalid required field prevents seal |
| Q1.02 | Omitted authored schema results in explicit compiled generated schema with origin |
| Q1.03 | Inferred schema does not silently adjust to accept a malformed refresh |
| Q1.04 | Empty collection/unknown shape follows declared weak-schema or explicit-declaration policy |
| Q1.05 | `description` is always a string; missing authored description does not fabricate meaning |
| Q1.06 | `required`, `nullable` remain distinct on fields |
| Q1.07 | Missing optional, present `null`, empty text, empty array and operational error are distinguishable |
| Q1.08 | Unicode-scalar-distinct object keys and entry IDs do not alias through Swift `String` canonical equivalence |
| Q1.09 | Exact large integer/decimal survives preparation, or downstream conversion explicitly rejects it |
| Q1.10 | No string/error-sentinel mechanism appears in a sealed ContentValue |
| Q1.11 | JSON Schema `default` does not mutate instances; `format` assertion policy is explicit |
| Q1.12 | `contentEncoding`/`contentMediaType` alone do not assert codec success or markup safety |
| Q1.13 | Semantic date/URL/reference qualifiers run after relevant source transformations |

## Q2. Descriptor sharing and effective annotations

| ID | Assertion |
|---|---|
| Q2.01 | Every entry and accessible nested field exposes a descriptor handle |
| Q2.02 | Thousands of identical-schema entries share descriptor contents rather than copying verbose descriptions |
| Q2.03 | Descriptor metadata is read-only and source provenance/annotation origin is retained |
| Q2.04 | Evaluation-scoped oneOf/if/then field variants yield the correct effective descriptors |
| Q2.05 | Conflicting successfully applicable `anyOf`/`allOf` annotations refuse seal or use an explicitly qualified policy |
| Q2.06 | Dynamic reference targets are not guessed by static JSON Pointer inspection |
| Q2.07 | Process-local descriptor index is not treated as stable cross-generation ID |
| Q2.08 | Private metadata and raw schema internals do not automatically appear in public Liquid projections |

## Q3. Content transformation, references and sealing

| ID | Assertion |
|---|---|
| Q3.01 | Normalized output is validated after value-changing mappings/defaults |
| Q3.02 | Typed author reference resolves across owning collections |
| Q3.03 | Duplicate exact IDs, invalid join keys, multi-match ambiguity and unresolved required references fail according to declared policy |
| Q3.04 | Derived `recent_articles` has explicitly stable order and bounded size |
| Q3.05 | A source array can yield many entries without losing source lineage |
| Q3.06 | Invalid G2 leaves G1 unchanged/readable and rendering byte-identical for same template/profile/request |
| Q3.07 | No generation activates partially after a schema/representation/source failure |
| Q3.08 | Concurrent request captures never mix fields/descriptors/references from distinct generations |
| Q3.09 | Initial startup with no valid generation fails readiness instead of inventing G1 |
| Q3.10 | Date/locale/seed/ordering and transformation-plan identities are reproducible |

## Q4. Qualified representations and output safety

| ID | Assertion |
|---|---|
| Q4.01 | Canonical text stays unescaped; `htmlText` is a separate prepared value |
| Q4.02 | HTML fragment requires declared target-context qualifier; simple `text/html` annotation insufficient |
| Q4.03 | Malformed Base64 rejected only when extra required content codec is configured, not by passive JSON Schema annotation |
| Q4.04 | Base64-valid but media-invalid bytes fail if media validator required |
| Q4.05 | Missing required `html` prevents seal; absent optional representation not silently empty string |
| Q4.06 | `.$html` access does not run Markdown converter or sanitizer at render time |
| Q4.07 | Representation/source/qualifier policy revisions participate in provenance and compatibility checks |
| Q4.08 | `.htmlText` is not described or tested as safe for JS/CSS/URL or HTML attributes |

## Q5. Swift-Liquid System Value behavior

| ID | Expression | Expected semantics |
|---|---|---|
| Q5.01 | `{{ x }}` | Primary value output |
| Q5.02 | `{{ x | escape }}` | Existing escape filter on primary |
| Q5.03 | `{{ x.$descriptor.description }}` | Shared metadata field exposed without schema re-evaluation |
| Q5.04 | `{{ x.$html }}` | Prequalified named representation or strict typed unavailability error |
| Q5.05 | `{{ x.descriptor }}` | Ordinary field, never system descriptor |
| Q5.06 | `{{ x["$descriptor"] }}` | Literal content key, never system descriptor |
| Q5.07 | `{{ x.$value.descriptor }}` | Explicit underlying ordinary object member `descriptor` if primary is object |
| Q5.08 | `{% assign y = x %}{{ y.$descriptor.title }}` | Assignment preserves System Value identity |
| Q5.09 | `{% assign y = x | upcase %}` | Ordinary transformed string, unproven descriptor not inherited |
| Q5.10 | `{% if x == "hello" %}` | Scalar primary comparison |
| Q5.11 | `{% if x %}` / `{% unless x %}` | Standard primary truthiness, including false/null |
| Q5.12 | `{{ x | json }}` | Primary JSON only, no descriptor leakage |
| Q5.13 | `{{ x.size }}` | Existing intrinsic/object priority unchanged |
| Q5.14 | `{% for item in x %}` | Primary array/range iteration, loop quotas unchanged |
| Q5.15 | `{% render "card", item: x %}` | Explicit partial binding preserves System Value; isolated scope stays isolated |
| Q5.16 | Array `where`/`sort`/`map` | Primary comparators; no arbitrary descriptors in newly computed values |
| Q5.17 | `{{ x.$unknown }}` | Explicit unknown system-property error in extended profile |
| Q5.18 | `{{ x.$descriptor }}` under standard mode | Rejected extension syntax; ordinary valid Liquid corpus unchanged |
| Q5.19 | Nested bracket+dot access `a["b"].$descriptor` | Parsed as ordinary key then system access |
| Q5.20 | Direct context `LiquidObject` | Existing public render consumer source-compatible |

## Q6. Hosts and portability

| ID | Assertion |
|---|---|
| Q6.01 | Native Swift host and manifest host create identical normalized collection values for identical declared inputs/policy |
| Q6.02 | YAML frontend (if included) rejects duplicate keys, unapproved tags, unbounded aliases and lossy numeric coercion |
| Q6.03 | Unauthorized local/remote source cannot be accessed by template text or ordinary system-property reads |
| Q6.04 | Host view size beyond projection caps fails, rather than silent truncation |
| Q6.05 | Liquid context admission remains separately bounded (`contextValues`, nesting, steps, loops, output) |
| Q6.06 | An authorized Vapor route and static publisher produce equivalent HTML for same templates/profile/generation/encoding |
| Q6.07 | A Vapor 5 request keeps consistent generation until render completion |
| Q6.08 | Core Linux and WASI gates execute on qualified target toolchains; Vapor and optional adapters have separate target qualification |
| Q6.09 | Test evidence includes source revisions, toolchain, exact command/exit, structured logs and known environmental blockers |

## Diagnostic and audit policy

An architecture gate is **not passed** merely because it has a source file or test name. Every report must separate code review, compilation, executed tests, interoperability, runtime platform coverage and security/operational limitations. Record negative cases with their exact expected error category. A failing qualifier cannot be upgraded to a warning in order to publish content.

**Scope note:** This matrix states evidence obligations; it is deliberately not a sprint backlog, calendar or release ETA.
