# Working in Swift Content Collections

Swift Content Collections loads JSON, Markdown, YAML, TOML and CSV files into named, schema-validated collections. It produces an immutable snapshot that Vapor/Liquid sites and static builds render from.

## Source of truth

- **[Documentation/SPEC.md](Documentation/SPEC.md)** is the only binding specification.
  - When behavior changes, update it in the same PR.
  - If the spec is unclear or wrong, propose the change in the PR. Do not work around it.
- **Decisions:** short ADRs in `Documentation/Decisions/`, at most half a page. Write one only for changes to public API, dependencies, supported formats or platforms.
- **Background, not binding:**
  - The S00–S15 specification packets (archived out of `main`, see `Documentation/Archive/README.md`) and `Documentation/Archive/`, including the dated reviews of November 2026. They can be useful for edge cases.
  - The tag `archive/spec-v0-implementation`, which holds the previous implementation.
  - [The audit](Documentation/Archive/Reviews/2026-11-14-ZERO-BASED-AUDIT.md) explains why that material was superseded.

## Build and test

```bash
swift build
swift test
swift test -c release   # same tests, about 100x faster: Swift-JSON's schema compiler is slow unoptimized
```

That is the evidence. A change is done when the relevant tests exist, `swift test` passes and CI is green on Linux and macOS. CI runs the full suite on Linux; macOS builds, runs the platform-specific file-system tests and builds the libraries for iOS. Changes to the documentation alone skip macOS. The documentation site has [its own guide](Documentation/Documentation-Site.md).

There are no evidence folders, status JSONs, return manifests or obligation registers. Do not create new ones.

## How we work

- **One vertical slice per branch,** following the milestones in SPEC.md §16.
  - Every slice ends with a runnable example in `Examples/` and tests.
  - Prefer PRs that can be reviewed in under an hour.
- **Commit early and often.** Never leave days of work uncommitted.
- **Owner approval:** don't push to `main`, tag, publish or message other projects without the owner's approval.
- **Make routine implementation choices yourself.** Ask only about product scope, public API shape or new dependencies, and come with a recommendation.
- **Report plainly:** what works, what doesn't, what's next. If something is blocked, say what unblocks it and continue with independent work.

## Code rules

- Swift 6 language mode, strict concurrency. Public types are `Sendable`.
- No force unwraps or `fatalError` in library code.
- **Values:**
  - Content is Swift-JSON `JSON`. Never convert through `Double`, `Any` or `Codable` dictionaries.
  - Missing, `null` and wrong-kind are distinct. There are no silent defaults, coercions or fallbacks, except where SPEC.md explicitly allows them.
- **Data integrity:**
  - Never invent IDs, wrapper objects or fields.
  - Never return a partial snapshot.
- **Determinism:** ordering comes from SPEC.md, such as sorted discovery and source order. It never comes from dictionary or `Set` iteration.
- **Errors:** errors are `ContentError` with the collection, location and pointer filled in. Messages must not contain absolute paths.
- **Bounds:** respect `ContentLimits`. Check `Task.checkCancellation()` between files and at least every 1,024 entries.
- **Dependencies:**
  - Use the portfolio packages: Swift-JSON, Swift-GFM, Swift-Liquid, Swift-YAML, Swift-TOML and Swift-CSV.
  - Do not reimplement parsers or vendor C libraries here.
  - A new dependency needs an ADR.
- **Package boundaries:**
  - The core target `ContentCollections` must not import Liquid, Vapor, NIO, or any format target other than JSON.
  - The Liquid adapter is the `ContentCollectionsLiquid` target of the root package (ADR 0018). Only it imports Liquid, behind the `Liquid` trait; the CLI sits behind `CLI` (ADR 0021). Keep both dependencies trait-conditional.
- **Simplicity:** keep it simple. Plain limits plus Task cancellation are enough. Do not reintroduce budget ledgers, escrow and leases, authority tokens, issuing gateways or custom binary codecs without an ADR that justifies them against a concrete need.

## Tests

- Use Swift Testing (`import Testing`). Test names describe behavior, for example `@Test("dangling reference names entry and pointer")`.
- **Every `ContentError.Code` has at least one negative test.** Also test:
  - missing vs `null` vs wrong kind;
  - duplicate keys and duplicate IDs;
  - limit overflow;
  - a failed reload keeping the previous snapshot.
- Prefer small content trees written by the test itself (see `TempContent` in the tests). Larger fixtures go in `Tests/<Target>Tests/Fixtures/`.
- No placeholder tests, no skipped tests, no tests that only assert that code compiles.

## Earlier implementation

The spec-v0 implementation was removed in slice S1. Its code, tests, fixtures and process documents are preserved at tag `archive/spec-v0-implementation`. Reuse ideas from it deliberately. The atlas fixtures of the S00–S15 packets remain available as test inspiration in the archived specification (`Documentation/Archive/README.md`).
