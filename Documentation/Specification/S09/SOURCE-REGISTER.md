# Sources and evidence scope

The previous S06/S08 archive is included unchanged, SHA-256 e8b0ee78ae1ee3fe6950650a759a8367ac5c651797bb15bb5220d121012f715b. It recursively preserves all earlier chapter/source packets and the complete 218-rule register. S09 carries every S08 requirement forward in registers/S08-crosswalk.json.

Pinned Swift-JSON inspection at f975ac1c5a18af9b422db0994cbc551fd37eee2f confirms JSONSHA256Core and its accounting interface are package-only. The exact retrieved file/blob/source URL is preserved under evidence/github and registers/sources.json. It is access-boundary evidence; it is not copied/imported into a Content implementation.

Primary documentation consulted on 18 October 2026:

- [SQLite transaction control](https://www.sqlite.org/lang_transaction.html): explicit transactions and busy behavior inform the named atomic command protocol.
- [SQLite atomic commit](https://www.sqlite.org/atomiccommit.html): journal mechanisms and storage assumptions; our future backend still needs its own qualification.
- [SQLite pragmas](https://www.sqlite.org/pragma.html): profile settings must be checked. S09's DELETE/EXTRA, page size and limits are deliberate Content policy choices, not a claim of an executed native setup.
- [SQLite autocommit state](https://www.sqlite.org/c3ref/get_autocommit.html): local transaction-state inspection informs recovery; it does not replace the durable request receipt.
- [SQLite length limits](https://www.sqlite.org/limits.html) and [runtime limits](https://www.sqlite.org/c3ref/c_limit_attached.html): motivate bounded row/frame transport rather than one huge payload BLOB.
- [Apple flock manual](https://developer.apple.com/library/archive/documentation/System/Conceptual/ManPages_iPhoneOS/man2/flock.2.html) and [Linux flock manual](https://man7.org/linux/man-pages/man2/flock.2.html): cooperative shared/exclusive locking and descriptor lifetime inform the selected quiescence protocol. Native behavior must be qualified; the design forbids lock conversion/replacement and uncoordinated forked use.
- [apple/swift-crypto](https://github.com/apple/swift-crypto) and [SHA-2 source](https://github.com/apple/swift-crypto/blob/main/Sources/Crypto/Digests/HashFunctions_SHA2.swift): public Crypto SHA-256 backend selected. The inspected main URLs are not a release/toolchain lock; exact dependency selection belongs to S15.

The Merkle/page framing, navigation index, root/catalog envelope, native schema, request journal and quiescent-GC policy are Content design decisions. They are not attributed as standards mandates or existing sibling implementations.

The packet's Python sqlite3 DDL checker executes only empty schema creation/inspection and foreign-key checks in memory. It does not run native store operations, process crashes, locks, persistent transactions or filesystem fault tests. No new architecture proof is claimed.
