# CoreOnly

A consumer that uses Content Collections only to load content. It depends on the root
package with `traits: []`, so its `Package.resolved` holds Swift-JSON and the format
parsers but neither Swift-Liquid nor swift-argument-parser
([ADR 0021](../../Documentation/Decisions/0021-optional-liquid-and-cli-traits.md)).

```sh
swift run --package-path Examples/CoreOnly CoreOnly
```

## A native catalog client

`Catalog` is a Swift client for a small synthetic book catalog. It needs no template engine and no server.
It uses the `ContentCollections` product only. The manifest, three JSON Schemas, a site document,
author records and a JSON array of books all sit in a `ContentMemoryFileTree`.

```sh
swift run --package-path Examples/CoreOnly Catalog    # output: expected-catalog.txt
swift test --package-path Examples/CoreOnly
```

- `CatalogPage` reads everything from one `ContentSnapshot`: the site document, the author records,
  the books in the order of the `byYear` view, an ID lookup (`b2`) and the declared `/author`
  reference. Entries decode into typed `Book` and `Author` models. Because a snapshot is
  immutable, one page never mixes two generations, even while a reload is running.
- `CatalogHost` gives every reload its own immutable copy of the source with
  `ContentStore.reload(files:)`
  ([ADR 0025](../../Documentation/Decisions/0025-reload-from-captured-files.md)). It captures and
  reloads strictly in turn. Otherwise an older, slower capture could reach the store after a newer
  one and be published last; a test shows that too.
- Revision 2 adds a book whose author does not exist. The reload fails with
  `danglingReference` (file, row and pointer), and `ContentStore.current` keeps the first
  generation. Revision 3 adds the author, and a new generation is published. The revision 1
  snapshot is still readable and answers exactly as before.

`CatalogHost` does not care where the files come from. For a catalog in a SQLite database, start with
[Examples/Magazine](https://github.com/ThorFuchs/Swift-Content-Engine/tree/main/Examples/Magazine) of Swift Content Engine.

A native client can use Content Collections directly because the snapshot already holds validated,
exact JSON with resolved IDs, references and views. Rendering, if any, is the client's own code.
`Package.resolved` lists only Swift-JSON and the format parsers. `qualify-examples.sh` checks the
output and checks that the lock contains neither Swift-Liquid nor swift-argument-parser.
