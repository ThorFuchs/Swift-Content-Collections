# CoreOnly

A consumer that uses Content Collections only to load content. It depends on the root
package with `traits: []`, so its `Package.resolved` holds Swift-JSON and the format
parsers but neither Swift-Liquid nor swift-argument-parser
([ADR 0021](../../Documentation/Decisions/0021-optional-liquid-and-cli-traits.md)).

```sh
swift run --package-path Examples/CoreOnly CoreOnly
```
