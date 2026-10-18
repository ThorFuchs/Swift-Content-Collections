# S09 Backend profile and store opening

ContentCollectionsStorage owns generic verification/read/coordination contracts. ContentCollectionsSQLiteStore implements the native backend using private CSQLite. The in-memory reference backend implements the same logical operations with processResident capability. No backend claims capabilities from its product name alone.

## Native V1 profile

| Property | Required choice |
|---|---|
| Storage | One database for all authoritative payload bytes, catalogs, pins, scopes, requests and journals |
| Journal | DELETE; no attached authority databases or external authoritative blobs |
| Sync | EXTRA; macOS fullfsync requested/verified under qualified VFS profile |
| Transactions | Short explicit write transactions; no read transaction spans scope lifetime, user await or getter |
| Filesystem | Host-authorized private local directory with qualified SQLite and advisory-lock behavior |
| Coordination | Stable companion activity-lock file; shared clients and exclusive maintenance |
| SQL | Fixed library-owned statements, bound values, foreign keys ON, strict schema, finite busy/operation budgets |
| Pages/objects | SQLite page size 4096 at creation; private object frames at most 65600 bytes; table frames at most 65536 |
| Data identity | Exact UTF-8 names and opaque IDs as BLOBs; semantic UInt64 as big-endian BLOB8 |

contracts/native-profile.json fixes requested settings and format constants. contracts/sqlite-schema-v1.sql defines the coordination schema. The actual SQLite/Crypto version pins, feature probes, native build options and macOS/Linux VFS qualification are S15 exit work. STRICT-table support is required. The DDL checker used here does not qualify that native build.

The profile has no network filesystem, distributed locking, multi-host writer, read-only-file client, WAL or live database-file replacement capability. Normal readers register pins, so the coordination database must be writable. A truly immutable export/read-only backend needs its own profile rather than pretending a writable pin protocol works on a read-only mount. SQLite Source is a different acquisition product, not this store.

## Open/create sequence

The host supplies backend/location authority and finite limits through ContentStoreConfiguration. A manifest cannot select a new directory or raise store permissions. No credentials/signed locators are persisted as store identity.

Creation acquires the new stable lock file exclusively, creates and initializes the database/schema/store allocation ID and lock nonce, verifies settings, then releases creation ownership. Schema/store identity initialization commits as one transaction after creation-only settings are established. A missing/incomplete store_info is initializationIncomplete, never evidence of an empty successful store; V1 fails closed for explicit exclusive recovery/new-store handling. It must not publish a partially initialized store. Existing-store opening requires the matching lock file/nonce, acquires a shared activity lock before SQLite access, reads application/schema/store/profile identity and rejects mismatches. Missing/replaced live coordination files are errors, not permission to create a new independent lock inode.

The lock file is never unlinked, replaced or used for lock conversion while clients may exist. Path aliases/symlinks and directory moves are admitted by the host's native location policy; simultaneous copies of one store identity are unsupported. No raw live copy/rename of the database or its journal is a backup protocol. Moving/restoring a store requires quiescence and a host-qualified identity/location procedure; foreign-store imports are not silently accepted as local seals.

Every SQLite connection establishes/checks foreign keys, sync/profile settings, finite busy handling and resource limits. Connections are serialized by a blocking worker; an actor is not permission to use a C handle concurrently. Buffers bound to statements have explicit ownership until completion/reset. A connection cannot be returned to the pool while a statement, transaction, interrupt or progress handler remains active.

Unknown schema version/profile, wrong application ID, unsupported feature, inconsistent store ID/lock nonce or maintenance-in-progress yields a typed failure. No automatic migration or fallback to another database occurs. A newly constructed idle facade may release all database handles/activity locks; the next operation reacquires them. The activity owner stays alive while any read scope, prepared handle, stage or in-flight operation needs it.

## Limits and operational accounting

Library-owned frame buffers, row blobs, decoded values/metadata, retained handles, object/edge counts, hashing, range/table traversal, batches, retries and diagnostics charge the shared ledger. Native caps include database page count, statement/value length, binding/column/query complexity, connection count, busy deadline and batch size. SQL queries use keyed access/explicit bounded scans; OFFSET over an unbounded corpus is not a paging implementation.

SQLite cache/journal/internal allocations and host filesystem space require their stated native profile bounds. Cache-size and journal-size preferences are not advertised as hard physical-memory/disk caps. A strict physical-space requirement needs a qualified host quota/reservation; otherwise the capability reports a logical storage limit plus native storage-full behavior. Errors never permit unbounded retry or deleting protected data to make space. S14 fixes numerical operational defaults below these format ceilings. The native SQLITE_LIMIT_LENGTH must admit at least 262144 bytes so a maximum-size request plus final receipt and row overhead fit; choosing a smaller native row limit makes this profile unsupported rather than truncating fields.

Use a private Crypto.SHA256 streaming implementation for the S08/S09 hash domains. Chunk hashing is charged before/while feeding bytes. Core contains only digest bytes/IDs and no crypto dependency. The selected Swift-JSON pin has package-only SHA internals, so a separate package cannot reuse those symbols. The Storage external dependency is recorded explicitly; no third-party crypto type appears in public signatures.
