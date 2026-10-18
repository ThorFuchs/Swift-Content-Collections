# S00 to S02 qualification requirements

Static packet checks cover source preservation, identifiers, fixture structure, rule mappings, package acyclicity and links. They do not execute Content Collections. Every scenario below is a planned implementation check.

| ID | Scenario | Required result |
|---|---|---|
| Q-S01 | Scalar/null/array/object documents | Exact value, no synthetic wrapper/ID |
| Q-S02 | Empty array in both root modes | Distinct explicit root metadata |
| Q-S03 | Scalar item in records | Candidate rejected |
| Q-S04 | Anonymous records | Local ordinal works; stable lookup unavailable |
| Q-S05 | Duplicate stable IDs | Reject; preserve old active generation |
| Q-S06 | Provenance-derived ID | No automatic JSON injection |
| Q-S07 | Composed/decomposed names | Exact scalar identities distinct |
| Q-S08 | Equivalent decoded escape spellings | Same key; prohibited duplicate rejected |
| Q-S09 | Star property versus array-item pattern | Typed identity differs |
| Q-S10 | Missing/null/empty values | Distinct; wrong kind is error |
| Q-S11 | Large integer/exact decimal | No Double loss |
| Q-S12 | Ordinary description/value/html/$descriptor keys | No metadata/system collision |
| Q-S13 | Missing authored description | Empty plus absent origin |
| Q-S14 | Applicable descriptor variants/conflict | Preserve variant; no first-branch guess |
| Q-S15 | Default/format/readOnly annotations | No mutation/coercion/authorization |
| Q-S16 | Unknown constraint knowledge | No false Boolean or swallowed error |
| Q-S17 | View versus derived target | Existing owner versus new qualification |
| Q-S18 | Anonymous ordinal reference | No cross-generation stable claim |
| Q-S19 | Activation during pinned read | Existing reader retains old generation |
| Q-S20 | Record/view page | Bound/order/original ordinals preserved |
| Q-S21 | Oversized subtree | Limit failure, no truncation/eager whole corpus |
| Q-S22 | Scope closes while values survive | New work fails; resident handles remain valid |
| Q-S23 | Wrong-generation token/handle | Explicit mismatch |
| Q-S24 | Missing/corrupt artifact | Failure, no source reread/silent generation switch |
| Q-S25 | Representation availability | Explicit status/error, no lazy conversion |
| Q-S26 | Equal HTML bytes/different context | Distinct qualification |
| Q-S27 | Core-only external consumer | No renderer/native-provider compile dependency |
| Q-S28 | External backend constructor access | Verified gateway works; unchecked handles unavailable |
| Q-S29 | Source/HTTP/SQLite composition | No Liquid dependency or second JSON grammar |
| Q-S30 | Actual root resolution | Matches documented optional dependency cost |
| Q-S31 | Liquid sibling install | Real independently consumable package |
| Q-S32 | JSONTransform unavailable | Named gate, no private evaluator substitute |

The fixture manifest contains declared root modes, raw JSON and semantic observations. Exact numbers remain raw tokens. It is not an eligibility model or executed source-to-seal suite.

Codex connects these requirements to real public Swift interfaces. The thirteen-case atlas and all detailed adapter/stage matrices remain the full end-to-end target. Swift 6.4/concurrency, actual sibling integration, source confinement, storage fault behavior and measured performance remain implementation qualification.

