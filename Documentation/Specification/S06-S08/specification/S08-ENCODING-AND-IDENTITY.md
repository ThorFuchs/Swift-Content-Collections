# S08 Exact value bytes and persistent identity

This is a V1 encoding contract for implementation, not an executed Swift codec. General JSON parsing, exact numbers, bounded construction/comparison and key admission remain owned by Swift-JSON. The Content codec maps that admitted value to a versioned artifact format; it does not add JSON evaluation or decimal arithmetic.

## SCCV-1 value frame

Header: ASCII SCCV (hex 53 43 43 56), then unsigned big-endian UInt16 version 1 (00 01), then one encoded value. Nested values omit the header. There are no trailing bytes. Every count/length is an unsigned big-endian UInt64, checked for platform conversion, overflow and the caller's finite limits before allocation. B(bytes) is UInt64 byte length followed by exactly those bytes. T(text) is B(strict UTF-8 of the admitted scalar sequence).

| Tag byte | Value payload |
|---|---|
| 00 | null; no payload |
| 01 | false; no payload |
| 02 | true; no payload |
| 03 | number: T(normalized exact number text) |
| 04 | string: T(exact decoded scalar text) |
| 05 | array: UInt64 element count, then that many nested values in order |
| 06 | object: UInt64 member count, then T(exact key), nested value pairs in stored member order |

Invalid UTF-8, unknown tags/versions, truncated fields, extra bytes, exact duplicate keys, impossible counts and noncanonical number spellings fail artifactEncodingInvalid. No Unicode normalization, lossy replacement decode, automatic key sorting or JSON stringify is applied to content. Decoding uses qualified bounded sibling constructors and the S03 cumulative allowance bridge. Untrusted source data cannot bypass ordinary admission by arriving in SCCV bytes.

Strings/keys preserve scalar spelling, including NUL where otherwise admitted. JSON escape spelling and source whitespace are not part of decoded value identity. Arrays preserve every position. Objects preserve member insertion order because iteration exposes it, even though JSON semantic equality ignores it. Two equal JSON objects may consequently have different Content revisions; that is deliberate conservative identity, not a claim that JSON equality changed.

## Exact numbers

Encoding invokes actual public JSONNumber.numericText(style:.normalized,limits:) under an allocated finite allowance. The qualified V1 output grammar is zero as 0; otherwise optional minus, nonzero coefficient with no leading/trailing zero, followed by e and a nonzero signed decimal exponent only when exponent is not zero. Exponent has no plus, leading zeros or negative zero. It lies within the supported signed Int64 profile and caller's finite absolute-exponent limit. Coefficient digits remain bounded. Example: 1, 1.0 and 1e0 encode text 1; 1000 encodes 1e3; 1.0000000000000000001 retains all its significant digits in normalized coefficient/exponent form.

The decoder first admits the token with public JSONNumber(parsing:limits:), then renders normalized text and requires byte-for-byte equality with the stored token. This delegates meaning/canonicalization to the sibling and rejects alternate wire spellings. It never converts through Double, Foundation Decimal, description, private components or exponent-sized zero expansion. The eventual dependency pin must reproduce the V1 vectors; a changed normalized renderer needs a versioned compatibility decision, not silent digest drift.

originalLexeme is optional source-admission provenance and is excluded from SCCV value identity. Preparation can reconstruct a number with the normalized lexeme. All resident and stored Core preparation follows this same admitted numeric profile. Applications requiring exact original tokens, JSON escapes, whitespace or source-byte spans must request a separate captured source artifact/map. No capture is fabricated for generated values. A transform/profile that deliberately reads source spelling must receive it through a separately declared capture/binding, include that revision in its dependencies, and cannot justify reuse from SCCV value equality alone. Canonical-value consumers use the normalized read profile consistently; unspecified lexical observations are not a compatible cache contract. Negative zero has the sibling's one mathematical zero identity. This does not lose exact numerical value or widen accepted numeric grammar.

## Domain framing and hash IDs

H is SHA-256. Its raw result is 32 bytes. B/T use the same UInt64 length prefix above. Define D(label, parts) as ASCII SCCD, UInt16 big-endian 1, T(label), UInt64 part count, then B(part) for each part. The exact UTF-8 domain label and all part boundaries are hashed. No raw concatenation or Swift Hasher is a persistent identity.

| Identity | V1 definition |
|---|---|
| ContentBlobID | H(raw payload bytes), displayed sha256: followed by 64 lowercase hex digits |
| ContentRevisionID for artifact | H(D("scc.artifact-record.v1", [SCCV-1 canonical artifact-record descriptor])) |
| Plan revision | H(D("scc.plan.v1", [qualified canonical admitted-plan bytes])) |
| Manifest revision | H(D("scc.manifest.v1", [SCCV-1 manifest bytes])) |
| Authority-state revision | H(D("scc.authority-state.v1", [SCCV-1 complete scope pin/tombstone ledger])) |

Revision display is r1- plus 64 lowercase hex digits. The wrapper alone does not erase its semantic domain; admission checks its expected kind/format and verifies the corresponding preimage. Same bytes under different domains are different products. A digest collision/duplicate-ID record with inconsistent bytes/metadata is integrity failure, never overwrite. Hashes give byte-integrity evidence under the chosen algorithm, not authorization, source snapshot, publisher authentication or editorial truth.

## Artifact-record descriptor

Canonical descriptor fields are blobID, byteLength, context, dependencies, format and kind. The descriptor's own revisionID is excluded from the preimage. context is bounded kind-specific nonsecret interpretation metadata, including owner/profile/policy where the artifact contract requires it. dependencies is an array of {ordinal, revisionID, role}, ordered by exact role UTF-8 then ordinal; each role/ordinal pair is unique. These are immutable artifact dependencies, not the possibly cyclic domain-reference graph. The full manifest inventory stores this descriptor together with its computed revisionID.

Metadata object keys are sorted lexicographically by exact decoded UTF-8 bytes at every metadata-object level. Metadata arrays follow their declared semantic ordering; sets use an explicit sort rule. This metadata canonicalization does not sort content object keys or arbitrary JSON embedded as content. Kind schemas identify whether a JSON subtree is content or metadata; an unspecified mixed subtree cannot be hashed under an assumed rule. Plan canonical lowering remains S13; do not hash a pretty-printed authoring manifest as if it were the admitted plan.

Initial artifact kinds are exactRoot, schemaBundle, semanticMetadata, identityIndex, referenceTable, viewMembers, body, resource, representation, dependencyLedger, evidence, plan, policy, authorityState and productCatalog. exactRoot uses SCCV-1. Text/bytes use raw-utf8-1/raw-bytes-1 only under the admitted kind/profile; structured metadata uses SCCV-1 and a registered kind-schema version. S09 must define paged physical layouts/index codecs and require their round-trip/ownership validation. An implementation cannot seal a required artifact whose kind/format codec is unspecified or unqualified. This packet does not falsely label those physical layouts complete.

## Allocation IDs and no circular digest

ContentStoreID, ContentBuildID, ContentGenerationID and ContentActivationRequestID are independent opaque 16-byte nonzero allocation IDs, displayed as s1-/b1-/g1-/a1- plus 32 lowercase hex digits respectively. Trusted allocation uses a host-qualified unique-ID source, with store collision checks and finite retry. They are not timestamps, sorted counters, pathnames or a promise of cryptographic authority. Scope/collection/view/entry logical IDs remain exact admitted names, not these allocation IDs.

Allocate generation G first; create roots and generation-local metadata using G; compute artifact-record revisions in dependency order; construct the manifest listing them; compute its blob and manifest revisions; finally issue the external seal attestation. The manifest contains G, not its own digest. Seal/activation receipts are not members of the manifest whose final digest they attest. Source-domain cyclic references are encoded as logical names/locators, not recursively embedded artifact digests; they do not require a hash fixed point.

Reuse may preserve generation-neutral root/blob artifacts. Any artifact embedding old generation addresses, ordinals, authority context or view membership must be revalidated and rebound into new metadata. Old IDs/digests are not live generation leases. A cache key needs complete dependencies and host-authority isolation in addition to the persistent encoding; secrets are never included in a public preimage to pretend a digest makes them private.
