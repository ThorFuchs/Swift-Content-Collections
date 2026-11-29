#!/usr/bin/env bash
# The same complete qualification is used by Studio CI and direct runs.
set -euo pipefail

root=${SCC_QUALIFY_SOURCE_ROOT:-$(git rev-parse --show-toplevel)}
cd "$root"
expected=${1:-$(git rev-parse HEAD)}
actual=$(git rev-parse HEAD)
if [[ ! "$expected" =~ ^[0-9a-f]{40}$ || "$actual" != "$expected" ]]; then
  echo "Expected an exact commit matching HEAD" >&2; exit 2
fi
tree=$(git rev-parse HEAD^{tree})

platform=$(uname -s)
architecture=$(uname -m)
if [[ -n "${SCC_EXPECT_ARCH:-}" && "$architecture" != "$SCC_EXPECT_ARCH" ]]; then
  echo "Expected architecture $SCC_EXPECT_ARCH, got $architecture" >&2; exit 2
fi
if [[ "${SCC_REQUIRE_STUDIO_VOLUME:-0}" == 1 ]]; then
  [[ "$platform" == Darwin ]] || { echo "Studio volume check requires macOS" >&2; exit 2; }
  mount | grep -q ' on /Volumes/Backup (' || { echo 'Backup is not mounted' >&2; exit 2; }
  test -w /Volumes/Backup/GitHub-Runners/swift-content-collections/_work || {
    echo 'SCC Backup workspace is not writable' >&2; exit 2;
  }
  free_kib=$(df -Pk /Volumes/Backup | awk 'NR == 2 { print $4 }')
  [[ "$free_kib" =~ ^[0-9]+$ && "$free_kib" -ge 20971520 ]] || {
    echo 'Studio Backup needs at least 20 GiB free before macOS qualification' >&2; exit 2;
  }
fi

if [[ -n "${SCC_QUALIFY_LOCK_ROOT:-}" ]]; then
  lock_root=$SCC_QUALIFY_LOCK_ROOT
elif [[ "$platform" == Darwin ]] && mount | grep -q ' on /Volumes/Backup (' && \
     test -w /Volumes/Backup/GitHub-Runners/swift-content-collections/_work; then
  lock_root=/Volumes/Backup/GitHub-Runners/swift-content-collections/locks
elif [[ "$platform" == Linux && -d /scc-locks ]]; then
  lock_root=/scc-locks
elif [[ "$platform" == Linux && -d "${HOME:-}/actions-runners/swift-content-collections/locks" ]]; then
  lock_root=$HOME/actions-runners/swift-content-collections/locks
else
  lock_root=${TMPDIR:-/tmp}/scc-qualification-locks
fi
mkdir -p "$lock_root"
lock="$lock_root/active"
if ! mkdir "$lock" 2>/dev/null; then
  echo "Another SCC qualification holds $lock; do not remove an active lock" >&2; exit 1
fi
printf 'host=%s\npid=%s\ncommit=%s\n' "$(hostname)" "$$" "$actual" > "$lock/owner"
if ! work=$(mktemp -d "${TMPDIR:-/tmp}/scc-qualify.XXXXXX"); then
  rm -f "$lock/owner"; rmdir "$lock"; exit 1
fi
complete=0
lock_snapshot=0
lockfiles=(Package.resolved Integrations/Swift-Content-Collections-Liquid/Package.resolved
           Examples/Basics/Package.resolved Examples/Blog/Package.resolved Examples/Website/Package.resolved)

hash_locks() {
  for file in "${lockfiles[@]}"; do
    test -f "$file"
    if command -v sha256sum >/dev/null 2>&1; then sha256sum "$file"; else shasum -a 256 "$file"; fi
  done
}

finish() {
  local result=$?
  trap - EXIT
  if [[ "$lock_snapshot" == 1 ]]; then
    if ! hash_locks > "$work/after" || ! cmp -s "$work/before" "$work/after"; then
      echo 'ERROR: a qualification lockfile changed' >&2
      [[ "$result" != 0 ]] || result=1
    else
      echo 'Lockfile SHA-256 after qualification (unchanged):'
      cat "$work/after"
    fi
    if ! git diff --quiet HEAD -- "${lockfiles[@]}" || ! git diff --cached --quiet HEAD -- "${lockfiles[@]}"; then
      echo 'ERROR: qualification lockfiles differ from the source commit' >&2
      [[ "$result" != 0 ]] || result=1
    fi
  fi
  if ! git diff --quiet || ! git diff --cached --quiet; then
    echo 'ERROR: tracked source files changed during qualification' >&2
    [[ "$result" != 0 ]] || result=1
  fi
  if [[ $(git rev-parse HEAD) != "$actual" || $(git rev-parse HEAD^{tree}) != "$tree" ]]; then
    echo 'ERROR: source commit or tree changed during qualification' >&2
    [[ "$result" != 0 ]] || result=1
  fi
  rm -rf "$work"
  rm -f "$lock/owner"
  rmdir "$lock" || { echo "ERROR: could not release $lock" >&2; [[ "$result" != 0 ]] || result=1; }
  if [[ "$result" == 0 && "$complete" == 1 ]]; then
    echo "QUALIFICATION PASS commit=$actual platform=$platform architecture=$architecture"
  else
    [[ "$result" != 0 ]] || result=1
    echo "QUALIFICATION FAIL exit=$result commit=$actual platform=$platform architecture=$architecture" >&2
  fi
  exit "$result"
}
trap finish EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

echo "Source commit: $actual"
echo "Source tree: $tree"
echo "Platform: $(uname -sm)"
swift_version=$(swift --version)
printf '%s\n' "$swift_version"
printf '%s\n' "$swift_version" | grep -Eq 'Swift version 6[.]4[.]2([[:space:]]|$)' || {
  echo 'Expected Swift 6.4.2' >&2; exit 2;
}
if [[ "$platform" == Darwin ]]; then
  xcode_version=$(xcodebuild -version)
  printf '%s\n' "$xcode_version"
  printf '%s\n' "$xcode_version" | grep -qx 'Xcode 27.2' || { echo 'Expected Xcode 27.2' >&2; exit 2; }
fi
git diff --quiet && git diff --cached --quiet || { echo 'Tracked source is not clean' >&2; exit 2; }
git diff --quiet HEAD -- "${lockfiles[@]}" && git diff --cached --quiet HEAD -- "${lockfiles[@]}" || {
  echo 'Lockfiles do not match the source commit' >&2; exit 2;
}
hash_locks > "$work/before"
lock_snapshot=1
echo 'Lockfile SHA-256 before qualification:'
cat "$work/before"
if (echo > /dev/tcp/127.0.0.1/18081) 2>/dev/null; then
  echo 'Website qualification port 18081 is already in use' >&2; exit 1
fi

jobs=${SCC_SWIFT_JOBS:-2}
[[ "$jobs" =~ ^[1-9][0-9]*$ ]] || { echo 'SCC_SWIFT_JOBS must be positive' >&2; exit 2; }
test_jobs=${SCC_TEST_JOBS:-2}
[[ "$test_jobs" =~ ^[1-9][0-9]*$ ]] || { echo 'SCC_TEST_JOBS must be positive' >&2; exit 2; }
# Swift Testing otherwise starts many schema-heavy tests at once, even when
# SwiftPM compilation uses --jobs. This limits parallelism, not test selection.
export SWT_EXPERIMENTAL_MAXIMUM_PARALLELIZATION_WIDTH="$test_jobs"
echo "SwiftPM compilation jobs: $jobs; Swift Testing maximum parallelization width: $test_jobs"
echo 'Running root build'
swift build --force-resolved-versions --jobs "$jobs"
echo 'Running root release tests'
swift test -c release --force-resolved-versions --jobs "$jobs"
echo 'Running root debug tests'
swift test --force-resolved-versions --jobs "$jobs"
echo 'Running Liquid adapter release tests'
swift test -c release --force-resolved-versions --jobs "$jobs" --package-path Integrations/Swift-Content-Collections-Liquid
echo 'Running Liquid adapter debug tests'
swift test --force-resolved-versions --jobs "$jobs" --package-path Integrations/Swift-Content-Collections-Liquid
echo 'Running CLI, examples, exact HTML and Website HTTP qualification'
bash Scripts/qualify-examples.sh

# The pinned Linux container intentionally has no Python. Use the installed Swift
# toolchain to verify every checked-out Git revision against every tracked lockfile.
cat > "$work/check-pins.swift" <<'SWIFT'
import Foundation

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let paths = ["Package.resolved", "Integrations/Swift-Content-Collections-Liquid/Package.resolved",
             "Examples/Basics/Package.resolved", "Examples/Blog/Package.resolved", "Examples/Website/Package.resolved"]
for path in paths {
    let lock = root.appendingPathComponent(path)
    guard let json = try JSONSerialization.jsonObject(with: Data(contentsOf: lock)) as? [String: Any],
          let pins = json["pins"] as? [[String: Any]], !pins.isEmpty else {
        fputs("Invalid lockfile: \(path)\n", stderr); exit(1)
    }
    let build = lock.deletingLastPathComponent().appendingPathComponent(".build")
    guard let workspace = try JSONSerialization.jsonObject(with: Data(contentsOf: build.appendingPathComponent("workspace-state.json"))) as? [String: Any],
          let object = workspace["object"] as? [String: Any], let dependencies = object["dependencies"] as? [[String: Any]] else {
        fputs("Invalid SwiftPM workspace state for \(path)\n", stderr); exit(1)
    }
    var checkouts: [String: String] = [:]
    for dependency in dependencies {
        guard let reference = dependency["packageRef"] as? [String: Any],
              let identity = reference["identity"] as? String,
              let state = dependency["state"] as? [String: Any],
              state["name"] as? String == "sourceControlCheckout",
              let subpath = dependency["subpath"] as? String else { continue }
        guard subpath.range(of: "^[A-Za-z0-9._-]+$", options: .regularExpression) != nil,
              subpath != ".", subpath != "..", checkouts.updateValue(subpath, forKey: identity) == nil else {
            fputs("Invalid or duplicate checkout in \(path)\n", stderr); exit(1)
        }
    }
    for pin in pins {
        guard let name = pin["identity"] as? String,
              name.range(of: "^[a-z0-9._-]+$", options: .regularExpression) != nil,
              let state = pin["state"] as? [String: Any], let expected = state["revision"] as? String,
              expected.range(of: "^[0-9a-f]{40}$", options: .regularExpression) != nil else {
            fputs("Invalid pin in \(path)\n", stderr); exit(1)
        }
        guard let subpath = checkouts[name] else {
            fputs("Missing checkout in \(path): \(name)\n", stderr); exit(1)
        }
        let checkout = build.appendingPathComponent("checkouts/\(subpath)")
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        process.arguments = ["git", "-C", checkout.path, "rev-parse", "HEAD"]
        let output = Pipe(); process.standardOutput = output; process.standardError = FileHandle.nullDevice
        try process.run(); process.waitUntilExit()
        let actual = String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard process.terminationStatus == 0, actual == expected else {
            fputs("Checkout mismatch: \(path) \(name): expected \(expected), got \(actual)\n", stderr); exit(1)
        }
        let status = Process()
        status.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        status.arguments = ["git", "-C", checkout.path, "status", "--porcelain", "--untracked-files=no"]
        let changes = Pipe(); status.standardOutput = changes; status.standardError = FileHandle.nullDevice
        try status.run(); status.waitUntilExit()
        guard status.terminationStatus == 0, changes.fileHandleForReading.readDataToEndOfFile().isEmpty else {
            fputs("Modified checkout: \(path) \(name)\n", stderr); exit(1)
        }
        print("Resolved \(path): \(name) \(state["version"] as? String ?? "revision") \(actual)")
    }
}
SWIFT
echo 'Verifying actual checkout revisions'
swift "$work/check-pins.swift"
complete=1
