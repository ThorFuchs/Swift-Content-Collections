#!/usr/bin/env bash
# Builds one DocC archive per library product. Warnings (an unresolved link, a missing topic) fail the build.
#
#   bash Scripts/Docs/docc.sh OUT [SOURCE]
#
# SOURCE is the checkout to document, by default this one. OUT must be new or empty; it receives
# <Module>.doccarchive for each module and modules.txt. Runs on Linux and macOS: no module has an API that
# only an Apple SDK provides.
#
# Optional environment, set by Scripts/Docs/site.sh:
#   DOCS_HOSTING_BASE  the site's path prefix, such as Swift-Content-Collections; each archive is then built
#                      to be served from /<prefix>/<Module>/
#   DOCS_SOURCE_URL    a GitHub blob URL of the documented commit; symbol pages link to their declaration
#
# Adapted from Scripts/CI/docs.sh of Swift Math Engine (Apache-2.0).
set -euo pipefail

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
[[ $# -ge 1 ]] || { echo "usage: docc.sh OUT [SOURCE]" >&2; exit 2; }
mkdir -p "$1"
out="$(cd "$1" && pwd)"
[[ -z "$(ls -A "$out")" ]] || { echo "error: $out is not empty" >&2; exit 2; }
source_dir="$(cd "${2:-$repo}" && pwd)"
cd "$source_dir"

modules=(ContentCollections ContentCollectionsMarkdown ContentCollectionsYAML ContentCollectionsTOML
         ContentCollectionsCSV ContentCollectionsLiquid)
docc=(docc)
if [[ "$(uname -s)" == Darwin ]]; then docc=(xcrun docc); fi

log="$(swift package --force-resolved-versions dump-symbol-graph --minimum-access-level public 2>&1)" || { echo "$log"; exit 1; }
graphs="$(sed -n 's/^Files written to //p' <<<"$log" | tail -1)"
[[ -d "$graphs" ]] || { echo "$log"; echo "error: no symbol graphs" >&2; exit 1; }

for module in "${modules[@]}"; do
  options=()
  if [[ -n "${DOCS_HOSTING_BASE:-}" ]]; then
    options+=(--transform-for-static-hosting --hosting-base-path "$DOCS_HOSTING_BASE/$module")
  fi
  if [[ -n "${DOCS_SOURCE_URL:-}" ]]; then
    options+=(--source-service github --source-service-base-url "$DOCS_SOURCE_URL" --checkout-path "$source_dir")
  fi
  mkdir -p "$out/symbols/$module"
  cp "$graphs/$module.symbols.json" "$out/symbols/$module/"
  cp "$graphs/$module"@*.symbols.json "$out/symbols/$module/" 2>/dev/null || true
  echo "== $module"
  "${docc[@]}" convert "Sources/$module/$module.docc" \
    --fallback-display-name "$module" --fallback-bundle-identifier "swift-content-collections.$module" \
    --additional-symbol-graph-dir "$out/symbols/$module" --output-path "$out/$module.doccarchive" \
    ${options[@]+"${options[@]}"} --warnings-as-errors
  echo "$module" >> "$out/modules.txt"
done
