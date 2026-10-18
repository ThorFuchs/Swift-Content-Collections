# Swift Content Collections — Acquisition Constitution v0.1

**Date:** 2026-10-16 (Europe/Berlin)  
**Status:** proposed normative architecture for design ratification; **no source code or release claims**  
**Supersedes:** the acquisition/adapters parts of Architecture Baseline v0.1 where inconsistent. All previously accepted Content Schema, qualified values, sealed-generation, JSONTransform, and Liquid `.$` boundaries remain intact.

This packet defines the source acquisition and decoding constitution for **Swift Content Collections**, a distinct Git repository that depends on the public, qualified products of **Swift-JSON**. It is an architecture specification, not a coding sprint or a request to migrate the legacy source tree.

## Reading order

1. [`ACQUISITION-CONSTITUTION.md`](ACQUISITION-CONSTITUTION.md) — normative rules, numbered **AC-001 …** and stage invariants.
2. [`annexes/A-SOURCE-CONTRACTS.md`](annexes/A-SOURCE-CONTRACTS.md) — candidate entities, Swift-facing interfaces, source observability and lifetime rules.
3. [`annexes/B-FORMATS-AND-PROVIDERS.md`](annexes/B-FORMATS-AND-PROVIDERS.md) — adapter inventory, source-format profiles, normalized semantics, security policies.
4. [`annexes/C-SCHEMA-AND-NORMALIZATION.md`](annexes/C-SCHEMA-AND-NORMALIZATION.md) — exact JSON, source-native exceptions, mapping, schema hints/inference, bridge boundaries.
5. [`annexes/D-FAILURE-PROVENANCE-AND-SECURITY.md`](annexes/D-FAILURE-PROVENANCE-AND-SECURITY.md) — trust, budgets, errors, completeness and atomicity.
6. [`annexes/E-QUALIFICATION-MATRIX.md`](annexes/E-QUALIFICATION-MATRIX.md) — **proposed (not executed)** acceptance tests and release gates.
7. [`annexes/F-LEGACY-CROSSWALK.md`](annexes/F-LEGACY-CROSSWALK.md) — what the supplied archives support and what must not be reused.
8. [`DECISIONS-AND-OPEN-QUESTIONS.md`](DECISIONS-AND-OPEN-QUESTIONS.md) — adopted design direction vs implementation-open questions.
9. [`ARCHITECTURE-DELTA.md`](ARCHITECTURE-DELTA.md) — reconciliation with the previously agreed architecture baseline.
10. [`SOURCE-BASIS.md`](SOURCE-BASIS.md) — internal provenance, official format/security references, limits of evidence.
11. [`examples/`](examples/) — **illustrative** configuration and input fixtures, not runnable package syntax.
12. [`diagrams/`](diagrams/) — standalone Mermaid sources for later architecture documentation.

## Core thesis

> **The host grants source authority. Providers acquire. Decoders interpret. Extractors identify source records. Swift-JSON transforms structures. The Content compiler assigns meaning, schema, identity and qualification. Only sealed generations publish.**

A decoder is not a schema compiler; an acquired source is not a content entry; an external source's schema is not the Content Schema authority; a source's revision string is not evidence of a global snapshot; and an arbitrary JSON transformation does not automatically preserve content qualification.

## Status and terminology

- **MUST / MUST NOT**: binding requirements *if this constitution is ratified*.
- **SHOULD**: preferred design; deviations require a documented reason.
- **MAY**: optional capability subject to required qualification.
- **Proposed API**: illustrative declaration, **not implemented** and not necessarily compilable without further design.
- **Qualified**: demonstrated by relevant source- and platform-bound tests; code existence alone is not qualification.
- **Source evidence**: observations supported by supplied archives or cited standards. **Design policy** is our proposed future contract and is not presented as existing behavior.

No Git branch, repository, source code, CI run, remote service, source adapter or benchmark is created/executed by this packet.
