# Qualification plan

All scenarios below are planned implementation checks, not executed proof results. They extend rather than replace the previous packet's 32 checks and canonical source matrices. The prior Python models and old Swift 6.2.1 spike remain their originally labeled evidence; this packet does not rerun or upgrade them.

Use SwiftPM external-consumer tests at the actual toolchain/dependency pin. Keep tests focused on observable invariants and failure boundaries, with real backend corpora where a model cannot establish parser/transport behavior. Swift concurrency qualification needs suspended operations and cancellation races, not just a sequential happy path. S08/S09 add crash-injection tests.

| Check | Requirement | Trigger | Expected outcome |
|---|---|---|---|
| Q-S03-001 | S03-R001 | unknown or incompatible decoder registration | opening fails before provider open is called |
| Q-S03-002 | S03-R002 | manifest locator escapes a granted root or redirect scope | provider denies access; parser cannot reopen it |
| Q-S03-003 | S03-R003 | adapter fabricates success report or wrong attempt ID | coordinator rejects; no envelope |
| Q-S03-004 | S03-R004 | byte and direct-value routes complete independently | each requires its nonoptional route-specific receipt |
| Q-S03-005 | S03-R005 | first selected record valid; final row malformed | attempt fails after useful output; candidate cannot seal |
| Q-S03-006 | S03-R006 | two next calls suspended at a provider await | one owns demand; other receives concurrentSourceOperation |
| Q-S03-007 | S03-R007 | abort races with late provider callback | no post-abort record or envelope escapes; cleanup once |
| Q-S03-008 | S03-R008 | finish before actual exhaustion and finish twice | first reports sourceNotExhausted; repeated successful finish is rejected |
| Q-S03-009 | S03-R009 | event expands to many records; pump stalls or retains a suffix | bounded one-output demand; retained bytes charged; stalled adapter fails |
| Q-S03-010 | S03-R010 | CSV empty/absent/null-like text plus exact Unicode keys | distinct exact payloads and honest logical locators |
| Q-S03-011 | S03-R011 | origin contains credential and SQL type hint | credential never reaches named input; hint never asserts schema authority |
| Q-S03-012 | S03-R012 | individual ETags supplied for common-snapshot requirement | consistency predicate fails while coverage may be complete |
| Q-S03-013 | S03-R013 | two branches consume one source at different speeds | one physical owner; bounded backpressure/staging; independent counts |
| Q-S03-014 | S03-R014 | retry resumes from suffix without immutable revision proof | reject replay; never splice attempts |
| Q-S03-015 | S03-R015 | many small valid records exhaust parent job quota | failure despite each per-record cap being satisfied; leases release correctly |
| Q-S03-016 | S03-R016 | syntax failure followed by close failure and timeout | syntax remains primary; bounded secondary cleanup report |
| Q-S05-001 | S05-R001 | authored/frozen authority fails or pin cannot load | no fallback; old active authority/content preserved |
| Q-S05-002 | S05-R002 | same JSON array selected as document and records targets | authored topology remains distinct; records reject nonobjects |
| Q-S05-003 | S05-R003 | schema ref points to unregistered HTTP URI | no fetch; public offline compiler reports unresolved resource |
| Q-S05-004 | S05-R004 | sidecar and inline x-content requests mixed; key exists inside default | inline request rejected only at actual schema location; data key preserved |
| Q-S05-005 | S05-R005 | late materialized record invalidates provisional inference | no accepted summary/pin from incomplete attempt |
| Q-S05-006 | S05-R006 | composed/decomposed keys and precise noninteger decimal | distinct fields; exact numeric kind; record permutation leaves summary invariant |
| Q-S05-007 | S05-R007 | repeated identical values/fields in structural-v1 | no enum/const/required/closedness/format invented |
| Q-S05-008 | S05-R008 | zero records, empty document array, sparse and heterogeneous data | honest distinct schemas/evidence and weaknesses |
| Q-S05-009 | S05-R009 | observed-required-v1 with nested objects mixed with null | denominator counts only object occurrences; observational origin retained |
| Q-S05-010 | S05-R010 | requiredObservedPaths absent or item evidence empty | explicit acceptance failure without silently adding schema constraints |
| Q-S05-011 | S05-R011 | failure/crash/CAS conflict between seal and activation | content and proposed pin never diverge; former active state retained |
| Q-S05-012 | S05-R012 | new scalar type under frozen schema; explicit evolution | refresh rejects; evolution validates full candidate before CAS |
| Q-S05-013 | S05-R013 | anyOf/allOf/oneOf/if and dynamic references with title annotations | only successful applicability, complete collection; compare public sibling locations |
| Q-S05-014 | S05-R014 | conflicting titles and equal-precedence overrides | fail conflict; explicit empty string retained; exact fallback origins |
| Q-S05-015 | S05-R015 | nullable/required summary unsupported or diagnostics exhausted | undetermined only for supported calculus limit; operational exhaustion throws |
| Q-S05-016 | S05-R016 | delete last occurrence of field; exceed descriptor variant cap | recompute unless qualified removal algebra; never stale summary or truncated descriptors |
| Q-S07-001 | S07-R001 | Markdown frontmatter/body extracted and body associated after transform | no implicit JSON field; canonical body artifact and owner recorded |
| Q-S07-002 | S07-R002 | relative image/path requests undeclared acquisition | reject/unresolved reference; no converter I/O |
| Q-S07-003 | S07-R003 | two resource aliases share bytes but publication names collide | semantic identities remain distinct; collision policy rejects publication |
| Q-S07-004 | S07-R004 | facets added to exact text and source-native time token | canonical JSON unchanged; explicit qualifying revision and source distinction |
| Q-S07-005 | S07-R005 | converter requests missing dependency or attempts host callback | only closed prepared dependencies supplied; missing required input fails |
| Q-S07-006 | S07-R006 | converter returns safe flag or forged qualification metadata | proposal alone cannot construct accepted representation |
| Q-S07-007 | S07-R007 | resource membership/absence changes with same owner text | invalidate and recompute according to recorded dependencies |
| Q-S07-008 | S07-R008 | identical output under different qualifier/context revision | do not reuse trust solely by digest |
| Q-S07-009 | S07-R009 | required representation is inapplicable or rejected | candidate cannot seal |
| Q-S07-010 | S07-R010 | optional permitted data rejection versus cancellation/limit/integrity | only explicit data category records optionalFailure; operational errors propagate |
| Q-S07-011 | S07-R011 | prepare payload then close parent scope; request oversize payload | prepared handle stays valid/pinned; oversize preparation fails before exposure |
| Q-S07-012 | S07-R012 | plain-v1 receives exact text then a numeric/object value | text preserved; unsupported kinds inapplicable, no stringify |
| Q-S07-013 | S07-R013 | entity-looking input, markup, quotes and CRLF through html-text-v1 | exact fixture outputs; one escaping pass from canonical text |
| Q-S07-014 | S07-R014 | malformed/foreign HTML, events, encoded schemes and reparse mutation | strict parser/tree/URL policy rejects; no unqualified backend fallback |
| Q-S07-015 | S07-R015 | leap day/local time/-00:00/relative URL without base | only declared exact grammar admitted; no ambient timezone/base or I/O |
| Q-S07-016 | S07-R016 | unknown facet/receipt version and cross-generation body/resource | version/integrity/generation admission error; cannot mint a trusted handle |

## Acceptance boundaries

The actor facade must pass a real Swift 6.4 external-consumer compile and the race checks before transport API qualification. Failure may prompt an API spelling/access adjustment or reopening D-S03-01; it may not weaken unique demand, cumulative bounds or terminal semantics.

The schema consumer must use the actual public options/result surface and test successful-branch completeness, dynamic references, exact numeric/key handling and operation-budget reconciliation. Source inspection alone is insufficient.

The HTML/URL profile requires a real parser/serializer corpus, including serialized reparsing in the declared context, namespace and encoded-URL cases. html-text literal checks cannot certify fragment safety. Temporal profile tests include Gregorian leap rules, fractional limits, exact offset/instant mapping and rejection of unsupported spellings.

Package graph/build, backend pin/licence and platform CI checks remain S10/S11/S15. Full readiness requires S16's executable acceptance checklist. No new early feasibility proof is proposed unless one of those concrete checks exposes an architecture-changing uncertainty.
