# F-05 — Counterexamples and Adversarial Probes

Each probe describes an architectural behavior the acceptance gate must detect. **Model-executed** means a narrow Python check exists; **future qualification** means the real Swift implementation needs a test.

| Probe | Adversarial condition | Required behavior | Current evidence |
|---|---|---|---|
| CE-01 | Good first 100 CSV rows, malformed final CSV record | Whole-source receipt denied | Model terminal flag; real parser future |
| CE-02 | JSON array emits values before trailing malformed token | Provisional results cannot seal | Model; Swift stream has completion events |
| CE-03 | Source selects three API pages but claims entire catalog | Reject whole-source claim | Model |
| CE-04 | Valid selected scope, unverified unrelated content | May seal *only* under selected-scope policy | Model |
| CE-05 | Provider reached EOF but decoder not finalized | Reject source completion | Model |
| CE-06 | Decoder complete, extractor fails | Reject source completion | Model |
| CE-07 | Failed HTTP digest/trailer after useful JSON values | Reject source completion | Model; real transport future |
| CE-08 | Observed SHA of corrupted remote response mistaken for trusted expected digest | Must distinguish observed/verified integrity | Model integrity predicate |
| CE-09 | Weak/unknown ETag presented as pinned revision | Revision predicate not satisfied | Model |
| CE-10 | Two pages each have strong ETags, but no common pagination snapshot | No coordinated snapshot claim | Model |
| CE-11 | Two separate sources have same revision spelling | Does not prove coordinated snapshot | Model |
| CE-12 | Coordinator witness strings match but host never verified | Reject strict coordinated policy | Model |
| CE-13 | SQLite tables read in different transactions | No shared source-snapshot claim | Future provider qualification |
| CE-14 | File modified after immutable capture | Historical generation remains valid; freshness separate | Architecture only |
| CE-15 | File path-derived record ID renamed, digest unchanged | Invalidate identity/dependents | F01/F03 dependency rule; future |
| CE-16 | New `.meta.yml` changes inherited documents | Negative dependency invalidates cache | F03 model; F05 receipt gate |
| CE-17 | New post appears and changes latest-post ordering | Membership dependency invalidates view | F03 model; F05 receipt gate |
| CE-18 | Missing optional author becomes present | Absence dependency must invalidate join/view | F03 model; F05 gate |
| CE-19 | Two fan-out consumers accidentally see union of columns | Branch isolation failure blocks seal | F02 model; real Swift future |
| CE-20 | Branch finished but required third branch absent | Reject whole candidate | Model |
| CE-21 | Duplicate SKU under valid item schema | Semantic uniqueness blocks seal | Model |
| CE-22 | Schema validation passed but author reference unresolved | Reject semantic receipt | Model |
| CE-23 | Markdown source valid but required prepared HTML fails | Reject representation receipt | Model |
| CE-24 | F04 empty schema accepted as strong drift contract | Emit weakness gap; policy decides acceptance | F04 model + F05 model |
| CE-25 | Later refresh re-inferring schema to accept new wrong type | Reject unapproved schema revision | Model |
| CE-26 | Two concurrent first bootstraps for same collection | One CAS winner, loser rebase/reject | Model + SQLite CAS |
| CE-27 | Candidate sealed; power/process stops before activation | Active G0 survives | SQLite abrupt-process oracle (not power loss) |
| CE-28 | Crash after commit but before API acknowledgment | Active G1 survives; retry inspects state | SQLite abrupt-process oracle |
| CE-29 | G1 active while a reader pinned G0 | Reader stays on G0 across lookups | Model + SQLite WAL snapshot oracle |
| CE-30 | GC deletes superseded blobs while G0 reader alive | Must preserve pinned resources | Model; cross-process leases future |
| CE-31 | Unverified staged disk blob referenced by active manifest | Fail closure before activation | Architectural requirement; storage proof future |
| CE-32 | Two writers activate from stale G0 | Compare-and-swap conflict | Model + SQLite |
| CE-33 | Content G1 sealed, website deploy fails halfway | Content remains valid; publisher release separate | Architecture only |
| CE-34 | URL contains secret in source receipt/manifests | Redact; only nonsecret logical identifiers/fingerprints | Model minimal selection fingerprint; security review future |
| CE-35 | Source digest matches, selection profile changed | Cache key must include selection/projection/plan | F02/F03 rule; real cache future |
| CE-36 | Lossless streaming fan-out with unlimited slow-branch backlog | Bound staging/backpressure or fail | F02 logical proof; Swift performance future |
| CE-37 | Two targets independently pass but belong to same atomic group | Neither independently activates | Model |
| CE-38 | Actor-local lock mistaken for cross-process activation atomicity | Require backend CAS transaction | SQLite feasibility; Swift integration future |
| CE-39 | Hash includes Double-rounded source number | No trusted exact digest unless encoding qualified | F04 exact Decimal oracle; real codec future |
| CE-40 | Required schema registry `$ref` unavailable after seal | Do not seal; full immutable schema-resource closure | Architectural requirement; integration future |

**Adversarial audit principle:** every relevant failure must have a type, a named gate, a definitive stop condition, and an expected active-state outcome. A check's success in the Python models is not evidence that the source parser, decoder or Swift runtime performs that check in production.
