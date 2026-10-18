# Swift Content Collections: S03, S05 and S07 contracts

Version 0.1 • 18 October 2026 • specification milestone, not an implemented release

This packet advances the repository specification toward a complete SwiftPM scaffold and a Codex implementation handover. It specifies acquisition (S03), schema authority and effective descriptors (S05), and the dependency-independent body, resource and representation contracts of S07. The full repository is not yet implementation-ready.

The [previous S00–S02 packet](evidence/Swift-Content-Collections-S00-S02-Specification-v0.1-2026-10-18.zip) is included unchanged. It contains the reconciled architecture, package graph, 218 inherited detailed rules, all original source packets and their evidence. Extract that archive beside this packet when reviewing the complete baseline. This packet is an additive specification delta; [DECISIONS.md](DECISIONS.md) identifies the few deliberate refinements of earlier API sketches. Original source files are not silently rewritten.

## Reading order

1. [S03 acquisition contract](specification/S03-ACQUISITION.md), [API and state machine](specification/S03-API-AND-STATES.md), [authority and budgets](specification/S03-AUTHORITY-AND-BUDGETS.md).
2. [S05 schema lifecycle](specification/S05-SCHEMA-LIFECYCLE.md), [inference](specification/S05-INFERENCE.md), [effective descriptors](specification/S05-DESCRIPTORS.md).
3. [S07 bodies, resources and facets](specification/S07-BODIES-RESOURCES-FACETS.md), [representation pipeline](specification/S07-REPRESENTATIONS.md), [initial profiles](specification/S07-PROFILES.md).
4. [API ownership](API-OWNERSHIP.md), [integration gates](INTEGRATION-GATES.md), [qualification plan](QUALIFICATION.md), and [validation record](VALIDATION.md).

Normative terms: MUST is required; SHOULD permits a documented reason to differ; MAY is optional. Public Content-prefixed names are implementation targets, not claims of compiled Swift declarations. The sibling API evidence is pinned source inspection, not a release dependency lock. No placeholder implementation or empty Swift package is presented as ready software.

## Outcome

- S03 fixes observable ownership, termination, adapter registration and source-completion authority. An actor-backed public session is selected; Swift concurrency and backend cancellation qualification remain implementation gates.
- S05 fixes authority selection, inference profiles, freezing, effective annotation conflict rules and semantic sidecars. Existing public Swift-JSON validation annotations provide the intended integration route; dynamic-branch and completeness behavior still require consumer tests.
- S07 fixes preparation and trust boundaries, facet payloads and initial output policy definitions. Backend selection, physical encoding, resource delivery and Liquid projection remain assigned work.

The 16 root products from S02 remain unchanged. A pure budget interface is assigned to Core so Acquisition, Schema and Compiler can share one job ledger without a dependency cycle; active counters remain above Core.

Run `python3 verify_packet.py` from this directory to check packet structure, hashes, register references and literal examples. This is document QA. It does not validate production Swift behavior, HTML parsing, schema execution or recovery. See VALIDATION.md for the exact claims.

Next: S06 references/views and S08 candidate/generation lifecycle, followed by S09 persistence/read protocols. S04 can be completed when Swift-JSON publishes the pending JSONTransform contract. Actual backend decisions belong to S10/S11; manifests, limits, renderer integration and the final scaffold/handoff follow the programme register.
