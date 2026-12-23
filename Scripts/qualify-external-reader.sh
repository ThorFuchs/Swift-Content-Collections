#!/usr/bin/env bash
# Builds and runs Examples/Reader as packages outside this repository.
#
#   Scripts/qualify-external-reader.sh --release 1.1.1            Content Collections from its GitHub release
#   Scripts/qualify-external-reader.sh --checkout .               Content Collections from a checkout
#   ... --project DIR [--database FILE]                           also reads content of the same layout from a local path
#   ... --keep DIR                                                leaves the packages in DIR, which must not exist
#
# Two packages, because they answer two questions:
#   client    the reader on files, with the published library as its only dependency
#   capture   the reader on files and SQLite, with a copy of the capture code from Examples/SQLite, which is no product
# Each package resolves exactly one Content Collections; the script checks which one. Nothing from --project or
# --database is copied or printed beyond the title, edition names and passage IDs.
set -euo pipefail

repository=$(cd "$(dirname "$0")/.." && pwd)
examples="$repository/Examples"
release= checkout= keep= arguments=()
while [[ $# -gt 0 ]]; do
  [[ $# -ge 2 ]] || { echo "missing value for $1" >&2; exit 64; }
  case "$1" in
    --release) release=$2 ;;
    --checkout) checkout=$(cd "$2" && pwd) ;;
    --keep) keep=$2 ;;
    --project) arguments+=(--project "$(cd "$2" && pwd)") ;;
    --database) arguments+=(--database "$(cd "$(dirname "$2")" && pwd)/$(basename "$2")") ;;
    *) echo "unknown option $1" >&2; exit 64 ;;
  esac
  shift 2
done
if [[ -n "$release" && -n "$checkout" ]] || [[ -z "$release$checkout" ]]; then
  echo "give either --release or --checkout" >&2; exit 64
fi

if [[ -n "$keep" ]]; then
  mkdir "$keep"; work=$(cd "$keep" && pwd)
else
  work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
fi
if [[ -n "$release" ]]; then
  library=".package(url: \"https://github.com/ThorFuchs/Swift-Content-Collections.git\", exact: \"$release\", traits: [])"
else
  library=".package(name: \"Swift-Content-Collections\", path: \"$checkout\", traits: [])"
fi

# Prints the packages of a graph and fails unless it holds the one Content Collections that was asked for.
show_graph() {
  swift package --package-path "$1" show-dependencies --format json > "$1/graph.json"
  python3 - "$1/graph.json" "$release" "$checkout" <<'EOF'
import json, os, sys
graph, release, checkout = json.load(open(sys.argv[1])), sys.argv[2], sys.argv[3]
found = {}
def visit(package):
    for child in package["dependencies"]:
        found.setdefault(child["identity"], set()).add((child["version"], child["url"]))
        visit(child)
visit(graph)
for identity, places in sorted(found.items()):
    print(" ", identity, ", ".join(sorted(version for version, _ in places)))
(version, url), = found["swift-content-collections"]
assert version == release if release else os.path.realpath(url) == os.path.realpath(checkout), (version, url)
EOF
}

swift --version 2>&1 | grep -E 'Swift version|Target'
[[ -z "$checkout" ]] || echo "Checkout: $(git -C "$checkout" describe --always --dirty 2>/dev/null || echo 'no Git revision')"

client="$work/client"
mkdir -p "$client/Sources"
cp -R "$examples/Reader/Sources/EditionReader" "$examples/Reader/Sources/ReadFiles" "$client/Sources/"
cat > "$client/Package.swift" <<EOF
// swift-tools-version: 6.4
import PackageDescription

let content = Target.Dependency.product(name: "ContentCollections", package: "Swift-Content-Collections")
let package = Package(
    name: "FileReader",
    platforms: [.macOS(.v15), .iOS(.v18)],
    dependencies: [$library],
    targets: [
        .target(name: "EditionReader", dependencies: [content]),
        .executableTarget(name: "ReadFiles", dependencies: [content, "EditionReader"]),
    ]
)
EOF
echo 'client: files only'
swift build --package-path "$client"
show_graph "$client"
swift run --package-path "$client" --skip-build ReadFiles "$examples/Reader/project" "$examples/Reader/expected-reading.json"

capture="$work/capture"
mkdir -p "$capture/Sources" "$capture/Tests"
cp -R "$examples/Reader/Sources/." "$examples/SQLite/Sources/SQLiteContent" \
  "$examples/Publication/Sources/DirectoryCapture" "$examples/Publication/Sources/PublicationControl" "$capture/Sources/"
cp -R "$examples/Reader/Tests/." "$capture/Tests/"
cp -R "$examples/Reader/project" "$examples/Reader/expected-reading.json" "$capture/"
cat > "$capture/Package.swift" <<EOF
// swift-tools-version: 6.4
import PackageDescription

let content = Target.Dependency.product(name: "ContentCollections", package: "Swift-Content-Collections")
let json = Target.Dependency.product(name: "JSON", package: "Swift-JSON")
let sqlite = Target.Dependency.product(name: "SQLiteSwift", package: "Swift-SQLite")
let package = Package(
    name: "ExternalReader",
    platforms: [.macOS(.v15), .iOS(.v18)],
    dependencies: [
        $library,
        .package(url: "https://github.com/ThorFuchs/Swift-JSON.git", from: "2.0.0"),
        .package(url: "https://github.com/ThorFuchs/Swift-SQLite.git", from: "1.7.0"),
    ],
    targets: [
        .target(name: "DirectoryCapture", dependencies: [content]),
        .target(name: "SQLiteContent", dependencies: [content, sqlite, json]),
        .target(name: "EditionReader", dependencies: [content]),
        .target(name: "EditionRecords", dependencies: [content, "SQLiteContent"]),
        .target(name: "PublicationControl"),
        .target(name: "EditionPublication", dependencies: [
            content, json, "DirectoryCapture", "EditionReader", "EditionRecords", "PublicationControl", "SQLiteContent",
        ]),
        .target(name: "EditionFixture", dependencies: [sqlite]),
        .executableTarget(name: "ReadFiles", dependencies: [content, "EditionReader"]),
        .executableTarget(name: "Reader", dependencies: [
            content, "DirectoryCapture", "EditionReader", "EditionRecords", "EditionFixture",
        ]),
        .executableTarget(name: "PublishEditions", dependencies: [
            content, "EditionReader", "EditionPublication", "EditionFixture", "PublicationControl",
        ]),
        .testTarget(name: "EditionReaderTests", dependencies: [
            content, "DirectoryCapture", "EditionReader", "EditionRecords", "EditionPublication", "EditionFixture", "PublicationControl",
            "SQLiteContent",
        ]),
    ]
)
EOF
echo 'capture: files and SQLite'
swift build --package-path "$capture" --build-tests
show_graph "$capture"
swift test --package-path "$capture" --skip-build
swift run --package-path "$capture" --skip-build Reader > "$work/reader.txt"
cmp "$work/reader.txt" "$examples/Reader/expected-reader.txt"
if [[ ${#arguments[@]} -gt 0 ]]; then
  swift run --package-path "$capture" --skip-build Reader "${arguments[@]}"
fi
