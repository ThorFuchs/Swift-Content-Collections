# F-05 — Coverage, Selection, Completion and Integrity

## 1. Coverage is a set of obligations, not a boolean

A source specification declares a **source universe** (file, selected folder inventory, JSON document, SQL snapshot/table, API result scope, etc.), a **native selection** (rows, columns, subtrees, files or pages), and a **verification requirement** (whole-source or selected-scope). These must be fixed in the build plan before the provider session opens.

The source receipt separately records:

- `sourceID`, invocation/build ID, provider/projection profile version, authorized source location reference;
- declared source universe and projection selector fingerprints (never secret-bearing raw URL tokens);
- native selection: what would be forwarded as canonical JSON; branch selector mapping from F02;
- **verification scope**: which bytes/records were syntax/framing checked; whether the universe's enumeration closed;
- provider completion, decoder completion (including trailing input where relevant), extractor completion, and terminal transport/integrity checks;
- observed counts and accounting (input, inspected units, selected units, delivered units, omitted units where knowable);
- revision/snapshot evidence with separate origin, strength, trust, validity and scope;
- typed failure/cancellation with bounded diagnostics; no fabricated success after stream abandonment.

### Whole-source verified

For a single file, whole-source verification means its declared framing was fully checked through final transport/EOF and source structure, even if an output native selector retained only a few rows or columns. Discarded material may be parsed and thrown away *without constructing* a JSON value. A malformed last CSV row or JSON trailing token still blocks completion when whole-source syntax is promised.

For a folder or API, **whole source** requires a well-defined and completed enumeration boundary. A scan of the first 20 filenames or API pages cannot claim whole-source coverage. A provider-reported `hasMore=false` may close its *contracted query response* under a documented profile, but does not necessarily prove completeness of a mutable remote catalog unless that contract and any required consistency evidence warrant it.

### Selected-scope verified

A caller may explicitly request only 200 rows, the `/authors` subtree, or API pages 1–3. The selected scope is a first-class declared universe for verification. The provider and decoder must still complete the required selected-scope parsing/framing; excluded input is not claimed valid. The target may seal under an acceptance policy permitting selected-scope data.

**Never promote** selected-scope receipts to whole-source receipts because all *selected* units were processed. Native physical pruning, decode/discard, and post-decode selection are execution profiles, not evidence of identical verification coverage.

## 2. Selection versus verification versus delivery

Example: one 10-million-row CSV, two targets. A branch requests first 1000 rows and columns `id,title`; another requests rows 500–999 and columns `id,category`. The coordinator can decode the union, but delivers branch-specific views. A complete source scan may verify all 10 million rows while delivering only 1000 relevant rows, or the policy may explicitly permit a selected prefix. Each branch receipt proves its owed units were delivered with no spurious/duplicate units.

The **fan-out receipt** belongs to F02 and is independent of the source `ProviderCompletion/DecoderCompletion/ExtractorCompletion` triad. The target `JSONTransform` end event does not certify the source if its tail has not been parsed/verified as required.

## 3. Integrity is independent of completion

- A successfully computed SHA-256 over bytes read attests *what was read*, not what bytes the publisher intended; it is a local fingerprint unless checked against a trusted expected digest.
- A checked upstream `Content-Digest` (RFC 9530) is an integrity observation for HTTP message content; it does not authenticate the application domain, grant authorization, or prove a common snapshot across multiple endpoints.
- An HTTP ETag (RFC 9110) identifies selected representations in validator semantics; a strong ETag can help revision checks for a *representation*, but identical revision-looking tags on distinct resources are not cross-resource transaction evidence.
- `Content-Length` alone does not prove completeness; body completion, trailers, decoding, and declared framing rules all remain relevant.

Distinct evidence fields: `observedDigest`, `expectedDigestVerified`, `contentEncoding`, `transportComplete`, `trailingChecked`, `sourceRevisionEvidence`, `sourceSnapshotWitness`.

## 4. Three events never to confuse

1. **Selection satisfied:** a branch has received all units it requested; source may still need validation.
2. **Source scope verified:** required input was examined and declared scope closed, including late errors.
3. **Source snapshot consistent:** input corresponds to a revision/snapshot under the source's consistency mechanism.

None implies the other two universally. A coordinator may consume remaining input after downstream early termination to verify a whole-source requirement. Once the candidate has already failed, it should abort/clean up rather than drain gratuitously.

## 5. Failure principles

- Missing required file or cursor, incomplete pagination, mismatched source scope, canceled stream, malformed discarded CSV cell, late decoder error or failed checksum: **no qualifying source receipt**.
- A source can be missing by design only if the **authored** materialization declares an allowed absent input and the dependency ledger tracks that absence. Do not turn unforeseen missing sources into empty arrays.
- Optional quarantine belongs to a distinct authored policy; it modifies collection membership and must report exclusions. Fail-closed remains default.
- Future transport/replay optimizers must produce the same scope/projection evidence. Unverified re-reads of a mutable URL/path do not count as revision-stable replay.

## Standards evidence

- RFC 9110, HTTP ETag strong/weak comparison: https://www.rfc-editor.org/rfc/rfc9110.html
- RFC 9530, `Content-Digest` versus `Repr-Digest` and integrity scope: https://www.rfc-editor.org/rfc/rfc9530.html
- Acquisition Constitution AC-019/020/021 and F02 `04-REPLAY-STAGING-AND-EVIDENCE.md` are the local predecessors.
