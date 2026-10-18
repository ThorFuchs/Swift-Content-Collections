# ADR-003 — Closed Swift-Liquid System Values & Views and the `.$` Namespace

**Date:** 2026-10-16  
**Status:** Authoring syntax and closed semantic direction agreed; lexer/runtime transport API requires prototype.  
**Owner:** Swift-Liquid; `ContentCollectionsLiquid` is a consumer.  
**Compatibility baseline:** Shopify Liquid core unchanged for all previously valid syntax and ordinary values; extension acceptance tested separately.

## Decision

Swift-Liquid provides a **closed System Value** whose two facets are named after liquid-rust's concepts: `ValueView` and `ObjectView`. `ValueView` controls ordinary Liquid rendering and operations; `ObjectView` exposes read-only, built-in system properties. No arbitrary host-implemented Drop protocol, property hooks, filesystem methods or async value resolvers are added.

System properties use dedicated **dot-dollar** syntax, distinguishing them from ordinary Liquid object members:

```liquid
{{ article.title }}
{{ article.title | escape }}
{{ article.title.$value }}
{{ article.title.$descriptor.title }}
{{ article.title.$descriptor.description }}
{{ article.title.$plain }}
{{ article.title.$htmlText }}
{{ article.body.$html }}
```

Only Swift-Liquid owns the closed system-property vocabulary. Other libraries may supply qualified values through an approved typed constructor/immutable host environment but cannot register new property names or change the semantics of built-ins.

## 1. Why this is a value-system extension, not simply a lexer tweak

Current `LiquidValue` supports `.null`, `.bool`, `.integer(Int)`, `.number(Double)`, `.string(String)`, `.array([LiquidValue])`, `.object(LiquidObject)`. Parsing/renderer code converts `LiquidObject` to invocation-local ordered `RuntimeObject` and plain scalars to standard Swift values. A lexical `.$descriptor` token must reach the runtime as a **different access kind**. The value must also remain a system value through assignments and partials, yet behave like its primary in filters, conditions, equality and loops. Ordinary `LiquidObject` does not offer this dual behavior today.

LiquidJS illustrates the value/property split with `Drop.valueOf()` and property lookup. liquid-rust illustrates `ValueView.render()/as_scalar()/as_object()` versus `ObjectView.get()`. Our design adopts the concepts **without** publicly exposing arbitrary runtime drop conformance or user-supplied callbacks.

## 2. Grammar and compatibility

**Proposed extension-only grammar:**

```text
ordinary-access ::= "." Identifier
system-access   ::= "." "$" SystemIdentifier
bracket-access  ::= "[" LiquidExpression "]"

SystemIdentifier ::= one exact, known name from Swift-Liquid's system vocabulary
```

The lexer recognizes `$` only where a property segment follows a dot (including after bracket access). It must not globally permit `$` at the start of ordinary identifiers, roots, assign targets, tags or filters. Parser AST distinguishes `.systemAccess` from `.access(.literalString)`; a lowered ordinary-key lookup would create ambiguity.

| Syntax | Interpretation |
|---|---|
| `article.title` | Ordinary member lookup; if returned value is System Value, direct output uses its primary facet |
| `article.title.$descriptor` | Closed system accessor on the System Value |
| `article.title.$value` | Underlying undecorated primary value |
| `article.title.descriptor` | Ordinary content property named `descriptor` (or ordinary scalar lookup behavior) |
| `article["$descriptor"]` | Ordinary user-data key literally named `$descriptor` |
| `article.title["$html"]` | Literal user-property lookup, **not** a system accessor |
| `article.title.$html` | Built-in system representation lookup |
| `article["title"].$descriptor.description` | Bracket ordinary lookup followed by explicit system access |

Shopify Liquid's lexer does not accept `$` as an ordinary dotted identifier. Standard-only mode rejects `.$` rather than silently interpreting it as content. The extended mode adds only this explicitly scoped syntax. Existing parsing of ordinary property names including `size`/`first`/`last` remains unchanged. Exact Unicode scalar identity and case-sensitive system-name lookup apply.

**Language profile:** The existing `LiquidSyntaxMode` (`lax`, `strict`, `strict2`) has parser-error behavior; the proposed *extension acceptance* setting may be a distinct syntax profile instead of overloading those modes. This is open, but a standard-only profile MUST exist.

## 3. Closed System Values and fields

The system vocabulary is intentionally small and versioned:

| Name | Type/semantics |
|---|---|
| `$value` | Direct primary `LiquidValue` without descriptor decoration |
| `$descriptor` | Fixed read-only `LiquidSystemDescriptor` containing approved metadata |
| `$plain` | Prepared plain Unicode text when qualified |
| `$htmlText` | Prepared HTML text-node encoding when qualified |
| `$html` | Prepared HTML element-content fragment when qualified |
| `$markdown` | Prepared Markdown when qualified (possibly later edition) |

`$descriptor` exposes a stable read-only shape, e.g. `title`, `description`, `type`, `format`, `required`, `nullable`, `deprecated`. Swift-Liquid describes these fields; Content Collections maps its shared descriptor into them. The descriptor is not a free-form reference to raw schema AST/plan, not an authorization object, and not an unconstrained property callback object. Fields not authorized for public presentation are omitted or rejected at environment construction.

System property names are **not reserved as ordinary data names**. There is no collision with `article.descriptor` or `article["$descriptor"]`.

## 4. ValueView dispatch matrix

| Operation | Required behavior |
|---|---|
| Direct output `{{ x }}` | Primary value's ordinary Liquid output |
| `if`, `unless`, `default` | Primary's Liquid truthy/false/blank semantics |
| `==`, `contains`, ordering, arithmetic | Primary semantics, existing conversion and error rules |
| Built-in standard filters | Receive primary values, never descriptor internals by accident |
| `x | json` | Serialize primary, not hidden descriptor metadata |
| `{% assign y = x %}` | Preserve immutable System Value and descriptor handle |
| `{% assign y = x | upcase %}` | Return ordinary new string; don't inherit false qualification |
| `x.size`, `x.first`, `x.last` | Existing intrinsic or ordinary object property semantics unchanged |
| `x.$descriptor.description` | Read-only metadata property lookup |
| `x.$html` | Prepared representation lookup, **no transformation/IO** |
| `for x in sequence` | Iterate primary array/range/record per existing Liquid semantics |
| `{% render 'card', x: x %}` | Explicitly passed decorated value survives isolated partial boundary |

Selection-only filters, e.g., `map` selecting an existing stored field or `sort` reordering existing elements, MAY return the same System Value instances or identity-preserving handles when semantics allow. Filters *constructing changed values* (`upcase`, arithmetic, `replace` etc.) MUST NOT falsely retain the original descriptor. Any optimization that retains qualified decoration after transformation requires a provable descriptor requalification rule and is outside the initial feature.

## 5. ObjectView dispatch

On a System Value, the evaluator has two different operations:

```swift
// Conceptual only, deliberately NOT public arbitrary protocols.
internal func primaryValue(of admitted: RuntimeValue) -> RuntimeValue
internal func readOrdinaryMember(_ key: ScalarKey, from admitted: RuntimeValue) -> RuntimeValue?
internal func readSystemProperty(_ property: SystemProperty, from admitted: RuntimeValue) throws -> RuntimeValue
```

The last function accepts a closed `SystemProperty` enum; there is no `readSystemProperty(name: String, callback: ...)`. It resolves immutable descriptor handles or already-prepared representations; never evaluates JSONPath, creates a content collection, fetches a URL, reads a file or invokes a user callback.

Accessing an unknown `.$identifier` can fail parsing in the extended profile. Accessing a known but unsupported/unavailable property on an admitted System Value throws a typed system-property availability error under the strict System profile. An ordinary Liquid value does not silently become a System Value. Its legacy missing-property behavior stays unchanged outside the new explicit system syntax.

## 6. Admission, memory and trust

System Values must be immutable and checked `Sendable`. Admission budgets cover primary nested value count/bytes, descriptor depth, referenced descriptor size or registered/shared accounting, prepared representation bytes, number of property reads, loop/filter consumption and output. Shared descriptor references must not bypass logical quotas and must not cause deep recursion at output.

An existing `LiquidFilter` host callback API may remain for general Swift-Liquid use. A strict Content Collections presentation profile installs **no effectful custom filters**, no dynamic property resolvers, and only a host-supplied, prequalified template bundle. This is a hosting guarantee, not proof that arbitrary trusted host code cannot do I/O.

## 7. Public API evolution

Do not commit to an enum case until source compatibility is tested. `LiquidValue` has public exhaustive-switch risk. Candidate mechanisms:

- **Additive typed environment API (preferred to investigate):** `LiquidSystemEnvironment` stores `LiquidSystemValue` alongside ordinary values and provides render overloads; current `render(...context: LiquidObject)` remains unchanged.
- **New enum case:** minimal conceptual transport, but downstream exhaustive switches may break; needs API-versioning decision.

Either must support deeply nested objects/arrays and explicit bindings in isolated partials. The architecture does **not** expose a public `ValueView` or `ObjectView` protocol for arbitrary conformance. Internal protocols may be used for code organization.

## 8. Qualifying edge-case matrix

1. Plain Shopify templates parse and render byte-identically in standard mode.
2. `{{ x }}`/`{{ x | escape }}`/`{{ x.$descriptor.description }}` all work for the same decorated text value in extended mode.
3. `{{ x["$html"] }}` and `{{ x.$html }}` have different, predictable meanings.
4. Reserved ordinary content names `descriptor`, `value`, `html`, `size` do not disappear or shadow system namespace.
5. `{% assign y = x %}` preserves decorated identity, while `y = x | upcase` does not.
6. Null, false, zero, empty strings, empty array truthiness and defaults follow the primary.
7. Numeric primary values obey exact representability policy at the adapter boundary, then ordinary Liquid arithmetic rules.
8. `where`, `map`, `sort`, `uniq`, nested `for`, `contains`, `json` do not output descriptor internals or mis-compare values.
9. `{% render 'card', x: x %}` passes a System Value only through the explicit binding; isolated scope remains isolated.
10. Unknown system names, unavailable representations, corrupted descriptor handle, exceeded quotas and cancellation fail clearly.
11. Standard variable analysis, partial dependency inspection and new extended path inspection do not execute content acquisition.
12. Benchmarked ordinary string/object fast paths have no material unexpected overhead in standard-only mode.

## Open questions

How to represent the typed environment publicly; exact syntax-profile API; whether `.$plain` is mandatory for System string values; descriptor projection whitelist; strict error variants; how to memoize property-path ASTs while preserving system-vs-ordinary distinction. These are implementation/qualification questions, not reasons to introduce a new operator like `::`.
