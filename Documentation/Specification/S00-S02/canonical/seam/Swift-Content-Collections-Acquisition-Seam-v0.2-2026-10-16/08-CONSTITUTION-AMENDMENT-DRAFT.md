# Proposed acquisition constitutional clarification — v0.2 delta

**Not yet ratified.** This is a minimal amendment proposal for the existing 80 AC rules, not a wholesale replacement.

## Clarify AC-017 (source session)

A source session is a single-owner, single-attempt, invocation-owned read authority. It exposes provisional source/header information and a demand-driven cursor or direct-record transport, but **not** a completed source envelope. The session has a distinct success finalization and abort/cleanup path; only success finalization may contribute provider completion evidence.

## Clarify AC-019 (no early success)

Provider EOF, decoder grammar finalization, and extractor finalization are **independent** necessary conditions of completed acquisition. If an application has selected enough records early, the remaining input must still undergo the required validity checks before the coordinator can issue a completed envelope. An already terminal failed/cancelled attempt aborts rather than draining to claim success.

## Clarify AC-021 (observable count)

The immutable completed envelope records counts actually consumed/decoded/extracted, their measurement scope, parser and extraction profile identities, matching attempt provenance, and final completion evidence. Provisional headers/observations cannot be represented as complete. Structured-record providers substitute an explicitly qualified record-protocol finalization rather than an imaginary byte decoder completion.

## Clarify AC-024/025/026 (ordering and revision)

Deterministic record enumeration is defined **conditional on the same observed source snapshot**. Completion does not imply multi-source transactional consistency. Digests of observed bytes and weak external source tokens are different kinds of evidence; snapshot assertions require a provider-verified mechanism.

## Clarify AC-029/037/039/040 (decode/extract boundary)

A format decoder owns grammar and final EOF verification. The extractor owns source-record selection, body/resource splitting and extraction cardinality/uniqueness checks. `ContentSourceRecord` is always unqualified, with source locator and provenance references, and never directly becomes a Content Entry. Normalization into exact JSON and schema authority remain downstream.

## Clarify AC-060–069 (single ledger, terminal states)

Each source session and the aggregate build use finite declared budgets. A producer must not silently drop records, spin on empty chunks, or buffer without a bound. A canceled or failed session cannot resume under a new budget and later produce a completed envelope. A new attempt is a new read with a distinct attempt identifier and separately accounted costs.

## New recommended terminology

- **`ContentSourceHeader`** — provisional immutable metadata at open.
- **`ContentSourceSession`** — unique in-flight cursor and resource ownership.
- **`ContentSourceRecord`** — unqualified source-oriented record.
- **`ProviderCompletion`** / **`DecoderCompletion`** / **`ExtractorCompletion`** — stage evidence from a single attempt.
- **`ContentSourceEnvelope`** — completed immutable acquisition evidence issued by coordinator.

This vocabulary is proposed for architecture ratification; final Swift type names and library visibility remain implementation-open pending strict Swift 6.4 proof.
