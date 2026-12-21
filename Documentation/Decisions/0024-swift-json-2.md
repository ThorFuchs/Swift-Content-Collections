# 0024 — Swift-JSON 2 and the 1.0 format packages

**Status:** Accepted by the owner on 2026-12-21 (Swift-JSON 2 migration of the content stack).

Swift-JSON 2.0.0 is the stable successor of the 1.x line that Content Collections, Swift-Liquid
and the format packages share. Applications and web adapters on Swift-JSON 2 could not resolve
Content Collections while it required Swift-JSON 1.14.0 and the 0.1.x format packages, which
admit only Swift-JSON 1.x.

The package now requires Swift-JSON `from: "2.0.0"`, Swift-YAML, Swift-TOML and Swift-CSV
`from: "1.0.0"` (their first stable releases, on Swift-JSON 2) and, with the `Liquid` trait,
Swift-Liquid `from: "4.0.2"`, the first Swift-Liquid release that admits Swift-JSON 2. Each stays
within its major version; Swift-JSON 1.x is no longer admitted. The examples follow.

The source change is limited to Swift-JSON 2's operation statistics: `compileWithReport` and
`writeWithReport` became `compile(..., statistics:)` and `write(_:statistics:)`. The loader and
the configuration identity collect them with `JSONOperationReport.collecting`, so work accounting
against `maxWorkUnits` and the remaining work budget is unchanged.

Compared with the Swift-JSON 1.14.0 graph:

- Parsed numbers keep their spelling and `JSONSHA256` is unchanged, so the generation of a
  manifest-configured site and the export of authored data are byte-identical (checked on
  `Examples/Blog` and a number-edge tree with JSON, YAML, TOML and CSV sources).
- Numbers built in Swift without a spelling are written differently. Swift-JSON 1.x wrote
  `JSONNumber(integer: 40)` as `4e1`; 2.x writes `40`, like the parsed token. A Swift-configured
  default or filter value with such a number therefore gets a new `configuration.v2` generation,
  now equal to the manifest form. No released version carried the old value, so the encoding
  version stays `configuration.v2`.
- Values computed by transforms keep their exact value but use Swift-JSON 2 spellings in exports
  (`1000` instead of `1e3`, `0.25`, `1e+22`), as SPEC §15 already allows.

Liquid projection keeps its `.lossless` and `.string` rules: Swift-Liquid 4.0.2 applies the same
number rule on both Swift-JSON majors, including `Double` values staying floating point.
