# S05 Finite inference and evidence

The F04 full rules remain authoritative. This chapter fixes the default profile and deterministic lowering needed for implementation. Inference consumes postmaterialization exact JSON, after declared source-kind mapping and JSONTransform. It is not a decoder heuristic or a sample of the first records.

## Structural summary

At each typed evidence path retain: occurrence count; observed JSON kinds; object occurrence count and per-exact-key presence/child summaries; array occurrence count, empty-array count, total item observations and merged item summary. For records also retain total/empty owning-array counts and object-record count. Counters use checked finite integers. Evidence paths use property(JSONKey) and arrayItems; concrete indices remain addresses, not the aggregate item wildcard.

Each object increments its own object-occurrence denominator. A property's requiredness observations compare presence only to objects at that path, not null/string occurrences. Missing is absence of a property observation, never a null observation. Child observations merge across all occurrences, not by first-seen order. Array items merge across every array at the path, including arrays of objects mixed with scalars. Empty arrays contribute array evidence and zero item evidence.

Exact decoded scalar keys are distinct; composed and decomposed spellings remain distinct. Alternate escapes decoding to the same key spelling are the same property. Do not accumulate summaries in ordinary Swift String-keyed dictionaries if their equality collapses the required identity. JSONKey and qualified exact-key structures remain authoritative.

Numbers are classified by mathematical exactness, not machine floating point or lexical punctuation. 1, 1.0 and 1.000 are integers; 1.0000000000000000001 is a nonintegral number. Combining integer and number produces number. Overflow, huge exponents and comparison work remain bounded by the public exact-number API and allocated work allowance. No Double conversion may decide the inferred type.

## structural-v1 lowering

1. The observed type set is emitted in the fixed order null, boolean, object, array, integer, number, string, after integer is absorbed by number. A singleton uses the ordinary type string; a union uses a type array. Type-specific keywords coexist under the normal JSON Schema applicability rules. Do not infer oneOf alternatives or correlations from marginal observations.
2. Object summaries emit properties for every observed exact key, recursively lowered. Property order uses lexicographic UTF-8 bytes of decoded scalar spelling, independent of source record order. Do not infer required, additionalProperties:false, unevaluatedProperties:false or propertyNames constraints.
3. Array summaries emit items for the merged nonempty item summary. If zero items were observed, items is true. Do not infer tuple/prefixItems positions, minItems, maxItems, contains or uniqueItems.
4. Do not infer enum, const, numeric/string bounds, patterns, format, title, description, defaults, semantic roles or discriminators. A source hint contributes only through an explicitly selected declaration-generated authority, not by secretly changing this profile.
5. A records root always emits type:array and object items because the authored records mode requires objects. With zero records, items is {type:object}; fields are undetermined. An empty document array instead has items:true. An empty document object has type:object with no observed properties.
6. Emit the Draft 2020-12 dialect identifier at the generated root and an inference profile/report reference in Content metadata. Do not invent a global schema URI or include source credentials. Schema semantic identity is separate from JSON document byte order; canonical physical identity encoding is S08.

No summary occurs at a path that was never reached. A schema generated from null-only observations is a null type, not an unconstrained value. A path observed with both null and string gets both types; absence elsewhere does not itself add null.

## observed-required-v1

This explicit alternative applies structural-v1 plus required for every property whose presence equals the object-occurrence count at that object path. Sort the required keys by the same exact UTF-8 order. A zero object denominator emits no required claim. Report that the constraint is observational and can reject future valid business content. It does not imply requiredness in a sibling object branch, closedness or a minimum record count.

## Acceptance and weaknesses

Inference acceptance is an explicit finite predicate set, not a confidence percentage. Supported targets: allowEmptyRecords; minimumObjectObservations at a typed evidence path; requiredObservedPaths; maximumObservedTypeCount; and requireNonemptyItemEvidence at selected array paths. requiredObservedPaths is evidence coverage, not a request to emit JSON Schema required. Contradictory/impossible configuration fails admission. User-defined executable predicates require trusted Swift registration and a revision; they cannot enter through manifest code.

Reports enumerate weak evidence such as zero records, empty arrays, sparse properties, heterogeneous types and missing requested evidence. The default structural-v1 accepts these structural cases and exposes the weakness; an authored acceptance policy may reject them. A report must not say all business requirements were validated merely because its generated schema accepts its observations.

## Completion, incremental work and budgets

An accumulator may produce provisional summaries while records flow, but finish requires the complete materialized target and its source dependency receipts. Invalid late input invalidates the attempt's inference result. No sample-only profile is enabled in V1. Memory/work caps cover distinct paths, exact keys, counters, kinds, recursive depth, source evidence, generated schema size and diagnostics. Exhaustion fails, never silently truncates the schema.

Merging exact complete contributions is associative and order-independent for the schema summary, subject to checked limits; target record order is still semantically significant. Additions may merge summaries. Deletion/replacement/reuse requires an exact contribution ledger and qualified removal algebra; absent that proof, recompute the affected summary from the complete retained materialized target. Do not subtract approximate counters or keep a deleted field because a cached union cannot shrink.

The generated schema is admitted and validated by Swift-JSON. Synthesis is not a substitute validator. Reusing a summary requires matching materialization revision, root mode, inference profile, exact-key/number policies and complete dependency evidence. A frozen refresh generally validates the pin and need not reinfer; drift evidence, if requested, is a separate bounded report and cannot change authority.

## Literal examples

The fixture file stores source JSON as text to preserve exact numbers and Unicode spelling. Expected schema fragments omit the dialect header only for readability.

| Case | Expected structural result |
|---|---|
| records [] | array with object items; zero field evidence |
| document [] | array with items:true |
| [{a:1},{b:null}] | object items with a:integer and b:null; neither required |
| [{a:1},{a:2}] under observed-required-v1 | a:integer and required:[a] |
| [1.000,1.0000000000000000001] | number items, not integer |
| [{x:[]},{x:[1,"s"]}] | x array items union integer/string |

Examples are specification cases for implementation tests. The packet verifier checks their literal encoding and expected-profile references; it does not implement inference or certify Swift-JSON execution.
