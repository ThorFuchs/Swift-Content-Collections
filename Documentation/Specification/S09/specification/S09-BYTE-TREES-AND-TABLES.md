# S09 Authenticated byte trees and ordered tables

All integers below are unsigned big-endian. U16/U64 have their fixed widths; B(bytes) is U64 length followed by those bytes; T is B(strict UTF-8). H and D are the S08 SHA-256/domain framing. Counts/lengths/offset arithmetic are checked before allocation. Format ceilings are not permission to exceed smaller caller/S14 budgets.

## SCCK-1 byte tree

Payload bytes are cut into 65536-byte leaves, with only the final leaf shorter. Empty bytes have one empty leaf. A leaf frame is ASCII SCCK, U16(1), tag 00, U64(startOffset), U64(length), then exactly length raw bytes. Its maximum length is 65559 bytes.

A branch frame is SCCK, U16(1), tag 01, U16(level>=1), U64(startOffset), U64(totalLength), U64(childCount), followed by childCount pairs of U64(childLength), 32-byte child object ID. Fanout is at most 256. Child starts are implied by prefix sums; their decoded ranges and level must agree. All leaves are at the declared derived depth. A physical byte-node ID is H(D("scc.byte-node.v1", [complete frame])).

Construction groups consecutive leaves into batches of 256 bottom-up, repeating until one root remains. Only final groups may be short; a one-child root is collapsed. An internal final group may contain one child when required by this canonical grouping. Root height/count/ranges are derived from total length and grouping, not arbitrary producer choice. Extra levels, gaps, overlaps, reordered children, nonfinal short leaves and checked-arithmetic overflow fail. The U64 length model needs at most six branch levels for this chunk size; a malformed deeper tree is rejected.

The stream finalizer computes the ordinary ContentBlobID H(all raw bytes) and byte-tree root together under the same admitted input/length. A finalized layout records raw blob ID, total length, root ID and codec/profile. The artifact descriptor context contains byteTree={format:scck-1, root, length}; this binds partial-read proofs into the artifact revision. A matching digest supplied by a caller is not accepted without finalization/verification. Same raw blob ID with conflicting bytes/layout is integrity failure.

Range preparation verifies root/branch/leaf frame hashes, domains, level/ranges and the expected seal-bound layout before exposing requested bytes. Full payload preparation also hashes all assembled raw bytes against ContentBlobID. A smaller requested range is verified against the historically finalized tree; it does not claim that unrelated disk bytes were freshly audited. Corruption encountered anywhere on the requested proof path fails explicitly. Full store audit is separate bounded maintenance work.

The first implementation stores node frames as immutable SQLite BLOB rows. No row contains a multi-gigabyte artifact. Leaf writes/prefetch/retention are finite; full input is not secretly collected into Data. Physical object IDs display as o1- plus 64 lowercase hex digits; wire references use their 32 raw digest bytes and expected domain. Frames remain implementation-private and are never a new JSON value type.

## SCCP-1 table pages

Table keys are unsigned lexicographically ordered byte sequences, at most 8192 bytes each. Page frames are at most 65536 bytes. They are independent from SQLite B-tree layout and are authenticated logical physical objects, so a backend cannot make an unverified SQL index authoritative.

Leaf frame: SCCP, U16(1), tag 00, U64(rowCount), then sorted unique rows. Each row is B(key), raw row ContentBlobID digest bytes (32), row SCCK root ID (32), U64(rowLength). The row payload is a complete strict SCCV-1 metadata value under the table's row profile. Every row is referenced rather than requiring a large inline value to fit a page. Empty tables have one zero-row leaf.

Branch frame: SCCP, U16(1), tag 01, U16(level>=1), U64(childCount), then B(firstKey), B(lastKey), U64(subtreeRows), 32-byte child page ID for each child. Child ranges are strictly disjoint/increasing, nonempty and complete; row counts sum exactly. Nonroot branch fanout is at least two. Root with one child collapses. The ID is H(D("scc.table-page.v1", [complete frame])).

Leaves are packed greedily left-to-right by encoded byte size without splitting a row. Parent pages are likewise greedily packed. If a final internal group has one child, move the last child of the preceding group to it; the key/page ceilings ensure three maximum-size child descriptors fit, so this produces two valid groups. Repeat by level. All leaves have the same depth. Canonical roots/row counts are reproducible for identical ordered key/row data. No locale/Swift String collation is used.

SCCT-1 descriptor bytes are ASCII SCCT, U16(1), T(rowProfileID), U16(rootHeight), U64(totalRows), 32-byte root page ID. This small descriptor is the logical artifact payload and itself has a normal raw blob/SCCK layout. Its table root is a second format-declared physical root. Height is bounded by U64 row count and the caller's finite traversal budget (never more than 64 branch levels); malformed or nonprogressing paths fail.

Lookups verify the authenticated root-to-leaf path, key fences/order/counts and selected row reference. Absence is established in the correct verified leaf/range of the complete seal-checked table. SQL can accelerate locating an object ID, but cannot replace these checks. Range/paging follows authenticated neighboring key ranges and charges every page/row/proof byte; no hidden full-corpus scan or unbounded OFFSET is permitted.

## Physical closure

Byte-branch edges point to byte children; table branches point to page children; table leaves point to each row's SCCK root. Edge rows are a checked SQLite acceleration index, not a substitute for parsing frames. Every frame hash/domain and every expected raw-row digest/length is verified during creation/seal or requested preparation. Required codecs enumerate all physical roots/children deterministically.

Private pages/row blobs are components of a logical artifact, not extra content collections or extra semantic artifacts silently missing from the S08 inventory. The manifest lists logical artifact records. The external seal envelope additionally attests the complete physical root set needed for their formats and for manifest/read-catalog transport. GC traverses those format roots/edges and verifies them during maintenance.

## Complete value navigation

A readable canonical target exactRoot (sccv-1) depends on a semanticMetadata artifact with format scct-1, row profile scc.value-directory.v1. Its context binds the exact root raw blob ID, SCCK root/length and codec version; it never points back to the root artifact revision, avoiding a digest cycle. The root artifact's valueIndex dependency points to that index revision.

Node IDs are zero-based U64 preorder numbers, generation-neutral only for identical root bytes/order. Keys: 00||nodeID8 for node headers; 01||parentID8||00||exactPropertyUTF8 for object lookup; 01||parentID8||01||arrayIndex8 for array lookup; 02||parentID8||memberOrdinal8 for original object member order. Header fields are kind, offset, length, nullable parentNode, childCount. Child rows contain childNode and member ordinal/key as applicable. Root node 0 begins at byte offset 6, after the SCCV header. Nested extents exclude any synthetic header.

Seal-time traversal proves that every node/child/member row matches the complete SCCV structure, counts, key identity, nesting and byte extents, with no omitted/extra row. Oversized composite keys fail the declared storage profile; they are not truncated or normalized. S14 defaults must fit the physical 8192-byte key ceiling.

Preparation walks typed path segments through the directory, verifies the selected extent and loads just the bounded SCCK range. It may prefix the SCCV header for nested-value decoding. Binary wire scanning belongs to this codec; scalar/number/key admission uses public Swift-JSON constructors. No independent JSON grammar/number evaluator is introduced. Missing/wrong-kind behavior follows S01.

SCCV array counts precede elements. Unknown-count materialization therefore uses finite admitted staging or revision-qualified replay, followed by final assembly once the count is known. Both passes are charged. This is not another live-source read, an unbounded array in memory or permission to certify a prefix as the final root.
