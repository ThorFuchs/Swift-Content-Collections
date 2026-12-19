# 0022 — Content file trees and entry decoding

**Status:** Accepted by the owner on 2026-12-19 (provider audit, decision F2: a small source abstraction already in 1.0).

Content Collections could only read a directory on disk. Hosts that keep content elsewhere (embedded in a
binary, fetched over the network, in an archive, on WASI without a usable file system, or in tests) had to
write it to a temporary directory first.

The public protocol `ContentFileTree` has two calls: list a directory and read a file, each with an upper
bound the tree may use to stop early. Everything that makes a load deterministic and bounded stays in the
loader: path validation, name checks, UTF-8 ordering, glob matching, discovery and byte limits, error
locations and the generation hash. The on-disk directory is the internal `ContentRoot` tree, so
`ContentLoader(root:)` behaves as before; `files:` initialisers on `ContentLoader`, `ContentStore` and
`ContentConfiguration.manifest` take any tree. `ContentMemoryFileTree` is the built-in in-memory tree. A
`Bundle` needs no type of its own: its resource URL is a directory. `ContentSource` (file, directory,
inline) is unchanged and names what to read inside the tree, so the protocol got its own name.

`ContentEntry.decode(_:coding:)` decodes an entry through Swift-JSON's value decoder and reports the new
open code `modelDecoding` with collection, location and pointer. Content itself stays `JSON`.

Not part of 1.0: async trees, change notifications for incremental reload (roadmap 1.3), a public
file-system tree type. A SQLite-backed tree or format (ADR to follow, 1.2) builds on this protocol.
