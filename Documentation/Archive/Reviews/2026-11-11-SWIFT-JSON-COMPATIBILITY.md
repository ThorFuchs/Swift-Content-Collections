# Swift-JSON 1.8 → 1.9: compatibility observation

This is an independent scoped comparison of published tags, not an audit of every public behavior or a test of any named downstream application. Swift-JSON 1.8.0 is `66718f11514d8c555f6a6b0ecc738e5029405a55`; 1.9.0 is `f2a0d12da7028edfbcb0cb307f19a921a3a12d03`. Content's currently selected older revision `1a0306d076a08c8c43281f91412a11cd744ff3f6` is a separate comparison, not the 1.8 tag. No upstream repository or release tag was modified.

## Signature and access check

SwiftPM's actual `diagnose-api-breaking-changes 1.8.0` against the 1.9 tag exited 1 with ten JSONInspection diagnostics. They all refer to five declarations that were `package`-only in 1.8: `JSONStoreRecordMetadata`, `JSONStoreReferences`, `JSONStoreFailureCode`, `JSONStoreFailure` and `JSONStoreCollectionProfile`. Actual external Swift typechecks successfully imported the 1.8 JSONInspection module but could not reference each of these five types. In this independently reproduced run the diagnostics are not ordinary downstream public source breaks. The tool reported no breaking changes in the other inspected library modules. The 1.9 release notes describe a package-only false-positive but summarize it as one finding; this run produced ten diagnostics across five package-only types. No claim is made about unexamined clients using unsupported package access or about binary compatibility.

## Documented public behavioral differences

`JSON.withComposition` is a public API and its 1.8 guide labels it experimental. Both changes below are documented in the 1.9 release notes and composition guide. Source compatibility does not mean every call continues to succeed under identical custom limits:

- **Completion accounting:** 1.9 reserves 424 additional logical retained bytes and charges 50 work units for its report on the same ledger. A real null admission with 32 retained bytes succeeds in 1.8 and fails in 1.9 with a retained-byte limit error, attempted 456. Balanced defaults succeeded in the probe on both. This is a real behavioral compatibility risk for callers with tight budgets; its existence does not establish that any particular downstream is affected.
- **Document input cap:** for two `null` documents under `inputBytes = 4` within a single composition, the 1.8 probe rejects the cumulative second document, while 1.9 succeeds because the capacity applies per document. Work, retained and report accounting have their own rules. Applications that relied on the former cumulative input cap should review their independent total-input policy.

## Executed scope

`Tests/JSONReleaseCompatibility/run.py` generated two separate outside-repository consumers from the same probe source, resolved and verified each exact tag from the public repository, and compiled and executed both on Mac arm64 and wasm32-wasip1 with Swift 6.4.2 and Node 26.5.0. Exact large-number parsing, single-document streaming, explicit EOF and malformed tail, and balanced composition passed in both; the two version-specific behaviors above were reproduced on both hosts. This tests JSON/JSONStreaming cases only; it does not cover every product, WASI host, browser, limits configuration or external application. The WASI SDK was `swift-6.4.2-RELEASE_wasm`; this is a matched-toolchain comparison, not a rerun of the 1.8 release's original entire lane.

The reproducible probe, genuine lock files, source/toolchain identities, binaries and unmodified command logs are retained under `Evidence/runs/json-public-compat-2026-11-11/`. The first API-digester attempt failed because the desktop sandbox denied its nested sandbox; a subsequent authorized run produced the diagnostics above. A first native probe build failed due to a missing macOS deployment declaration in the disposable manifest; the corrected run retained Content's 27 floor. Neither failure is hidden. Source signature checking and the small runtime probe do not establish full compatibility or absence of problems in unknown downstreams.

## Consequence for Content

Content must deliberately select a new engine, account for its real costs under existing ancestor caps, and issue truthful new engine/profile provenance. The private candidate path now rejects attempts to issue the historical schema profile under candidate accounting; the old profile remains available for non-issuing exact-byte verification. Root repin, public source session, complete S04 integration, sealing and pinned reading are still open. No version downgrade, compatibility shim, upstream edit or release action is implied by these observations.
