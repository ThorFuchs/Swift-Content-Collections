# Annex C — Completion, cancellation, consistency and failure semantics

## C.1 Formal completion requirements

Let `P` be provider completion, `D` decoding completion (or independently typed direct-record completion), `X` extraction completion, and `Q` the acquisition policy consistency/authority checks. Then:

**EligibleEnvelope = P ∧ D ∧ X ∧ Q.**

All four conditions must be successful *for the same source attempt and compatible profiles*. A signature/count check and attempt-identity check are required in the coordinator. `nil` from the provider's underlying iterator is **not** equivalent to `P` unless the provider's required EOF/transport checks have also completed.

The completed envelope is a capability-like value issued only by the library's acquisition coordinator; its initializer is not public. No `isComplete = true` Boolean from a registered source provider is accepted without qualifying stage receipts. A provider is trusted host code but not unilateral semantic authority.

A successful **generation** additionally requires all selected source envelopes + normalized JSON admission + schema and semantic qualification + generation sealing. Do not conflate this with `EligibleEnvelope`.

## C.2 Source session phase contract

| Phase | Allowed operation | Forbidden interpretation |
|---|---|---|
| `planned` | Resolve specifications and obtain host grant | No I/O before grant |
| `open` | Open one authorized attempt, emit provisional header | Header is not completion |
| `reading` | Single-reader `next()` under demand/budget | Delivered prefix isn't complete |
| `draining` | Finish *required decoding/extraction* after early selection | Drop-the-stream isn't drain |
| `providerEOF` | Finalize transport/checksums/counts/revision | Provider receipt isn't decoder success |
| `decoderFinal` | Verify incomplete buffers/grammar/character encoding | Decoder receipt isn't extraction success |
| `extractorFinal` | Verify cardinality, fields and selection rules | Still no schema-certified entries |
| `completed` | Issue immutable envelope; release source resources | No continued session reads |
| `failed` | Abort/cleanup, record primary/secondary errors | No completed envelope |
| `cancelled` | Cooperatively cancel and close, preserve cancellation cause | No successful EOF |

A one-shot `readAll()` or `for await` convenience is possible only if it owns the complete stage contract and returns a receipt; it cannot simply collect elements and assume that iteration termination validates decoder/extractor state.

## C.3 How a downstream short-circuit should behave

Example: a JSONTransform plan wants the first matching article. Once the first matching article is produced:

- The semantic selection may be **done**.
- The source read and its JSON/NDJSON/CSV decoder may be **not done**.
- Before a successful build commit, the coordinator must drain remaining required data through all syntax and extraction validation stages, respecting budgets and cancellation.
- The only optimization that may skip unread material is a declared source/profile that gives a **separately qualified subset read** with adequate source completeness/consistency contract; it must not masquerade as whole-source acquisition.

If the rest contains malformed bytes, a changed revision, an invalid UTF-8 sequence or a short malformed row, the candidate build fails. Already collected candidates are discarded as publishable results (diagnostic observations may be preserved under quotas).

If a transform itself already failed, the coordinator should abort and close promptly; draining to derive additional syntax errors is unnecessary unless a separate diagnostic operation is explicitly requested.

## C.4 Multi-source consistency

Source A: `authors.json` and Source B: `articles.csv` may both complete with strong byte digests and still be **mutually inconsistent** if they were updated at different times. Source integrity != cross-source snapshot.

The generation should record at least:

- per-source observed revision evidence and read mechanism;
- per-source consistency category (`unknown`, `singleRead`, `repeatableRead`, `snapshotVerified`) grounded in actual provider behavior;
- cross-source build consistency (`independentCompletedSources` versus an explicitly qualified coordinated snapshot);
- any declared dependency/referential checks performed by the semantic compiler.

A completed build can truthfully say "all selected inputs were fully observed and their content was sealed in one immutable generation" without saying "all upstream systems were atomically read at one moment."

ETags are categorized by actual strength; file `mtime` is at best weak evidence. A content digest attests accepted bytes, not pre/post read stability. Database transaction snapshots or versioned HTTP pagination can support stronger claims, but need concrete provider evidence.

## C.5 Revision changes and retry

If the selected policy requires repeatable/snapshot reading, and a provider detects changed revisions mid-read, it must reject that attempt. A retry is permitted only when explicitly configured with bounded attempt count, fresh budget accounting and a new attempt ID. It must not silently stitch different attempts' records, suppress earlier failures, or reuse a stale completion receipt.

For a weaker profile, changed/unknown revision evidence can be recorded without claiming repeatability *only if that weaker profile was explicitly authorized*. The resulting envelope remains source-observation evidence rather than a snapshot proof. The host policy chooses whether the content build may proceed with that quality of evidence.

## C.6 Finite resource accounting

Require both a source-scoped and an aggregate build limit for supported domains:

- byte acquisition, decoded bytes, maximum chunk size and source-native materialization;
- parser work/depth, pending field/line bytes, string scalars and number digits;
- records, extracted output cardinality, internal queue depth and concurrent active sessions;
- schema hints, body/resource references, diagnostics retained;
- host-provided deadline, retry count, HTTPS redirect/page count or database cursor rows;
- final sealed generation size/materialization where bounded by policy.

A prospective record's size should be checked before large allocations where possible. No host callback/remote instruction-time bound can be inferred from a local logical work counter. Resource exhaustion is terminal for that attempt; a new quota may not be silently substituted midstream to 'recover' it.

**Backpressure:** A pull cursor must not schedule arbitrary ahead-of-demand work; async callback producers use bounded, non-dropping buffers and await capacity. For sources that cannot pause, the adapter must enforce a documented bounded limit and fail or use a separately qualified spool mechanism. Silently dropping records is never an acceptable default.

## C.7 Cancellation and termination hierarchy

On cancellation or failure:

1. Latch the first decisive failure/cancellation for classification.
2. Stop issuing source demand and stop producer tasks.
3. Cancel/close provider resources according to the transport profile.
4. Release owned parser buffers and incomplete extraction records.
5. Preserve bounded secondary cleanup errors and exact stage ownership.
6. Prevent envelope generation and generation activation.

Cancellation must not be converted to an ordinary `.none` record, successful iterator EOF or automatic missing-field default. A platform that cannot interrupt an in-flight blocking read must disclose that limitation and not promise prompt cancellation.

## C.8 Output and provenance

Candidate `ContentSourceRecord`s can be streamed into staging data structures and normalization before source completion, subject to finite budgets. The compiler may retain them, but **cannot publish them**. Final `ContentSourceEnvelope` contains a pointer to the observed attempt and provenance graph; it need not repeat every record's location and descriptor byte-for-byte.

A source's last observed record ordinal is not a cryptographic digest; a generic `[JSON]` equality check is not source integrity; and an updated file URL or database primary key is not evidence of source temporal consistency. Each evidence field must name its actual measurement and coverage.

## C.9 Explicitly out of scope for v0.2

This design does not choose the filesystem confinement syscall sequence, an HTTP client, OAuth, database transaction API, a canonical archive format, cryptographic digest implementation, or a global incremental caching strategy. It requires those future implementations to satisfy the same explicit evidence/authority contract.
