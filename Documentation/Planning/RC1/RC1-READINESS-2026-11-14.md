# RC1 readiness and critical path

**Assessment:** 14 November 2026. This is a working assessment of the current
implementation against the adopted [sprint plan](SPRINT-PLAN-2026-11-12.md)
and the original contracts. It changes neither the specifications nor release
scope. An earlier Mac preview remains the first public milestone; RC1 retains
the full agreed scope.

## The product we need to prove

A host admits an explicit, fully understood plan and authorizes its sources.
Content completes the sources and their evidence, produces and validates the
semantic and physical closure, seals a generation, and supplies a pinned reader
of that generation. The host retains its I/O authority. The work is bounded,
and failed or incomplete input cannot produce a successful completion.

**We do not have this end-to-end journey yet.** We have substantial, exercised
building blocks, including Core accounting and identities; bounded Acquisition
and JSON paths; Schema evidence; and private Storage codecs, trees, tables,
directory and artifact observations. They are useful foundations, not a public
admitted plan, complete source envelope, semantic seal, durable store or pinned
reader. A physical digest or privately validated artifact pair does not confer
those authorities.

| Capability | Current position | What still establishes the capability |
| --- | --- | --- |
| Budget, identity and ownership | Implemented and tested in bounded Core and owner-specific paths. | Exercise the actual combined workflow, including ancestor accounting, cancellation and lifetime; retain open Core obligations. |
| JSON and source | The selected root lock is Swift-JSON 1.9.0. A memory route and provisional session actor have scoped tests. | Public opening and final cleanup, plan/build binding, complete stage tails and a genuinely issued source envelope. |
| Plan and execution | Storage has a private plan-domain hash observation with S13 vectors. Compiler is guarded. | Compiler-owned, all-eleven-section admission, registry and policy binding; actual execution and semantic ownership. |
| Schema, semantic and physical closure | Schema evidence and private canonical physical primitives exist. | Complete authored provenance, required facets and associations, typed semantic/artifact closure, and owner-issued acceptance. |
| Generations and reads | Bounded private memory staging and verified preparation exist. | An accepted generation, qualified seal and public pinned read scope. No private staging result is a seal or pin. |
| Durable storage and other sources | The selected architecture and source candidates are documented. | Actual native closure, SQLite implementation, durability and race/fault qualification, and the remaining provider/format roster. |
| Host integrations and release | Public Liquid 2.0.0 is selected for the separate adapter seed. | Actual Content rich exposure/projector and separately qualified adapter/Vapor graphs; complete CLI, platform, native and release matrix. |

The task and obligation registers are execution tracking, not a percentage of
release completeness. Assigning a requirement or passing a private slice does
not prove the complete public feature.

## Main blockers, in dependency order

1. **Compiler admission and its build closure.** A source envelope must bind a
   real admitted plan and build identity. The actual Compiler target is still
   guarded. Its fixed SwiftPM graph unconditionally reaches URL, HTML and native
   media support, even for a plan which will not use those capabilities. The
   recorded target-build attempt stopped at the native media guard. Real source,
   configuration and qualification for the necessary closure must be delivered,
   or a separately reviewed architecture decision must change the graph. A fake
   implementation, removed guard or unreviewed target split is not a solution.
   In parallel, implement the actual Compiler plan owners: all eleven sections,
   registrations, effective policies and unsupported-capability rejection.

2. **Public session and complete source evidence.** The existing actor and
   private coordinator are not a public completed source. Implement the public
   opener, final/abort and concurrent cleanup contracts, operation-bound grants,
   retained values and all required provider/decoder/extractor terminal facts.
   Bind those facts to the admitted plan, build and actual source attempt. Only
   the qualified coordinator may issue an envelope after every required tail is
   complete. Compiler and Acquisition preparation can proceed in parallel; the
   envelope depends on their qualified handoff.

3. **Semantic acceptance, sealing and pinned reading.** Connect real source
   observations to Schema and Compiler evidence, typed artifact closure and the
   owning seal gateway. Implement a process-resident generation and pinned read
   scope for the first preview. Prove explicit document and records roots,
   missing/null/wrong-kind distinctions, late failures, quotas, cancellation and
   retained ownership from a separate public consumer. Until then, neither
   private trees nor source observations are a usable sealed generation.

4. **Complete S04 binding.** Swift-JSON 1.9.0 provides the relevant public
   JSONTransform interfaces; waiting for those interfaces to be invented is no
   longer the blocker. Content must bind the actual program codec/evaluator and
   indexed-selection channel to the complete admitted plan, real ledger and
   owner-bound membership, and qualify the full transformation semantics. This
   can be prepared alongside the preview but remains required for RC1.

5. **Native, persistence and remaining product surfaces.** The native closure
   is not vendored merely because candidates were selected. Produce actual
   sources, generated configuration, namespace/allocator and notice evidence,
   and `Native.lock`; implement the fixed private SQLite engine and S09 store,
   including DELETE/EXTRA, short transactions, activation CAS, request journal,
   explicit pins and recovery/GC. Source and format providers, media and
   representations, facade and eleven CLI commands, and all applicable platform
   and negative/fault lanes also remain necessary for the full release.

## Dependency position

- **Swift-JSON:** The root manifest/lock selects 1.9.0 at
  `f2a0d12da7028edfbcb0cb307f19a921a3a12d03`. Old-profile verification is
  preserved. JSONTransform integration, actual graph provenance and relevant
  independent consumer qualification are Content work. The root and independent
  harnesses resolve some different transitive pins; a declaration or one lock
  does not attest every binary or graph.
- **Swift-Liquid:** The separate adapter seed resolves published 2.0.0 at
  `390016a96a64a558bdc7844a0a456bf601156307`. Public-only upstream tests were
  run in the earlier scoped observation; the Content adapter is still guarded.
  Root dependencies must not absorb Liquid or Vapor. A released upstream API is
  not an issued Content exposure or a complete rich host.
- **Swift-Liquid-Vapor:** The sibling reports a locally qualified Liquid 2
  migration and separate graph tests, but the reported combined Content
  participation was limited to `ContentExposureLimits`. Public migration,
  actual Content-issued exposure, host policy and applicable combined-graph
  lanes remain to be checked. See the [current status](../../Implementation/CURRENT-STATUS.md)
  for the exact sibling evidence and its limits.
- **Swift-SQLite:** The sibling is useful coordination, not an adopted Content
  backend. Its roadmap describes opt-in rollback-profile and isolated-engine
  work; current availability is not proof of Content's complete source/store,
  durability and prefixed-engine contract. The agreed immediate experiment
  remains the [existing private-target probe](SWIFT-SQLITE-PROBE-DIRECTION-2026-11-12.md).
  Any replacement of the fixed graph or durability profile requires an explicit
  design decision and contract crosswalk. The sibling's EXTRA option alone does
  not establish the complete required profile.

## Scale and realistic milestone evidence

The current memory source is capped at 8 MiB per source. The JSON decoder's
finite per-call reservation includes up to 8 million cumulative work units and
32 MiB retained; actual ancestor clamps and failed/unreported full debit apply.
The default build policy currently allows 1 billion work units and 256 MiB
retained, shared with other work. Consequently, the proposed preview workload
of 1,000 records / about 10 MiB cannot be inferred to fit a single current
memory source, and repeated calls or concurrently retained results can exhaust
the shared budget before those nominal totals. Workload shape and live owners
matter. These are current policy observations, not measured throughput or a
promise of hard RSS bounds.

The preview and later 100,000-record / approximately 100 MiB RC1 workload
proposals are candidates for measurement and review, not established accepted
limits. Measure actual input/source partitioning, work, native options, bytes,
peak live ownership, timing and failure behavior before revising a policy or
claiming a scale. Never retry a failed bounded call under a larger policy while
presenting the original call as successful.

## Roadmap and next executable work

1. **Reproducible baseline:** preserve the authorized working tree, reconcile
   actual root and independent locks and establish clean source identities for
   external qualification. The current HEAD alone cannot identify the dirty
   implementation.
2. **First public vertical path:** prepare the real Compiler build closure;
   implement complete minimal-plan admission and the public memory source
   session concurrently; connect their real evidence. Complete semantics,
   accepted generation, seal and pinned reader, then run an independent public
   Mac preview including negative and late-failure cases.
3. **Expand without faking the first path:** integrate real S04, investigate and
   implement the private native/SQLite closure, and complete additional sources,
   formats, representations and the separate host integrations. Work may overlap,
   but each acceptance waits for its actual dependencies and owner evidence.
4. **RC1 qualification:** complete the specified facade and CLI, durable
   lifecycle and all required platform, external-consumer, atlas, fault,
   sanitizer, source/lock and release checks. A successful Mac preview is not
   the full multi-platform RC1.

The highest-value next implementation tranche is the real fixed-graph Compiler
closure and complete plan-admission design/implementation, alongside public
source finalization. Track an explicit build witness and a separately reached
public-session witness; join them only when both can issue the required bound
evidence. The original [sprint plan](SPRINT-PLAN-2026-11-12.md) contains the
full scope and done conditions. Dates or a percentage would be speculative
until the first public path and native closure have measurable evidence.

## Evidence and source limits

The assessment started from branch `codex/schema-identity-evidence`, HEAD
`d13d46d039ca38cd5432c0b9c3473b04f317edd6`, with substantial authorized
modified and untracked work. The actual root `Package.resolved` SHA-256 was
`1aca968ee3c94395459afe259f261779ec84c17d155481f9a92cd3c110c89593`.
This identifies the committed base and lock, not the whole dirty source tree.

The latest private plan observation has retained [source-bound evidence and
original logs](../../../Evidence/runs/plan-digest-source-2026-11-14/return/return-manifest.json),
including the failed first attempt, subsequent focused/regression tests and
the root Storage build. The earlier [Compiler target failure](../../../Evidence/runs/rc1-plan-source-cleanup-2026-11-12/compiler-guard.log)
and [session work](../../Implementation/SESSION-PRIVATE-FINAL-CLEANUP-2026-11-12.md)
are separately scoped observations. They must not be promoted to whole-product
or current-clean-checkout qualification. The refreshed static checks for this
assessment are retained under `Evidence/runs/rc1-readiness-2026-11-14/`:
scaffold, selected-lock, JSON declaration/lock provenance, preflight and
`git diff --check` exited successfully. The eight files in the earlier private
plan observation's inventory still match their recorded hashes. The checks
used the explicitly selected Xcode installation and macOS 27.2 SDK with local
dependency overrides unset. Static success is not a Swift runtime or binary
attestation result. No new runtime suite is claimed for this documentation and
status reconciliation.
