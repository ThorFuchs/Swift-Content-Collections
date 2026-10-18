# F-01 — Decision Register

## Proposed decisions for acceptance

| ID | Proposal | State |
|---|---|---|
| F01-D01 | Source JSON remains strictly the format profile's admitted exact JSON projection | Recommended |
| F01-D02 | Independent source facts are evidence, not content | Recommended |
| F01-D03 | Explicit, allowlisted source-fact binding as *separate* JSONTransform input | Recommended |
| F01-D04 | No implicit metadata injection or reserved keys inside the original Source JSON | Recommended |
| F01-D05 | Optional provenance-derived ContentEntryID is separate from target JSON root | Recommended |
| F01-D06 | Every source-fact binding requires developer request AND host authorization | Recommended |
| F01-D07 | Missing facts fail; no invented values or false source completion | Recommended |
| F01-D08 | File-relative logical path profile is versioned, root-constrained and has documented stability | Recommended |
| F01-D09 | Row ordinals/JSON offsets are locators, not automatically durable IDs | Recommended |
| F01-D10 | Compiler records fact dependencies for refresh correctness | Recommended |
| F01-D11 | Source keys already present in JSON are transformed by generic JSONTransform, not reclassified as provenance | Recommended |
| F01-D12 | Composite wrapper (if used) is ephemeral and semantically equivalent to named transform bindings | Recommended |
| F01-D13 | Identity collisions and fact authorization failure are terminal candidate failures | Recommended |
| F01-D14 | Keep F-02/03/04/05 distinct; F-01 does not solve fan-out/joins/inference/consistency | Recommended |

## Exact public/implementation decisions deliberately open

| ID | Issue | Proposed qualification |
|---|---|---|
| F01-O01 | Native `JSONTransform` multi-input names and compile/execution API | Wait for public Swift-JSON 1.7 integration evidence; no local query fork |
| F01-O02 | Efficient mapping-frame ownership and `~Copyable` stream interaction | Prototype with one provider, one metadata binding, cancel/fail paths |
| F01-O03 | Filesystem root-coordinate normalization, suffix/dotfile policy and platform case semantics | Version a portable projection profile and test on actual platforms |
| F01-O04 | Host authorization model for publishing path data | Extend scoped host grants with fact-exposure allowlist; avoid generic broad permissions |
| F01-O05 | Precise provenance lineage with map/filter/fan-out/joins | Guarantee record-level now, finer tracing only after implementation proof; handle joins in F-02/F-03 |
| F01-O06 | Optional vs required facts and typed errors in manifests | Qualify policy and errors before shipping |
| F01-O07 | Per-entry fact projection and cache retention limits | Measure in benchmark with 100,000+ Markdown records |

## Order of next chapters

1. **F-02:** one source feeding many independently materialized targets, coordinated streaming selection, bounded replay/staging and source-revision guarantees.
2. **F-03:** metadata inheritance, explicit joins, deterministic precedence and dependency-aware generation.
3. **F-04:** empty/weak synthesized schemas, admissibility and explicit evolution.
4. **F-05:** source coverage, remote snapshots/consistency and seal evidence.
