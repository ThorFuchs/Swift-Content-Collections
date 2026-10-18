# F-03 — Proposed Qualification Matrix

**Proposed tests; not all executed.** Model tests (where present) are tagged `M`. `I` means future real Swift-JSON/JSONTransform integration. `P` means future performance/portability/evidence gate. IDs are stable for the F-03 chapter.

## Q1 — Compilation-plan semantics

| ID | Scenario | Gate |
|---|---|---|
| F03-Q01 | Every source and derived target declared before open | M/I |
| F03-Q02 | Unknown target reference rejected before open | M/I |
| F03-Q03 | Derived stage cycle rejected | M/I |
| F03-Q04 | Cyclic *content references* remain representable as IDs | M/I |
| F03-Q05 | Static plan fingerprint changes on transform version | I |
| F03-Q06 | Runtime-undiscoverable dependency widens to collection | M/I |

## Q2 — Metadata inheritance

| ID | Scenario | Gate |
|---|---|---|
| F03-Q07 | Root metadata reaches descendant | M/I |
| F03-Q08 | Closer ancestor overrides root | M/I |
| F03-Q09 | Page front matter overrides ancestor under selected profile | M/I |
| F03-Q10 | Explicit `null` overrides, absence does not | M/I |
| F03-Q11 | Nested arrays replace rather than concatenate | M/I |
| F03-Q12 | Object recursive merge only when explicitly selected | M/I |
| F03-Q13 | Same-priority conflicting values fail unless ordered | M/I |
| F03-Q14 | `guide` path doesn't match `guidelines` | M/I |
| F03-Q15 | `..` path or root escape rejected | M/I |
| F03-Q16 | New ancestor metadata file invalidates previously unaffected descendant | M/I |
| F03-Q17 | Change to source-relative path invalidates title/slug/identity if used | M/I |
| F03-Q18 | Missing/not-authorized origin scope fails safely | I |

## Q3 — Joins, exactness and cardinality

| ID | Scenario | Gate |
|---|---|---|
| F03-Q19 | Many-to-one join with shared author | M/I |
| F03-Q20 | Missing required right key fails | M/I |
| F03-Q21 | Optional right key absent remains absent/null only by policy | M/I |
| F03-Q22 | Insertion of formerly absent right key invalidates join | M/I |
| F03-Q23 | Right duplicate key fails, no last-wins | M/I |
| F03-Q24 | Numeric 123 and string `"123"` don't implicitly match | M/I |
| F03-Q25 | Null key distinct from missing and empty string | M/I |
| F03-Q26 | Global join exceeds finite index/fanout quota -> terminal failure | M/I/P |
| F03-Q27 | Join output has at least record-level contribution provenance | I |
| F03-Q28 | Joined target conforming to authored schema; wrong value rejected | I |

## Q4 — Derived views and semantic identity

| ID | Scenario | Gate |
|---|---|---|
| F03-Q29 | Recent-post view sorted with stable tie break | M/I |
| F03-Q30 | New post enters a previously established view | M/I |
| F03-Q31 | Deleting a referenced post invalidates view | M/I |
| F03-Q32 | View stores IDs/references, not record JSON copies | M/I |
| F03-Q33 | Duplicate record IDs fail prior to view construction | M/I |
| F03-Q34 | Anonymous rows don't acquire durable positional IDs | M/I |
| F03-Q35 | New derived JSON content gets own schema qualification | I |
| F03-Q36 | Qualified descriptor reused by views without per-view schema synthesis | I |

## Q5 — Invalidation and generation completeness

| ID | Scenario | Gate |
|---|---|---|
| F03-Q37 | Exact change propagates across transitive reverse DAG closure | M/I |
| F03-Q38 | Unknown read dependencies cause conservative invalidation | M/I |
| F03-Q39 | Cache reuse rejected for changed schema/transform/policy version | I |
| F03-Q40 | Clean vs incremental rebuild equivalence | M/I/P |
| F03-Q41 | Candidate late failure keeps old sealed generation | M/I |
| F03-Q42 | Failure of required representation aborts new generation | I |
| F03-Q43 | F-02 branch selector isolation preserved in joins | I |
| F03-Q44 | Whole-source completion not inferred from selected prefix | I |
| F03-Q45 | Weak cross-source consistency not upgraded by successful join | I |
| F03-Q46 | Budget exhaustion cleans staging without partial seal | I/P |
| F03-Q47 | Multi-platform behavior Linux/Apple/WASI as actually qualified | P |
| F03-Q48 | No second general-purpose content query/merge evaluator | source audit |
