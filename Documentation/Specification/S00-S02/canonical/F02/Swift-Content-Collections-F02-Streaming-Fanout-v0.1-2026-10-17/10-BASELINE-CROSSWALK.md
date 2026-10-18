# F-02 — Crosswalk to Predecessor Architecture and Current Swift-JSON

| Predecessor | Existing commitment | F-02 addition, not a replacement |
|---|---|---|
| Acquisition Constitution v0.1 `AC-001`–`AC-080` | Host authorization, decoder/extractor boundaries, bounded source ownership | Branch plan is assembled before opening source; no implied new grant |
| Acquisition Seam v0.2 | Unique session cursor; provider, decoder, extractor completion triad | One matched completed envelope may be cited by many branch receipts |
| Universal Source JSON factorization | Format-defined, exact JSON projection; general mapping happens only in JSONTransform | Union of source-native *selections* and routing does not add transform semantics |
| E2E 13-case gate `E2E-007` | One source may feed many target collections without inconsistent reread | Explicit group, union, view isolation, bounded dispatch and receipt model |
| F-01 Source Facts | `data` and opt-in `origin` separate bindings; provenance-derived identity not automatically data | Each branch independently requests origin facts, original source locator preserved |
| JSONTransform v1.7.0 Codex briefing | Proposed public transform engine with explicit named inputs, finite pull semantics | Async multi-branch handoff remains unqualified; no assumed public interface |
| Generation baseline | Immutable full generation, prior generation survives failed refresh | Branch outputs are provisional until ALL source/target obligations settle |

## Important semantic clarification

A `Source JSON` value is a **logical structural value**. With different authored native selectors, two branches may have different logical *views* of the same physical source JSON parse. The fanout coordinator must not declare the private selector union to be each branch's canonical input. This retains exactly one JSON structural model while permitting genuine source-level pruning and zero or more target consumers.

## Source basis

- Local: `/mnt/data/Swift-Content-Collections-F01-Source-Facts-v0.1-2026-10-17/01-ARCHITECTURE-CONTRACT.md` (first predecessor), `/mnt/data/Swift-Content-Collections-End-to-End-Stress-Test-v0.1-2026-10-17/FINDINGS-AND-AMENDMENTS.md` (F-02 origin).
- Local: `/mnt/data/Swift-Content-Collections-Acquisition-Seam-v0.2-2026-10-16/01-SEAM-ARCHITECTURE.md` (completion triad); `/mnt/data/Swift-JSON-v1.7.0-JSONTransform-Codex-Packet-2026-10-16/CODEX-BRIEFING.md` (future public API intent).
- Current pinned repo evidence from `ThorFuchs/Swift-JSON@f975ac1c5a18af9b422db0994cbc551fd37eee2f`: `JSONEventSequence.swift`, `JSONEvent.swift`, `JSONTopLevelArraySequence.swift`. Current public event APIs prove serial pull and provisional completion, **not** arbitrary nested selector fan-out.

No claim is made that any Codex train has implemented F-02 or that the v1.7 JSONTransform release has passed its planned gates.
