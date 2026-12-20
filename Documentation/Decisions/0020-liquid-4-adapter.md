# 0020 — Liquid adapter on Swift-Liquid 4.0

**Status:** Accepted; since 2026-12-20 the dependency is `from: "4.0.0"` (CC08). History: CC07 pinned the Swift-Liquid 4.0 candidate by revision (f42baf4, from branch `claude/4.0-wp3`, so the pin survives that branch being deleted on merge); the
dependency switches to `from: "4.0.0"` once Swift-Liquid 4.0 is released. The change was merged with the revision pin; the switch is required before Content Collections can be tagged, because SwiftPM does not resolve a versioned package that depends on a revision.

Swift-Liquid 4.0 moves to an `Int64` integer domain (its ADR 0003), takes Swift-JSON as a
core dependency (its ADR 0001) and adds `LiquidSystemEnvironment.Limits.site` for generated
sites. The adapter follows:

- The `.lossless` number policy delegates to `LiquidJSONNumberPolicy.shortestRoundTrip`,
  which is the rule the adapter already applied: integers must fit `Int64`, decimals convert
  only when the shortest `Double` spelling denotes the same value. The adapter no longer keeps
  its own conversion for that path. `.string`, which passes such numbers as exact decimal
  text, stays an adapter policy because Swift-Liquid deliberately has no lossy text fallback.
- `residentEnvironment` defaults to `LiquidSystemEnvironment.Limits.site` and `engine()` to
  `LiquidLimits.site`. Liquid's `.default` environment limits reject a site of about 1,000
  Markdown entries shown in a collection and three views, and its `.default` engine limits
  reject every render of a site from about 1,500 entries (`contextValues`); tests pin both
  outcomes, the second with a 2,000-entry index.
- `residentEnvironment` has one entry point instead of three overloads:
  `residentEnvironment(descriptors: = [], markdown: = nil, descriptorLimits: = .default, limits: = .site)`.
  Existing call sites keep compiling; the no-argument call now builds through the same path
  as the others.
- An entry is projected once per build and shared by its collection, its views and its
  groups, in both the ordinary and the resident build. A tag-grouped site no longer
  multiplies its entries. A shared resident entry is still depth-checked at each position.
- The public adapter API otherwise keeps its shape. Projected integers are `Int64`, which is a source
  change only for code that matches `LiquidValue.integer` against an `Int`.

The ordinary and resident builds still start from the snapshot's entries rather than from
`LiquidSystemEnvironment(_ json: JSONObject)`, because entries carry `id`, `source`,
Markdown bodies with qualified HTML and authored descriptors that a plain JSON object does
not. The resident build still converts each entry once to an ordinary value before decorating
it; whether that intermediate step matters is measured in RC1.
