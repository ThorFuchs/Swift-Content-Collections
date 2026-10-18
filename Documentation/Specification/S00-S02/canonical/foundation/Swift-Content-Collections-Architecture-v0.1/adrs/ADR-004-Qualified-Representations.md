# ADR-004 — Prepared, Qualified Content Representations and Output Contexts

**Date:** 2026-10-16  
**Status:** Architectural direction accepted; qualifier/capability library and output-context enforcement require further design.  
**Owners:** Swift Content Collections; consuming adapters: Swift-Liquid, Vapor, CLI, static/output publishers.

## Decision

Canonical Content Values and rendered/encoded representations are **not the same object**. A text value remains Unicode text even when the compiler prepares a Base64-decoded payload, Markdown body, escaped HTML text, or a qualified HTML fragment. A `ContentDescriptor` declares a finite, named set of available representations, with validity and trust policy. Required representations are generated and checked **before sealing a Content Generation** and never synthesized on a Liquid property read.

The key developer contract:

```liquid
{{ article.title }}
{{ article.title.$plain }}
{{ article.title.$htmlText }}
{{ article.body.$html }}
```

`.$...` values use Swift-Liquid's *closed* system property namespace; strings remain strings and can be supplied through existing Liquid formatting/output functions. The difference lies in the qualified descriptor and the associated prepared representation, not an ad hoc HTML primitive installed by a template author.

## 1. Three distinct layers

**Canonical semantic value.** Example `ContentValue.text("Swift & Vapor")`; stable, unescaped source meaning after declared normalization.

**Descriptor-backed capability.** The Content Schema declares which representations a value may have and which qualifiers must have succeeded. Example `htmlText` requires exact HTML-text escaping; `html` requires an element-content HTML-sanitization or trusted-generation policy.

**Prepared representation.** A string or other approved typed output physically available within a sealed generation or a compatible sealed presentation bundle, with provenance (source, converter version, sanitizer/trust policy, format, target context, resource report). Its access is pure and side-effect free.

## 2. Initial representation vocabulary

| System accessor | Meaning | Typical creation stage | Safe uses |
|---|---|---|---|
| `.$plain` | Human-readable plain Unicode, never implicitly HTML-escaped | Normalize or derive | Text, then output-specific encoding |
| `.$htmlText` | HTML-entity encoding for an **HTML text node** | Prepare target profile | Between normal HTML tags; not JS/CSS/URL/attributes |
| `.$html` | Qualified HTML **element-content fragment** | Target-profile preparation with required qualifier | Between approved tags under trusted template policy |
| `.$markdown` | Markdown source/derivative with provenance | Body preparation | Consumers whose target is Markdown; not automatic HTML |

Exact initial vocabulary spelling is provisionally accepted, subject to Swift-Liquid system-property versioning. Future forms may include `json`, `rss`, `latex`, `svg`, `text`, etc. Each needs its own schema, target semantics and qualification before being promoted. The library MUST NOT treat a property named `raw` or `escaped` as an unqualified universal bypass.

## 3. Schema example (illustrative extension syntax)

```json
{
  "$schema": "https://json-schema.org/draft/2020-12/schema",
  "type": "object",
  "properties": {
    "title": {
      "type": "string",
      "description": "Public article heading",
      "x-content": {
        "kind": "text",
        "representations": {
          "plain": {"operation": "identity"},
          "htmlText": {"operation": "html-text-escape"}
        }
      }
    },
    "body": {
      "type": "string",
      "contentMediaType": "text/markdown",
      "x-content": {
        "kind": "document",
        "representations": {
          "plain": {"operation": "markdown-to-text"},
          "html": {
            "operation": "markdown-to-html",
            "qualification": "html-element-fragment-v1"
          }
        }
      }
    }
  }
}
```

The `x-content` spelling/keyword taxonomy is **not currently implemented**; its semantics are a separate Content compiler contract. Draft 2020-12 validation must not reinterpret `contentMediaType` as a trust grant or `default` as a mutation. Unknown required operation or qualifier fails compilation. A metadata-only declaration cannot implicitly execute a converter.

## 4. Encoding is not validation, validation is not trust

- `contentEncoding: "base64"` alone is an annotation. A Content qualifier may require RFC 4648 strict Base64 syntax, bounded decoded size and a declared permitted alphabet/padding policy.
- `contentMediaType: "image/png"` alone is not proof that decoded bytes contain a syntactically valid and safe PNG. A qualified media decoder must check required invariants.
- Marking a Unicode string as `text/html` doesn't prove it is well-formed HTML or safe against XSS.
- A sanitizer can qualify a fragment **for a specific output context and policy version**; it cannot grant safety in any attribute, JS, CSS, URL or embedded subcontext.
- HTML escaping a canonical string does not produce a universal sanitized HTML fragment. `htmlText` and `html` must remain different capabilities.

## 5. Target context examples

```liquid
<!-- Escaped at render time for normal HTML text -->
<h1>{{ article.title | escape }}</h1>

<!-- Pre-escaped HTML text-node content; don't escape again -->
<h1>{{ article.title.$htmlText }}</h1>

<!-- Prequalified element-content HTML fragment -->
<article>{{ article.body.$html }}</article>

<!-- Explicit schema description is plain text -->
<aside>{{ article.title.$descriptor.description | escape }}</aside>
```

**Critical limitation:** Swift-Liquid's ordinary output is not auto-escaped. Today, after a prepared representation is lowered to a normal `String`, no static type tag necessarily survives to the HTML parser's destination context. The Content compiler's representation qualification is not a substitute for template trust boundaries or future HTML-context-aware rendering verification. An author who writes `<a href="{{ article.body.$html }}">` is making a categorically invalid context use even if the fragment was originally approved for HTML element content.

If a strict publisher wishes to **guarantee** output-context safety, it must additionally lint/prove template contexts or use a target-aware emitter. This is an explicit future gate; not a claim provided merely by field names.

## 6. Failure policy

Each declared representation has an availability/requirement state:

```text
Required + qualified       → sealed, usable
Required + failed          → no generation seal
Optional + not requested   → unavailable, explicit in metadata
Optional + failed          → explicit failed candidate or no seal under profile policy
Undeclared name            → parse/config/profile error; no hidden converter
```

Under strict System Value access, a known accessor without an admitted corresponding representation throws a typed error. The engine must not fetch, parse, sanitize, convert or silently return an empty string in response. Ordinary Liquid missing-property behavior is unaffected for ordinary values.

### Representation dependencies and versioning

A representation is identified by `(canonical value identity, representation name, qualification policy ID/version, converter revision, target profile)` rather than only string bytes. Two identical HTML strings may have different trust provenance. Don't deduplicate by bytes **as a semantic identity shortcut**, though byte-level dedup of immutable storage is acceptable if metadata remains distinct.

When a representation policy changes, compatible generations/presentation bundles must be requalified. A host cannot keep serving stale, previously qualified HTML under a new asserted sanitizer contract without explicit validation.

## 7. Output independence

The core may store `ContentBody` in Markdown, plain text or another canonical semantic form. Exports to HTML, JSON, CSV, RSS, PDF/EPUB, LaTeX or search indexes happen through independent output-adapter contracts. Prepared HTML is **one derivative** of canonical content, not the universal truth. Different output formats may require distinct representations, which must be declared and qualified before their consuming render operations.

## 8. Qualification matrix

1. Canonical text containing `&`, `<`, quotes and Unicode escapes is unchanged by representation preparation.
2. `htmlText` is encoded exactly once for HTML text content and never smuggled as safe JS/attribute text.
3. `html` cannot be sealed without an approved element-content qualifier.
4. Unauthorized literal HTML source cannot simply declare itself trusted.
5. Markdown body can produce headings, excerpt, plain and HTML representation with traceable provenance.
6. Malformed Base64 is rejected by a configured strict content codec even if JSON Schema itself reports valid string.
7. Base64-valid but PNG-invalid payload fails an additional required PNG validator.
8. Missing required representation prevents sealing; optional absence never becomes empty string implicitly.
9. Changing a policy version invalidates dependent derivative qualification.
10. Resource budget exhaustion/cancellation does not return a partially trusted fragment.
11. Liquid property reads cannot trigger a converter or source acquisition.
12. Adapters for other formats need no HTML-specific assumptions in `ContentValue`.

## Open implementation questions

Exact qualifier registration policy (still a **closed** trusted deployment/operator catalogue), output-context checker strategy, whether profiles seal together with content or as compatible derived bundles, how to surface unavailable representation reasons, content-body media parsing and URL-scheme allowlist. These must not weaken the architectural boundary.
