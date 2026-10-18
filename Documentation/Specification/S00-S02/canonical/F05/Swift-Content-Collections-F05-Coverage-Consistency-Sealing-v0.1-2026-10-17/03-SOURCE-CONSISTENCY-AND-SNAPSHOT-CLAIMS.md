# F-05 — Consistency, Revision Identity and Freshness

## 1. Reject the temptation of one global consistency grade

`observedComplete`, `revisionChecked`, `sourceSnapshot` and `coordinatedSnapshot` describe different facts. They are *not* an unquestioned total order. For example, stable bytes from one HTTP response do not establish a database read snapshot or consistency across independently paginated API responses.

The compiler records a **consistency evidence vector**, then evaluates the consumer's **policy predicates**:

| Dimension | Evidence required | What it cannot imply |
|---|---|---|
| Observed source completion | Provider/decoder/extractor receipts for admitted scope | Stable revision beyond acquisition |
| Integrity | Observed/checksummed bytes or verified expected digest | Trusted provenance or correctness of fields |
| Revision stability | An actual provider revision validation, immutable blob or checked content equality | Simultaneous view of distinct resources |
| Single-source snapshot | Transaction/cursor/snapshot contract with an attested scope/lifetime | Cross-provider common time |
| Coordinated snapshot | Trusted multi-resource snapshot coordinator/witness naming precisely the included sources and revision set | Freshness at future render time |
| Freshness | Separate host-specific age/currentness criterion with provenance, clock assumptions and acceptable lag | Completeness or schema qualification |

Policies are expressed as **predicates** such as `requireVerifiedScope: whole`, `requireRevisionPin: true`, `requireSourceSnapshot: true`, or `requireCoordinatedSnapshot: group XYZ`. An implementation may expose friendly profiles but must not discard the underlying evidence vector.

## 2. A few concrete cases

### Local immutable blob

A captured immutable blob with a verified digest can be replayed by many branches. It proves equality of bytes under the qualified blob store and digest algorithm, not automatically source authenticity. If one editor writes to the source path after capture, the generation remains a valid snapshot of the *captured* content; it is no longer necessarily the latest version.

### SQLite source

Within a read transaction in SQLite WAL mode, the reader has a stable snapshot; a later writer commit is not visible to that read transaction. To claim single-source snapshot for related tables, all relevant reads need the same qualified transaction/snapshot scope. Reading table A in one transaction and B in another does not establish a shared snapshot. SQLite's snapshot API can pin historical WAL snapshots in supported configurations; using separate databases or connections requires explicit coordination.

### Paginated remote catalog

Successful HTTP GET of page 1 followed by successful GET of page 2 gives two completed responses. `ETag` values for each page alone do not guarantee pagination consistency, prevent inserted rows shifting offset pages, or establish a common source snapshot. A server-issued stable cursor/snapshot token *may* provide the needed assurance if its documented scope and behavior justify it and are checked. Otherwise the seal explicitly says `selectedScope, perResponseObserved` with no common snapshot, or rejects under a stronger policy.

### Joined CSV + Markdown + authors

A successful materialization of all three inputs can satisfy a policy allowing per-source observations even if they were read at different times. If the author requires one coordinated snapshot across those distinct providers, the compiler must obtain real common-snapshot evidence from an authorized coordination mechanism or **fail**; matching timestamps, same request ID, or same human-chosen label do not suffice.

## 3. Policy composition and witnesses

Proposed `SourceConsistencyRequirements` are declarative predicates. A `CoordinatorWitness` is issued by a **trusted** mechanism and binds source IDs, authorized scopes, revision tokens and active lifetimes. It is *not* just a string that separate providers could print. Its verifier must be explicitly qualified and its absence a hard failure under strict policy.

If the compiler accepts a lower consistency level, it records exactly that fact. **A seal is a qualified statement about a constructed immutable result, not a claim that upstream systems were globally synchronized or are still unchanged.**

## 4. Rollback, retry and mutable sources

- A failed revision check invalidates the candidate, even if all JSON values happened to pass their schemas.
- Retrying another HTTP page does not repair the earlier pages' consistency evidence unless the complete policy is reestablished.
- F02 staged replay can restore exact stored values without rereading mutable upstream data; stage integrity is local evidence, not a provider snapshot.
- Plan and source-version fingerprints must include relevant source-selection profiles, decoder versions and declared consistency requirements, with no secret tokens in public manifests.
- Cache-reused immutable artifacts must carry sufficiently qualified source and dependency evidence for the current generation policy; a matching body hash alone is not an automatic full receipt.

## 5. Documentation and actual standards

- SQLite snapshot isolation: https://www.sqlite.org/isolation.html
- SQLite WAL and limitations: https://www.sqlite.org/wal.html
- SQLite snapshot API: https://www.sqlite.org/c3ref/snapshot.html
- HTTP entity tag validation: https://www.rfc-editor.org/rfc/rfc9110.html

No cross-source transaction implementation is included in this F05 packet. The Python model treats a coordinator witness as **trusted model evidence**, not a verified production attestation.
