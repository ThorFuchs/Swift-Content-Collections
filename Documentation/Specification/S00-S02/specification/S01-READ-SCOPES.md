# S01 Prepared reads and lifetime

Core owns immutable catalog/value/page types. Storage owns ContentReader and the ContentReadScope actor. Store preparation can perform bounded I/O over sealed artifacts; prepared value access is synchronous and pure.

## Selection

ContentReader.open(selection, limits:) is async throwing and returns a scope pinned to active or an explicit generation. It captures one manifest/schema authority consistently. No active generation is an explicit error. Corruption/missing retired generations do not silently choose another generation.

The scope has immutable generationID. Writer activation affects future active opens, not existing readers. Every path, entry, view, representation and continuation is checked against that generation.

## Explicit preparation

| Operation | Result |
|---|---|
| collections(after:limit:) | Bounded catalog page |
| collection(id) | Presence of catalog handle |
| prepareValue(in:at:limits:) | Presence of one complete bounded subtree |
| prepareRecords(in:after:limit:limits:) | Complete entries, original target ordinals and explicit continuation |
| prepareEntry(in:id:limits:) | Stable-ID lookup; anonymous collections reject this operation |
| view(id) | Qualified view catalog |
| prepareViewRecords(after:limit:limits:) | Ordered bounded entry references with owners/ordinals |
| prepareRepresentation(handle, limits:) | Resident sealed derivative, without conversion |
| prepareResource(handle, limits:) | Explicit bounded bytes/stream under S07/S09 contract |
| close() | Reject new work and settle/cancel in-flight preparation |

Continuations bind generation, collection/view, selection/profile, order and next position. They cannot silently resume a different scope definition. Wire encoding belongs to S08/S13.

Result count, subtree depth/nodes/text/numbers, descriptor/facet/representation size, retention and work have finite per-operation and cumulative scope quotas. Pagination is explicit; a complete subtree is never truncated. Store lookup/index/scanning capability is declared and charged. No constant-time or constant-memory guarantee is inferred from a path API.

## Lifetime and concurrency

Prepared handles are Sendable and retain their region plus shared generation lease. Child handles share immutable storage. Returning JSON preserves value semantics and cannot mutate the generation through an alias.

close rejects new store operations and settles in-flight work. Already returned resident values remain readable. Their leases can outlive the parent scope; close does not promise all pins are released while handles survive. The last live retained handle releases its lease. Plain serialized IDs/tokens are not live pins. S09 qualifies durable/multi-process/GC behavior.

The actor serializes control state. Suspension alone does not prevent reentrant cursor advancement; in-flight and close transitions need explicit guards. An error does not silently move the reader to another generation.

## Error boundary and hosts

Closed scope, wrong root mode, generation mismatch, unavailable stable identity, corrupt artifacts, resource exhaustion and cancellation are distinct errors. Ordinary absence may return missing; operational failure cannot.

A render host explicitly prepares finite values/representations before calling Liquid. The renderer receives no read scope, source grant, session or loader callback. Native Swift may deliberately prepare another bounded page through its pinned scope.

