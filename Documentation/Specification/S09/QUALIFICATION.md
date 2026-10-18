# S09 qualification plan

The 40 cases below are planned implementation acceptance work. The current packet executes only document/hash/literal and empty-DDL QA. No Swift, native backend, OS-lock, crash/power-loss, paging or GC proof is claimed.

| Check | Requirement | Trigger | Required outcome |
|---|---|---|---|
| Q-S09-001 | S09-R001 | fail/crash between payload writes and activation metadata | one-database authority never points at unstaged external data |
| Q-S09-002 | S09-R002 | wrong pragma/schema/feature/VFS at open | reject profile, never silently switch WAL/NORMAL or migrate |
| Q-S09-003 | S09-R003 | many small operations, full database, soft cache preference and host quota | cumulative caps/full error; no hard-cap claim from a preference |
| Q-S09-004 | S09-R004 | wrong store/nonce, missing lock file, foreign/unknown schema | typed rejection without new lock identity or fallback |
| Q-S09-005 | S09-R005 | external consumer tries package-only SHA; selected Crypto implementation | only public Crypto path; actual SHA vectors/budgets at pin |
| Q-S09-006 | S09-R006 | U64 above Int64.max, exact composed/decomposed names | BE8/exact BLOB round trip, no truncation/collation alias |
| Q-S09-007 | S09-R007 | same object ID supplied with changed frame/edges | compare and reject integrity conflict; no replace/update |
| Q-S09-008 | S09-R008 | raw digest/length differs from complete finalized tree input | finishBlob/seal rejected, not a partial success |
| Q-S09-009 | S09-R009 | empty/64KiB boundary, reordered/gapped/nonfinal-short leaves | canonical tree succeeds; bad range/frame/domain fails |
| Q-S09-010 | S09-R010 | max key/page sizes, internal singleton tail, duplicate table keys | canonical packing; duplicate/oversize fail without truncation |
| Q-S09-011 | S09-R011 | unverified SQL cache says absent but tree has member | verified table proof governs; mismatch is integrity error |
| Q-S09-012 | S09-R012 | missing/extra child row or wrong subtree offset in value directory | seal rejects index; small valid path reads only bounded proofs |
| Q-S09-013 | S09-R013 | unknown row profile/field/facet status or malformed descriptor knowledge | required codec fails, no best-effort metadata truncation |
| Q-S09-014 | S09-R014 | catalog omits target/artifact or includes own root-set digest | projection/closure fails; no self-hash fixed point |
| Q-S09-015 | S09-R015 | receipt payload is opaque unknown version or serialized native pointer | cannot seal required stage; actual owning codec required |
| Q-S09-016 | S09-R016 | materialization count unknown, first record useful, bad final source tail | charged staging/assembly; no source-prefix completion |
| Q-S09-017 | S09-R017 | freeze races close/cancel; all nodes durable but gate missing | at most one immutable seal; no selection/pin mutation |
| Q-S09-018 | S09-R018 | crash releasing stage holds after successful freeze | generation roots protect closure; only extra holds remain |
| Q-S09-019 | S09-R019 | two identical pending requests and same key with altered args | one executor/pending reply; altered binding rejected |
| Q-S09-020 | S09-R020 | concurrent CAS and bootstrap/evolution on same predecessor | one winner; full old/new authority/selection/receipt together |
| Q-S09-021 | S09-R021 | COMMIT IO/cancellation/ack loss and failed status query | committed or explicit unknown; no false definitely-not-committed |
| Q-S09-022 | S09-R022 | G1 receipt retried after G2/current and G1 payload collection | original bounded receipt returned; G2 unchanged; quota does not expire key |
| Q-S09-023 | S09-R023 | pin/open races retirement and active switch | one consistent eligible generation with pin, or explicit failure |
| Q-S09-024 | S09-R024 | small subtree, oversized whole root, foreign generation handle | complete bounded subtree/limit error/generationMismatch |
| Q-S09-025 | S09-R025 | getter invoked after preparations and source/store access instrumented | zero IO/evaluation/conversion; known-name availability stays explicit |
| Q-S09-026 | S09-R026 | page has some entries then next is too large; first too large | correct next continuation or error; no partial entry/implicit cursor advance |
| Q-S09-027 | S09-R027 | mutated/foreign/stale continuation and forged checksum | binding/limits checked; checksum does not grant read authority |
| Q-S09-028 | S09-R028 | scope close wins while read suspended; worker connection reused | no late result or wrong-operation interrupt; bounded cleanup |
| Q-S09-029 | S09-R029 | export JSON/Data then release handles and mutate native copy | owned resident bytes valid; no borrowed storage; delivery budget not reset |
| Q-S09-030 | S09-R030 | parent closes but child handle lives in another task | pin/shared activity remain until last lease owner |
| Q-S09-031 | S09-R031 | stale heartbeat/PID or process kill while others read | no online pin expiry; EX fence required for stale cleanup |
| Q-S09-032 | S09-R032 | lock file replaced, forked state, child unlock or SH-to-EX conversion | native profile rejects misuse; private owner never releases another lease |
| Q-S09-033 | S09-R033 | generation eligible for retirement but a reader/pending activation exists | retirement refused; physical collection waits for quiescence |
| Q-S09-034 | S09-R034 | old content collected while its frozen schema remains current | authority/schema dependencies retained independently |
| Q-S09-035 | S09-R035 | mark budget exhausted, missing root edge, corrupt frame | stop before sweep; never collect from partial/unverified marks |
| Q-S09-036 | S09-R036 | crash after each detach/layout/edge/object sweep batch | durable maintenanceRequired and retained closure; idempotent exclusive recovery |
| Q-S09-037 | S09-R037 | hot journal, active corruption, readable older generation | qualified SQLite/app recovery or explicit failure; no fallback selection |
| Q-S09-038 | S09-R038 | leftover pending owner after exclusive fence versus committed receipt | only actual noncommit becomes abandoned; committed receipt preserved |
| Q-S09-039 | S09-R039 | unknown schema, raw live copy or requested online migration/backup | explicit unsupported capability; no automatic identity/pin reset |
| Q-S09-040 | S09-R040 | memory/native outputs and custom backend without atomic pin/CAS | logical outputs agree; unsupported backend capability rejected |

## Implementation exit evidence

Use real Swift 6.4 external consumers and the selected SQLite/Crypto pins. Compare memory/native and incremental/full logical products under identical admitted plans/evidence. Verify every wire/version/domain and error boundary with actual codecs. Exercise max-key, chunk/table boundaries, absent keys, arrays/object order, precise numbers, metadata limits and corrupted proof paths.

Run native multi-process tests for pin/selection/retirement, shared/exclusive lock lifetime, final handle release, request races, unknown acknowledgements and interrupted maintenance. Crash-inject each transaction/maintenance boundary. Separate process death, OS crash and power-loss/storage fault claims and publish the actual VFS/filesystem assumptions. A Linux Python sqlite3 DDL parse is none of those tests.

Qualify the short-transaction schedule, busy/cancellation deadlines, connection ownership, root/index audit, database/request capacity and retained-handle effects. Record throughput/space costs against representative corpus sizes; do not infer constant memory/latency or 100k-entry performance from the layout design alone.

Native flags/IDs/roots must be verified before accepted Core handles are minted. No implementation may replace unknown profile data, failed validation or absent required artifact with an empty value to pass the tests. S04/S13 actual semantic payload codecs and S14 numerical defaults remain integration work.
