# Source register and evidence limits

## Preserved specifications

The previous S03/S05/S07 archive is included unchanged, SHA-256 95a92a896239117170ecd1af5cecbac29c86134086e44bb80be3f0110adec2c7. Its nested S00–S02 packet retains all canonical foundation/acquisition/seam/F01–F05 sources and the 218-rule register. The relevant new crosswalk covers all 18 F03 and 36 F05 rule IDs without claiming S04's transform details are complete.

S06 draws particularly on F03 exact joins, reference-only views, static stage DAG and positive/absence/membership dependencies. S08 draws on the full F05 evidence gate, immutable seal/activation distinction, concurrent bootstrap, atomic freeze, recovery/retention and publisher boundary. The S01 allowance for generation-local anonymous views is reconciled explicitly in DECISIONS.md.

## Pinned public sibling inspection

ThorFuchs/Swift-JSON at f975ac1c5a18af9b422db0994cbc551fd37eee2f, inspected 18 October 2026. Full text/blob IDs/source URLs are preserved under evidence/github and registers/sources.json.

- JSONNumber.swift exposes exact mathematical identity, originalLexeme, bounded parsing, isZero/isNegative/isInteger; decimal components remain package-only.
- JSONNumberConversions.swift exposes bounded numericText with normalized/preserved styles. This is the intended exact wire-number bridge; binary/Decimal conversions are not used for identity.
- JSONObject.swift exposes insertion-ordered members and bounded exact-key construction with order-independent equality. This supports keeping observable object order distinct from JSON equality.
- JSON.swift confirms the exact carrier and its cases. DecimalComponents.swift is stored only to substantiate the access boundary; Content does not import/copy it as an implementation.

These are source facts, not executed consumer qualification, a release dependency lock or a claim that JSONTransform has shipped. The prior packet preserves earlier schema/key/comparison inspection.

## Primary standards checked

- [NIST FIPS 180-4](https://csrc.nist.gov/pubs/fips/180-4/upd1/final) identifies the SHA-256 standard used by this design. Selecting it does not assert FIPS module validation, authenticated signatures or secrecy of a digest preimage.
- [SQLite atomic commit](https://www.sqlite.org/atomiccommit.html) documents transactional mechanisms and storage assumptions; it does not qualify our future backend or external blobs.
- [SQLite WAL](https://www.sqlite.org/wal.html) limits multi-attached-database atomicity and describes its own concurrency/storage model. S09 must choose/qualify a concrete configuration rather than infer cross-file safety.

The allocation IDs, SCCV/SCCD framing, manifest field schema, activation epoch/idempotency policy and tombstone behavior are Content design decisions. They are not quotations from these standards. No new runtime proof is claimed from reading source/documentation.
