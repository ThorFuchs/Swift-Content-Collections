# F-05 — Proof Closure and Admission Gate

## 1. A proof graph is an internal compiler artifact

Each receipt is bound to `BuildID`, `PlanFingerprint`, `StageID`, input revisions/scopes, output digest and a trustworthy issuer. A user-provided JSON document claiming to be a valid receipt is **not** itself a receipt. In the real runtime, the host controls stage issuers and evidence handoffs; trust in arbitrary compiled third-party provider code is still bounded by what the host can authorize or sandbox.

```mermaid
flowchart TD
  P[Compilation plan + policy] --> Gate[F05 proof closure]
  S[Provider / Decoder / Extractor completions] --> E[Source envelopes]
  E --> Gate
  F[F02 fan-out coverage] --> Gate
  T[F03 transform/derivation completion] --> Gate
  D[F03 dependency ledger including absence/membership] --> Gate
  Q[F04 schema authority and verdicts] --> Gate
  M[Semantic identity / reference checks] --> Gate
  R[Prepared representation and asset proofs] --> Gate
  Gate -->|satisfies all| Seal[Sealed generation manifest]
```

The DAG's edges are **semantic dependencies**, not recursive Content Collection values. Each edge must be supported by explicit receipts or accounted for through conservative whole-stage invalidation. No missing evidence is silently synthesized.

## 2. The acceptance procedure

1. Resolve the exact immutable candidate plan: atomic generation scope, all named sources, native selection, projection groups, branch targets, target root modes, schema strategies, derivation/view dependencies, representation policy, source-consistency predicates, resource quotas.
2. Bind receipts to that build and plan. Check issuer provenance, version and that the receipt sets exactly match the declared required nodes. Optional inputs are represented through authored absence policies and membership dependencies.
3. Validate acquisition authority and final source coverage: provider/decoder/extractor completion for the declared scope, transport/integrity, and actual fan-out branch delivery.
4. Evaluate consistency *without upgrading it*. A source can complete with insufficient consistency for this build; such a candidate must be rejected under a stronger policy.
5. Check target settlement: complete JSONTransform, exact document/records root, deterministic ordering/IDs, full declared output extent and finite work accounting. A prefix result is never substituted for a complete required branch.
6. Check F04 authority: authored/declaration/frozen target schema validates independently; inferred bootstrap schema is synthesized from the complete target, compiled and integrity-checked. Require a visible inference-strength report when bootstrap, and pin the accepted schema with its first activated generation.
7. Check semantic identity uniqueness, all required references, finite views, external assets/representations, context qualification, positive+negative+membership dependencies and their reuse proofs.
8. Verify immutable artifact closure and hashes using a **qualified exact encoding**; do not assume arbitrary byte encoding or serializer versions produce equivalent hashes. Check there are no mutable references to candidate-owned temporary blobs.
9. Issue a sealed generation manifest and gate verdict. This is **not** activation and not a website deployment.
10. Activate using a crash- and concurrency-qualified store with predecessor compare-and-swap. A conflict is a distinct outcome; never overwrite the newly active generation with a stale candidate by default.

## 3. Inference acceptance is not external validation

A bootstrap target is admitted after its schema's synthesis integrity check, semantic checks, and declared inference-strength policy. A future refresh uses the **previous frozen** schema unless an explicit schema evolution plan is present. This remains true if the current data could generate a new schema that would validate itself. An empty table's weak inferred item schema is not incorrectly advertised as having strong drift detection.

## 4. Reusing previously qualified artifacts

F03 cache reuse is permissible when its receipt proves the stage's entire current dependency closure, including negative dependencies (`authors[id]` missing), membership dependencies (`latest posts`), and versioned plan/schema/representation policies. If precision cannot be established, recompute conservatively. A cached target digest alone is insufficient when a new metadata file, new source membership or schema policy would affect the result.

## 5. Failure priority

A primary typed failure ends candidate progression. Diagnostic records may include bounded secondary failures from cleanup. Cancellation is terminal, not a successful empty output. The plan can distinguish retryable transport errors from semantic/schema failures, but retry count/work must be finitely metered. Never downgrade a failed required stage to a warning without an authored acceptance policy.

## 6. Evidence limitations

A proof DAG can show **all declared checks were performed**. It cannot prove that every source adapter or custom code is bug-free, that external information is true, or that a schema which was inferred from data matches undeclared business intent. Its correctness depends on qualified stage implementations, truthful trusted issuers, and complete declaration of consumer requirements.
