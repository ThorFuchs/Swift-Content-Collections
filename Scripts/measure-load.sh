#!/usr/bin/env bash
# Measures loads of generated records in release mode, with a release of the library or with a checkout.
#
#   Scripts/measure-load.sh (--release VERSION | --checkout DIRECTORY) [--quick] [--build DIRECTORY]
#
# Prints Markdown tables. It builds copies of the sources in a temporary directory, so that both variants use the same
# code and the same toolchain, and removes everything at the end. Close other programs first. `--quick` leaves out
# 25,000 records, and `--build` keeps the build for the next run. There are no thresholds: a time says something about one machine.
set -euo pipefail

release= checkout= quick= build=
while [[ $# -gt 0 ]]; do
  case "$1" in
    --release) release="$2"; shift 2 ;;
    --checkout) checkout=$(cd "$2" && pwd -P); shift 2 ;;
    --quick) quick=1; shift ;;
    --build) mkdir -p "$2"; build=$(cd "$2" && pwd -P); shift 2 ;;
    *) echo "unknown argument: $1" >&2; exit 64 ;;
  esac
done
if [[ -n "$release" && -n "$checkout" ]] || [[ -z "$release$checkout" ]]; then
  echo "give either --release or --checkout" >&2; exit 64
fi
examples=$(cd "$(dirname "$0")/../Examples" && pwd -P)
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
build=${build:-$work}
if [[ -n "$release" ]]; then
  library=".package(url: \"https://github.com/ThorFuchs/Swift-Content-Collections.git\", exact: \"$release\", traits: [])"
else
  library=".package(name: \"Swift-Content-Collections\", path: \"$checkout\", traits: [])"
fi

rm -rf "$build/package/Sources"; mkdir -p "$build/package/Sources"
cp -R "$examples/Load/Sources/." "$examples/SQLite/Sources/SQLiteContent" "$examples/Publication/Sources/DirectoryCapture" "$build/package/Sources/"
cat > "$build/package/Package.swift" <<EOF
// swift-tools-version: 6.4
import PackageDescription

let content = Target.Dependency.product(name: "ContentCollections", package: "Swift-Content-Collections")
let json = Target.Dependency.product(name: "JSON", package: "Swift-JSON")
let sqlite = Target.Dependency.product(name: "SQLiteSwift", package: "Swift-SQLite")
let package = Package(
    name: "MeasureLoad",
    platforms: [.macOS(.v15)],
    dependencies: [
        $library,
        .package(url: "https://github.com/ThorFuchs/Swift-JSON.git", exact: "2.0.1"),
        .package(url: "https://github.com/ThorFuchs/Swift-SQLite.git", exact: "1.7.0"),
    ],
    targets: [
        .target(name: "DirectoryCapture", dependencies: [content]),
        .target(name: "SQLiteContent", dependencies: [content, sqlite, json]),
        .target(name: "LoadCases", dependencies: [content, sqlite, "DirectoryCapture", "SQLiteContent"]),
        .executableTarget(name: "MeasureLoad", dependencies: [content, json, sqlite, "LoadCases"]),
    ]
)
EOF
swift build -c release --package-path "$build/package" > "$build/build.log" 2>&1 || { cat "$build/build.log" >&2; exit 1; }
tool="$(swift build -c release --package-path "$build/package" --show-bin-path)/MeasureLoad"

echo "Library: ${release:-checkout $(git -C "$checkout" describe --always --dirty --tags 2>/dev/null || echo 'without a Git revision')}"
swift --version 2>&1 | grep -E 'Swift version|Target'
"$tool" environment
if [[ "$(uname)" == Darwin ]]; then sysctl -n machdep.cpu.brand_string; else grep -m 1 'model name' /proc/cpuinfo || uname -m; fi
swift package --package-path "$build/package" show-dependencies --format text | sed -nE 's/^[^A-Za-z0-9]*([a-z0-9-]+)<.*@([^@>]+)>.*$/  \1 \2/p' | sort -u

# measure MODE DATA COUNT ARGUMENTS...
measure() { local mode="$1" data="$2" count="$3"; shift 3; "$tool" "$mode" "$work/$data" "$count" "$@"; }
sizes=(20 500 5000); [[ -n "$quick" ]] || sizes+=(25000)
repeats() { if (( $1 <= 500 )); then echo 15; elif (( $1 <= 5000 )); then echo 7; else echo 3; fi; }

echo; echo 'Data, checked against the generator before anything is measured'
for count in "${sizes[@]}"; do
  mkdir "$work/one-$count"; measure generate "one-$count" "$count"
  measure verify "one-$count" "$count" --raised
  if (( count > 1000 )); then
    mkdir "$work/shards-$count"; measure generate "shards-$count" "$count" --shards 1000
    measure verify "shards-$count" "$count" --shards 1000 --raised
  fi
done

echo; echo 'Milliseconds: median (smallest-largest) of the repeated runs in one process; the first run separately'
echo '| Passages | Limits and files | Source | First run | Total | Read | of it in the transaction | Rows to JSON | Load |'
echo '|---:|---|---|---:|---:|---:|---:|---:|---:|'
for count in "${sizes[@]}"; do
  n=$(repeats "$count")
  for source in directory stored query; do measure time "one-$count" "$count" "$source" --repeats "$n"; done
  measure time "one-$count" "$count" query --prepared --repeats "$n"
  measure time "one-$count" "$count" query --unchecked --repeats "$n"
  if (( count > 1000 )); then
    for source in directory stored query; do measure time "shards-$count" "$count" "$source" --shards 1000 --repeats "$n"; done
    measure time "shards-$count" "$count" query --shards 1000 --prepared --repeats "$n"
    measure time "one-$count" "$count" stored --raised --repeats "$n"
    if (( count > 5000 )); then measure time "one-$count" "$count" query --raised --repeats "$n"; fi
  fi
done

echo; echo 'Milliseconds in turn, with the same bytes: parsing the record files, a load, and `ContentStore.reload`'
echo '| Passages | Limits and files | Source | Parse, values | Parse with positions | Load | Load and activate |'
echo '|---:|---|---|---:|---:|---:|---:|'
for count in "${sizes[@]}"; do
  if (( count > 1000 )); then measure compare "shards-$count" "$count" query --shards 1000 --repeats "$(repeats "$count")"
  else measure compare "one-$count" "$count" query --repeats "$(repeats "$count")"; fi
done

# Three processes for each case; prints the smallest and the largest peak.
memory() {
  local lines
  lines=$(for _ in 1 2 3; do measure memory "$@"; done | sort -V)
  echo "$(head -n 1 <<< "$lines")-$(tail -n 1 <<< "$lines" | sed 's/.*| //') |"
}
echo; echo 'Largest resident memory of a process that does only this, in MiB (smallest-largest of three processes)'
echo '| Passages | Limits and files | Source | MiB |'
echo '|---:|---|---|---:|'
memory one-20 20 query --idle
for count in "${sizes[@]}"; do
  if (( count > 1000 )); then data=shards-$count options=(--shards 1000); else data=one-$count options=(); fi
  for source in directory stored query; do memory "$data" "$count" "$source" ${options[@]+"${options[@]}"}; done
  memory "$data" "$count" query ${options[@]+"${options[@]}"} --retain
  memory "$data" "$count" query ${options[@]+"${options[@]}"} --prepared
done
