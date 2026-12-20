# 0007 — Align portfolio dependency ranges

**Status:** Implemented; the version numbers are superseded by later requirements (see `Package.swift` and SPEC §15). The range policy itself still applies.

**Context.** Exact JSON and GFM requirements restricted composition with other packages. The format packages now admit JSON 1.9 and 1.10, and GFM has a published 1.1.0 release.

**Decision.** Require Swift-JSON 1.10.0, Swift-GFM 1.1.0 and Swift-Liquid 2.0.0 or compatible later releases within their major versions; require Swift-YAML, Swift-TOML and Swift-CSV 0.1.1 within the 0.1 minor line. Keep the existing platform floors and APIs.

**Consequences.** SwiftPM lockfiles record the selected graph, while library consumers may resolve other compatible versions. CI and semantic tests qualify the concrete revisions; accepting a range does not claim that every future version has already been tested.
