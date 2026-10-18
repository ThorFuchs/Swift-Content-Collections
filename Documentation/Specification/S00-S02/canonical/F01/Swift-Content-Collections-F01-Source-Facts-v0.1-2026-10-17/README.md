# Swift Content Collections — Architecture Boundary F-01

**Source Facts and Materialization Input Binding · v0.1 · 17 October 2026**

This package resolves the **logical contract** for F-01 uncovered by the 13-case source-to-seal architecture stress test: making source-derived metadata available to an authored JSON materialization **without altering Source JSON or creating another transformation language**.

## Suggested reading order

1. [01-ARCHITECTURE-CONTRACT.md](01-ARCHITECTURE-CONTRACT.md): architecture, invariants, source/evidence separation, identity semantics, typed failures and proposed amendment.
2. [02-PROPOSED-API-AND-MANIFEST.md](02-PROPOSED-API-AND-MANIFEST.md): non-executable mapping sketches and path/root policy.
3. [03-CASE-REPLAY.md](03-CASE-REPLAY.md): which of the original 13 cases does F-01 directly address, and what remains deferred.
4. [04-QUALIFICATION-MATRIX.md](04-QUALIFICATION-MATRIX.md): 26 proposed qualification scenarios and release gates.
5. [05-DECISIONS-AND-OPEN-QUESTIONS.md](05-DECISIONS-AND-OPEN-QUESTIONS.md): 14 recommended decisions, seven implementation-open questions and the four next chapters.
6. [06-EVIDENCE-AND-CROSSWALK.md](06-EVIDENCE-AND-CROSSWALK.md): sources, superseding decisions, and distinctions between facts and proposals.
7. `fixtures/`: exact illustrative JSON inputs/outputs and model scenarios; `proof/verify_model.py`: independent **Python** check of limited fixture invariants, not a Swift engine test.

## Central contract

**The adapter yields exact source data as `JSON` and keeps source facts in independent evidence. The compiler may explicitly expose an authorized, versioned subset of those facts as a separately named JSON input to the same public `JSONTransform` evaluator. Independently, an authored identity rule may obtain a ContentEntryID from provenance without writing it into canonical content JSON.**

This chapter makes no claim of an implemented `ContentCollections` repo, a qualified Swift-JSON 1.7 `JSONTransform` public API, a tested Swift 6.4 session, or actual streaming performance. The included oracle tests are illustrative and intentionally narrow.
