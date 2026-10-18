# F-05 — Immutable Manifest, Seal, and Activation

## 1. Two transitions, two different meanings

- **Seal:** all mandatory source and content checks completed; artifact set and generation manifest are frozen/verified and cannot change. A sealed candidate can exist without being current.
- **Activate:** choose one sealed candidate as the new active generation via an atomic, generation-version-checked commit. Readers pin the resulting active handle. This operation must not partially change schema authority or source-to-target mappings.

State sketch:

```text
Planned → Acquiring → Materializing → Qualifying → Prepared → Sealed → Active
       ↘ failure/cancel  ↘ failure    ↘ failure     ↘ conflict
          Aborted           Aborted      Aborted      Unactivated
```

`Sealed` candidates may be disposed of, retried under compatible policies, or subjected to expiry. An unactivated sealed candidate is not an automatically current generation. Active generations may become *superseded* but remain available to pinned readers.

## 2. Manifest minimal fields

- Versioned format and explicit digest/encoding algorithm (no unstated cross-language numeric canonicalization).
- Immutable `GenerationID`, `BuildID`, `PlanFingerprint`, producing compiler/adapter/JSONTransform/schema-engine versions and meaningful configuration digest.
- Declared generation scope; names and `document`/`records` root modes for owning collections; count and immutable artifact identifiers.
- Every target's compiled schema identity, authority (authored/declaration/bootstrap/frozen), inference evidence/strength identifier, and semantic qualification receipt.
- Source-envelope references with exact coverage, projection, selection, revision/snapshot and integration evidence; no credentials or raw private paths.
- Fan-out dispatch and materialization completion digests, dependency ledger/absence/membership closure proof.
- Derived views, order policies, reference verification and qualified representation/asset identities.
- Policy identifier, source consistency acceptance verdict and separate freshness (if any), resource/accounting summary and seal verifier revision.
- Checksums of every immutable blob and a **closure check** that all referenced blobs and schemas are available before activation.

An artifact digest verifies bytes according to an exact, versioned format. It does not authenticate a publisher without an appropriate trust mechanism, prove snapshot consistency, or establish semantic correctness. A content-addressed blob store may be used, but is not a constitutional requirement.

## 3. Activation as compare-and-swap

Provisional API behavior:

```text
activate(seal: S, expectedActive: G0)
  check S is sealed and artifact closure is durable/available
  in one storage atomicity boundary:
      if currentActive != G0: reject conflict
      publish manifest S and its schema pins
      set currentActive = S.generationID
  return activation commit evidence
```

If two builds both based their work on G0 and one activates first, the other MUST NOT blindly overwrite it. It may reject or undergo an explicit rebase/requalification (especially of schema evolution and dependencies). `actor` isolation alone is not sufficient to guarantee multi-process crash safety; the physical store needs a real compare-and-swap transaction or qualified equivalent.

A stable generation handle pins **all** Content Collections, descriptors, indexes, views and representations from one immutable manifest. A rendering request must not fetch authors from the current G1 pointer and articles from a previously pinned G0 pointer.

## 4. One credible but not mandatory physical strategy

A single SQLite database can transactionally store small manifests, schema pins and an active generation pointer. Immutable large blobs may be staged externally **only if their durability and digest verification are completed before** the activation pointer can reference them; otherwise pointer atomicity does not prevent dangling data. Another backend may use a single atomic manifest-pointer replacement with properly qualified filesystem durability and concurrent-writer coordination.

The attached Python/SQLite proof demonstrates **single-database**, process-abrupt-exit pre/post-commit behavior under local conditions and WAL reader snapshot isolation. It does not qualify cross-filesystem renames, attached-database WAL multi-file transactions, storage APIs on all Apple/Linux/WASI targets, storage driver failures, corrupted block devices, or power loss. SQLite documentation explicitly limits multi-attached-database WAL transaction atomicity to individual files.

## 5. First-run schema freeze is in the same transaction

If G1 creates the first inferred schema, ordinary readers of G0 see the old schema authority, not a premature G1 schema. On G1 activation, the new schema pin is made visible with G1. Failure before commit leaves both old generation and prior schema state intact; recovery after commit sees both new generation and new schema revision. A concurrent bootstrap competitor cannot silently override the first accepted schema.

## 6. Orphan staging, crash recovery and retention

- Crash before seal: discard/recover candidate scratch; never change active pointer.
- Crash after seal but before activation: sealed artifact may remain recoverable but not active; garbage-collect only after retention/ownership checks.
- Crash during activation: storage must recover to **exactly one** valid active pointer, either old or new, with matching schema and artifact closure.
- Crash after commit before acknowledgement: caller may not know activation succeeded; retry requires idempotent generation identity/commit-id semantics and fresh pointer inspection, not an assumed rollback.
- Superseded generation: preserve immutable blobs needed by pins, history/retention policy and active readers; garbage collection must not make a live handle dangling.
- Hash mismatches or missing sealed blobs on recovery are explicit **integrity failures**, not fallback permission to serve a partial generation. Recovery/fallback to last verified predecessor needs an authored, auditable policy.

## 7. Separation from downstream publication

Content Generation activation and publishing HTML to a multi-file tree are different atomicity domains. A host may construct a separate immutable **PublishedRelease** from a pinned generation, perform routing/collision/HTML context checks, and switch its own release pointer atomically if its storage permits. Failure of a website deploy does not retroactively make the sealed content invalid; it is a separate publisher failure.

## Primary source links

- SQLite atomic commit: https://www.sqlite.org/atomiccommit.html
- SQLite WAL and snapshot reads: https://www.sqlite.org/wal.html
- SQLite multi-file WAL limitation: https://www.sqlite.org/wal.html
