# Swift Content Collections — Architecture Package v0.1

**Date:** 2026-10-16  
**Status:** First consolidated architecture baseline for design review. **No implementation, tests or release qualification implied.**

## Start here

1. **[ARCHITECTURE.md](ARCHITECTURE.md)** — complete, self-contained architecture baseline, including all major boundaries, semantic value model, mandatory schemas, representations, closed Swift-Liquid System Values & Views, `$` grammar, host environments, portability, security and unresolved implementation decisions.
2. **[DECISION-REGISTER.md](DECISION-REGISTER.md)** — accepted design direction versus implementation-open questions and prior ideas superseded.
3. **[adrs/ADR-001-Host-Bound-Environments.md](adrs/ADR-001-Host-Bound-Environments.md)** — host preparation/render boundary, revised for the System Value model.
4. **[adrs/ADR-002-Schema-Qualified-Values.md](adrs/ADR-002-Schema-Qualified-Values.md)** — mandatory schema, effective field descriptors and compact sharing.
5. **[adrs/ADR-003-Liquid-System-Values.md](adrs/ADR-003-Liquid-System-Values.md)** — ValueView/ObjectView facets, closed `$` namespace, lexer/parser and runtime contract.
6. **[adrs/ADR-004-Qualified-Representations.md](adrs/ADR-004-Qualified-Representations.md)** — `plain`/`htmlText`/`html`, codecs and target-context qualification.
7. **[adrs/ADR-005-Preparation-and-Sealing.md](adrs/ADR-005-Preparation-and-Sealing.md)** — compiler lifecycle, ownership, generation isolation and host binding.
8. **[qualification/ACCEPTANCE-CONTRACT.md](qualification/ACCEPTANCE-CONTRACT.md)** — falsifiable qualification cases, no sprint assignments.
9. **[examples/](examples/)** — deliberately illustrative manifest, source fixtures and Liquid authoring example; not a runnable package.
10. **[SOURCE-BASIS.md](SOURCE-BASIS.md)** — predecessor documents, legacy archive evidence and public-source pins.

## Quick architectural picture

```text
       Authorized source adapters (host Swift / CLI manifest)
                            |
             Swift-JSON exact decode/transform
                            |
         Swift Content Collections: normalize, schema, derive
                            |
          Semantic values + shared descriptors + representations
                            |
                 SEALED CONTENT GENERATION
                            |
        host selects/binds finite, authorized presentation values
                            |
      Swift-Liquid System Values (ValueView + ObjectView; .$ namespace)
                            |
                     Vapor / CLI / other output
```

### What is explicitly locked

- Source acquisition and all content compilation happen **outside** Liquid.
- A published collection is always schema-qualified; schema authored by user **or** generated/frozen by compiler.
- Every accessible field/entry exposes descriptor semantics, shared in memory.
- Prepared representations are not on-demand transformations.
- Liquid system names are **`.$...`**, not reserved ordinary `.value`/`.html` members.
- System Values & Views is a **closed Swift-Liquid capability**; not arbitrary host Drop protocols.
- Existing valid Shopify core expressions retain behavior, and a standard-only profile can reject the extension.
- One render uses one sealed generation; no partial updates or silent exactness violations.

### What is *not* yet locked

Exact Swift type layouts, schema-inference algorithm, annotation-conflict resolution, System Value transport API, parser implementation details, initial vocabulary spelling, target/version matrix, budgets, archive format and incremental scheduler. These choices must not cross the locked boundaries.

## Provenance and verification

The architecture synthesizes earlier in-chat research, locally available Markdown artifacts, legacy `Structural.zip`/`Pipeline.zip` **source review**, and source inspection of current GitHub implementations. The legacy archives were not transplanted. This package contains **documentation and illustrative fixtures only**. Any JSON examples checked syntactically by the packaging script are not a functional validation of the design.
