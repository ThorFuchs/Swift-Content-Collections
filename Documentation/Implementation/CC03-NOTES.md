# CC03 first T05 value codec tranche

Continues reviewed CC02 `0f1e5f34fba86594c37f44186cbd3475ce1638dd` on
`codex/w00-w01-core`; initial source was clean, with no later work to reset.
CC02 cleanup and digest scope is preserved. Original normative packets and previous
returns remain unchanged. No public codec or Storage service is added. Root products
remain16, implementation/private targets27, original test targets17, public owners239.
Only the existing codec test target gains permitted explicit JSON/Core dependencies.

Storage's private/package `_SCCVCodec` is one SCCV-1 content-value encoder/hostile-byte
decoder. It preserves exact scalar/key spelling, NUL, array/member order and sibling
normalized numeric meaning. It calls actual public JSONNumber parse/normalized-render,
JSONObject.build and JSON.withComposition/admitTrusted. No decimal/JSON engine, JSON
text round-trip, blanket metadata sort, Compiler import or accepted artifact is supplied.
Unknown/truncated/invalid UTF8/tag/version, impossible claims, exact duplicates and
noncanonical numeric spellings refuse artifactEncodingInvalid. Impossible claims are
checked against remaining bytes before conversion/allocation from claims. Policy/health
at entry and valid-wire local limits retain their resource/configuration/cancel outcomes.

Core adds only package `admitUnreportedCall`, atomically clamping finite work/numeric/live
admission over the actual complete ancestor chain. It issues opaque ledger allowances
and leases, with no arbitrary-report settlement. Storage uses the exact49-value balanced
JSON base plus recorded local/profile/ancestor overrides: generic outerwork65536,
numeric4096, nominal live16777216, further bounded by the outer codec region. Every
separate public call consumes its full admitted work/numeric escrow on success or failure.
The composition report is intentionally not used for measured settlement in this profile.
Each repeated object-child/final admission traversal gets a separate actual charged call.
Legacy S12 numeric projection8192 is unchanged. Native options validate before invocation.

`sccv-owner-logical-v1` pre-reserves an outer logical region:
65536 + 8*wireByteCap + 512*nodeCap + 128*depthCap, with checked U64/Int bounds.
This covers geometric wire growth, text/number/render overlaps, container/member/index
metadata and bounded recursion. Native scratch is separately reserved during each actual
call; its returned result transfers into the already reserved outer graph region. No
reported peak releases output ownership. Wire scans/copies/nodes and encoder measurement
and writing passes charge work. Strict stdlib UTF8 validation/copy has a separate finite
2*fieldBytes logical pre-debit, bounded before/after the opaque call. These weights are
conservative logical policy, not allocator-exact/RSS or instruction measurements.

Owned byte/value/blob bundles retain real leases after scope close. Internal trusted
callers MUST retain the matching bundle while any extracted copyable JSON/byte alias
remains live. Swift's copyable carriers do not type-enforce that protocol. No public
export/accepted handle is issued by these package gateways. Deinitialization is synchronous;
leases release idempotently and cumulative charges never refund. Failed partial data does
not escape. Borrowed input remains retained/accounted by its real caller through return.

`scc-crypto-raw-owner-v1` calls the actual reviewed private SCCDigest with raw full SCCV
bytes: cost256 + 128*ceil(byteCount/1024), plus owned byte work at each actual update;
logical call context/chunk/result scratch5152 and retained blob64. The complete opaque
cost must fit, is escrowed and fully consumed without a report. Input bundle captures
outlive the actual hash invocation; the wrapper explicitly destroys the invocation before
releasing context ownership. Hooks check the same owner before/after opaque work and at
post-finalize delivery. Each update is <=1024 bytes, with an explicit owner checkpoint immediately after
its actual return and a direct post-update cancellation regression. Typed primitive failures map by context:
invalidPolicy configuration, actual capacity/overflow resource, inconsistent trusted
state/length/count accounting, hook ContentFailure unchanged. Hostile-wire framing is
handled by the decoder before hashing. Unreachable primitive-error branches retain source
mapping evidence; the private digest driver separately executes its own negative routes.

The actual-root private Storage harness mirrors root codec tests, uses existing public
Storage/Core products and pinned JSON, and has no implementation copy. A separate staged
public consumer checks Storage import/link and six exact package-access refusals with a
successful positive control; it does not execute a public codec or reader. Current tests
cover all16 historical +16 supplemental vectors, supplied hostile cases,911 strict prefixes,
local/numeric/width/work/live caps, actual49-value options, shared/concurrent ancestor
escrow, full debit, retained bundles, native cancellation and Crypto result refusal. An
additional independent Python-hash fixture exercises actual multi-chunk Storage hashing
and second-chunk cancellation. Exact final discovered/reached IDs and original logs govern
qualification; this note does not substitute for those records.

Final Mac checks explicitly select full Xcode-beta/SDK27.2, Swift6.4/language6 and floors27.
Global developer selection is unchanged. Private/public/negative/digest execution remains
separate. Early access/test-member mistakes and the initial negative checker assumption are retained
as unqualified original evidence. Swift public lookup hides package names as module
"has no member named"; the checker requires that exact module/name, actual private
source/runtime proof that the name exists, and an independent successful public control.
No required check is skipped or inferred from a zero-test autorun.

T01/T02/T04/T05 remain partial beyond the stated codec/owner/Mac-debug scope. All30 Storage
public services remain unimplemented: typed artifact/metadata codecs, physical trees/tables,
public SCCC, memory backend, readers/pins, closure/seals, activation/export and durability
are later work. The inherited continuationInvalid/stock-S14 catalogue decision remains
open before public SCCC. T06 SQLiteStore/native inventory/Native.lock and platform/race/
allocator qualification remain absent. T15 needs actual public JSONTransform codec/evaluator/
ordinal-token APIs; T19 needs rich Liquid and coordinated separate Vapor migration. No
optimized/sanitizer/Linux/iOS/WASI/native/benchmark/full-repository/release claim is made.
Stop after this bounded slice and return for control-tower review before another tranche.
