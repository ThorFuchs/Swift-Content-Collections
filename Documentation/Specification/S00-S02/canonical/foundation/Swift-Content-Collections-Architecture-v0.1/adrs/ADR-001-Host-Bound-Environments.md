# ADR-001 — Host-Bound Content Environments (Consolidated Restatement)

**Date:** 2026-10-16  
**Status:** Architectural boundary accepted. This is the authoritative *restatement* within Architecture v0.1 of the earlier ADR-001; later `.$` and typed System Value decisions supersede older examples that assumed `LiquidObject` was the only possible transport.

## Decision

**The host creates the Content Environment. Liquid consumes it.** All content source acquisition, schema compilation, exact JSON transformations, semantic normalization, reference resolution and representation preparation occur in explicit host-controlled stages outside Liquid syntax and invocation. A host may be native Swift application code, a Vapor service, a separate CLI interpreting an approved manifest, or a WASI-compatible processor. It selects a sealed generation and provides only the finite, authorized values that a rendering operation needs.

Swift-Liquid is a language and rendering engine, **not** a collection loader, schema evaluator or JSONPath interface. A Liquid template may use ordinary variables, filters, loops and prepared partials. It may **not** load a file/URL, create a collection or invoke content transformations through language/system property access. The proposed `.$...` accessor extension is **read-only**, closed, and only inspects already-admitted System Values.

## Hard boundaries

1. **Source authority outside template text.** Source providers obtain explicit file, network, DB, or host-supplied capabilities; no ambient acquisition in Liquid.
2. **Pure compiled content operations.** Transform/normalization/derivation operate on admitted values; no hidden I/O.
3. **Mandatory completed qualification.** Candidate entries are not visible until the entire required schema/semantic/representation/ref contract is satisfied.
4. **One sealed generation per operation.** A render invocation observes one immutable generation and a compatible prepared template/representation bundle, not a mixture across refreshes.
5. **Explicit visibility and finite projection.** `site`, `page`, optional `content` are prepared by an exposure policy; no automatic full collection or Vapor Request dumps.
6. **No rendering-time conversion.** `.$html`, `.$plain`, `.$descriptor` access is a pure lookup on closed built-in System Values, not a hook for network, schema validation or sanitizer execution.
7. **System values are read-only at content level.** Liquid may use local `assign` or `capture`, but can neither mutate Content Generation nor modify a shared descriptor.
8. **Existing partial semantics preserved.** `{% render %}` uses isolated scope; values the partial needs are passed explicitly. Partial/template source maps are approved by host.
9. **Host formats separate from Liquid language.** CLI manifests may be strict JSON or optional qualified YAML. Loading inline JSON belongs to the host, never a Liquid source directive.
10. **Explicit output contract.** HTML escaping/safe insertion belongs to the target profile; a sealed representation does not confer universal output-context safety.

## Integration sketch

```text
Vapor/CLI host → authorized load/transform/schema/semantic qualifier
             → SealedContentGeneration
             → authorized bounded System Environment
             → already-parsed LiquidTemplate (+ host-provided partials)
             → completed rendering output
             → qualified publisher
```

The core Content Collections API does not depend on Swift-Liquid. Swift-Liquid does not depend on Swift-JSON, Content Collections or Vapor. Only `ContentCollectionsLiquid` bridges their public typed contracts. The optional Vapor adapter continues to be independently usable without Content Collections.

## Exceptions / limitations

Swift-Liquid's pre-existing general-purpose **custom filter callbacks** are trusted host code and can perform work outside logical quotas. The strict Content Collections host profile must not install effectful callbacks; the system-property interface does not add any. A host that deliberately installs arbitrary side-effecting extensions cannot cite this ADR as a process sandbox or an I/O impossibility proof.

Dynamic/per-request content is a future feature, not a justification for allowing Liquid to fetch sources. A host may eventually prepare a request-specific sealed snapshot **before** rendering under a separately qualified scope and consistency policy.

## Acceptance

A template containing only `article.title`, `article.title.$descriptor.description`, `site.collections.recent_articles` and standard `for`/`if` cannot acquire files/network data or modify collection registration. Invalid next-generation content never becomes visible. A CLI host and a Vapor host can bind equivalent qualified content while independently supplying their own source authority and publication logic. Refer to `qualification/ACCEPTANCE-CONTRACT.md`.
