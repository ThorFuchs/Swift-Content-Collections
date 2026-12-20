# 0005 — Lean v1 rescope

Status: accepted; the Liquid projection decision is superseded by [0008](0008-resident-liquid-values.md), 27 November 2026.

**Context.** The S00–S15 specification grew into a full content database and compiler:
- 239 public types and 27 targets
- 13 vendored C libraries
- a SQLite generation store
- budget ledgers enforced per JSON node
- 1,126 obligations

After four weeks there was no usable load-validate-read path, and the remaining estimate was close to a year. See the [zero-based audit](../Archive/Reviews/2026-11-14-ZERO-BASED-AUDIT.md).

**Decision.**
- **Specification:** Replace S00–S15 with the single living [SPEC.md](../SPEC.md) as the binding specification for v1. The old packets stay as non-binding background.
- **Process:** Replace the old process with the one-page [AGENTS.md](../../AGENTS.md). Green `swift test` in CI is the evidence. No evidence packets, registers or return contracts.
- **v1 scope** (the owner's decisions from §13 of the audit):
  - The snapshot lives in memory and is replaced atomically on reload. No SQLite store.
  - The Liquid adapter uses plain Liquid 2.0 values (later extended by decision 0008).
  - An authored JSON Schema is required for every collection.
  - Views are implemented in Swift.
  - Configuration is a Swift API plus an optional `content.json`.
  - Formats: JSON, Markdown with frontmatter, YAML, TOML and CSV.
  - YAML, TOML and CSV parsers are new portfolio packages, not vendored C code.
  - The static publisher is a separate package.
- **Code:** The previous implementation is preserved at tag `archive/spec-v0-implementation`. v1 starts with a new package graph in slice S1.

**Consequences.**
- **Kept from the old spec:**
  - exact JSON values
  - the distinction between missing, null and wrong kind
  - all-or-nothing snapshots
  - no I/O during rendering
  - deterministic output
  - explicit limits
  - optional consumers
- **Deferred:** durable generations, activation, the media pipeline, HTTP and SQLite sources, transforms and schema inference. Each can return later through its own ADR.
- **New dependency:** Swift-YAML, Swift-TOML and Swift-CSV become portfolio dependencies on the path to v1.0.
