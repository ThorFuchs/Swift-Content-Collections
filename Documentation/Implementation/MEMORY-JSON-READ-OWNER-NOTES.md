# Private memory JSON operation owner

Formats now has a private owner that composes the actual token-gated Acquisition
memory input with the selected public JSONStreaming document decoder. It binds
each decoder pull to a private demand token, rechecks its own exclusive state
and ledger after suspension, and waits for actual decoder EOF and memory cursor
finalization before returning local counts. Those counts are observations, not a
completed source envelope. The [profile](../Contracts/memory-json-read-owner-v1.json)
records its finite scope and the remaining authority boundaries.

`JSON_OWNER_001`–`007` exercise actual valid root and provider finalization,
early and repeated finish, late invalid input, concurrent demand/finish, abort
after decoder return and after provider finalization, cancellation first cause,
retained output lifetime and pre-admission quota refusal. The combined real
Acquisition/Formats harness passed 43 Swift Testing cases on Mac arm64 debug.

This is not a public source session: source/attempt identity, host
registry/authorization/grant, extractor receipts, coverage/consistency and
bounded cleanup report remain open. Compiler and Schema semantic closure, typed
artifacts, seal, pinned reader, S04 migration, rich host and native/release
qualification are also still open. No public owner or ordinary target edge was
moved.
