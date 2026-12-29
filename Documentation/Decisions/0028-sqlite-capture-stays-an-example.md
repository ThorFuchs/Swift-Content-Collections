# 0028 — The SQLite capture stays an example

**Status:** Accepted for 1.2 (issue #76). No library change, no new package.
**Superseded** by [ADR 0030](0030-the-engine-owns-the-sqlite-capture.md) as far as it concerns the location of the capture. The text below is history.

ADR 0026 asked for a consumer outside this repository before deciding on a packaged adapter. `Examples/Reader` now has a
schema of its own, builds in a package outside the repository and uses the capture unchanged. The comparison of the three
consumers is in [Examples/SQLite at 1.2.0](https://github.com/ThorFuchs/Swift-Content-Collections/blob/1.2.0/Examples/SQLite/README.md#consumers-in-this-repository).

**What the evidence says.** The boundary holds: one read transaction, bounds, path checks and exact columns are the same
for all three, about 400 lines. Tables, queries, permission, refresh and publication differ each time and stay with the
host. But the interface is young. The third schema was the first that did not have the tables `meta` and `resources`, and it
needed a new type, `CaptureLayout`, and a way to add host files. A check against an independently defined schema shows
that the code fits. It does not show that somebody depends on it.

| Option | Gain | Cost |
|---|---|---|
| **Keep the example** (recommended) | can still change; no graph changes | hosts copy five files and miss later fixes |
| Small separate package | one place for fixes | a repository, releases, a support promise and version ranges for Content Collections and Swift-SQLite, for an interface that changed with its last consumer |
| Extension of Swift-SQLite | near the transaction | makes a database library depend on Content Collections, or moves the path checks away from the file tree they protect |

A target or trait of the root package is still ruled out (ADR 0026). ADR 0027 also stands: Swift-SQL keeps its own graph.

**The smallest interface**, should it be extracted: `ContentCapture`, `CapturedContent`, `CaptureLimits`, `CaptureLayout`,
`RecordQuery` and `RecordColumn`. Without `CaptureLayout.resources`, which describes the tables of the example. SQL
authoring, writes, permission and subscriptions stay out. It needs raw SQLite values and not Swift-SQLite's JSON codec.
Files with a manifest from the host and rows bound to an export (`Examples/Reader`), and commit notifications
(`Examples/LiveReader`) build on it from outside.

**Revisit** when a maintained project outside this repository depends on the capture, or copies it and needs a fix that was
made here. By then the interface should have served two releases without a breaking change. Commit notifications also
need a Swift-SQLite release: the live example is pinned to a revision after 1.7.0.

**Open:** who would own such a package, and whether stored files (`CaptureLayout.StoredFiles`) belong in it, since the
independent schemas hold records only.
