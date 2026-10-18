# F-05 — Qualification Matrix (102 proposed scenarios)

**Status:** architecture acceptance scenarios, **NOT** 102 executed implementation tests. The separate Python model and SQLite oracles report their own actual test counts.

Each scenario has a testable expected outcome and an evidence-status label. `model` = current focused logical oracle; `SQLite` = current local SQLite proof; `future` = Swift/provider/backend integration remains to be implemented. Crosswalk references cite predecessor architecture rather than newly run proofs.

## Coverage

| ID | Adversarial input / condition | Expected gate outcome | Evidence status |
|---|---|---|---|
| F05-Q001 | Whole-file CSV with pruned columns reaches physical EOF | Accept whole-source after full syntax and completion receipts | model |
| F05-Q002 | CSV selected prefix contains all requested rows but unread malformed suffix | Reject whole-source claim despite useful prefix | model/Swift future |
| F05-Q003 | Selected remote page set closes exactly | Allow only selected-scope policy; record page scope | model |
| F05-Q004 | Requested whole catalog but provider has no enumerable terminal boundary | Reject as unprovable | future |
| F05-Q005 | Provider EOF with incomplete decoder final buffer | No source completion | model |
| F05-Q006 | Decoder complete but extractor not finalized | No source completion | model |
| F05-Q007 | Source cancellation after provisional branch output | Abort candidate; retain prior active | model |
| F05-Q008 | Folder scan reports unchanged but newly added file changes membership | Require snapshot/inventory evidence or conservative invalidation | F03 model; future |
| F05-Q009 | Empty header-only CSV with terminal source receipt | Admit zero records under authored records mode | model/F04 |
| F05-Q010 | JSON subtree selected without verifying sibling syntax | Do not advertise whole-document coverage | model |
| F05-Q011 | Duplicate fan-out delivery of a selected record | Reject target dispatch receipt | F02 model; future |
| F05-Q012 | Physically pruned binary file claims skipped bytes validated | Reject unsupported verification claim | future |

## Integrity

| ID | Adversarial input / condition | Expected gate outcome | Evidence status |
|---|---|---|---|
| F05-Q013 | Observed local SHA-256 exists with no trusted expected digest | Report observed bytes only, not externally verified integrity | model |
| F05-Q014 | Trusted expected digest matches all completed bytes | Allow declared verified-integrity predicate | model |
| F05-Q015 | Trusted expected digest mismatches | Reject source | future transport; model flag |
| F05-Q016 | HTTP response ends before required trailer or Content-Digest check | Reject transport completion | model |
| F05-Q017 | Declared Content-Length matches partial first chunk only | Do not certify stream completion | future |
| F05-Q018 | Repr-Digest for range reconstruction checked against right representation | Distinguish representation integrity from content bytes | future |
| F05-Q019 | Blob digest matches while plan/selector changes | Invalidate/re-qualify dependent target | F02/F03 model; future |
| F05-Q020 | Corrupted sealed artifact on activation | Reject manifest/artifact closure; no pointer change | model manifest tamper; blob future |

## Consistency

| ID | Adversarial input / condition | Expected gate outcome | Evidence status |
|---|---|---|---|
| F05-Q021 | Two independent successful HTTP pages with no snapshot token | Accept only per-response observed policy | model |
| F05-Q022 | Strict coordinated snapshot required but sources have no witness | Reject with consistencyInsufficient | model |
| F05-Q023 | Two sources expose identical unverified snapshot strings | Reject as insufficient host attestation | model |
| F05-Q024 | Trusted coordinator witness covers both source IDs and revisions | Accept strict coordinated policy (model assumption of witness truth) | model |
| F05-Q025 | Trusted witness covers only first of two sources | Reject strict coordinated policy | model |
| F05-Q026 | One file digest checked after prior capture | Establish byte equality only, not source freshness | future |
| F05-Q027 | Revision-pinned HTTP response lacks provider revision evidence | Reject revision-pin requirement | model |
| F05-Q028 | Source revision token changes during pagination | Reject under pinned-revision policy | future |
| F05-Q029 | SQLite read transaction uses one consistent source snapshot | Accept single-source snapshot when provider proves transaction scope | SQLite mechanism; provider future |
| F05-Q030 | SQLite related tables read in separate transactions | No source-snapshot claim without coordination | future |
| F05-Q031 | Strict freshness requested without qualifying freshness attestation | Reject, do not infer freshness from last modified | model |
| F05-Q032 | Replayed mutable URL returns identical content under trusted checksum | Can claim equality of checked bytes, not common remote snapshot | F02; future |

## Fanout and materialization

| ID | Adversarial input / condition | Expected gate outcome | Evidence status |
|---|---|---|---|
| F05-Q033 | One JSON source feeds document+two record collections | Require three branch receipts before seal | model/atlas |
| F05-Q034 | Only two of three declared fan-out branches finish | Reject whole candidate | model |
| F05-Q035 | One branch receives another branches pruned field | Reject branch-view isolation | F02 model; Swift future |
| F05-Q036 | Same source read under incompatible decoder profiles | Split projection groups or qualified byte-stage; never reinterpret silently | F02; future |
| F05-Q037 | Branch accepts transformed prefix but upstream tail invalid | No whole-source seal | model |
| F05-Q038 | Native selection omits field needed by JSONTransform | Plan failure instead of treating as null | F02; future |
| F05-Q039 | Transform returns scalar under records root | Reject shape regardless of schema inference | atlas/F04 |
| F05-Q040 | Record-window streaming plus global sort hits disk budget | Fail finite resource gate, not truncate | F03; future |
| F05-Q041 | Source replay from mutable URL differs from first pass | Reject mixing revisions | F02; future |

## Schema authority

| ID | Adversarial input / condition | Expected gate outcome | Evidence status |
|---|---|---|---|
| F05-Q042 | Authored target schema validates completed root | Independent conformance receipt required | model/atlas |
| F05-Q043 | Authored target schema rejects changed price type | Reject, do not fall back to inference | F04 fixture; future Swift |
| F05-Q044 | First inferred schema is synthesized from completed target | Synthesis integrity receipt, not source correctness | F04 model/F05 model |
| F05-Q045 | Empty records target yields weak object-item schema | Allow only if declared inference-strength policy permits | F04/F05 model |
| F05-Q046 | Bootstrap lacks inference-strength report | Reject bootstrap acceptance | model |
| F05-Q047 | Target conforms to frozen inferred schema | Permit later refresh with same schema authority | model |
| F05-Q048 | Refresh silently produces new schema revision | Reject unless explicit schema evolution | model |
| F05-Q049 | Two concurrent first bootstraps race | Only one CAS activation; losing build rebase or fail | model/SQLite |
| F05-Q050 | Schema resources external $ref are missing from sealed closure | Reject even if validation was previously cached | future |
| F05-Q051 | Effective descriptor variant condition changes | Invalidate descriptor evidence based on actual schema evaluation | F04; future |

## Semantic qualification

| ID | Adversarial input / condition | Expected gate outcome | Evidence status |
|---|---|---|---|
| F05-Q052 | SKU keys duplicated under a valid JSON Schema | Reject identity uniqueness | model |
| F05-Q053 | Post references missing author | Reject semantic qualification | model |
| F05-Q054 | View references deleted entry | Reject view qualification | model |
| F05-Q055 | Required Markdown HTML conversion fails | Reject representation receipt | model |
| F05-Q056 | Prepared HTML in text context reused in JS attribute | Context policy must fail in publisher/representation contract | future |
| F05-Q057 | New derived owning content bypasses target schema | Reject owning content qualification | F03; future |
| F05-Q058 | Nested XML document has mixed content order | Require fidelity-preserving JSON profile | atlas; future |
| F05-Q059 | Declared identity from pathname missing on in-memory source | Explicitly fail or use authored fallback | F01; future |
| F05-Q060 | Source facts input not authorized by host | Reject binding prior to transform | F01; future |
| F05-Q061 | Required asset blob has no verified digest | Reject artifact closure | future |

## Dependency closure

| ID | Adversarial input / condition | Expected gate outcome | Evidence status |
|---|---|---|---|
| F05-Q062 | Ancestor metadata changes child page defaults | Invalidate all affected descendants | F03 model |
| F05-Q063 | Previously nonexistent nearer meta file is created | Negative dependency invalidates affected pages | F03 model |
| F05-Q064 | Missing optional author becomes present | Absence dependency invalidates join | F03 model |
| F05-Q065 | New post outranks last latest-posts view member | Membership dependency invalidates view | F03 model |
| F05-Q066 | Schema policy changes with same target JSON | Invalidate schema/descriptor-dependent results | F04; future |
| F05-Q067 | Source decoder projection version changes with same bytes | Invalidate dependent materializations | F02/F03; future |
| F05-Q068 | Dependency proof cannot be resolved precisely | Conservatively recompute larger stage | F03 model |
| F05-Q069 | Cache contains matching content hash but stale author join | Do not promote cache entry without dependency closure | F03; future |
| F05-Q070 | All F03 input scopes and reference views settled | Permit dependency receipt for seal | model |

## Seal and activation

| ID | Adversarial input / condition | Expected gate outcome | Evidence status |
|---|---|---|---|
| F05-Q071 | All declared sources/branches/schema/semantics settled | Produce immutable sealed candidate | model |
| F05-Q072 | Sealed candidate exists but activation not called | Active pointer stays at earlier generation | model |
| F05-Q073 | Source receipt refers to different build ID | Reject mismatched proof chain | model |
| F05-Q074 | Fan-out branch set contains undeclared extra output | Reject unexpected receipt set | model |
| F05-Q075 | Manifest mutated after sealing | Detect changed digest; block activation | model |
| F05-Q076 | Concurrent writers both expect G0 | One CAS winner; one conflict | model/SQLite |
| F05-Q077 | Content + schema pins committed in one SQLite transaction | No readers observe mixed schema/manifest state | SQLite |
| F05-Q078 | Attempt to activate fabricated seal ID | Reject unknown/corrupted seal | model |
| F05-Q079 | Schema authority changed in refresh without explicit evolution | Reject prior to seal | model |
| F05-Q080 | One target qualified, sibling failed in same atomic group | Never activate subset | model |
| F05-Q081 | Activation conflict after successful seal | No forced last-wins activation | model/SQLite |
| F05-Q082 | Reactivating identical immutable candidate | Require explicit idempotency semantics | future |

## Reader pinning and recovery

| ID | Adversarial input / condition | Expected gate outcome | Evidence status |
|---|---|---|---|
| F05-Q083 | Reader pins G0 before writer activates G1 | Reader continues seeing G0 across all collections | model/SQLite |
| F05-Q084 | New reader starts after G1 commit | Reader sees G1 and its schema pins | SQLite |
| F05-Q085 | Process exits before SQLite transaction COMMIT | Old manifest, pins and pointer survive in tested environment | SQLite abrupt exit |
| F05-Q086 | Process exits after COMMIT before response | New manifest, pins and pointer visible on reopen | SQLite abrupt exit |
| F05-Q087 | Orphan staged blob from failed candidate remains | Not externally visible, safely collectible | future |
| F05-Q088 | GC triggered with pinned superseded generation | Retain pinned generation and its artifacts | model |
| F05-Q089 | GC runs after last pin release | May collect superseded generation per policy | model |
| F05-Q090 | Crash after seal before activation | Candidate remains noncurrent; recovery/GC rules apply | model/SQLite future |
| F05-Q091 | SQLite attached two databases in WAL | Do not claim cross-file atomicity | official SQLite docs |
| F05-Q092 | External blob missing after pointer commit | Integrity failure; do not serve incomplete handle | future |
| F05-Q093 | Power is cut mid-transaction on target platform | Must independently qualify durability assumptions | future |
| F05-Q094 | Reader lease exists only in dead process | Recover lease correctly; no premature delete or leaks | future |

## Publisher and security

| ID | Adversarial input / condition | Expected gate outcome | Evidence status |
|---|---|---|---|
| F05-Q095 | Content activated but HTML route collision occurs | Publisher release fails separately | future |
| F05-Q096 | Content activated but CDN upload fails | Do not call Content Generation invalid; publisher handles rollback | future |
| F05-Q097 | Two versions read by independent user requests | Allowed, each request pinned internally | architecture |
| F05-Q098 | Private signed URL appears in public manifest | Reject/redact secret-bearing content | model partial; security future |
| F05-Q099 | Provider attempts out-of-grant file access | Reject at source-grant boundary | F01 acquisition; future |
| F05-Q100 | Stage diagnostic exceeds bounded log memory | Fail/limit diagnostics under quota | future |
| F05-Q101 | Catalog export uses source freshness claim without time policy | Do not claim latest data | model |
| F05-Q102 | Undeclared source domain schema fails on harmless raw input | No mandatory source-schema validation by default | architecture |

## Acceptance direction

The default is fail-closed: any missing required receipt, inconsistent plan/build identity, unsupported consistency requirement, target qualification failure, invalid immutable artifact, or activation conflict cannot publish partial content. Where a weaker declared policy is accepted (e.g. selected-scope remote pages), the actual scope and consistency evidence remain visible in the seal.

The logical qualification suite must eventually be realized as real Swift 6.4 cross-platform tests against the public source adapters, JSONTransform, Schema compiler, semantic qualifiers and durable generation backend.
