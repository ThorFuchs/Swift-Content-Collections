# F-05 — Evidence Sources, Predecessor Compatibility and Release Gates

## Predecessor contracts retained verbatim in meaning

| Earlier source / decision | F05 integration | Change? |
|---|---|---|
| Acquisition Constitution AC-019/020/021 | Provider completion includes terminal framing, observed bytes, and scoped revision evidence; no early success | Clarified coverage predicates |
| Acquisition Constitution AC-065, AC-068 | Fail-closed candidate and previous active generation untouched before atomic activation | Strengthened physical definition |
| Acquisition seam v0.2 | Provider, decoder, extractor must all finalize; source envelope is immutable evidence, not the stream | Preserved |
| F01 Source Facts | Sources have separate data/facts channels and authorized bound metadata | No metadata injected into target JSON |
| F02 Fan-Out | One source session may feed multiple branches, but every branch's selection and delivery must close | F05 adds global proof closure |
| F02 selected-vs-whole coverage | Selection coverage and verification coverage remain distinct | Formal acceptance predicate |
| F02 stage/replay | Immutable stage blobs or qualified re-reads need exact equivalence; no fake cross-source snapshot | Consistency predicates retained |
| F03 stage DAG | Inheritance, joins, references, views and dependencies have explicit stage receipts | F05 adds missing/extra receipt detection |
| F03 negative/membership dependencies | Changed scope/absence may invalidate even if old positive dependencies unchanged | Required proof for cache reuse |
| F03 bounded resources | Streaming does not mean constant memory; disk spill/sorts/joins under finite quotas | F05 checks all resource receipts |
| F04 target schema | Every owning root has exactly one compiled target schema | Preserved |
| F04 bootstrap | Descriptive inference with weakness report, integrity test, freeze only on accepted first generation | Activation freezes schema atomically |
| F04 frozen refresh | Pinned prior schema constrains future materialization, explicit evolution only | CAS prevents competing rebootstrap |
| Content Collection topology | `document` or `records`, always JSON | Preserved; proof DAG is **not** content topology |
| Host-bound Liquid/Swift publisher | Templates/projectors only see host-projected sealed data; no source acquisition from render | Preserved, publisher release separate |

## External primary sources checked for this F05 study

**HTTP RFC 9110** — Representation validators, strong vs weak entity-tag comparisons, preconditions. Relevance: strong ETag evidence does not equal global multi-resource snapshot. https://www.rfc-editor.org/rfc/rfc9110.html

**HTTP RFC 9530** — Integrity fields `Content-Digest` and `Repr-Digest`, with scopes and no built-in authorization/authentication semantics. Relevance: completed bytes, integrity and producer trust separate. https://www.rfc-editor.org/rfc/rfc9530.html

**SQLite transaction isolation** — WAL read transactions have stable snapshots; unrelated transaction scopes do not automatically share history. https://www.sqlite.org/isolation.html

**SQLite WAL documentation** — Reader/writer concurrency, journaling assumptions, attached DB multi-file atomicity limitation. https://www.sqlite.org/wal.html

**SQLite atomic commit** — Transaction commit all-or-nothing mechanism; note the linked article is about rollback mode, not automatically a WAL power-loss proof. https://www.sqlite.org/atomiccommit.html

**SQLite snapshot C API** — Explicit WAL database snapshot objects and limited historical reads. https://www.sqlite.org/c3ref/snapshot.html

**JSON Schema Draft 2020-12** — Assertions, annotations, schema authority, format handling and compiled vocabulary distinction. https://json-schema.org/draft/2020-12

**Swift-JSON 1.6.0 public API snapshot** (repo `ThorFuchs/Swift-JSON`, inspected SHA `f975ac1c5a18af9b422db0994cbc551fd37eee2f`): `JSONEventSequence`, `JSONTopLevelArraySequence` with explicit document completion; `JSONSchemaCompiler` and `JSONSchemaValidator` with offline registry, finite quotas; no Content Collections F05 seal. The JSONTransform extraction is in a separate 1.7.0 implementation train and is **not** assumed complete.

## What the model actually proves

- Python `f05_model.py`: trusted-input logical predicate evaluation and immutable generation pointer semantics; does not generate truthful upstream receipts or exercise real Swift.
- Python `sqlite_activation_oracle.py`: single SQLite file, WAL, transaction coupling between illustrative manifests/schema pins/pointer. Abrupt process exits before/after commit, two-connection WAL reads and optimistic predecessor checks exercise a plausible backend mechanism; they do **not** simulate kernel/power failures, multi-file transactions, external blobs, or platform-independent filesystem durability.
- Copied 13 original target fixtures: check target root modes, per-root illustrative F04 schemas, and synthetic **assumed** source completion receipts; does not rerun source adapters.
- F03/F04 inherited oracles remain earlier evidence, not re-executed by F05 proof unless expressly invoked.

## Compatibility and non-goals

This F05 packet does not merge/retag Swift-JSON, create a Content Collections repository, change a Liquid runtime, add `data` tags, compile Markdown to website output or implement remote transactions. It **proposes** a seal contract for later Swift 6.4 implementation and multi-platform qualification.

## Release gates after architecture consolidation

1. **CompilationPlan + actual stage-issuer APIs**: no public ability to forge a passed source/branch receipt; explicit coverage/consistency selectors.
2. **End-to-end vertical slice**: CSV and strict JSON selected stream → JSONTransform → authored/frozen/inferred Draft 2020-12 qualification → immutable roots + receipt chain.
3. **Single-file durable activation prototype**: CAS, schema pin atomicity, crash injection, multi-process readers, blob readiness and retention.
4. **Multi-target + dependency integration**: F01 admitted source metadata, F02 fan-out, F03 absent/membership dependency closure.
5. **Remote provider consistency**: paginated HTTP under selected scope; capability-gated source snapshot/revision witnesses; insufficiency fails as policy mismatch.
6. **Real Swift ABI/platform proof**: pinned pin Swift 6.4 and package dependencies, qualify on declared macOS/Linux targets and explicitly scoped WASI. Confirm resource/throughput results rather than infer from model tests.
7. **Publisher separation proof**: host renderer only consumes a pinned generation; website deployment failures do not tear the content generation.

The next recommended phase is **architecture v1.0 consolidation**, incorporating the accepted F01–F05 logical decisions, resolving cross-chapter terminology and exposing remaining physical qualification gates before implementation sprint briefs.
