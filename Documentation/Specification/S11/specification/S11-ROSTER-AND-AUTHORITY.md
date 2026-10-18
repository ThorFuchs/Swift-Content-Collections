# Included roster and grant boundary

## Profiles and authority

The included roster is supplied exact JSON, supplied bytes, trusted host rows, regular file, bounded directory set, HTTPS single response, HTTPS Link-next set, immutable SQLite image query and guarded SQLite path query. contracts/provider-profiles.json fixes identities and limitations. Registration resolves profile/version, payload route, decoder/extractor, consistency predicates, finite limits, transport/native capabilities and metadata exposure before opening. Unknown profiles or unsupported stronger requirements fail, including for optional products. A locator is never a grant.

Only providers/native transport services receive the host permit through Acquisition's scoped ContentSourceGrant. Bind it to source/build/attempt, operations, exact object/destination/query scope, authorization partition, expiration/deadline and actual configuration revision. Child unit authority is derived through the authorizer within the admitted parent scope; a next link, file name, parser node or credential reference cannot widen it. Grants and live handles are not JSON, named transform facts, reader metadata or serializable manifest values. The registry/authorizer is trusted native host code; this is not an in-process sandbox.

Non-memory sources require an explicit permit. Supplied immutable memory is authorized by invocation ownership, still with exact admission and limits. Providers request read-only source operations; private coordination/staging is separately described and never authorizes source edits, SQL mutations, POST remote operations, extension loading or code execution. SQLite live-profile SHM/locking coordination is explicitly separate from strict byte-read-only filesystem authority.

## Supplied sources

memory-json-v1 accepts an invocation-owned exact JSON value or ordered finite list of such values under a declared extractor. Snapshot/freeze its actual value ownership before iteration; no callback getters, lazily bridged Any/Codable values or mutable backing pointers. Preserve JSONKey/JSONNumber and object insertion order. An empty supplied sequence and one supplied JSON null are different. Each direct value has a zero-based logical locator and the explicit exact-json-v1 mapping identity. The direct admission report replaces a decoder report; it does not skip extractor and coordinator completion.

memory-bytes-v1 copies or safely retains an immutable supplied byte region under a lease, emits chunks at most the requested maximum, and reaches EOF only at its actual end. Empty input is a completed byte stream, whose decoder may still reject an empty document. No hidden buffer replacement, file-backed lazy Data or uncharged alias is accepted as a complete resident supplied buffer. A source digest covers the exact supplied bytes, not a reserialization.

host-rows-v1 wraps a trusted explicitly registered host producer with single-owner demand, bounded structured units, finalization, abort and honest source consistency facts. It must hand over owned exact JSON; source-native types are mapped before this handoff. AsyncSequence nil alone is not a completed source: require the producer's terminal report and cleanup protocol. No implicit background Task/AsyncStream buffer or unbounded row prefetch. A custom host producer may own outside services, but its registration must declare those authority and capability boundaries; it cannot receive a generic claim of memory-only/no-I/O merely because its final rows are JSON.

None of these sources chooses document versus records from payload shape. The authored target owns that decision, and records still require objects. Supplied row sequence indices, SQLite keys, filesystem names and HTTP page indices are not content IDs.

## Secret and metadata policy

Secrets resolve only from the host secret service for one allowed request scope. Secret values never appear in SQL/URL manifests, persisted public provenance, diagnostics, cache IDs or source payload wrappers. Error descriptions from native libraries are filtered and bounded before persistence; do not log full paths, query parameters, SQL bindings, HTTP authorization/cookies or response bodies by default. Redacted logical locator/profile/request-template IDs and safe structured codes are sufficient for normal reports. An authored metadata allowlist may expose explicitly nonsecret facts through F01; it cannot expose grants.
