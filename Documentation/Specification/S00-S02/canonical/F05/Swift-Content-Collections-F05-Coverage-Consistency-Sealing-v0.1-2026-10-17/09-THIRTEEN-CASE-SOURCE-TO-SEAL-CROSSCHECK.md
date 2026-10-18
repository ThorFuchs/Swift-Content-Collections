# F-05 — All Thirteen Source-to-Seal Acceptance Traces

**Source of target examples:** exact `UC-01`–`UC-13` fixtures from the earlier architecture gate, copied via F04 to `fixtures/e2e/`. Their existing root-mode declarations are copied to `fixtures/e2e/ROOT-MODES.json`. F05 does not silently replace source/target meanings.

Each trace states the **accepted declared source scope**, target shape/authority, positive F05 acceptance evidence, and a negative counterexample. These are logical acceptance traces, not actual end-to-end source acquisition runs.

## UC-01 — Headered CSV: anonymous members table

**Source / selection:** one CSV document; optionally a row/column native selector. Under whole-source policy, scan all required records including discarded rows and quoted delimiters to EOF. **Projection:** canonical JSON array of object rows with string values (`00123`, `true` stay strings). **Materialization:** anonymous `records` target. **Schema:** first-run bootstrap inferred from the completed target, with strength report; schema freeze and root receipt are co-activated. **Seal:** one source triad + branch dispatch and schema synthesis integrity; no identity requirement. **Counterexample:** malformed final quoted row after selected prefix -> source completion fails -> no new seal. If selected-scope was expressly chosen, claim only that selected scope.

## UC-02 — Products CSV with SKU identity

**Source:** complete headered CSV with explicit column projection, or declared selected scope. **Target:** `products: records`, stable `sku` entry identity index, exact strings unless authored conversion. **Schema:** bootstrapped or declared/frozen target. **Seal:** source + transform + schema + uniqueness witness. **Counterexample:** two products have same SKU despite valid JSON Schema -> semantic receipt fails and previous generation stays active. Subsequent ID/index recalculation cannot silently change ordering or identity policy.

## UC-03 — JSON object keyed by author ID

**Source:** one keyed JSON document, not a records array by format fiat. **Selection:** declared root or keyed subtree; provenance includes original keys as **content structure**. **Target:** `authors: records` via authored JSONTransform key enumeration, with stable IDs and deterministic enumeration order. **Schema:** inferred target array schema, not original object schema. **Seal:** full source completion as declared, key-to-value transformation, unique target IDs, schema. **Counterexample:** explicit key normalization causes two original keys to produce one target ID; reject without arbitrary last-wins. Source schema hints do not silently become target schema authority.

## UC-04 — YAML/TOML singleton settings

**Source:** one exact, versioned projection to Source JSON; unsupported native constructs reject unless explicitly accommodated by a qualified profile. **Target:** one `settings: document` root, no entry IDs. **Schema:** inferred structural target or authored target. **Seal:** exact projection profile receipt, completed document framing, target schema and resource accounting. **Counterexample:** local TOML date/time automatically converted into UTC or YAML cycle discarded under strict profile; projection loses meaning and must not certify exactness. No need for a source-level schema conformance requirement.

## UC-05 — Markdown folder to posts

**Source:** declared file inventory with versioned Markdown/front-matter projection, often native-file selection. **Target:** `posts: records`, body strings, optional provenance-derived identity. **Schema:** target item schema or first-run inferred. **Seal:** completed file-set enumeration; F01 path fact binding if slug field is authored; identity uniqueness; required body representation receipt. **Counterexample:** new Markdown file appears in selected directory while scan claims complete unversioned inventory, or a renamed path invalidates path-derived ID but cache reuses old ID; require inventory/snapshot evidence or conservative invalidation.

## UC-06 — Documentation metadata inheritance

**Source:** Markdown files, ancestor `.meta.yml` and navigation configuration within an explicitly enumerated scope. **Target:** qualified `documents: records`; navigation as derived ordered reference view. **Schema:** after F03 inheritance, not raw source defaults. **Seal:** applied metadata precedence, dependency graph with ancestor file + *absence* of closer metadata file, valid references/views, required representations. **Counterexample:** newly introduced descendant `.meta.yml` affects pages despite not being in prior positive dependency set; stale cached pages fail F03 closure/recompile before F05 seal.

## UC-07 — Blog posts and authors

**Source:** Markdown posts plus author records; may have different source revision evidence. **Target:** `posts` and `authors` records collections in one declared generation. **Schema:** separate target schema for each; can bootstrap/freeze independently within same activation. **Seal:** all sources settle, ID-valued author references resolve, category and latest-post views derive deterministically, generation-wide completeness. **Counterexample:** a post points to a missing author and `posts` finished but `authors` is incomplete; do not activate posts alone.

## UC-08 — One source feeding three owning targets

**Source:** one JSON document with `/site`, `/authors`, `/articles`; F02 coordinated selector union. **Target:** `settings: document`, `authors: records`, `articles: records` from one source attempt. **Schema:** three separate target authorities; source root schema does not automatically qualify each target. **Seal:** one source triad, matching fan-out dispatch to all three branches, each branch's complete qualification, reference validity. **Counterexample:** `/articles` consumed early then decoder misses trailing invalid source or branch view accidentally inherits `/authors` fields; reject under whole-source policy, or detect violated branch isolation.

## UC-09 — CSV + Markdown + JSON authors

**Source:** three named providers and independently attested scopes. **Target:** `articles` + `authors` records via explicit exact-key join/cardinality and body qualification. **Schema:** two target authorities; F03 join and provenance checks. **Seal:** all source coverage, join validity, references, representations, dependency closures. **Consistency:** ordinary per-source completion allowed only if policy explicitly accepts that; a coordinated snapshot cannot be invented across the three. **Counterexample:** independent sources drift during sequential reading when `requireCoordinatedSnapshot` is set -> reject for insufficient evidence even if JSON/schema checks pass.

## UC-10 — Authored Draft 2020-12 complex catalog

**Source:** one JSON document, identity Source JSON projection. **Target:** `catalog: document` retaining the original nested structure. **Schema:** **authored schema**, explicitly bound to the target, compiled and independently validated; no inference rescue. **Seal:** source completion and exact canonical numeric validation, schema receipt, optional semantic additions, immutable manifest. **Counterexample:** `price` becomes a string and authored schema rejects it. A self-inferred schema that would admit the bad value must never replace the authored authority.

## UC-11 — Paginated remote products

**Source:** remote selected pages or explicitly full enumerated result, with declared native selector and a pagination termination contract. **Target:** `remoteProducts: records`, with IDs and target schema. **Seal:** every required page and transport/trailer/integrity receipt; truthful revision/snapshot evidence, duplicates checked. **Policy example:** per-response observed coverage may be acceptable in a preview build; a transactional catalog export policy requires a server-supported snapshot or equivalent trustworthy evidence. **Counterexample:** page 2 uses a changed source revision and repeats product `r1`; both duplicate-ID qualification and consistency requirements may independently fail. Completed HTTP responses alone do not prove catalog snapshot consistency.

## UC-12 — Empty CSV and later evolution

**Source:** header-only CSV with completed selected/whole scope and zero row observations. **Target:** `emptyMembers: records` -> `[]`; root mode is authored. **Schema:** first-run inferred `{"type":"array","items":{"type":"object"}}`, with empty-corpus weakness report. **Seal:** only if declared minimum inference strength allows such weakness; schema pin activates with empty generation. **Counterexample:** a new field in a later record conforms to weak prior schema; the compiler must **not** call this a drift failure unless an actually frozen constraint is violated. Similarly, do not silently re-infer stronger constraints on refresh.

## UC-13 — XML mixed content into document tree

**Source:** one XML document projected under a versioned, fidelity-preserving ordered-tree profile. **Selection:** optional subtree; coverage appropriately scoped. **Target:** `xmlArticle: document`, nested JSON with ordered `children`; no graph topology. **Schema:** authored or inferred target. **Seal:** decoder completes XML framing, namespace/text-order handling satisfies projection profile, target schema+required reps complete. **Counterexample:** adapter flattens alternating text/element children into a key-value dictionary, losing mixed-content order; cannot claim qualified exact source projection. An incomplete XML subtree must not get a whole-document receipt.

## F05 crosscase outcome

All thirteen can be given a meaningful F05 acceptance policy, using the **same four evidence planes** and two target root modes. None requires a general graph-shaped owning collection. **UC-06, UC-09, UC-11 and UC-12 remain especially sensitive** to metadata dependency closure, multi-source consistency, pagination snapshots and inferred-schema weakness; they are now representable as explicit gate conditions rather than exceptions to the pipeline.

The included Python atlas tests validate the copied **materialized target fixtures** against illustrative F04 schemas (UC-10 against a separately authored catalog schema) and exercise F05 receipt/activation logic. They do **not** perform acquisition, remote API calls, Swift transformations, real source-native selection or the actual Content Collections compiler.
