# Gates after S09

S09 fixes physical container bytes, coordination schema, native transaction/lock/pin strategy and the read/maintenance contracts. It does not claim native Swift code or fault qualification has executed.

| Gate | Owner | Exit evidence |
|---|---|---|
| S09-CODECS | Storage implementation | Real SCCV/SCCK/SCCP/SCCT/SCCC round trips, table absence/range proofs, row/profile validation and full root/catalog projection verification |
| S09-NATIVE | SQLiteStore / S15 | Actual SQLite/Crypto/toolchain pins, checked pragma/VFS/lock behavior, external-consumer builds and native process/OS/storage fault matrix |
| S09-LIFETIME | Storage implementation | Pin capture/close races, retained handles, crash-stale rows, exclusive maintenance exclusion and finite GC recovery |
| S09-DISPOSITION | Storage implementation | Coupled CAS/schema/request journal; duplicate requests, lost acknowledgements, cancellation/IO failures and historical receipt replay |
| S04-TRANSFORM | Swift-JSON sibling / Compiler | Actual public stream/cardinality/work and view membership contracts; no local evaluator |
| S05-SCHEMA | Schema implementation | Complete successful/dynamic annotations and supported constraint knowledge at selected sibling pin |
| S10-FORMATS | Format products | Parser/converter/HTML/URL backend choices, native-kind mappings, supported grammar and licences/pins |
| S11-PROVIDERS | Provider products | Filesystem/HTTP/database grant and source-consistency/cancellation profiles |
| S12-LIQUID | Dedicated sibling | Actual closed prepared SystemValue/View and representation-context/publication bridge |
| S13-AUTHORING | Compiler/CLI | Canonical plan/policy/program payload codecs and Swift/manifest equivalence; S09 must reject unknown required payload profiles until then |
| S14-LIMITS | All owners | Finite operational defaults below format ceilings, cumulative native allowance bridges and diagnostic/commit-disposition envelopes |
| S15-S16 | Root repository | Platform/CI/locks/licences, scaffold/AGENTS and complete phased Codex handover |

Native V1 is deliberately local, single-database, rollback-journal and quiescent-GC. Online physical GC, WAL, external authoritative blob storage, distributed/read-only store and streaming resource APIs need separately specified profiles; they are not silently pending parts of a V1 getter. Backup/migration capability is explicit and no automatic schema upgrade is implemented for nonexistent earlier store versions.

Continue with S10. Actual format/backend decisions can now target concrete artifact/read/store boundaries. Narrow early proofs remain reserved for an architecture-changing uncertainty; normal codec/concurrency/crash/paging/accounting tests are implementation acceptance work.
