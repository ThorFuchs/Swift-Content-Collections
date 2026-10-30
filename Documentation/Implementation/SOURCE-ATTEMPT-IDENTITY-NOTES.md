# Live source-attempt identity

`ContentSourceAttemptID` is now a public, opaque Acquisition-owned value. The actual private memory-attempt owner issues a distinct live identity for each opening; copying an ID preserves equality, and holding it retains its admitted identity region and ledger ancestry after the attempt or scope closes. The actual root record and local coverage carry the same identity. There is no public constructor.

This is a deliberately limited in-process identity, not a durable or serializable source-attempt ID. It has no string or byte encoding and cannot yet bind persisted evidence, a build/plan revision or a public source envelope. The public source session and its registered, authorized issuance path remain unimplemented. [The profile](../Contracts/source-attempt-identity-v1.json) records this scope and the separate persistent allocation work.

Existing untracked owner files and historical specification packets remain unchanged. S04, rich-host, native, seal and reader gates remain open.

The [scoped status](source-attempt-identity-status-v1.json) records the actual partial declaration separately from the inherited task map; assignment of the owner to T08 is not full API or task acceptance.
