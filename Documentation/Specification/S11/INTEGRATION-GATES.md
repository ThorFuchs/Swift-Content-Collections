# Implementation and integration gates

| Gate | Owner | Required evidence |
|---|---|---|
| Supplied/single/set coordination | implementation/S15 | Real Swift isolation/ownership, no source prefetched Task, independent child framing/receipts, aggregate limit and late-tail cases |
| Filesystem | implementation/S15 | Darwin/Linux FD and exact-name behavior, Linux openat2 flags/no fallback, hardlink/symlink/mount/rename/type races, mutation and final membership scans |
| Network authority | implementation/S15 | Actual DNS result set and numeric connect path, rebound/mapped/mixed peer cases, TLS hostname/trust/ALPN before credentials, no proxy/redirect/cache inheritance |
| HTTP codec bridge | implementation/S15 | Strict real NIO header/framing limits and bounded multi-body batch; malformed frames/status/close/cancel cases; identity coding policy |
| Page/retry/replay | implementation/S15 | Real local controlled TLS fixture server, Link grammar/cycles/caps/late failures, fresh opening IDs, Retry-After and bound 304 replay |
| SQLite source/store engine | S15 | Exact maintained amalgamation/compile/prefix/license inventory; source authorizer/native rows/transaction/namespace tests and every S09 DDL/durability/read-pin/GC scenario |
| Native worker services | implementation/S14/S15 | Bounded stalled libc/file calls, retained slots/FDs/leases, no late connect/record, bounded shutdown dispositions |
| Source payload/plan lowering | S13 | Register closed source-facts/unit inventories in S09 evidence/manifest profiles; canonical admitted source options/grant references/query registration bytes |
| JSONTransform | sibling/S04 | Actual public API, membership/token channels and semantic payload codecs; no invented evaluator |
| Renderer | S12 | Real public Swift-Liquid SystemValues/Views/qualification placement and separate adapter distribution |
| Full repository delivery | S14–S16 | Finite defaults/diagnostics, Swift 6.4/native platform matrix, root manifest/dependency pins/CLI and Codex scaffold acceptance commands |

No runtime provider capability is qualified by this packet. Unsupported stronger confinement/snapshot/preemption/transport requirements fail explicitly. The full repository remains short of implementation readiness until the remaining chapters/integration gates are completed.
