# 0021 — Liquid adapter and CLI behind package traits

**Status:** Accepted by the owner on 2026-12-19 (provider audit, decision F1).

Content Collections is a general content provider. Yet a package using only the
`ContentCollections` product still resolved Swift-Liquid and swift-argument-parser, with their
version requirements.

The root package now declares the package traits `Liquid` (gates `ContentCollectionsLiquid`,
brings Swift-Liquid) and `CLI` (gates `ContentCLI` and `swift-content`, brings
swift-argument-parser), both on by default. Each dependency carries
`condition: .when(traits:)`; gated sources are wrapped in `#if Liquid` / `#if CLI`. With a trait
off its products stay but are empty, and `swift-content` exits with status 1. A consumer that
only loads content depends with `traits: []` and resolves neither package (checked with
SwiftPM 6.4). Format products stay unconditional: small first-party parsers sharing Swift-JSON.

ADR 0018 stands; default users see no change. `Examples/CoreOnly` depends with `traits: []`;
`Scripts/qualify-examples.sh` fails if its `Package.resolved` names a gated dependency and
builds the root with `--disable-default-traits`. A second package was the fallback had
traits not pruned resolution.
