# Search: full text over the entries of a snapshot

Searches entries by words, beginnings and parts of words, and with typing errors. It takes the same `ContentFilter` as a
view. The search is Swift-SQLite's `SQLiteSwiftSearch`; the library itself has no database dependency
([ADR 0026](../../Documentation/Decisions/0026-sqlite-in-an-example-package.md)).

```bash
swift run --package-path Examples/Search SearchBlog    # the posts of ../Blog; output: expected-search-blog.txt
swift test --package-path Examples/Search
```

This package pins an unreleased revision of Swift-SQLite, in a graph of its own, like [../LiveReader](../LiveReader/README.md).

## How it works

```swift
let posts = try snapshot.view("recentPosts").entries
let search = try await ContentSearch(posts, fields: [.text("/title", weight: 5), .text("/tags"), .body])

let results = try await search("frontmater", filter: .equals("/author", "ada", ifMissing: .exclude))
for hit in results { print(hit.item.id, hit.match) }    // hit.item is a ContentEntry
```

- **One index per snapshot.** It is a temporary file built from the entries and never changed. After a reload, build a new
  search, switch to it and call `close()` on the old one. Hits and entries then always belong to the same generation.
- **Index only what a reader may see.** Suggestions come from all indexed words and don't know the filter. The view in the
  example keeps drafts out.
- **Fields** are strings, arrays of strings or the Markdown body. A missing or `null` value is an empty text; any other kind
  is a `wrongKind` error with the entry's location.

## Filters

`SQLitePredicate(filter, column:)` selects the entries that a view with this filter selects. A test compares both for every
kind of JSON value: missing and `null` differ, `true` is not `1`, and `1`, `1.0` and `10e-1` are equal.

| Refused | Why |
|---|---|
| comparison with a decimal, or an integer outside `Int64` | SQLite would compare a rounded number |
| comparison with an array or object | SQLite would compare spelling, not content |
| a member name with `"`, `\` or a control character | it has no JSON path |
| a text with NUL in an entry | SQLite's JSON functions end the text there |

Use a view for such a filter and index its entries. One difference remains: a pointer that leads through a scalar fails the
load of a view, and here it is missing.
