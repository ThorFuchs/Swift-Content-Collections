# Private memory JSON root completion observation

The finite root extractor now returns a retained, attempt-bound local observation only after it has produced the root, drained the decoder to actual EOF and finalized the real memory provider. It keeps actual byte and unit counts separate from the one decoded document and one selected root. The observation verifies the exact provisional record against the same live attempt and concrete ledger; it cannot be constructed from caller reports or a matching source name.

The observation reserves its own live region before provider finalization. It follows the actual attempt and ledger after close. A quota failure, late input error, cancellation, abort, early finish or repeated finish cannot produce another observation. It is private and does not claim a public source envelope, coverage/consistency, host authorization, semantic acceptance or generation. See [the profile](../Contracts/memory-json-root-completion-v1.json) and the exact-source evidence for the bounded checks.

Public attempt identity, host-issued provider grants, completed stage receipts and coverage/cleanup remain necessary before the Acquisition coordinator can issue an envelope. Semantic closure, seals and pinned readers remain open, as do the selected S04 and rich-host gates.
