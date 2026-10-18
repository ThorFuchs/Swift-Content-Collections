# F-03 — Failure, Atomicity, Resource Bounds and Evidence

## 1. Error classes

- **Plan**: undeclared source, dynamic acquisition, conflict in precedence, invalid join/cardinality declaration, derived-producer evaluation cycle, unsupported transform operation.
- **Origin/scope**: requested F-01 fact unavailable/not granted, path escape, ambiguous ancestor scope.
- **Input**: source decoding/acquisition completion failure, late input after provisional output (F-02), source-consistency insufficiency (F-05).
- **Transform**: unmatched required join, duplicate right key, exact-key comparison mismatch under explicit policy, 0/1/N cardinality violation, invalid stage output shape.
- **Qualification**: authored/frozen target schema failure, synthesized-schema integrity bug (different from independent conformance), identity/reference failure, view pointing at missing/deleted entry, required representation failure.
- **Resources**: join fanout/retention, index memory, input stage, output materialization, recursive inheritance, schema complexity, retries, disk spill, work/concurrency quotas.
- **Cancellation**: terminal cancellation with cleanup; no success receipt after cancellation.

## 2. No partial seal

All inputs and branch outputs are provisional until generation-wide stage and source receipts satisfy F-05 policy. Failure at any required stage rejects the candidate and preserves the prior immutable active generation. Reused blobs from previous generations remain immutable; release of speculative temporary resources is independent of visible publication.

Different publication units require **separately declared generation scopes**. The compiler must not silently publish `authors` but roll back `articles` inside one declared atomic candidate.

## 3. Determinism

No iteration over nondeterministically ordered hash maps as publication order. For ordered views, record the explicit sort keys and stable tie-breaking; missing sort keys fail or follow an authored policy. Equal-priority metadata conflicts fail absent a defined deterministic order. Source-read races do not create arbitrary last-wins values.

A cross-source join requires explicit cardinality and known ordering. A group with no declared order does not inherit whatever sequence happened to arrive first from an API unless that is explicitly the contracted semantic order.

## 4. Resource geometry

Streaming **does not guarantee constant RSS**. A join may require a right-side index or left-side spool, and a global sort necessarily stages some data. Every such operation declares finite work/retention/output quotas. An execution plan requiring a size bound unavailable under host policy may fail rather than silently allocate unbounded memory.

Bounded staging may use disk with verified exact reconstitution and secure cleanup where supported (F-02). On platforms without an eligible spill strategy, an over-budget plan fails; portability is qualified per target. No assumed WASI disk support.

## 5. Completeness and source consistency

A completed upstream JSON event stream is not proof of remote snapshot consistency. The provenance/evidence records the **actual** acquisition scope and consistency grade and cannot be upgraded by merging, sorting, caching, or sealing. F-05 governs acceptance policy of those grades; F-03 contributes dependency requirements and must not settle F-05 prematurely.

## 6. Evidence levels

- **Model demonstrated:** prototype Python oracle for overlay, join, views, dependency invalidation, failure preserving old generation.
- **Source-grounded:** peer front matter and workflow documentation listed in chapter 12.
- **Not demonstrated:** public Swift-JSON JSONTransform API, Swift 6.4 concurrency, native source decoder routing, bounded RSS/disk spill, large-corpus throughput, remote source consistency or actual atomic storage activation.
