# 0018 — Liquid adapter as a product of the root package

**Status:** Accepted by the owner on 2026-12-13 (audit decision D1).

The Liquid adapter lived in a separate package under `Integrations/` that referenced the
root by path. A path dependency cannot be published, so the adapter had no way to ship
with 1.0, and every change needed two lockfiles and two test runs to stay in step.

The adapter is now the `ContentCollectionsLiquid` library product and target of the root
package, with its tests in `Tests/ContentCollectionsLiquidTests`. The boundary that matters
stays: only that target imports Liquid; `ContentCollections` and the format targets never do.

Cost: SwiftPM resolves Swift-Liquid for every consumer of the package, even one that only
uses the core. It is fetched but not built unless the product is used. Swift-Liquid is a
first-party, dependency-light package, so we accept that for one release line and one
version of the adapter.
