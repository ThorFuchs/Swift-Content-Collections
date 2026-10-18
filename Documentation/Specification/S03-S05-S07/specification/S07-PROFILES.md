# S07 Initial representation profiles

These are policy definitions for implementation, not claims of an installed safe-HTML backend. No backend output can be marked qualified until its exact profile has passed the checks in QUALIFICATION.md. Further profiles require explicit host registration, revisioning and context compatibility.

## plain-v1

Input is canonical string text or an admitted textual body. Identity conversion preserves exact decoded scalar spelling and newline sequence; output context is plainText and UTF-8 text payload. Objects, arrays, numbers, booleans and null are inapplicable unless a separate explicit formatting profile is requested. There is no implicit JSON stringify, locale format or missing-to-empty conversion.

Markdown-to-plain is a distinct converter/profile with a pinned backend and rules for links, image alt text and block spacing. It cannot claim to be the identity converter. Plain text carries no HTML trust; downstream insertion must honor its context.

## html-text-v1

Input is exact canonical string text or textual body. Converter: identity text. Qualifier performs one scalar pass replacing & with &amp;, < with &lt;, > with &gt;, double quote with &quot;, and apostrophe with &#39;. Other scalars and newline sequences are preserved. Replacement output is not reprocessed during the same pass. Output context is htmlText; payload is UTF-8.

Already entity-looking input is still text. `A &amp; B` becomes `A &amp;amp; B`. `<b>O'Reilly</b>` becomes `&lt;b&gt;O&#39;Reilly&lt;/b&gt;`. No entity decoding, prior-safety detection or de-duplication of escaping is permitted. This profile does not qualify attribute, script, style or URL contexts. S12 must arrange correct downstream handling exactly once for this context.

## fragment-v1: strict flow fragment

Input is either a separately registered Markdown converter's proposed HTML or explicitly authored HTML body selected by the plan. The target is a flow-content fragment in an HTML-namespace div context, with a fixed no-script preparation environment. It is not an entire document, table-context fragment, foreign namespace or arbitrary insertion context. The final renderer placement must enforce that exact supported context.

The qualifier uses a qualified standards-conforming fragment parser and serializer under that pinned context. Parse errors are rejected under this strict profile. An inert/no-script parse setting alone is not qualification. The complete parsed tree must satisfy this allowlist and URL/resource policy. Regex substitution and trusting the converter's safe-output claim are prohibited.

| Item | Accepted by strict V1 |
|---|---|
| Elements | p, br, strong, em, code, pre, ul, ol, li, blockquote, h1–h6, hr, a, img, table, thead, tbody, tr, th, td |
| Namespace | HTML only; no foreign-content transition |
| Attributes | a: href/title; img: src/alt/title; all other elements: none |
| Other nodes | Text only; comments, processing instructions and doctypes rejected |
| URL attributes | Parsed and qualified as described below; original attribute quoting never grants safety |

Event attributes, style/class/id, data attributes, custom elements, templates, SVG/MathML, forms, iframe/object/embed, script/style and any unlisted syntax are rejected. The serializer may normalize accepted HTML spelling/tree insertion rules, recording a changed derivative revision. A serialize-and-reparse pass under the same context must yield an equivalent accepted tree and URL/resource set; nonconvergence or policy change fails. The exact equivalence algorithm and parser error API must be qualified in S10. No unsafe fallback is allowed if a chosen backend lacks these operations.

Markdown raw HTML is escaped by the default Markdown conversion profile, never passed through unexamined. A distinct explicitly requested authored-HTML route still receives the same parsed-tree qualification. Converters may produce constructs that strict V1 rejects; that is a recorded rejection, not an excuse to weaken the qualifier.

## Link and image policy

URLs are parsed with a pinned qualified URL implementation after HTML character-reference decoding by the parser. The policy rejects forbidden C0 controls/DEL and leading/trailing ASCII whitespace in the decoded attribute rather than relying on browser trimming. Scheme checks use parsed components. javascript, data, file and blob are denied; protocol-relative references and credentials are denied. Obfuscated, mixed-case and encoded forms must be tested against the actual parser, not a prefix regex.

An a[href] may be an absolute HTTPS URL without credentials, a same-document fragment, or a relative reference resolved against an explicitly pinned HTTPS publication base without escaping its allowed publication scope. No ambient request URL is a base. Relative scope is checked on parsed normalized path/origin, with percent-encoding ambiguity rejected by the qualified profile. Links are not fetched during qualification.

An img[src] must resolve to an explicitly associated accepted ContentResource through a closed logical alias mapping. The host's admitted publication mapping produces a same-origin scoped path or HTTPS URL, which is rechecked by the qualifier. Arbitrary remote image URLs are rejected by this initial profile. No automatic download, data URI, guessed filesystem path or transparent redirect acquisition is permitted. Missing required resource aliases fail; an optional representation may record that exact data-rejection only if its declared policy permits it.

Fragment-only links retain their declared spelling after qualified parsing/serialization. URL policy identifies an allowed destination form; it does not promise the external destination is trustworthy or reachable. Runtime network authorization remains S11 and host delivery concerns. Resource delivery/cache/path collision semantics remain S09/S12.

## Qualification gates

S10 must select/pin/license the Markdown, HTML and URL backends and verify malformed nesting, parser repairs, entities, raw HTML, namespace confusion, hidden controls, encoded schemes, relative paths, resource remapping and serialize/reparse stability. The allowlist is a concrete initial policy, not a substitute for that test corpus. A backend mismatch raises unsupportedRepresentationProfile; it never silently produces a trusted fragment.

This packet fixes the content-facing policy boundary. It does not assert that any raw HTML string, Foundation URL initializer or Markdown library currently implements it. The actual Liquid trusted-fragment constructor and placement rules remain a separate public-sibling integration gate.
