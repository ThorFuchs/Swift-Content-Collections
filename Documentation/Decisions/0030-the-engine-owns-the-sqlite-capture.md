# 0030 — Swift Content Engine owns the SQLite capture

**Status:** Accepted (issue #94, follows #76). No library change. Supersedes the location in ADR 0026 and 0028, and ADR 0027.

ADR 0028 kept the capture as an example until a maintained project outside this repository depends on it. That has
happened: Swift Content Engine started from a copy, published it as `ContentEngineSQLite` and is stable. Two versions of
the same code would drift apart, so the one here goes.

- **This package** turns a complete file tree into a snapshot. It depends on no database, not on Swift-SQL and not on the
  engine. No example here depends on the engine either, because the engine depends on this package.
- **The engine** captures sources with their revisions, combines them and remembers origins.
- **The host** queries its own database for search, filters and paging, and decides about edits and permissions.

**Where the coverage went**

| Was tested here | Now |
|---|---|
| Rows and revision in one transaction, a commit during the capture, exact values, declared tables, limits, cancellation | engine: `SQLiteContentSourceTests`, `AcceptanceTests` |
| Files stored in rows | engine: `StoredFilesTests`, as code of the host |
| Mixed revisions, failed refreshes | engine: `AcceptanceTests`, `ContentReleaseTests`, `Examples/Magazine` |
| Following commits (`LiveReader`) | engine: `LiveContentTests`, `LiveDatabaseTests` |
| Editions, order, references, permissions, late and cancelled refreshes | here, on files: `Examples/Reader`, `Examples/Publication`, `Examples/Website` |

**Gaps.** Not covered by a test any more: queries built with Swift-SQL, the native catalog and the blog read from tables,
load times of rows, and a permission that ends while a live reader follows a database. Stored files have no ready source.

## If you copied the example

A copy keeps working with this library. It gets no more fixes. To move, follow
[Moving from the SQLiteContent sample](https://github.com/ThorFuchs/Swift-Content-Engine/blob/main/Sources/ContentEngineSQLite/ContentEngineSQLite.docc/MovingFromTheSample.md)
and start from [Examples/Magazine](https://github.com/ThorFuchs/Swift-Content-Engine/tree/main/Examples/Magazine). It is not a drop-in
replacement. The last version is [Examples/SQLite at 1.2.0](https://github.com/ThorFuchs/Swift-Content-Collections/tree/1.2.0/Examples/SQLite).
