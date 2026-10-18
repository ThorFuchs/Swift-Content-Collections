# S07 Bodies, resources and semantic facets

Status: dependency-independent contract specified. Physical encoding, actual parser/converter backends and renderer/resource delivery integration remain open gates. Core owns accepted immutable payload metadata; acquisition/format adapters own unqualified source candidates; Compiler owns admission and dependency tracking.

## Candidate versus accepted body

ContentSourceBody is an unqualified acquisition candidate: source/attempt/locator, media/profile identity, source artifact reference, explicit encoding and bounded optional span. It is separate from front-matter fields. Decoding Markdown does not render HTML, fetch links or insert a JSON body key.

An authored ContentSemanticPlan association maps a body candidate to a concrete canonical value address after materialization. ContentBody records that owner address, stable logical body name, exact immutable body-artifact revision, media/profile, encoding, provenance and resource associations. Its payload is a complete qualified text/byte artifact, separate from JSON unless an explicit materialization plan also puts that text in JSON. This is not a second JSON root or an implicit document wrapper. ContentRootMode still governs the exact owning JSON value.

The default textual-body admission is strict UTF-8 with no replacement decoding, Unicode normalization or newline rewriting. A declared source decoding profile may explicitly translate another encoding before admission and record both source and admitted revisions. Exact authored source and any normalized derivative remain distinct identities. Binary bodies require an explicit media-specific consumer; they cannot pass a text profile through lossy decoding. Offsets state their coordinate space and encoding.

Multiple named bodies at one owner are allowed only when declared and unique by exact key. Ambiguous source-body association, missing required body or a cross-generation address fails. An optional inapplicable association is recorded as unavailable, not as an empty body. Body getters return metadata; payload preparation is explicit and bounded. Large body text cannot be smuggled through a scalar getter as an uncharged lazy read.

## Resources

ContentSourceResourceReference is an unqualified candidate with a source lineage and an authored logical alias or unresolved link spelling. It carries no permission. ContentResourceID is logical semantic identity; ContentResourceRevision is an immutable admitted artifact revision. A byte digest is an integrity/storage fact, not semantic identity or permission. Identical bytes can back two resources with different ownership, publication names or media policies.

ContentResource contains ID/revision, media type/profile, byte length, integrity identity, redacted provenance and declared associations. Source-suggested filenames/media types are hints until policy admits them. Public URL/path mapping is a separate host publication product with collision and encoding checks; it is never a filesystem path exposed as a trusted URL.

A body, converter or qualifier can consume only explicitly prepared resource dependencies from the closed admitted plan. Relative Markdown links are reported as unresolved references. They do not authorize a sibling file read, network fetch, recursion or redirect. A required logical resource association that cannot resolve fails qualification. Ordinary external hyperlinks need not become ContentResource values; they pass the selected link policy and remain links.

Resources are admitted only after their required source envelope, media/integrity checks and finite byte/association limits complete. A returned prepared resource is a complete immutable resident payload with its retention and generation leases. Preparation verifies integrity before exposing bytes. S09 may add a separate verified-stream API describing when integrity becomes known; it must not change this contract or label partially checked bytes as a fully verified prepared resource.

## Closed V1 facets

ContentSemanticFacets contains optional temporal, URL and body facets, plus bounded reference/resource association sets. Its wire version and known facet identifiers are explicit. There is no arbitrary executable facet dictionary. S06 completes the content-reference payload and view semantics. Facets always retain original canonical address, qualifying profile/revision and required dependency identity. They do not replace or coerce the exact JSON value.

| Facet payload | Required meaning |
|---|---|
| ContentTemporalFacet | One of civilDate, localTime, localDateTime, offsetDateTime or instant; explicit Gregorian components/offset/precision under the admitted profile |
| ContentURLFacet | Exact original string plus parsed/serialized URL components under a pinned parser/base policy; never a fetch grant or HTML trust claim |
| ContentBodyAssociation | Named accepted body identity and owning canonical address; payload is explicitly prepared |
| ContentResourceReference | Same-generation accepted resource ID/revision; a lightweight reference, not a pin or fetch capability |
| ContentResourceAssociation | Declared role/name, accepted resource reference and owner address; bounded ordered set |
| ContentReference | Same-generation qualified reference contract inherited from S01 and completed in S06 |

A temporal facet is admitted from a canonical string or explicit source-native candidate under a declared parser. The initial gregorian-text-v1 grammar accepts four-digit years 0001–9999, valid Gregorian month/day, time HH:mm:ss, optional 1–9 fractional digits and, where required, Z or signed HH:mm offset bounded to ±14:00. It rejects invalid dates, 24:00, leap seconds, -00:00 unknown offset, excess fraction precision and ambient time-zone interpretation. Offset plus local date/time maps to an exact instant; civil/local values do not claim one. Missing zone is local, not UTC. No lossy rounding or implicit DST lookup is allowed. This intentionally narrow profile is not a claim of accepting every ISO 8601/RFC 3339 spelling.

The host may register a different trusted temporal profile with explicit revision/grammar and qualification. A parser failure blocks a required facet; optional data rejection is recorded under the explicit policy. Representation formatting of a date is a separate derivative with locale/zone pinned, never an ambient process setting.

The initial absolute-https-v1 URL facet requires a qualified parsed absolute HTTPS URL without credentials or an implicit base. It retains original text and parser serialization separately. Relative references require a separately declared immutable base policy. Parsed URL validity does not establish safe network access, allowed redirects, safe HTML placement or resource ownership. The concrete URL parser and IDNA behavior are S10/S11 qualification dependencies; no Foundation string convenience is assumed equivalent without tests.

## API targets

| Core accepted types | Surface |
|---|---|
| ContentBody | id/name, owner address, revision, media/profile, encoding, provenance, resource associations |
| PreparedContentBody | metadata and complete resident immutable text/bytes; shared retention/generation lease |
| ContentResource | ID/revision, admitted media, byteLength, integrity and provenance metadata |
| PreparedContentResource | metadata and complete resident immutable bytes; explicit bound |
| ContentTemporalFacet | closed cases with exact components/precision and qualifying profile |
| ContentURLFacet | original exact text, parsed components/serialization, base-policy identity and qualifier |
| ContentBodyAssociation / ContentResourceAssociation | owner-qualified identity and role/name |

Storage adds read-scope prepareBody and prepareResource operations with explicit maximum resident bytes, in addition to S01 value/representation preparation. Prepared payloads share the generation lease and survive parent-scope close. Passing a resource/body from another generation or loading by a plain ID without an open scope is an error. Source candidates belong to Acquisition, not Core accepted-product constructors.
