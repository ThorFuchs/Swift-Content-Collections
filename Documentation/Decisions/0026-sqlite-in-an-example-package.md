# 0026 — SQLite in an example package

**Status:** Accepted for 1.1 (issue #55). No library change.
**Superseded** by [ADR 0030](0030-the-engine-owns-the-sqlite-capture.md) as far as it concerns the location of the capture. The text below is history.

Content that lives in a SQLite database can be loaded today: a host copies one revision into a `ContentMemoryFileTree`
(ADR 0022) and reloads from it (ADR 0025). What is easy to get wrong is the copy: one transaction, finite limits, exact
path bytes and nothing held open while content is loaded. `Examples/SQLite` shows it with tests.

The code stays in a standalone example package:

- The root package keeps its dependency graph. SwiftPM would resolve Swift-SQLite for every consumer of the root, even
  for those that never build a SQLite target.
- `ContentFileTree` stays synchronous and free of database calls. A tree that queries lazily would keep a transaction
  open during loading, or see several revisions without one.
- The tables, the permission column and the meaning of `revision` belong to the host. One consumer is not enough to
  decide which of them a packaged adapter should fix.

The package depends on Swift-SQLite from 1.7.0, product `SQLiteSwift`, with default traits. Its `SwiftJSON` trait stays
off: that trait admits Swift-JSON 1 only, and the capture needs raw SQLite values, not JSON codecs. The committed
`Package.resolved` holds a single Swift-JSON 2.

Two consumers use the capture: the native catalog and the Blog website (issue #59). They share the bounded read, the path
checks and the row projection, about 400 lines. They do not share tables, queries, permissions or refresh rules. That is
too little evidence for a packaged adapter. It would deserve its own decision once a consumer outside this repository
needs the same capture, and it would have to be a separate package, not a target or trait of this one.

A manifest cannot contain SQL or name a database. Persistent generation caches are not part of this decision.
