# F-03 — Adversarial Counterexamples

**Purpose:** disprove alluring shortcuts, not promise complete implementation coverage.

| ID | Shortcut | Counterexample and correct result |
|---|---|---|
| C01 | Join by Python-style loose equality | `"123"` vs `123`; unequal unless explicitly converted via JSONTransform |
| C02 | Last author wins on duplicate ID | Two `authors[id="ada"]`; declared many-to-one right cardinality fails |
| C03 | View depends only on its present entries | New most recent post appears; membership census invalidates view |
| C04 | Optional unmatched join has no dependency | Missing `authors[ada]` later inserted; absent-key watcher invalidates post |
| C05 | Inheritance depends only on files that existed | A new `docs/guide/.meta.yml` overrides inherited fields; scope watcher invalidates descendants |
| C06 | Prefix matching is sufficient for directory scopes | `docs/guide` must not apply to `docs/guidelines/page.md` |
| C07 | Null means no override | `description:null` deliberately suppresses inherited description where policy allows |
| C08 | Merge all arrays by concatenation | `tags:["new"]` silently combines with obsolete inherited values; v0.1 arrays replace |
| C09 | Non-deterministic map iteration is harmless | Two posts share date; view must use stable ID tie-break |
| C10 | A content graph cycle implies an illegal build graph cycle | Article A cites B and B cites A is valid data; only stage dependency cycles fail |
| C11 | A stage can run once a provisional record is available | A late malformed required source tail invalidates new generation |
| C12 | Successful join establishes source snapshot | API page 1 and page 2 may have different revisions; F-05 consistency stays weak |
| C13 | A view can be materialized as new records without validation | New computed `authorProfile` requires own target schema, not merely post IDs |
| C14 | A row offset is a stable cross-generation ID | Inserting CSV row before index 4 changes offset; forbid durable positional views |
| C15 | Same content bytes mean same content identity | Renamed path-derived ID changes, even if bytes unchanged |
| C16 | Cache key needs only input body hashes | Schema/transform/inheritance/authorization changes alter results without changing body |
| C17 | All transforms have record-local read sets | Global sort, join, archive, duplicate detection need collection/keyspace barriers |
| C18 | A conservative invalidation is an error | Rebuilding a whole collection is safe; reusing stale entries isn't |
| C19 | Source metadata is part of every source JSON record | Leaks physical paths, conflates origin and content, and changes inferred schemas |
| C20 | No need to bound fanout/retention once input streams | Many-to-many joins can grow quadratically; finite quota failure is required |
| C21 | Inferred schema proves inherited metadata semantically correct | First-run descriptive inference is self-confirming; semantic precedence/identity independently checked |
| C22 | Record refs and dependency DAG need same shape | Reference list stores IDs; DAG stores producer deps; neither changes owning JSON root topology |
