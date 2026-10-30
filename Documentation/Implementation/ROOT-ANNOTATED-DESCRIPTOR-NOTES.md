# Private root annotation descriptor wire observations

A separate Storage-only gateway now encodes and strictly reads the existing S09
root descriptor row shape with actual root title and description annotation
locations supplied by the current Schema evidence owner. Explicit empty strings
stay annotations; exact scalar spelling, the actual upstream absolute keyword
URI and document revision are retained. Unknown annotations, other contributors,
overrides and annotation artifacts are not inferred or silently dropped. The
old fallback-only gateway and its historical bytes are unchanged.

The Storage operation is an unqualified wire operation. Its caller-provided
revision and descriptor ID are not authority. Its returned observation owns the
actual decoded graph and a separately admitted row region; it does not retain
or replace the Schema evidence owner and cannot mint a descriptor, semantic
artifact, generation, seal or read scope. The test's authority revision is a
placeholder explicitly used for a wire-only exercise. The new contract is
[documented here](../Contracts/root-annotated-descriptor-v1.json), with the
[scoped status](root-annotated-descriptor-status-v1.json).

`ROOT_ROW_001`–`ROOT_ROW_004` exercise actual native root reports, explicit
empty and decomposed strings, fallback/absent, unsupported annotation, hostile
origin/key/prefix, cancellation and retained observation. Their Mac arm64 debug
scope and original outputs are under `Evidence/runs/root-annotation-row-2026-10-30`.

The user-requested complete schema and descriptor provenance, nonempty facets
and associations, and typed semantic table/artifact closure remain open. Their
actual semantic owners, complete reference/annotation and context bindings,
full cross-table correspondence, admitted plan and physical closure are not
established by this codec. The seal, accepted generation, pinned reader,
upstream S04 delivery and rich Liquid/Vapor gates remain open. No public API,
product or ordinary target/dependency edge changed.
