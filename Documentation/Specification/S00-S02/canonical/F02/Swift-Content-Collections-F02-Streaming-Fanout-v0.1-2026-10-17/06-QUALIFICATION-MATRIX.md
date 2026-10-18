# F-02 — Qualification Matrix

**48 proposed scenarios. None are claimed executed in Swift.** The Python model executes a narrow subset; source-to-source equality and all platform/cancellation/ownership properties remain implementation gates.

| ID | Required scenario | Owner / seam | Evidence required |
|---|---|---|---|
| F02-Q01 | Single source open/read/decoder attempt for compatible UC08 branches | Source owner | Deterministic fixture + failure receipt + implementation test |
| F02-Q02 | Three disjoint JSON paths, three exact branch inputs | Selector union | Deterministic fixture + failure receipt + implementation test |
| F02-Q03 | Branch views do not leak extra union-selected properties | Branch isolation | Deterministic fixture + failure receipt + implementation test |
| F02-Q04 | Two overlapping subscribers to /articles both receive all units | Overlapping selection | Deterministic fixture + failure receipt + implementation test |
| F02-Q05 | Path identity /authors/0 preserved after branch array reindex | Provenance | Deterministic fixture + failure receipt + implementation test |
| F02-Q06 | CSV overlapping windows unioned with original ordinals | CSV selector | Deterministic fixture + failure receipt + implementation test |
| F02-Q07 | CSV distinct columns projected independently with exact text | CSV selector | Deterministic fixture + failure receipt + implementation test |
| F02-Q08 | Disjoint row windows do not silently collapse semantics | CSV selector | Deterministic fixture + failure receipt + implementation test |
| F02-Q09 | Unspecified record fields under wildcard projection remain included | No selector inference | Deterministic fixture + failure receipt + implementation test |
| F02-Q10 | Unknown dynamic path conservatively forces broad acquisition | No selector inference | Deterministic fixture + failure receipt + implementation test |
| F02-Q11 | Missing required pointer vs explicit null distinguished | Structural selector | Deterministic fixture + failure receipt + implementation test |
| F02-Q12 | Empty selected array yields completed empty records branch | Empty branch | Deterministic fixture + failure receipt + implementation test |
| F02-Q13 | One document root and one nested records root share parse | Mixed roots | Deterministic fixture + failure receipt + implementation test |
| F02-Q14 | Incompatible CSV header profiles are not silently merged | Profile compatibility | Deterministic fixture + failure receipt + implementation test |
| F02-Q15 | Host grant denied for selection union fails before source open | Authorization | Deterministic fixture + failure receipt + implementation test |
| F02-Q16 | Whole-source verification catches late malformed tail | Completion | Deterministic fixture + failure receipt + implementation test |
| F02-Q17 | First-output query does not short circuit source completion | Completion | Deterministic fixture + failure receipt + implementation test |
| F02-Q18 | Provider EOF without decoder completion cannot seal | Completion triad | Deterministic fixture + failure receipt + implementation test |
| F02-Q19 | One branch transform throws; other staged branches rollback | Failure atomicity | Deterministic fixture + failure receipt + implementation test |
| F02-Q20 | Cancellation terminally aborts source and all branches | Cancellation | Deterministic fixture + failure receipt + implementation test |
| F02-Q21 | Source fails after branch produced provisional target; no seal | Late source failure | Deterministic fixture + failure receipt + implementation test |
| F02-Q22 | Downstream slow branch backpressures source within finite cap | Backpressure | Deterministic fixture + failure receipt + implementation test |
| F02-Q23 | Queue cap reached: wait or fail, never discard | Backpressure | Deterministic fixture + failure receipt + implementation test |
| F02-Q24 | Source read/decode work budget cumulative over all branches | Resource budgets | Deterministic fixture + failure receipt + implementation test |
| F02-Q25 | Per-branch output amplification charged separately | Resource budgets | Deterministic fixture + failure receipt + implementation test |
| F02-Q26 | Shared immutable value lifetime/release correct under leases | Resource/ownership | Swift integration / independent external consumer |
| F02-Q27 | Disk spill reaches cap: terminal error and cleanup | Staging | Deterministic fixture + failure receipt + implementation test |
| F02-Q28 | Disk spill roundtrip retains exact number/object order semantics | Staging | Deterministic fixture + failure receipt + implementation test |
| F02-Q29 | Staged byte checksum mismatch rejects replay | Staging | Deterministic fixture + failure receipt + implementation test |
| F02-Q30 | Changed source bytes across reread reject same-revision claim | Replay | Deterministic fixture + failure receipt + implementation test |
| F02-Q31 | Weak ETag alone never qualifies strict replay equality | Replay | Deterministic fixture + failure receipt + implementation test |
| F02-Q32 | Snapshot-pinned reread accepted only within declared guarantee | Replay | Deterministic fixture + failure receipt + implementation test |
| F02-Q33 | Different branch origin bindings remain independently authorized | F01 interop | Deterministic fixture + failure receipt + implementation test |
| F02-Q34 | Two source attempts do not silently share one completion receipt | Evidence | Deterministic fixture + failure receipt + implementation test |
| F02-Q35 | Plan selection change invalidates relevant cache keys | Refresh | Deterministic fixture + failure receipt + implementation test |
| F02-Q36 | Profile version change invalidates projection cache | Refresh | Deterministic fixture + failure receipt + implementation test |
| F02-Q37 | Branch failure preserves previous active generation | Generation | Deterministic fixture + failure receipt + implementation test |
| F02-Q38 | Async adapter and JSONTransform external consumer composition Swift 6.4 | Implementation gate | Swift integration / independent external consumer |
| F02-Q39 | Nested JSON router strict depth/duplicate-key/escape path behavior | Integration gate | Swift integration / independent external consumer |
| F02-Q40 | Cross-platform file/NDJSON/JSON streaming and resource tests | Portability | Swift integration / independent external consumer |
| F02-Q41 | Two branches want same Source JSON subtree in different orders, order declared | Determinism | Deterministic fixture + failure receipt + implementation test |
| F02-Q42 | Partial selected scope receipt never upgraded to whole source | Coverage | Deterministic fixture + failure receipt + implementation test |
| F02-Q43 | Remote pages same weak revision but inconsistent snapshot remain weak | F05 boundary | Deterministic fixture + failure receipt + implementation test |
| F02-Q44 | Missing source revision cannot claim replay equivalence | Replay | Deterministic fixture + failure receipt + implementation test |
| F02-Q45 | Entry identity sidecar does not force id into target JSON | Semantic boundary | Deterministic fixture + failure receipt + implementation test |
| F02-Q46 | Global sort branch uses finite staging or resource failure | Global transform | Deterministic fixture + failure receipt + implementation test |
| F02-Q47 | Staging cleanup error is secondary, no success receipt | Terminal diagnostics | Deterministic fixture + failure receipt + implementation test |
| F02-Q48 | Undeclared new branch after opening requires rebuild/replan | Static plan | Deterministic fixture + failure receipt + implementation test |
