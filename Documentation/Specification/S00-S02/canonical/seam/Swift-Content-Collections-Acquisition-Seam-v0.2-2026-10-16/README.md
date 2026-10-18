# Swift Content Collections — Acquisition Seam v0.2

**Architecture proposal for review · 2026-10-16**

This packet refines *Acquisition Constitution v0.1* with one focused subject: **how one authorized source session becomes a complete and trustworthy set of source records**, with strict Swift ownership and separate provider/decoder/extractor completion evidence.

## Reading order

1. [01-SEAM-ARCHITECTURE.md](01-SEAM-ARCHITECTURE.md) — architecture, lifecycle, completion law and diagrams.
2. [02-SWIFT-API-SURFACE.md](02-SWIFT-API-SURFACE.md) — public/internal Swift 6 ownership candidates and source-read API sketches.
3. [03-DECODER-TO-RECORD-HANDOFF.md](03-DECODER-TO-RECORD-HANDOFF.md) — exact records, locators, native data, schema hints and normalization boundary.
4. [04-COMPLETION-AND-CONSISTENCY.md](04-COMPLETION-AND-CONSISTENCY.md) — final receipts, cancellation, retry, revision evidence, budgets.
5. [05-QUALIFICATION-MATRIX.md](05-QUALIFICATION-MATRIX.md) — 40 proposed proof scenarios and qualification levels.
6. [06-DECISION-REGISTER.md](06-DECISION-REGISTER.md) — proposed decisions, constitutional delta and open technical questions.
7. [07-SWIFT-PROOF-RESULTS.md](07-SWIFT-PROOF-RESULTS.md) — **narrow** actual compiler feasibility probe.
8. [08-CONSTITUTION-AMENDMENT-DRAFT.md](08-CONSTITUTION-AMENDMENT-DRAFT.md) — minimal clarifications to AC-017/019/021/024–026/029/037–040/060–069.
9. [SOURCE-BASIS.md](SOURCE-BASIS.md) — prior-document, source-code and language-reference boundaries.
10. [VALIDATION-REPORT.md](VALIDATION-REPORT.md) — static checks and narrowly scoped executed Swift proof.

Editable Mermaid diagrams are in `diagrams/`; standalone Swift language feasibility sources are in `spike/`, and illustrative evidence objects are in `examples/`.

## Design in one line

**Host-authorized unique SourceSession → bounded provider/decoder/extractor → unqualified SourceRecords → completed immutable SourceEnvelope → normalized exact JSON → Content Schema compiler → sealed generation.**

### What is being proposed for acceptance

- A *provisional* `ContentSourceHeader` at open, and a **completed** `ContentSourceEnvelope` only after matching completion proofs.
- Source sessions with unique ownership, explicit success finalization and abort/cancellation.
- Bounded lossless demand and full grammar/extractor finalization before success.
- No second generic `DataValue`, no source-schema authority in adapters, no implicit access at render time.

### What is not being claimed

- No Swift Content Collections repository has been created or modified by this packet.
- No Swift 6.4, Apple, Linux cross-architecture or WASI qualified build is claimed.
- No production `ContentSourceSession`, adapter or decoder is implemented here.
- Public Swift signatures, provider registries, resource accounting, filesystem/HTTP confinement, schema-lock mechanics and `JSONTransform` coupling remain pending actual qualification.
- The toy spike does not implement JSON/CSV, cryptographic digests, or complete three-stage receipt authority.

## How to use this

Ratify or amend the proposed AS-D decisions first. Resolve the remaining public API/ownership questions with an isolated Swift 6.4 consumer experiment. Only then draft actual implementation sprints for the Content Collections repository.
