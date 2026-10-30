# Optional memory-source byte digest

The private memory provider can now opt in to a raw SHA-256 of the actual immutable input, using the existing Crypto-backed digest primitive. The cursor first delivers its normal bounded chunks and reaches actual EOF; only then does it hash the same retained input and attach the observed blob ID to its local summary. The root completion and coverage owners carry that observation when requested. No hash is invented when hashing is not selected.

The full unreported Crypto work allowance and scratch are admitted before the call and debited even if it fails; output retention stays live with the resulting owner. The previous un-hashed path keeps its original budgets and bytes. A digest identifies observed bytes only: it does not authenticate a publisher, grant host authority, prove a cross-source snapshot or issue an envelope, seal or generation. See [the profile](../Contracts/memory-source-digest-v1.json) and exact-source tests.

Non-memory sources still require their explicit host-issued permits. The public attempt/session, stage receipts, declared coverage and consistency, bounded cleanup, semantic closure, seal and pinned reader remain open. S04 and rich-host integration remain separate gates.
