# S02 Package distribution and module graph

**Status:** topology and ownership specified. Actual dependency pins, producer signatures and physical backends remain assigned downstream; no speculative manifest is presented as buildable.

## Distribution

Swift-Content-Collections has one root SwiftPM package. The root publishes the products below. A library's product and import module have the same name. The executable product is swift-content, target ContentCLI.

The root declares no Swift-Liquid, Vapor or Swift-Liquid-Vapor dependency. The Liquid integration is independently distributed as the sibling repository/package Swift-Content-Collections-Liquid, product/module ContentCollectionsLiquid. Its content-facing contract is maintained here; S12/S16 deliver the actual integration scaffold, pins and external consumer. This packet does not create that repository.

For rich formats, optional engine dependencies may be declared in the root after S10 selection. Core-only users can therefore resolve those dependencies even when they do not compile/import adapter products. This root-resolution cost is accepted and documented; compilation dependencies remain product-specific. This explicitly settles the earlier packaging fork.

## Products and permitted dependencies

| Product/module | Internal dependencies | External capability |
|---|---|---|
| ContentCollectionsCore | None | Swift-JSON JSON |
| ContentCollectionsSchema | Core | JSON, JSONSchema |
| ContentCollectionsAcquisition | Core | JSON; no concrete I/O/parser backend |
| ContentCollectionsStorage | Core | JSON as needed for exact artifacts |
| ContentCollectionsCompiler | Core, Schema, Acquisition, Storage | Actual public JSONTransform once supplied |
| ContentCollections | Core, Schema, Acquisition, Storage, Compiler | No renderer/server |
| ContentCollectionsFormats | Core, Acquisition | JSON/JSONStreaming; CSV/TSV/text adapters |
| ContentCollectionsFilesystem | Core, Acquisition | Native scoped filesystem |
| ContentCollectionsHTTP | Core, Acquisition | Qualified host transport |
| ContentCollectionsSQLiteSource | Core, Acquisition, CSQLite | Read-only query source |
| ContentCollectionsSQLiteStore | Core, Storage, CSQLite | Qualified generation backend |
| ContentCollectionsMarkdown | Core, Acquisition; Compiler for representation integration | Qualified backend selected S10 |
| ContentCollectionsYAML | Core, Acquisition | Qualified backend selected S10 |
| ContentCollectionsTOML | Core, Acquisition | Qualified backend selected S10 |
| ContentCollectionsXML | Core, Acquisition | Qualified backend selected S10 |
| swift-content / ContentCLI | Facade and all included native format/source/store products | Full native CLI; no Liquid/Vapor |

Core/Schema/etc. abbreviate the corresponding ContentCollections-prefixed modules. CSQLite is internal and not a public product. The Markdown representation bridge may use a private split target to retain a decoder-only dependency path. Both forms remain acyclic. Front matter dispatches to registered qualified YAML/TOML decoders, not another parser.

## Facade

The facade uses explicit public aliases and forwards. It creates no duplicate nominal types and uses no underscored exported-import mechanism. Advanced protocols/backends are imported from their documented owner. Raw JSON authoring uses an explicit JSON import.

Compiler/facade production integration is gated by the actual JSONTransform product. Independently owned Core, Schema, Acquisition and Storage contracts can progress. A scaffold cannot import a nonexistent product and claim a successful build.

## HTTP SQLite and CLI

HTTP owns read lifecycle, grants, redirects/retries, pagination and evidence. Its host transport is explicit. No Foundation or other transport is presumed to enforce strict destination/peer policies. S11 selects/qualifies the concrete built-in transport; unsupported stronger policy fails.

SQLite source and store are different modules sharing a private system binding. Source snapshot scope and generation activation scope are different. S09 selects metadata/blob readiness and durability; SQL transactions cannot certify unrelated blob writes.

The completed native CLI includes the qualified provider/format roster, persistent store, preparation/validation/inspection/verification and exact JSON/tabular exports. S13 fixes exact commands, manifests, grants and exit codes. The CLI does not imply renderer/site-builder ownership.

Vapor examples compose the root package, separate Liquid adapter and existing sibling host APIs. Example manifests are actual consumer packages, not fictional remote-subdirectory SwiftPM products. Portable core consumers do not compile the CLI/native products. Platform support remains independently qualified.

## Packaging decisions closed

| Item | Fixed now | Remaining owner |
|---|---|---|
| PKG-01 | Product set, root package and acyclic direction | S16 real manifest/pins |
| PKG-02 | Canonical owners and explicit aliases | External consumer/API checks |
| PKG-03 | Dedicated Liquid sibling distribution | S12/S16 actual contract and integration |
| PKG-04 | Root rich-format resolution, target-specific imports | S10 backend selection/pins/licences |
| PKG-05 | Host transport boundary and separate SQLite modules | S11 transport; S09/S15 storage/binding |
| PKG-06 | Full native CLI without renderer/server | S13 authoring and commands |

Closure is at topology/ownership level. It does not claim those remaining backends or interfaces are already implemented or release-pinned.

