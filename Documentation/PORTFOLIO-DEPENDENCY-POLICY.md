# Swift portfolio dependency policy

Published libraries should compose with independently versioned packages. A manifest's supported range describes what a consumer may resolve; a lockfile and qualification record identify the concrete revisions actually tested. A green run does not prove every future version in the range.

1. For a stable library, use `from:` with a justified minimum and the compatible major-version boundary.
2. For a pre-1.0 library, normally use `.upToNextMinor(from:)` with a justified minimum. Use an explicit bounded range when a known compatibility boundary warrants it.
3. Exact versions and revisions in distributable library manifests require a documented technical reason. Unreleased sibling branches are temporary development arrangements, not final public release dependencies.
4. Pin CI actions, security-sensitive infrastructure, lockfiles and qualification witnesses to reproducible identities. These pins are distinct from public compatibility requirements.
5. Qualify dependency upgrades through actual resolution, compilation and relevant semantic tests, recording resolved versions and revisions. Include independent consumer graphs where composition matters.
6. Do not broaden across an incompatible major or pre-1.0 minor boundary, or change a prerelease constraint, without demonstrating compatibility. Preserve documented platform and qualification limitations.
