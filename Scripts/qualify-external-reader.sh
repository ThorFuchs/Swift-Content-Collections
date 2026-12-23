#!/usr/bin/env bash
# Builds and tests Examples/Reader as a package outside this repository.
#
#   Scripts/qualify-external-reader.sh --release 1.1.1            Content Collections from its GitHub release
#   Scripts/qualify-external-reader.sh --checkout .               Content Collections from a checkout
#   ... --project DIR [--database FILE]                           also reads content of the same layout from a local path
#   ... --keep DIR                                                leaves the package in DIR, which must not exist
#
# The package holds copies of the reader, the capture and the producer, and depends only on Content Collections,
# Swift-JSON and Swift-SQLite. Each run resolves exactly one Content Collections. Nothing from --project or --database
# is copied or printed beyond the edition names, passage IDs and title.
set -euo pipefail

repository=$(cd "$(dirname "$0")/.." && pwd)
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
  mkdir "$keep"; consumer=$(cd "$keep" && pwd)
else
  consumer=$(mktemp -d); trap 'rm -rf "$consumer"' EXIT
fi
if [[ -n "$release" ]]; then
  dependency=".package(url: \"https://github.com/ThorFuchs/Swift-Content-Collections.git\", exact: \"$release\", traits: [])"
else
  dependency=".package(name: \"Swift-Content-Collections\", path: \"$checkout\", traits: [])"
fi

examples="$repository/Examples"
mkdir "$consumer/Sources" "$consumer/Tests"
cp -R "$examples/Reader/Sources/." "$examples/SQLite/Sources/SQLiteContent" "$examples/Publication/Sources/DirectoryCapture" "$consumer/Sources/"
cp -R "$examples/Reader/Tests/." "$consumer/Tests/"
cp -R "$examples/Reader/project" "$examples/Reader/expected-reading.json" "$consumer/"
cat > "$consumer/Package.swift" <<EOF
// swift-tools-version: 6.4
import PackageDescription

let content = Target.Dependency.product(name: "ContentCollections", package: "Swift-Content-Collections")
let sqlite = Target.Dependency.product(name: "SQLiteSwift", package: "Swift-SQLite")
let package = Package(
    name: "ExternalReader",
    platforms: [.macOS(.v15), .iOS(.v18)],
    dependencies: [
        $dependency,
        .package(url: "https://github.com/ThorFuchs/Swift-JSON.git", from: "2.0.0"),
        .package(url: "https://github.com/ThorFuchs/Swift-SQLite.git", from: "1.7.0"),
    ],
    targets: [
        .target(name: "DirectoryCapture", dependencies: [content]),
        .target(name: "SQLiteContent", dependencies: [content, sqlite, .product(name: "JSON", package: "Swift-JSON")]),
        .target(name: "EditionReader", dependencies: [content, "SQLiteContent"]),
        .target(name: "EditionFixture", dependencies: [sqlite]),
        .executableTarget(name: "Reader", dependencies: [content, "DirectoryCapture", "EditionReader", "EditionFixture"]),
        .testTarget(name: "EditionReaderTests", dependencies: [content, "DirectoryCapture", "EditionReader", "EditionFixture", "SQLiteContent"]),
    ]
)
EOF

swift build --package-path "$consumer" --build-tests
swift test --package-path "$consumer" --skip-build
swift run --package-path "$consumer" --skip-build Reader > "$consumer/output.txt"
cmp "$consumer/output.txt" "$examples/Reader/expected-reader.txt"
if [[ ${#arguments[@]} -gt 0 ]]; then
  swift run --package-path "$consumer" --skip-build Reader "${arguments[@]}"
fi

if [[ -n "$checkout" ]]; then
  if grep -q '"identity" : "swift-content-collections"' "$consumer/Package.resolved"; then
    echo 'the checkout run also resolved a released Content Collections' >&2; exit 1
  fi
  echo "Content Collections: checkout $(git -C "$checkout" rev-parse --short HEAD 2>/dev/null || echo unknown)"
else
  [[ $(grep -c '"identity" : "swift-content-collections"' "$consumer/Package.resolved") -eq 1 ]]
fi
python3 - "$consumer/Package.resolved" <<'EOF'
import json, sys
for pin in json.load(open(sys.argv[1]))["pins"]:
    print(f'{pin["identity"]} {pin["state"].get("version") or pin["state"]["revision"]}')
EOF
swift --version 2>&1 | grep -E 'Swift version|Target'
