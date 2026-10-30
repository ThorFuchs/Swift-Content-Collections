# Private semantic row codec subsets

This bounded Storage work adds strict, nonissuing SCCV codecs for S09
schema-resource rows, node-semantics rows with empty facets/associations, and a
root-only descriptor row with empty display fallback/absent description. The
codec does not turn caller fields, hashes, empty lists or decoding success into
schema, descriptor, plan, physical table, generation or seal authority. A URI
is matched byte-for-byte with its key, but no URI resolution is claimed.
Actual schema/semantic owners must prove every contributor, reference and
absence before a complete artifact can be issued.

The codec uses the existing SCCV/JSON/Crypto owners. Retained typed resource and
descriptor observations own both their decoded JSON graph and a distinct
conservative row region after close. Fixed metadata keys sort as required; input
content text is not normalized. Unknown fields and malformed exact revisions
fail, while nonempty unsupported semantic/origin payloads fail closed. The
explicit private 1024-byte text ceiling is not an unbounded-scale claim.

Ten `SEM_ROW_001`–`SEM_ROW_010` assertions execute exact independent bytes and
raw hashes, real UInt64 public numeric conversion, all strict hostile prefixes,
unknown fields and origins, key mismatch, cancellation, retained aliases, and
an actual memory-stage SCCK full verification. They are local checks, not
completion of the inherited full semantic requirements. The first SwiftPM
attempt failed sandbox DNS before tests; the later actual nine-pin fetch/build
and qualified runs are distinct. Original logs and independent vector generator
are in `Evidence/runs/semantic-row-codecs-2026-10-30`.

Complete descriptor contributors and context, physical schema/descriptor/node
semantic tables, verified cross-bindings, admitted plans, full manifest/closure,
seal and atomic pinned readers remain open. S04 and separately coordinated rich
Liquid/Vapor migration, native and full RC1 gates remain open. No public API or
ordinary dependency edge changes here.

The final non-overlapping Mac arm64 debug Storage harness passed all140 tests,
including these ten. A prior full run overlapped a rebuild and remains a
separate candidate; it is not the final source-provenance witness. Four static
Storage harness/graph/exclusion checks and the scaffold/lock audits passed.
Built-module public negative controls and a distinct same-package fileprivate
constructor refusal passed; a fresh staged public consumer for this revision
was not run, and previous consumers retain their earlier revision scope.
