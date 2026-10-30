# Private named memory attempt

A private Acquisition owner now combines an admitted exact source name with its own finite, token-gated memory input. The existing private JSON reader can retain this owner for an explicitly supplied name. Retries create distinct live owners and use distinct demand gates; a token from another attempt cannot close the active operation. The same concrete budget retains the name, attempt control and actual input, and its first failure or cancellation remains authoritative.

This is a bounded in-process prerequisite, not the specified public or durable `ContentSourceAttemptID`. Object identity is only meaningful while owners are live. No host authorization, provider capability, public session, extractor, coverage, source envelope or accepted generation is issued. See [the profile](../Contracts/memory-source-attempt-v1.json). The existing unnamed private reader remains available with its previous semantics.

`SOURCE_ATTEMPT_001`–`006` exercise distinct owners, exact spelling, foreign ledgers and tokens, real gated input and JSON decoding, quota/cancellation, and retention after ledger close. Exact-source run evidence and previous returns are kept under `Evidence/runs`.
