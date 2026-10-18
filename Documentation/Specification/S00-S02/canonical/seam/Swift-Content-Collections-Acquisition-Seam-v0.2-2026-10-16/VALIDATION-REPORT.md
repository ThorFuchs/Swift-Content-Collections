# Acquisition Seam v0.2 — Validation report

**Date:** 2026-10-16.  
**Evidence class:** Static architecture packet plus *narrow standalone Swift language feasibility*, not product implementation or release qualification.

## Static packet integrity

- Source document and attachment basis reviewed: Acquisition Constitution v0.1 (AC-001–080), Annex A–F, decision register and earlier legacy source audit.
- Markdown and Mermaid diagrams, illustrative JSON structure, document references and source example paths checked.
- The packet contains **14 proposed decisions**, **12 open questions**, and **40 proposed acceptance scenarios**.
- All attached SourceSeamProof/GenericCursor/NegativeDoubleFinish Swift sources are standalone conceptual experiments rather than committed package source.

## Actual Swift toolchain execution

Host `swift --version`: Swift 6.2.1, Linux x86_64. Compiler options: `-swift-version 6 -strict-concurrency=complete -warnings-as-errors -parse-as-library`.

Observed positive `SourceSeamProof.swift` output:

```text
PASS: early finish rejected
PASS: late-tail decoding failure after useful prefix
PASS: complete provider AND decoder receipts
PASS: provider EOF alone insufficient; decoder tail rejected
```

Observed positive `GenericCursor.swift` output:

```text
PASS generic cursor; count=2
```

`NegativeDoubleFinish.swift` rejected at module compilation with the expected `consumed more than once` error.

**Limitations:** Swift 6.4, Apple target builds, public SwiftPM API integration, true strict JSON/CSV decoding, provider security, budgeted stream implementation, three-way complete-envelope construction, cancellation and performance were not tested. The spike models the *feasibility* of noncopyable ownership and separation of provider vs decoder completion, not a real acquisition implementation.

The ZIP archive is assembled from the files in this directory; its per-file SHA-256 manifest excludes itself. Run `verify_packet.py` as a static packet check.
