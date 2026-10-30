# S04 public candidate observation

The separate Swift-JSON local and remote branch
`codex/1.8-selection-main-qa` was inspected at
`c9a5a4cd0c71a6c14fd743622d62026798b4b79d`. That candidate exposes public
source-definition prepare/encode/decode/compile and invocation-bound indexed
selection with explicit EOF completion. It is newer than Content's selected
`1a0306d076a08c8c43281f91412a11cd744ff3f6` and is not adopted by Content.

An isolated SwiftPM public-only probe resolves the candidate directly from its
public repository URL. Its source, candidate Package.resolved, original logs,
binary and exact tuple are retained under
`Evidence/runs/s04-public-candidate-2026-10-30`. Nine `S04_CANDIDATE_001`–`009` assertions passed for exact definition bytes,
reload, duplicate-valued positions, EOF/prefix, foreign-position refusal,
late failure, empty/zero limits and duplicate names. A separate public-only
compile refused position, completion and definition constructors. These
observations are a bounded interface spike, not S04 integration, complete upstream qualification,
release acceptance or a change to Content's root dependency lock. The candidate
must still pass the applicable public/negative, lifetime/cancellation,
shared-accounting, integration and platform checks, followed by a reviewed pin
migration and actual Content owner implementation. S04 remains open.

The candidate's decoder accepts equivalent JSON presentation and returns the
canonical bytes only after re-encoding. A future Content canonical admission
must explicitly compare the supplied bytes with that output when byte identity
is required. Selection position/scope/completion are non-Sendable and bind
positions to one invocation; reports are observations, while the completion
constructor and position constructors are restricted. The caller must keep
actual position owners alive and reconcile the sibling's effective limits and
reports under the Content ledger. No automatic provenance for arbitrary
transformed values or unbounded streaming follows from this interface.
