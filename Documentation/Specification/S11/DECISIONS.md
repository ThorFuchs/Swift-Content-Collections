# S11 decisions and amendments

| ID | Fixed decision | Effect |
|---|---|---|
| D-S11-01 | Include supplied JSON/bytes/host rows, file/directory, HTTPS and SQLite | Archives, GraphQL/vendor APIs and other databases retain extension seams only |
| D-S11-02 | Composite source sessions own independent child sessions/receipts | Extend S03/S10 at the acquisition coordinator; never concatenate file/page byte streams |
| D-S11-03 | Filesystem grants name file/root objects and a precise resolution model | Portable descriptor lineage and Linux beneath/no-mount enforcement are different capabilities |
| D-S11-04 | File/directory endpoint checks and byte digests are observations | Do not claim an upstream atomic snapshot without a separately qualified immutable/namespace guarantee |
| D-S11-05 | Native HTTPS uses public SwiftNIO HTTP/1.1 + NIOSSL, connecting to vetted numeric addresses | No default Foundation/AHC client, secondary DNS resolution, pooling, proxy, HTTP/2/3 or implicit redirect machinery |
| D-S11-06 | DNS returns a complete bounded address set; every connection is checked | Mixed permitted/denied answers fail; retain original hostname for TLS; explicit network exceptions remain host-granted |
| D-S11-07 | GET, identity content coding, explicit framing and manual redirects | Unsupported response codings/framing fail rather than disappear into an opaque client |
| D-S11-08 | Link-header next-page traversal is a named composite profile | Terminal absence of next is scoped server-protocol evidence, not global upstream snapshot isolation |
| D-S11-09 | Automatic retries finish before public session/header/record issuance | Each retry has a new attempt identity; late failure needs a fresh whole observation/candidate, never prefix splicing |
| D-S11-10 | HTTP conditional replay requires a bound verified cached body | A 304 is revalidation evidence; weak ETag never becomes byte-identity proof |
| D-S11-11 | SQLite supports immutable standalone images and guarded live-path transactions | Live path/sidecar namespace is a separate host capability; image input never silently discards WAL |
| D-S11-12 | The common private CSQLite binding uses a pinned symbol-isolated engine | Refines S02's provisional system binding; no ambient extensions, VFS/module/function registry or arbitrary borrowed connection |
| D-S11-13 | SQLite native cell conversion is explicit; REAL/BLOB reject by default | REAL round-trip decimal and bit-string, BLOB base64 are opt-in named policies, not silent exactness claims |
| D-S11-14 | Verify a declared total source-order tuple or at-most-one-row scope | Query order keys are provenance/order facts, not automatic ContentEntryIDs |
| D-S11-15 | Share private Crypto hashing support between Acquisition and Storage | Refines S09's private dependency location without changing any digest domain/codec |

D-S11-02 extends the single-unit source model without changing ContentProviderUnit's bytes/structured sum or adding a third owning content topology. Directory/page units are inside an admitted bounded source scope, not ad-hoc resource discovery or new materialization graph nodes. The coordinator alone issues single and composite completion envelopes.

D-S11-05 selects a narrow reusable transport built over existing public HTTP/TLS engines, not a second HTTP grammar parser. D-S11-12 changes the intended physical distribution of CSQLite; S09's SQL, transaction, storage, lock and durability contracts remain intact and must be requalified against the selected engine. D-S11-15 only factors private implementation support. No runtime support or shipping dependency pin is established by these decisions.
