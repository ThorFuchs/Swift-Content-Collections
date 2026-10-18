# F-04 — Adversarial Counterexamples and Resolutions

The goal is to test whether schema synthesis can mislead or break under realistic input, not just to generate plausible looking JSON Schema.

| # | Adversarial case | Unsafe implementation | Proposed resolution |
|---|---|---|---|
| CE-01 | Header-only CSV | Invent `name:string` from header even though no materialized records and no declarations | Only records-root object shape; schema notes no field evidence |
| CE-02 | First batch has strings, later batch has numbers | Finalize from first chunk | Wait for completed target, union exact observed types |
| CE-03 | Nested empty array | Treat as array of strings from field name `tags` | `items:true` and unknown item type report |
| CE-04 | JSON `1.0` | Treat lexeme as non-integer | Mathematical integral value is `integer` |
| CE-05 | Exact `1.000000000000001` | Float rounds to 1, infer integer | Exact decimal remains nonintegral `number` |
| CE-06 | CSV `00123` | Auto-coerce to integer | Remains string unless explicit materialization converter |
| CE-07 | `null` and absent | Translate absent into null | Track property-present counter and observed null type independently |
| CE-08 | First corpus happens to have `title` everywhere | Infer mandatory title from coincidence without declaration | Default open structural; `observed-required-v1` opt-in |
| CE-09 | Only two observed prices (10, 20) | Infer `enum:[10,20]` or `maximum:20` | Do not promote sample extrema unless declared policy |
| CE-10 | Two record variants overlap | Emit `oneOf` and reject an overlapping valid object | Conservative merged item properties or authored discriminator |
| CE-11 | Authored schema rejects data | Switch to inference and declare success | Reject; authored schema remains independent authority |
| CE-12 | Rebuild after frozen string→number drift | Re-infer and silently widen schema | Frozen conformance failure; explicit evolution proposal |
| CE-13 | New property on weak frozen schema | Claim schema ensures no field drift | Correctly accept under open schema and disclose lack of closedness |
| CE-14 | An author reference points nowhere | Infer `authorId:string` and declare content qualified | F03/F05 semantic reference validation still required |
| CE-15 | Source acquisition fails after first 100 rows | Freeze schema from seen prefix | No completed target receipt: forbid finalization |
| CE-16 | Selected source window excludes invalid rows | Claim original source fully schema-valid | Infer only materialized target; F05 source coverage remains scoped |
| CE-17 | Million unique field names | Produce unbounded schema or truncate silently | Finite field/schema quotas; fail candidate |
| CE-18 | YAML timestamp string without timezone | Automatically infer JSON `format:date-time` | Source projection policy and explicit conversion only |
| CE-19 | XML mixed-content nodes | Flatten all children into object properties | Adapter preserves ordered children; inference describes emitted JSON |
| CE-20 | Recursive authored schema with `$dynamicRef` | Ignore contextual scope in descriptor | Use compiled evaluation applicability; not raw declaration lookup |
| CE-21 | `default: false` annotation | Insert missing property | No mutation; explicit JSONTransform defaults only |
| CE-22 | Cached incremental summary after deletion | Keep stale field/type observations | Exact counted contribution subtraction or conservative clean recompute |
| CE-23 | Schema promotion fails after content prepared | Commit new schema but keep old content | F05 must activate candidate schema+content together or neither |
| CE-24 | Source target schema with root object reused for `products[]` records | Validate record array against wrong schema root | Require explicit appropriate target schema binding |
| CE-25 | A document JSON array of scalar values | Force into records and reject scalars | Author can choose document root; only records mode requires object entries |
| CE-26 | Multiple plausible human `description` values from `allOf` | Pick arbitrary last branch | Versioned effective-descriptor conflict policy |
| CE-27 | New derived view sorted by date | Infer stronger source chronology because result sorted | Schema describes target structure, not inferred semantic time-order business rule |
| CE-28 | Source-native selector changes field set | Cache schema based only on source bytes | Selector/transform plan and completed target dependencies enter F03 fingerprint |

**Conclusion:** These counterexamples do not force a new content topology or transformation engine. They require keeping inference descriptive, authority pinned, errors explicit, and semantic/coverage obligations separate.
