# F-02 — Decision Register, Alternatives and Open Interfaces

## Proposed decisions (not yet user-ratified)

| ID | Decision | State |
|---|---|---|
| F02-D01 | Coordinator owns one session per qualified attempt, rather than branch-owned cursors | Proposed |
| F02-D02 | Compile all branch selectors before the session starts; union selectors privately | Proposed |
| F02-D03 | Each branch receives its own semantically selected Source JSON view, never the raw union | Proposed |
| F02-D04 | Share a decoder only across compatible format profiles, grants and verification scopes | Proposed |
| F02-D05 | Preserve original source-unit locators alongside compacted view coordinates | Proposed |
| F02-D06 | Deterministic cooperative dispatch with backpressure is the default | Proposed |
| F02-D07 | Bounded, verified staging is permitted; unlimited broadcasts are prohibited | Proposed |
| F02-D08 | Revision-qualified reread is an explicit fallback, not the default | Proposed |
| F02-D09 | Provider/decoder/extractor receipt is shared, branch transform/qualification receipts are distinct | Proposed |
| F02-D10 | Any branch failure invalidates the candidate generation by default | Proposed |
| F02-D11 | Conditional source compatibility determines fan-out grouping; same path alone is insufficient | Proposed |
| F02-D12 | Schema synthesis/validation, derived views and semantic relationships remain downstream | Proposed |

## Rejected alternatives

| Alternative | Reason to reject |
|---|---|
| Three branch cursors calling `session.next()` concurrently | Conflicts with exclusive read semantics; undefined ordering and races |
| Broadcast one `AsyncStream` with default unlimited buffers per branch | Unbounded retained data and hidden runaway producer |
| Broadcast with drop-oldest/drop-newest buffers | Loses source records while pretending to preserve exact content |
| Parse source anew per target with no revision check | Could combine inconsistent source versions; unnecessary repeat parse |
| Expose selector union directly as every branch's JSON | Violates authored materialization semantics and changes schema inference |
| Push renaming or schema coercion into native selection | Adds a second transformation language and breaks common JSON contract |
| Seal individually finished targets early | Breaks generation-wide atomicity and late-tail correctness |
| Forbid all non-streamable transforms | Incorrectly excludes global sort, aggregates, full documents and valid use cases |
| Promise constant RSS regardless of branch speed/transform | False without backpressure, finite storage or replay |

## Implementation-open questions, each with an acceptance test

1. **F02-O01 — Exact Swift 6.4 ownership surface.** Generic owned cursor vs type erasure vs closure driver? Qualify unique `next`, cancellation, completion, actor reentrancy and portability in external consumer tests.
2. **F02-O02 — Nested JSON subtree streaming.** Expose public path/event routing and selected-value construction from Swift-JSON without a second parser or double core accounting. Probe deeply nested mixed arrays/objects and duplicate keys.
3. **F02-O03 — JSONTransform input execution.** 1.7.0's public runtime is still a briefed implementation train; verify 0/1/N outputs, named bindings, pull input, async bridging, and finite lease accounting.
4. **F02-O04 — Source-native selector capability API.** Represent unsupported union and conservative overread without semantic change; prove equivalence across different windows and column orders.
5. **F02-O05 — Spill encoding/ownership.** Exact JSON reconstitution, file permission, checksums, cancellation, scoped resource limits, crash cleanup and Linux/Apple/WASI policy.
6. **F02-O06 — Replay equivalence rules.** Which source providers can pin snapshot/immutable version? How are changed bytes detected without premature publication? Test mutable files and remote revisions.
7. **F02-O07 — Scheduling and fairness.** Cooperative single-task `accept` vs bounded actor channels; establish deadlock-free finite-progress guarantees under slow/global transforms.
8. **F02-O08 — Shared lease accounting.** Avoid double-counting identical buffers but correctly charge retained physical memory and per-branch logical work, especially when two branches keep the same object.
9. **F02-O09 — Dynamic and conditional consumer registration.** Keep first release static/plan-compiled; evaluate later conditional branches that are still statically declared with deterministic dependency scopes.
10. **F02-O10 — Typed error priority.** Choose single primary terminal failure with bounded secondary cleanup diagnostics; guarantee no branch can accidentally mask cancellation or quota errors.
11. **F02-O11 — Large document root projection.** Full-root and nested-root simultaneous readers require bounded staging or special persistent-value sharing; measure and reject over-cap workloads.
12. **F02-O12 — Integration with F-05 policy.** How to express per-branch selected-scope verification and generation-wide required coverage/remote consistency without falsely upgrading receipts.

## Preferred next chapter

Proceed to **F-03** after reviewing/ratifying these logical decisions: semantics of explicit multi-source joins, ancestor metadata inheritance and dependency tracking; don't fold it into the fan-out scheduler or a second content query language.
