# Sources and evidence

## Preserved baseline

[S00–S02 archive](evidence/Swift-Content-Collections-S00-S02-Specification-v0.1-2026-10-18.zip), unchanged SHA-256 0d72817abd413d9d10dd4324a9d53f57275e162739d7e9661c3e5ae49448c0a1. Its canonical foundation/acquisition/seam/F01–F05 sources and 218-rule reconciliation remain normative. Its included scope-programme archive preserves all 20 byte-distinct original supplied artifacts, representing the 22-upload inventory. This packet does not claim to have additional session memory beyond the recovered artifacts and current conversation.

## Pinned sibling source inspection

Repository ThorFuchs/Swift-JSON, commit f975ac1c5a18af9b422db0994cbc551fd37eee2f, inspected 18 October 2026. Full retrieved file text, blob IDs and source URLs are stored in evidence/github and indexed in registers/sources.json. Original licences are retained in source text. These are narrow API evidence, not a dependency release selection or compiled consumer proof.

- CompiledJSONSchema.swift: immutable compiled snapshot; validate returns a verdict or throws; node is raw inspection.
- JSONSchemaOptions.swift: explicit annotation collection and complete diagnostics options.
- JSONValidationResult.swift: completed validity separate from diagnosticsComplete; successful-branch annotations with exact payload and locations.
- JSONValidationIssue.swift: bounded location/keyword issues.
- JSONSchemaBuilder.swift: checked ordinary schema construction, with compilation retaining authority for dialect/syntax.

S00–S02 also contains earlier exact JSONKey and JSONComparison source evidence. JSONTransform remains a pending public sibling dependency; no declaration for it is fabricated here.

## Primary standards consulted for boundary design

- [JSON Schema Core, Draft 2020-12](https://json-schema.org/draft/2020-12/json-schema-core): annotation collection is affected by successful applicability and evaluation locations. S05's conflict/override/interner policy is a Content design decision layered on that result, not a standard-defined title precedence rule.
- [JSON Schema Validation, Draft 2020-12](https://json-schema.org/draft/2020-12/json-schema-validation): annotation/default/format semantics motivate keeping validation, mutation and facets separate. Actual supported behavior is qualified against the selected Swift-JSON release.
- [WHATWG HTML parsing](https://html.spec.whatwg.org/multipage/parsing.html): fragment parsing depends on context. The strict allowlist and round-trip requirements are our proposed Content profile, not a claim that parsing alone sanitizes input.
- [WHATWG URL Standard](https://url.spec.whatwg.org/): URL parsing produces structured results under a parser/base policy. HTTPS/resource restrictions and whitespace rejection are Content policy decisions, not a claim of universal URL safety.

No standards text is reproduced as a substitute implementation. The stored source register identifies inspected links and limitations; actual backend conformance and ongoing dependency maintenance remain implementation work.
