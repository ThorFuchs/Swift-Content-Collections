# 0007 — Select Swift-GFM 1.1.0

**Context.** The Markdown format used an unreleased Swift-GFM revision. A published 1.1.0 release is now available.

**Decision.** Select Swift-GFM 1.1.0 exactly in the root package. The adapter and examples inherit this dependency through the root package. The supported platform floors and Markdown API remain unchanged.

**Consequences.** SwiftPM resolves the release tag and records its commit in the root lockfile. Existing Markdown and end-to-end tests qualify the selected version. Swift-JSON remains at 1.9.0: the published Swift-YAML, Swift-TOML and Swift-CSV 0.1.0 releases require it exactly, so selecting 1.10.0 requires compatible releases of those packages first.
