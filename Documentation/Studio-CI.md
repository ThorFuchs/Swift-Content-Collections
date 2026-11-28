# Studio qualification

`Scripts/qualify.sh` is the single complete qualification entry point for CI
and direct execution. It checks the exact commit, tree, architecture and Swift
6.4.2 (plus Xcode 27.2 on macOS); records SHA-256 hashes of the five tracked
lockfiles before and after; runs the root build, release/debug root tests,
release/debug Liquid adapter tests, and the complete CLI/example/Website
script; then checks every actual SwiftPM checkout revision against its lockfile.
It fails if a tracked file or lockfile changes, a checkout differs, port 18081
is already in use, or any qualification step fails. The Website script includes
its host tests, CLI validation and export checks, exact HTML fixtures, a real
HTTP request and static/live byte equality.

## Direct execution from the MacBook

From a checkout containing the exact candidate commit:

```bash
bash Scripts/qualify-studio.sh <40-character-commit> both
```

Select `macos` or `linux-arm64` instead of `both` to run only one platform.
The launcher creates a Git bundle and fresh isolated checkouts; the Ubuntu VM
does not need GitHub credentials. macOS executes natively with Xcode 27.2. Linux
executes natively as ARM64 in the existing Ubuntu VM, in the exact Swift 6.4.2
image used by CI. The launcher extracts `qualify.sh` from the specified commit;
for older baseline commits that predate it, it uses the current external script
and records that fact and the script's SHA-256. No GitHub Actions job or
hosted-runner billing is involved.
Keep the SSH connection open for the duration. If it is interrupted, inspect
the retained logs and rerun the affected qualification; do not treat an
interrupted run as successful.

The Mac Studio workspaces, platform logs and `summary.txt` are retained under
`/Volumes/Backup/GitHub-Runners/swift-content-collections/direct/`. The Linux
workspace is retained separately inside the VM, and its path is recorded in
the summary. The launcher records both exit codes and the ordered Swift Testing
counts. These two platforms are
**PARTIAL** qualification: native Linux x86_64 is still required.

Each platform has a shared SCC lock outside the checkout. Studio CI and direct
runs use the same lock for that platform, so they cannot share port 18081 or a
build directory concurrently. A run refuses to remove an existing lock. If a
process is forcibly killed and leaves one behind, inspect its `owner` file and
confirm that no qualification is running before manually removing the stale
`active` directory. Do not remove another project's runner, checkout or logs.
Before scheduling, check MCP, EngineBench and other Studio workloads. The
direct macOS process runs at lower priority; the VM container is limited to two
CPUs and 6 GiB. The root and adapter build/test commands default to two SwiftPM
jobs, adjustable with `SCC_SWIFT_JOBS` when running the shared entry point.
The unchanged example script retains its own SwiftPM defaults. Swift Testing is also capped
at two concurrent tests using the Swift 6.4.2 testing runtime's
`SWT_EXPERIMENTAL_MAXIMUM_PARALLELIZATION_WIDTH` setting; `SCC_TEST_JOBS` changes
that cap. The cap does not select or omit tests.

## GitHub Actions

Automatic CI and owner-initiated `workflow_dispatch` run the same script on
the dedicated `scc-studio` macOS and Linux ARM64 runners. The macOS job checks
that Backup is mounted, writable and has at least 20 GiB free before checkout;
direct macOS runs make the same check before creating their workspace. A
Linux-only direct run requires 1 GiB on Backup for its bundle and logs; its
build lives in the VM. The Linux job uses the
pinned OCI index `sha256:23d9b28ad97fb1cf1999edc3a0cb265ee915ed42299a9344e7173d5a6d2b05f4`.
Both use the exact PR head or dispatched commit. There is no hosted fallback.
Only the private repository and trusted same-repository PR authors are admitted;
fork code is never run on these persistent runners. PR orchestration uses
`pull_request_target` so the trust gate comes from the base branch rather than
the proposed head. Only after that gate passes is the exact head checked out;
the token is read-only, no secrets are passed, and checkout credentials are not
persisted. Revisit the runner access policy before making the repository public.
Because the PR event uses the base workflow, qualify a proposed workflow change
with an owner-dispatched run of its branch before merging it.

`Qualification completeness` deliberately reports **PARTIAL** and fails when
native x86_64 was not run, even if both Studio jobs pass. There is no registered
native SCC x86_64 runner. The `Linux x86_64` lane is available only through an
owner-initiated `workflow_dispatch` with `native_x86_64=true`; choosing it is an
explicit authorization to use a paid hosted runner. Do not select it merely to
retry the Studio jobs. An emulated ARM-hosted AMD64 container would be
supplemental evidence only, not native x86_64 qualification.

After an approved x86_64 run, require all three native results for the same
commit and tree before treating qualification as complete. Do not merge or tag
solely because the two Studio lanes passed.
