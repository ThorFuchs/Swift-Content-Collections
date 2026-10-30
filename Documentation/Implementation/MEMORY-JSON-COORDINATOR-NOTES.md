# Private memory JSON coordinator

An Acquisition-owned coordinator now drives the actual named finite memory JSON attempt through a package-only typed driver implemented in Formats. It retains the emitted root until real EOF and provider finalization, then validates the exact attempt-bound memory coverage. An optional observed raw digest follows the existing owner; it does not authenticate a source. The result is private local coverage, not a source envelope.

The coordinator excludes concurrent reads and finish across awaits, rechecks cancellation and state on return, preserves the first failure, and suppresses late records or coverage after abort. The real driver uses the same ledger, permits only one coordinator claim, and independently guards its own awaited stages. Each owner has an admitted control region. The route holds the root record through coverage so its native value and attempt remain live for retained aliases.

The public attempt ID, registry, non-memory host grant, public source session, qualified stage/consistency and cleanup receipts, source envelope, accepted generation, seal and pinned reader remain open. S04 and rich-host integration remain separate gates. See [the bounded profile](../Contracts/memory-json-coordinator-v1.json) and the exact-source test evidence.
