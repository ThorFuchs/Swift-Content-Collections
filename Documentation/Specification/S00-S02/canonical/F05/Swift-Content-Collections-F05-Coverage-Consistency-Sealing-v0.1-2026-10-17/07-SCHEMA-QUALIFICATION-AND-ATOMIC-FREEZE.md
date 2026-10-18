# F-05 — F04 Schema Authority at the Activation Boundary

**Predecessor:** `Swift-Content-Collections-F04-Schema-Synthesis-v0.1-2026-10-17/01-ARCHITECTURE-CONTRACT.md` and `04-AUTHORED-DECLARED-FROZEN-LIFECYCLE.md`.

## 1. Four authorities, one mandatory target-schema slot

| Schema origin | Required qualification at F05 | What must be persisted |
|---|---|---|
| Authored | The completed target conforms to the exact compiled Draft 2020-12 contract, with checked offline reference registry and format policy | Exact schema document/revision, compiled schema profile, verdict/diagnostics digest |
| Declaration-generated | Target conforms to schema generated under authored field constraints and versioned generator | Declarations, generator version, exact output schema, verdict |
| Inferred bootstrap | Completed selected target was observed, synthesized schema compiles, self-conformance integrity check passes, declared weakness policy accepts it | Exact generated schema, inference profile, evidence report and gaps, acceptance authorization |
| Frozen inferred | Target conforms to the exact previously activated inferred schema version | Referenced immutable authority from prior active generation, verdict; no silent schema rewrite |

The root mode (`document` or `records`) is already specified in the Materialization Contract. A source JSON Schema may provide optional hints or independently requested source validation but never silently replaces the owning target schema. If a source schema is explicitly bound as a target schema (e.g. UC-10 identity projection), it is subject to the same normal target compilation and conformance test.

## 2. First bootstrap and concurrent builds

When no frozen schema yet exists:

1. Both candidates may start from `expectedActive = none`, each observing the target and constructing its own prospective inferred schema.
2. They may seal if each candidate independently qualifies; sealing **does not** publish schema authority.
3. The first activation commits both the candidate and its schema pin atomically.
4. The second candidate fails expected-generation CAS. It cannot claim the right to activate an independent inferred schema merely because both schemas were computed without an active schema at planning time.
5. To proceed, the second build must rebase/re-evaluate against the now-pinned schema or begin an **explicit** schema evolution workflow.

This prevents a race in which one build's data is published with another build's inferred schema.

## 3. Refresh and evolution

A later refresh resolves its schema authority **before** source acquisition. When the active generation pins `schema@A`, new target data are validated against `schema@A`. An automatic inference of `schema@B` to rescue invalid data is forbidden. If an authorized schema evolution is requested, a new candidate carries the new schema and a documented compatibility/strength delta. Promotion happens with generation activation; failure leaves both schema and data on the earlier generation.

Freezing an empty table's schema `{"type":"array","items":{"type":"object"}}` is still only a weak contract. A new row with unexpected fields may conform. The inference report must preserve that gap. The policy may reject first bootstrap for insufficient structural evidence rather than require a fabricated field schema.

## 4. Descriptors and representation coverage

The compiler's instance-effective descriptor resolution may need evaluated branches/annotations (`$ref`, `allOf`, `oneOf`, conditionals). Raw schema declaration lookup is not equivalent to effective instance qualification. The full seal must cite either a qualified descriptor derivation or explicitly limit the descriptor properties it promises. Required prepared representations (e.g. HTML fragment in a declared context) are separately proved; syntactic schema conformance of a Markdown string does not establish correct HTML output.

## 5. Model evidence

The F05 model checks schema pin equality on refresh, rejects repeated bootstrap after activation, admits explicit evolution and ensures schema pins travel with the activated manifest. SQLite tests separately validate a single-database transaction changing manifest, schema pin and pointer together. Neither test executes Swift-JSON's schema compiler, verifies effective descriptor resolution, or validates real Content Collections HTML conversion.
