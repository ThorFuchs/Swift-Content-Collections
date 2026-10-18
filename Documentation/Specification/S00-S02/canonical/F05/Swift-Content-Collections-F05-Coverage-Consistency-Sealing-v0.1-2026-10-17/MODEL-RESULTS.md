# F-05 — Executed Model Evidence and Limits

**Date:** 2026-10-17. **Two independent-ish oracles; neither is a Swift implementation.**

## Actual executed results

| Test suite | Executed | Result | Covers |
|---|---:|---|---|
| `test_f05_model.py` | **95** | Pass | Receipt-set closure, source coverage, separate consistency predicates, target/schema/semantic/asset/dependency statuses, CAS, schema pinning, reader pin/GC, and UC-01–UC-13 target-fixture checks |
| `test_sqlite_activation_oracle.py` | **9** | Pass | Single SQLite database WAL activation; schema + manifest + pointer in one transaction; crash before/after commit via abrupt child `os._exit`; CAS and reader snapshots |
| **Total** | **104** | **All pass** | Logical feasibility and one local storage mechanism, not production qualification |

Run logs: `proof/f05-model-tests.txt` and `proof/f05-sqlite-tests.txt`. Test versions: Python 3.13.5, SQLite 3.46.1, `jsonschema` 4.26.0 (local environment). F04 exact mathematical integer type-checker is adapted for Python `Decimal`; the test oracle does not use Swift-JSON's exact number implementation.

## What each test actually establishes

The *logical model* accepts immutable-looking dataclass receipts supplied by the test harness. It checks matching identifiers, declared receipt sets, basic terminal booleans, source/branch completion, independent revision/snapshot predicates, a synthetic coordinator witness flag, hashes of model fixture values, schema pin changes, frozen-schema refresh, and activation CAS. It does **not** perform I/O, authorize provider reads, execute JSONTransform, know whether an actual source provider told the truth, or evaluate an actual Content Collections semantic qualifier. A data source could lie to the Python model by supplying `decoder_done=True`; production issuer trust needs a separate mechanism.

The 13 atlas tests use **previously materialized target JSON** and F04 illustrative target schemas. The targeted assertions establish that the intended document/records roots are valid against the illustrated schemas and can be represented in the logical F05 seal model. These checks are not end-to-end tests against original input CSV/Markdown/XML/remote APIs.

The SQLite oracle creates one database containing illustrative `generations`, `schema_pins`, and `active` tables. One `BEGIN IMMEDIATE ... COMMIT` transaction changes a schema pin and active pointer with a generation manifest. Abrupt child-process exits before/after commit leave either old or new state on reopen. WAL reader transactions continue seeing old manifest/pins after another connection commits a new active pointer. This is tangible local feasibility of a possible storage backend; it cannot prove power-loss durability, arbitrary filesystem staging or Apple/Linux/WASI requirements.

## Compulsory limitations / remaining engineering evidence

1. Real Swift 6.4 source adapter completion, cancellation, native selection and exact projection behavior have not been executed.
2. Public `JSONTransform` integration, joined materialization, F02 fan-out and F03 dependency closure have not been exercised end to end.
3. Production schema compilation, effective descriptors, HTML representations and authored schema evolution require Swift tests.
4. The source-consistency oracle models trusted witness predicates; it does not validate live remote API snapshot tokens or cryptographically attest a multi-provider transaction.
5. Atomic activation assumes **one storage transaction** over all authoritative pointer/pin metadata; durable availability of external immutable blobs needs its own preparation and recovery proof.
6. Cryptographic digest functions in the model hash Python JSON-like serialized text and are not qualified Swift-JSON canonical representation hashes; decimal fixture hashing and cross-version determinism remain open.
7. The model's pin/GC implementation is process-local; distributed/multi-process pinning and crash-safe reclamation remain open.
8. Source freshness after sealing, publisher release deployment, CDN invalidation and output path conflict are expressly outside Content Generation atomicity.
9. The Python test corpus is illustrative, not a performance or resource-bound verification. Constant-memory claims are **not** made.

**Verdict:** F05 logical acceptance/activation model passes its designed adversarial checks, with a meaningful SQLite single-file transaction feasibility experiment. Production-grade sealing remains **conditional** upon qualified stage issuers, exact artifact closure, durable backend CAS/recovery and real platform tests.
