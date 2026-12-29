# 0027 — Swift-SQL in a separate example graph

**Status:** Accepted for 1.1 (issue #57). No library change.
**Superseded** by [ADR 0030](0030-the-engine-owns-the-sqlite-capture.md): the example is gone. The text below is history.

Hosts can write the record queries of ADR 0026 with the Swift-SQL builder. `Examples/SQLiteBuilder` shows it and
compares the result with SQL written by hand: same bindings, raw values, labels, order, projected bytes and generation.

It is a package of its own, not a target of `Examples/SQLite`. Swift-SQL has no release and has to be pinned to a
revision, here `d09b2e072ed847e30fa23afa13f1a18ad591d1f3`. A pin like that must not reach anybody who wants plain SQL,
and SwiftPM does not allow a package with a version requirement to depend on it.

The example uses the products `SQL` and `SQLSQLiteAdapter` of the root package Swift-SQL, with its trait
`SQLiteAdapter`. The adapter converts the bindings. There is no second conversion, and `RecordQuery` does not know
where its SQL comes from: the capture's transaction, limits, allowlist and column checks apply either way. Building a
query gives no permission to run it.

The graph holds one Swift-SQLite 1.7.0, one Swift-JSON 2.0.1 and one Content Collections checkout. Swift-SQLite's
`SwiftJSON` trait stays off (ADR 0026).

**Limits.** The pin is experimental and changes by hand until Swift-SQL has a release. The builder declares columns as
Swift types, but does not check them against the database. The typed fields of a renamed column fail when the query
runs. SQLite examples run on Linux and Apple platforms; WASI, musl and Android are covered for the libraries only.
