# SQLiteBuilder: the same queries, built with Swift-SQL

`Examples/SQLite` writes its record queries as SQL text. This package builds two of them with
[Swift-SQL](https://github.com/ThorFuchs/Swift-SQL) and loads the same database with both.

```bash
swift run --package-path Examples/SQLiteBuilder BuiltRecords    # output: expected-built-records.txt
swift test --package-path Examples/SQLiteBuilder
```

```swift
let select = Select { p.slug; p.title; p.viewCount.as("viewCount") }
    .from(p)
    .where(p.date.lessThanOrEqual(Bind(.text(last))))
    .orderBy { p.position.asc(); p.slug.asc() }
let query = SQLiteQuery(try select.emit(profile: .f2c))
```

`SQLiteQuery` is Swift-SQL's own adapter. Its `sql` and `bindings` go into a `RecordQuery` unchanged. Everything after
that is the code of [Examples/SQLite](../SQLite/README.md): one read transaction, limits, permitted tables, exact values
and column checks.

The tests run built and handwritten SQL in one transaction and compare labels, storage classes, bytes and order, with
ties, no matches, integers above 2^53, Unicode and NULL. They also compare the projected files and the generation.

**Swift-SQL is experimental.** It has no release, so this package pins a revision
([ADR 0027](../../Documentation/Decisions/0027-swift-sql-in-a-separate-graph.md)). Neither the library nor
`Examples/SQLite` depends on it.
