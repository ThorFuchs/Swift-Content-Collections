# Changelog

Notable changes to Swift Content Collections. The project follows
[Semantic Versioning](https://semver.org); from 1.0.0 on, the public API of the library
products is stable within a major version.

## Unreleased (1.0.0)

The first release. No earlier version was published; development builds from `main`
are not supported.

### Products

- `ContentCollections`: Swift configuration and `content.json` manifests, JSON sources,
  JSON Schema (Draft 2020-12) validation, ID strategies, references, defaults, views,
  declarative materialization with Swift-JSON transforms, `ContentSnapshot` and
  `ContentStore` with atomic publication, `ContentFileTree` and `ContentMemoryFileTree`.
- `ContentCollectionsMarkdown`, `ContentCollectionsYAML`, `ContentCollectionsTOML` and
  `ContentCollectionsCSV` (including tab-separated values): format adapters.
- `ContentCollectionsLiquid` (trait `Liquid`): renders a snapshot with Swift-Liquid 4.
- `swift-content` (trait `CLI`): `check` and `export`.

### Requirements

Swift-JSON 1.14.0, Swift-GFM 1.3.0, Swift-YAML, Swift-TOML and Swift-CSV 0.1.2, and with
their traits Swift-Liquid 4.0.0 and swift-argument-parser 1.6.0, each within its compatible
version range.

### Platforms

macOS 15, iOS 18, Linux (x86_64, arm64, static Musl), WASI and Android (aarch64, API 28).
Swift 6.4 or later.

### Notes for early adopters

- Generation identities use the versioned `configuration.v2` encoding. Values computed by
  earlier development builds differ; recompute any persisted cache keys.
- A package that only loads content can depend on this package with `traits: []` and
  resolves neither Swift-Liquid nor swift-argument-parser.
