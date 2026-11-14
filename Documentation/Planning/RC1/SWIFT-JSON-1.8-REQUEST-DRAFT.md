# Swift-JSON 1.8 transform binding request

29 October 2026 · feasibility assessment and proposed request · not commissioned upstream

## Assessment and inspected basis

This looks like a moderate additive feature if limited to a versioned source-program definition/codec and an explicit indexed-selection boundary over the existing evaluator. It is not a request for automatic provenance through arbitrary transformed values, serialized VM internals or a Content-specific engine. Qualification is a substantial part of the work; source inspection alone does not establish feasibility or completion.

Inspected the clean local 1.8 worktree `/Users/thorfuchs/.codex/worktrees/json-1-8-batches-store/Swift-JSON`, branch `codex/1.8-batches-and-store`, revision `5e27899230262a8d61cf0a5fd7d71fed18e105ac`. Its documented wave adds bounded Inspection workflows; existing Transform behavior is preserved. This proposal expands that wave and needs its own reviewed contract and source-bound qualification. It does not inherit the current 1.8 receipts.

The actual public `JSONTransformProgram` already compiles source with declared variables and executes through scoped `JSONTransformExecution`. Outputs retain leases; execution supplies cancellation, cumulative counters, terminal operational failures and successful native reports. The manifest has thirteen public products and no external dependencies. Both proposed additions can stay inside JSONTransform without a new product or dependency.

The inspected API lacks a public program-definition codec and typed population-selection results. Its `tokens` metric counts query lexical tokens, not Content membership. Private `FilterLocation` supports path-expression operations; it is not general provenance carried through every constructed container. Publishing that type would not establish the missing contract.

This is distinct from Content's selected JSON pin `1a0306d076a08c8c43281f91412a11cd744ff3f6`. No pin, source, resolver or qualification claim changes here. No Swift-JSON files were edited and no new executable proof was run for this assessment.

## Required addition A: versioned source-program definition and bounded codec

Provide a public immutable definition containing exact query source, explicit declared variable names and a known dialect/definition revision, plus deterministic bounded encoding/strict decoding and compilation through the existing compiler. API names and the precise wire spelling are for upstream design review, not imposed by this draft.

- Persist a source definition, not private FilterProgram nodes, VM frames, caches or compiled bytecode. A separate definition type avoids silently making existing compiled plans retain source text.
- Preserve source scalar spelling without Unicode normalization or query rewriting. Canonically order the variable-name set by exact UTF-8, reject duplicate/invalid names and unknown required versions/fields, and specify canonical escaping and metadata order with fixed byte vectors.
- Use the existing public/native JSON parser and writer internally. Bound source/input/output bytes, names/counts, traversal, sort work and live retained storage; pre-admit allocations and check cancellation at owned quanta. No new JSON or decimal implementation.
- Compile the decoded definition with explicit finite options through the same compiler as existing source compilation. Keep existing compile and execution signatures/semantics intact.
- Distinguish codec/dialect revision from implementation identity and effective execution policy. Content records the selected implementation and complete effective configuration in its plan closure; an implementation hash alone is not a language version.
- No file resolution, credentials, host closures, Content types, SCCV/SCCD encoding or artifact hashes belong in this format.

An upstream canonical UTF-8 definition codec would satisfy the missing owner-codec role most directly. Content then embeds those official bytes through its existing Storage resource/plan gateway. Round-tripping arbitrary JSON under a program label does not satisfy this addition. The final codec/profile still needs explicit mapping to S13 before Content admission can use it.

## Required addition B: explicit finite indexed selection

Offer a public selection profile that evaluates the same query language over an explicitly indexed finite population and emits ordered, scope-bound positions. The program selects indices explicitly while inspecting corresponding values through a documented input/binding convention. It does not return transformed row JSON and ask the host to infer its origin.

For example, filtering two byte-identical rows can return position42 rather than an indistinguishable JSON copy. Sorting may inspect values but must emit their original positions. Query evaluation remains the only predicate/sort engine. Existing ordinary JSON materialization remains unchanged.

- Define the selector input convention exactly. Prefer invocation-owned index input plus an explicit values binding, or an upstream-owned separate selection projection; do not insert metadata into stored Content values. Retain the admitted population once and own all projection/index slots.
- Validate every public output as an exact nonnegative UInt64 position in that population, with checked native-width conversion. Reject fractional, negative, null, string, overflow and out-of-range results without coercion or Double conversion.
- Return a typed position/output handle whose construction is private and whose invocation/population identity cannot be supplied by a caller. Its lifetime retains the necessary population/accounting owner. Foreign positions fail where accepted by an owner-bound API. No public unchecked completion constructor.
- Preserve engine output order and repeats. Content applies its declared reject/preserveOccurrences policy and binds deterministic tie rules into the actual program. The sibling must not secretly deduplicate or sort.
- Projection, complete input admission, VM evaluation, numeric validation, result slots and retained outputs share one invocation's cumulative work/retention policy. Do not loop over freshly metered public executions. Public mutable meters/package-only contexts are unnecessary.
- Invalid output and operational failure latch at the selection boundary; a caught error or previously emitted prefix cannot make the invocation successfully complete. Empty completed selection, EOF, null, provider error and cancellation remain distinct. Retained outputs survive scope close under their actual leases; escaped execution handles cannot resume work.
- Report actual successful work through a public invocation result/report route. Keep failure snapshots and first-cause behavior truthful; caller-provided statistics are not settlement authority.

Scope identity is generic and invocation-local. Content retains the finite mapping from selection position to generation/collection/owning ordinal, validates the complete declared population and independently enforces stable-member requirements. An engine position is not a Content stable ID, locator, seal or read grant. Multiple populations can use one explicitly ordered finite mapping; its ownership and complete admission stay with Content. This addition does not promise unbounded input streaming or solve Content's later staged bulk-build lane.

## Useful companion: compile reports

Consider an additive compile-with-report route through the same compiler/context. Current public compile returns the compiled plan but discards its statistics; execution already has a report. Actual successful compile accounting would avoid conservatively debiting an entire admitted allowance in Content. Without such a route, conservative full debit remains the safe integration behavior. This companion is useful, but not a reason to expose a public mutable meter or delay the two required contracts indefinitely.

## Qualification and review boundary

Three bounded increments make the work reviewable:

1. Agree the public/wire contracts; implement the source-definition codec and compile adapter with independent exact-byte vectors and strict rejection tests.
2. Implement indexed selection inside the existing invocation machinery, including finite allocation, typed ownership, terminal validation and reports. Prove exact identity for duplicate-valued members without modifying VM language semantics.
3. Qualify external public-only consumers and integration, then deliberately select/re-resolve the accepted upstream revision in Content. Update declaration/discovery inventories for additions; preserve every existing declaration and historical receipt.

Required tests include zero/exact/one-over/overflow caps; exact scalar source/numbers; canonical names and reload; invalid versions/fields; empty/multiple/repeated selection; deterministic ties; malformed/foreign/out-of-range positions; late invalid output after a valid prefix; cancellation/reentry/caught-failure terminality; aliases after close and final lease release; cumulative helper/projection/evaluation accounting; concurrent independent reuse of one compiled plan. Public constructor refusals are separate from behavior tests. Exercise the existing Transform/CLI and cross-product regressions, relevant Debug/Release/safety and supported platform lanes, docs and public API checks under the upstream CI contract. No empty or unavailable lane passes.

The first contract/prototype review should confirm that one-context admission and scope-bound outputs fit the existing private runtime cleanly. If they require broad provenance propagation, a new interpreter, public runtime internals or a guarantee of bounded streaming over arbitrary sorts/joins, the request has grown beyond this moderate scope and must be split. No calendar estimate or release acceptance follows from inspection.

## Effect on the Content roadmap

Given the available 1.8 window, the proposed preference is now to request these two bounded upstream additions first, with the compile report as a small companion. This is a revised recommendation, not an adopted decision or authorization to edit/message the upstream project. The earlier Content-owned source/token alternative remains a fallback requiring its explicit S06/S13 decision.

Keep M0 independent. U01 first fixes the upstream contract and public-only acceptance questions; C02 waits for an actually qualified binding and deliberately audited lock. S13 already requires the sibling codec, and S06 admits a qualified public ordinal channel, so this route minimizes normative change. Record the exact new profile mapping in an additive decision; do not rewrite historical S04 packets or declare their gate closed from a proposal. Full RC1 and the earlier Mac preview remain as agreed; input-scale targets remain pending.

Source anchors: `Sources/JSONTransform/JSONTransformProgram.swift`, `JSONTransformExecution.swift`, `JSONTransformLimits.swift`; `Sources/JSONFilterRuntime/FilterLocation.swift`, `FilterVM.swift`; `Documentation/Architecture/StructuralIntelligence/BoundedWorkflows1.8.md`; `Documentation/Qualification/Release1.8.md`. Content clauses: S06-VIEWS selection/order/lifetime and S13-AUTHORING/S13-CANONICAL-PLAN qualified sibling codec and complete plan identity.
