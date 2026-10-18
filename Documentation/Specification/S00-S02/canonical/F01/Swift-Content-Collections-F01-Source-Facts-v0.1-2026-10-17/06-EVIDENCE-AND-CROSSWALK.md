# Evidence and Crosswalk to Earlier Decisions

**Source basis:** Existing project architecture and stress-test documents, not a fresh implementation audit. Statements tagged *proposal* below are new judgments; they are not claims that the earlier docs or source code already implemented F-01.

## Existing project evidence

- `Swift-Content-Collections-End-to-End-Stress-Test-v0.1-2026-10-17/FINDINGS-AND-AMENDMENTS.md`: F-01 and E2E-006 explicitly isolate provenance-derived identity from mapping-visible metadata-as-JSON.
- `.../cases/UC-05.md`: file-derived ID works via provenance, while a source-path-derived *content field* needs an admitted metadata JSON input.
- `.../cases/UC-03.md`: keyed JSON object entries must carry JSON keys into resulting record identity through the generic transform, not the source-provenance interface.
- `.../cases/UC-06.md`: ancestor metadata and navigation processing stay after JSON projection and require dependency tracking (future F-03).
- `.../cases/UC-09.md`: cross-source article/author joins require source-aware provenance and consistent acquisition guarantees (future F-02/F-03/F-05).
- `Swift-Content-Collections-Acquisition-Constitution-v0.1-2026-10-16/annexes/A-SOURCE-CONTRACTS.md`: explicit `ContentSourceID` versus `ContentSourceRecordLocator` versus `ContentEntryID`, redaction and host grant principles, versioned input facts.
- `Swift-Content-Collections-Acquisition-Seam-v0.2-2026-10-16/03-DECODER-TO-RECORD-HANDOFF.md`: each source record retains a locator and lineage, no new general-purpose recursive value model.
- `Swift-JSON-v1.7.0-JSONTransform-Codex-Packet-2026-10-16/CODEX-BRIEFING.md`: planned public transformation API with explicit bindings and caller-provided `input`/`inputs`, no ambient I/O. This is a **briefed intention**, not successful runtime qualification.

## Reconciliations

- Earlier acquisition-seam drafts mentioned format-native typed candidate cells; the **later** universal Source JSON decision supersedes using those source-native typed cells as a general-purpose common value tree. The decoder may still internally handle non-JSON-native constructs before qualifying its JSON projection or rejecting it.
- The early model used `ContentSourceRecord` as a provisional item; the newer model treats the record's `JSON` as the canonical source-facing value with independently typed origin and evidence. This chapter proposes how to bind a *subset of that origin* as an optional JSON value without changing the source projection.
- Prior designs distinguish a Content Entry index from canonical JSON; a source-derived ID follows that prior distinction. A target `id`/`slug` field only exists if authored materialization places it there.
- Sources that do not contain a trustworthy, stable path must not acquire such a path merely because a generic manifest field exists.

## Independent reasoning added in F-01

The logical-channel model, explicit safe profile allowlists, cross-platform logical-relative-path guarantee, two-key authorization for path publication, and origin dependency requirements are **new architectural proposals** derived from the prior F-01 finding. All require eventual tests in the Swift compiler and provider stack.
