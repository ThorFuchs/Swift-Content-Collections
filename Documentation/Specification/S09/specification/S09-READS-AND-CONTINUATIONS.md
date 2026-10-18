# S09 Bounded reads and continuations

ContentReader is a facade over verified Storage preparation. ContentReadScope is an actor pinned to one generation. Native SQLite work runs on bounded serialized blocking workers; public async does not mean invoking synchronous C I/O on the main actor. All returned values are complete finite resident data, never borrowed SQLite buffers, mmap-backed lazy values or live BLOB handles.

## Capture and pin

open(active) acquires an activity session and executes captureActiveAndPin in one short write transaction. It reads the scope token, checks the selected sealed generation is eligible and inserts an owner-bound generation pin before commit. An explicit generation open similarly checks retained sealed state and inserts a pin atomically. No collector/retirement transition may intervene between selection and pin registration.

After registration, verify the bounded seal envelope/read-catalog header and requested capability/profile. Verification failure releases the pin when possible and throws; a failed release leaves conservative state for maintenance. A scope never silently switches generation. Explicit inactive-seal reads remain marked noncurrent. No active generation is an explicit error, not an empty catalog.

The scope holds manifest identity and authenticated catalog access, not a falsely complete resident manifest. prepareManifest(limits:) explicitly prepares the full bounded S08 manifest. Missing/corrupt/unsupported generation data is not substituted with a predecessor or newest sealed candidate.

## Preparation operations

| Operation | Work and result |
|---|---|
| collections / collection | Authenticated read-catalog paging/lookup; complete bounded catalog handles |
| prepareValue(collection,path) | Verify navigation rows, selected byte extent and all semantics for one complete subtree |
| prepareRecords(collection,after,limit) | Complete entries from original owning ordinals, with bounded descriptors/facets and explicit continuation |
| prepareEntry(collection,id) | Exact identity-index lookup, then owning ordinal; anonymous-only policy rejects stable lookup |
| prepareReference(reference) | Same-generation logical ID/index/locator agreement, then one complete entry |
| view / prepareViewRecords | Verified view catalog/membership, original owners and separate view positions; complete entries |
| prepareBody / prepareResource / prepareRepresentation | Complete resident sealed payload under byte/media/context bounds; full payload digest verification |
| prepareManifest | Complete logical manifest; no field truncation or hidden unloaded sections |

Every operation checks store/scope/generation, profile/definition revisions and finite limits. Returned ContentPresence.missing means ordinary proven absence in an admitted complete structure/index, never IO failure, pruned data or a missing codec. Wrong kind/root mode remains an error. Raw canonical strings/numbers are not coerced during access.

The preparation plan uses bounded table/range proofs. It charges every encoded byte/page/row/hash/decoded node and all descriptor/facet/origin data, including shared context retained for getters. Complete subtree preparation includes complete semantic metadata for every exposed node; an oversized field or semantic set fails. Partial projections require a distinct explicitly typed future product and cannot masquerade as ContentValue/ContentEntry.

The known relation/representation vocabulary and relevant applicability metadata are admitted into shared finite resident context during preparation. A getter can distinguish unknown name, known notRequested, declared missing/null/unresolved and recorded availability without I/O. Only requested/applicable product rows need exist; authenticated absence plus the admitted vocabulary establishes notRequested. Missing required rows for a present qualified node are integrity failures.

Record/view pages honor both count and cumulative byte/work/metadata bounds. If the next full entry cannot fit after some entries, return the prior complete entries and a continuation at that next position. If the first requested entry cannot fit, throw readLimitExceeded without returning/advancing a page. A complete entry is never shortened. Repeated view members may share immutable resident storage while keeping separate view positions.

## Lifetime and concurrency

Prepared handles share their region reservation and generation/activity lease. Child handles share ownership. close() first rejects new operations and invalidates pending result tokens, then settles/cancels in-flight work under finite cleanup limits. A result is issued only if its token is still valid at the actor's commit point. Already issued resident handles remain readable and keep the pin/activity alive. No late result escapes after close wins.

Independent preparation may run concurrently only within declared connection/operation/retention caps. Continuations are immutable positions, not a mutable implicit cursor. A C connection belongs to one operation until its statements/handlers/transaction settle. Cancellation/interrupt carries an operation token and cannot accidentally interrupt a later borrower of that connection.

The ledger reserves overlapping encoded buffers, decoded values and semantics before allocation where controllable. It also charges nonrefundable cumulative delivered-value bytes/work; released live leases do not reset scope totals. A plain exported JSON/Data value owns resident bytes and needs no disk pin, but it is not an accepted metadata handle or authority for further I/O. Arbitrary native copies/mutations beyond the admitted value export are host work. The library never returns a borrowed SQLite byte pointer as that export.

## SCCC-1 continuation bytes

Core ContentPageContinuation is opaque bounded data with package-controlled issuance. Wire: ASCII SCCC, U16(1), storeID16, generationID16, T(scopeID), one-byte kind (00 catalog, 01 records, 02 view), T(name), definitionRevision32, orderRevision32, U64(nextPosition), readProfileRevision32, then H(D("scc.continuation.v1", [all preceding bytes])). No trailing bytes or alternate encodings.

Catalog uses empty name and manifest/catalog-order revisions. Records use exact collection name, collection definition and root/order revision; position is next owning ordinal. Views use exact view name, definition and membership/order revision; position is next view occurrence ordinal. End of data returns no continuation. Token positions are checked against the sealed count; overflow, stale profile, foreign store/generation or mismatched selection fails continuationInvalid/generationMismatch.

The checksum detects malformed/accidentally changed tokens; it is not a signature or read grant. A caller can choose a different admitted seek position only within the authorized pinned scope and normal finite budgets. Serialized tokens/IDs do not pin a generation. S13 may present these exact bytes as canonical base64url in CLI/manifests, but cannot change their binding semantics.

No getter performs schema compilation, selection, conversion, sanitization, source acquisition or storage I/O. The renderer receives prepared finite products without scopes/grants/load callbacks. Large resource streaming is outside V1; requesting too large a resident payload fails honestly.
