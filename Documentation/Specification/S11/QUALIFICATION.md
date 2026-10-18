# S11 qualification plan

50 requirements have 50 planned implementation scenarios. 202 source/provider expected cases plus 15 lifetime/control cases are specifications only; no Swift/native provider test was executed in this turn.

Run fixtures against real supplied-source and filesystem adapters, a controlled local TLS test server/resolver with explicit nonpublic test grant, and actual source databases built from the SQL recipes. Do not contact public fixture IPs. Invalid frames require raw server response fixtures, not a high-level client mock that silently repairs them. Exercise every short-frame byte split, bounded deterministic partitions for large bodies, partial reads, malformed last units, slow consumers, cancellation before/after each suspension and actual native cleanup.

Directory cases need real case/normalization-sensitive and insensitive volume lanes where available; report unsupported guarantees honestly. Test Linux openat2 required flags and absence without fallback. HTTP tests must inspect actual TCP peer, original TLS hostname, every redirect/page/retry and secret header behavior. Run replay fixtures with tampered bytes/partition/policy/Vary inputs. Native service stall tests must show capacity stays charged rather than allowing unbounded replacement work.

Execute SQL source recipes through the real isolated engine and registered policy, with integer boundaries, real/native kind changes, embedded NUL/invalid UTF8, BLOB, zero-row duplicate columns, table/view/vtab/extension/function restrictions, ordering and late transaction errors. Then rerun S09 storage qualification against the same selected CSQLite build; source policy and store transaction control are separate connections/contexts.

Use public Swift-JSON exact comparisons/JSONKey semantics and explicit object order; no Foundation/Double oracle for canonical equality. Expected error categories are semantic targets; S14 assigns stable wire diagnostic codes. Source artifacts, actual result/rejection reports, native profiles, toolchain/pins and reproducible commands belong in Codex return evidence. A mocked success report or already materialized JSON is not physical provider qualification.
